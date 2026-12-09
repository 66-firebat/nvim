#!/usr/bin/env python3
"""Rank candidate bookmark names against a code line using static embeddings.

WHY THIS EXISTS
    Bookmark names are typed by hand, and the useful ones ("off by one error",
    "auth token", "db pooling") are short semantic summaries of the line under
    the cursor.  This script scores *candidate names* against the bookmarked
    line + its surrounding context, so the picker can show the most relevant
    ones first.

WHY IT RE-IMPLEMENTS MODEL2VEC INSTEAD OF `import model2vec`
    `model2vec` is not packaged in nixpkgs, but all three of its real
    dependencies are (numpy, tokenizers, safetensors).  A Model2Vec model is
    just a token->vector lookup table with no neural network at inference
    time, so inference is:

        tokenize -> drop [CLS]/[SEP] -> mean the token vectors -> L2 normalise

    That is the whole forward pass.  It was verified against the real
    `model2vec` package for minishlab/potion-base-8M and matches to
    cosine 1.000000.

    The model file (model.safetensors, ~30MB) is fetched from the HF cache or
    downloaded once via `huggingface_hub`.

INPUT  (stdin, JSON)
    {
      "line":    "local x = foo(bar) -- fix the off by one error",
      "context": ["...surrounding lines..."],       // optional
      "names":   ["off by one error", "auth token"] // the vocabulary
    }

OUTPUT (stdout, JSON)
    {"results": [{"name": "...", "score": 0.63}, ...]}   // sorted, best first

Failure is non-fatal by design: the caller falls back to plain
keyword suggestions, so any error here prints {"results": []}.
"""

from __future__ import annotations

import json
import os
import sys

MODEL_ID = "minishlab/potion-base-8M"

# BERT special tokens: including them in the mean drags every embedding toward
# a shared centroid and measurably changes the result (cosine 0.95 vs 1.00 when
# compared against model2vec's own output).
SPECIAL_TOKEN_IDS = {101, 102}

# Fallback caps when the caller does not pass explicit parameters.  These are
# only safety limits against pathological input; the caller controls the real
# values via `context_lines` / `query_context_words` (see options.lua).
MAX_CONTEXT_LINES = 66
MAX_LINE_CHARS = 4000

# NOTE: this bounds the CONTEXT lines (and the query), not the candidate source.
# It used to be 400, which silently cut a 1200-char LaTeX paragraph down to its
# opening sentence before any candidate was built.  The line is now processed in
# full; `max_name_chars` is what keeps the RESULT short.

# Longest suggestion returned, in characters.  A candidate built from the first
# N words of a long paragraph can run to hundreds of characters, which is
# unreadable in a picker row and hides the difference between similar names
# (two names sharing a 100-char prefix look identical once the row is clipped).
MAX_NAME_CHARS = 70


def _fail(msg: str) -> None:
    """Emit an empty result and log to stderr (never break the caller)."""
    print(f"bookmark_suggest: {msg}", file=sys.stderr)
    json.dump({"results": []}, sys.stdout)


# ── Candidate extraction from the bookmarked line ───────────────────────────

# Words that make a "name" useless: articles, pronouns, conjunctions, and the
# filler verbs that dominate prose ("is", "will", "provide").  A candidate made
# only of these is dropped.
STOPWORDS = {
    "a", "an", "the", "this", "that", "these", "those", "it", "its", "they",
    "them", "their", "we", "our", "you", "your", "he", "she", "his", "her",
    "i", "me", "my", "us", "and", "or", "but", "if", "then", "else", "when",
    "while", "as", "of", "to", "in", "on", "at", "for", "with", "from", "by",
    "is", "are", "was", "were", "be", "been", "being", "will", "would", "can",
    "could", "should", "may", "might", "must", "shall", "do", "does", "did",
    "has", "have", "had", "not", "no", "nor", "so", "than", "too", "very",
    "also", "such", "which", "who", "whom", "what", "where", "why", "how",
    "all", "any", "both", "each", "few", "more", "most", "other", "some",
    "there", "here", "into", "over", "under", "about", "between", "through",
}

# Shortest acceptable candidate, in characters.  Below this a "name" is noise
# ("IoT" gets through at 3, "it" does not).
MIN_CANDIDATE_CHARS = 4

_spacy_nlp = None
_spacy_tried = False


def _get_nlp():
    """Load the spaCy pipeline once per process.

    Returns None when spaCy or its English model is unavailable, in which case
    `_line_candidates` falls back to clause splitting.  Never raises: the whole
    module is best-effort and the caller falls back to a plain prompt.
    """
    global _spacy_nlp, _spacy_tried
    if _spacy_tried:
        return _spacy_nlp
    _spacy_tried = True
    try:
        import spacy  # noqa: PLC0415

        # Only the components needed for noun chunks + sentence boundaries.
        # Disabling the rest roughly halves load time on this short input.
        _spacy_nlp = spacy.load(
            "en_core_web_sm",
            exclude=["ner", "lemmatizer", "textcat"],
        )
    except Exception as exc:  # pragma: no cover - env dependent
        print(f"bookmark_suggest: spaCy unavailable ({exc}); using clauses", file=sys.stderr)
        _spacy_nlp = None
    return _spacy_nlp


def _is_useful(text: str) -> bool:
    """Reject candidates that are only stopwords, or too short to be a name."""
    text = " ".join(text.split())
    if len(text) < MIN_CANDIDATE_CHARS:
        return False
    words = [w for w in text.lower().split() if w.strip(".,;:()[]{}'\"")]
    if not words:
        return False
    # Every word is filler -> useless ("the project", "it is").
    if all(w in STOPWORDS for w in words):
        return False
    # Trailing/leading punctuation only.
    if not any(ch.isalnum() for ch in text):
        return False
    return True


def _clause_candidates(line: str) -> list[str]:
    """Split on clause punctuation without needing any NLP model.

    Commas, semicolons, colons, em/en dashes and parentheses are where prose
    naturally breaks into nameable units.  Also emits sentence-sized pieces so
    a short line still yields something when it has no internal punctuation.
    """
    import re

    text = line
    # Sentence boundaries first, then clause boundaries inside each sentence.
    chunks: list[str] = []
    for sentence in re.split(r"(?<=[.!?])\s+", text):
        for clause in re.split(r"[;:,()\[\]]|\s[-\u2013\u2014]\s+", sentence):
            clause = " ".join(clause.split())
            if clause and _is_useful(clause):
                chunks.append(clause)
    return chunks


def _noun_phrases(line: str) -> list[str]:
    """spaCy noun chunks, e.g. "sensor interfaces", "web-based dashboard"."""
    nlp = _get_nlp()
    if nlp is None:
        return []
    try:
        doc = nlp(line[: nlp.max_length])
    except Exception as exc:  # pragma: no cover - defensive
        print(f"bookmark_suggest: spaCy parse failed ({exc})", file=sys.stderr)
        return []
    out = []
    for chunk in doc.noun_chunks:
        text = " ".join(chunk.text.split())
        # Strip a leading determiner: "the dashboard" -> "dashboard".
        parts = text.split()
        while parts and parts[0].lower().strip(".,;:()[]{}") in STOPWORDS:
            parts = parts[1:]
        text = " ".join(parts)
        if text and _is_useful(text):
            out.append(text)
    return out


def _line_candidates(line: str) -> list[str]:
    """All name-shaped candidates the line can contribute, best first.

    Noun phrases lead (they read like names), then clause splits, then whatever
    survives.  Deduplicated case-insensitively so "Dashboard" and "dashboard"
    are not offered twice.
    """
    ordered: list[str] = []
    for group in (_noun_phrases(line), _clause_candidates(line)):
        for cand in group:
            key = cand.lower()
            if not any(c.lower() == key for c in ordered):
                ordered.append(cand)
    return ordered


def find_model_dir() -> str | None:
    """Return a local directory holding model.safetensors + tokenizer.json.

    Checked in order:
      1. $BOOKMARK_MODEL_DIR          (explicit override)
      2. the HuggingFace hub cache    (already downloaded)
      3. a fresh download via huggingface_hub
    """
    explicit = os.environ.get("BOOKMARK_MODEL_DIR")
    if explicit and os.path.isfile(os.path.join(explicit, "model.safetensors")):
        return explicit

    # 1/2: try the HF cache without network access.
    try:
        from huggingface_hub import snapshot_download  # type: ignore
    except Exception as exc:  # pragma: no cover - env dependent
        _fail(f"huggingface_hub unavailable: {exc}")
        return None

    try:
        return snapshot_download(
            MODEL_ID,
            allow_patterns=["model.safetensors", "tokenizer.json", "config.json"],
            local_files_only=True,
        )
    except Exception:
        pass

    # 3: one-time download.
    try:
        return snapshot_download(
            MODEL_ID,
            allow_patterns=["model.safetensors", "tokenizer.json", "config.json"],
        )
    except Exception as exc:  # pragma: no cover - network dependent
        _fail(f"could not obtain model: {exc}")
        return None


def load_model(model_dir: str):
    import numpy as np
    from safetensors.numpy import load_file
    from tokenizers import Tokenizer

    tok = Tokenizer.from_file(os.path.join(model_dir, "tokenizer.json"))
    emb = load_file(os.path.join(model_dir, "model.safetensors"))["embeddings"]
    return tok, emb.astype(np.float32)


def encode(tok, emb, texts):
    """Mean-of-token-vectors, L2 normalised.  Matches model2vec exactly."""
    import numpy as np

    out = []
    for text in texts:
        ids = [i for i in tok.encode(text).ids if i not in SPECIAL_TOKEN_IDS]
        if not ids:
            out.append(np.zeros(emb.shape[1], dtype=np.float32))
            continue
        vec = emb[ids].mean(axis=0)
        norm = np.linalg.norm(vec)
        out.append(vec / norm if norm > 0 else vec)
    return np.array(out, dtype=np.float32)


def main() -> None:
    try:
        payload = json.load(sys.stdin)
    except Exception as exc:
        _fail(f"bad input: {exc}")
        return

    line = (payload.get("line") or "")
    context = payload.get("context") or []
    names = payload.get("names") or []

    # Caller-controlled limits (see lua/config/options.lua).
    context_lines = int(payload.get("context_lines") or MAX_CONTEXT_LINES)
    max_name_chars = int(payload.get("max_name_chars") or MAX_NAME_CHARS)
    # HARD CAP on how many suggestions come back.  The picker treats this as an
    # absolute limit on the whole list (chunks + history filler), so the scorer
    # must not hand back more than this.
    max_results = int(payload.get("max_results") or 6)
    # Words either side of the cursor word that form the query.  0 = the word
    # alone; -1 = ignore the cursor entirely and use the whole line.
    query_context_words = int(payload.get("query_context_words") or 3)
    cursor_word = (payload.get("cursor_word") or "").strip()
    col = payload.get("col")

    if not line:
        json.dump({"results": []}, sys.stdout)
        return

    # ── Candidates derived from the LINE ────────────────────────────────────
    # WHAT WAS WRONG BEFORE: the line contributed "the first N words" for a few
    # values of N.  That can only ever produce PREFIXES of the line, so a
    # 160-word paragraph yielded five candidates that were all the same opening
    # sentence cut at different lengths — one candidate rendered five times.
    #
    # What a human actually names a bookmark after is a NOUN PHRASE or a short
    # CLAUSE ("sensor interfaces", "web-based dashboard", "real-time
    # visibility"), which can come from anywhere in the paragraph.  So:
    #
    #   1. spaCy noun chunks          — highest quality, needs en_core_web_sm
    #   2. clause split on , ; : — ( ) — fallback / supplement, no dependency
    #
    # Both are filtered by a stopword + length heuristic so we do not offer
    # "the project" or "it".
    for c in _line_candidates(line):
        if c and c not in names:
            names.append(c)

    # Shorten long candidates ONCE, here, so scoring and the returned names use
    # the same string.  An ellipsis marks the cut; `max_name_chars <= 0` means
    # "no limit".
    def shorten(text: str) -> str:
        text = " ".join(str(text).split())
        if 0 < max_name_chars < len(text):
            return text[: max_name_chars - 1].rstrip() + "\u2026"
        return text

    names = [shorten(n) for n in names]
    # Shortening can collapse two different long names onto the same prefix;
    # drop the repeats so the picker never shows the same row twice.
    deduped: list[str] = []
    for n in names:
        if n and n not in deduped:
            deduped.append(n)
    names = deduped

    # ── The query ───────────────────────────────────────────────────────────
    # WHAT CHANGED AND WHY: the query used to be the WHOLE line (twice) plus
    # surrounding context.  For a 160-word paragraph that dilutes the signal
    # across every topic it mentions, so every candidate scores mediocre and
    # the ranking is meaningless.
    #
    # Now the query is the WORD UNDER THE CURSOR plus a few words either side.
    # That is how a person actually decides a name: put the cursor on the thing
    # you care about ("dashboard"), and name THAT.  It also removes the need to
    # summarise the whole paragraph.
    #
    # `query_context_words < 0` restores the old whole-line behaviour.
    if query_context_words < 0 or not cursor_word:
        ctx_text = " ".join(str(c)[:MAX_LINE_CHARS] for c in context[:context_lines])
        query = " ".join([line, line, ctx_text])
    else:
        words = line.split()
        idx = None
        for i, w in enumerate(words):
            if w.strip(".,;:()[]{}'\"") == cursor_word:
                idx = i
                break
        if idx is None:
            query = cursor_word
        else:
            lo = max(0, idx - query_context_words)
            hi = min(len(words), idx + query_context_words + 1)
            query = " ".join(words[lo:hi])

    try:
        model_dir = find_model_dir()
        if not model_dir:
            return
        tok, emb = load_model(model_dir)

        import numpy as np

        names = [str(n) for n in names]
        q = encode(tok, emb, [query])[0]
        E = encode(tok, emb, names)
        # Both sides are L2-normalised, so the dot product IS cosine similarity.
        sims = E @ q
        order = np.argsort(-sims)
        results = []
        for i in order:
            if len(results) >= max_results:
                break
            if float(sims[i]) > 0.0:
                results.append({"name": names[i], "score": float(sims[i])})
        json.dump({"results": results}, sys.stdout)
    except Exception as exc:  # pragma: no cover - defensive
        _fail(f"scoring failed: {exc}")


if __name__ == "__main__":
    main()
