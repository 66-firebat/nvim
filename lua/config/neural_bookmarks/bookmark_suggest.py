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
# values via `context_lines` / `n_words` (see lua/config/options.lua).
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
    n_words = int(payload.get("n_words") or 0)
    max_name_chars = int(payload.get("max_name_chars") or MAX_NAME_CHARS)

    if not line:
        json.dump({"results": []}, sys.stdout)
        return

    # ── Candidates derived from the LINE ────────────────────────────────────
    # A long paragraph (a LaTeX abstract can be 1200 chars on ONE line) must not
    # collapse to a single candidate: `n_words = 66` of a 180-word line yields
    # one giant phrase, leaving the picker with nothing to choose between.
    #
    # So the line contributes a small family of name-shaped phrases instead —
    # a few word-counts, plus the sentence's leading clause.  Each is scored
    # independently, which is what gives the picker real options.
    if n_words > 0:
        words = line.split()
        # Distinct lengths, from a short label up to the configured cap.  Kept
        # to a handful so the model does not spend time on near-identical
        # prefixes (they all shorten to the same string anyway).
        spans = [n for n in (4, 6, 8, 10, 12, 16) if n < n_words]
        spans.append(n_words)
        for n in spans:
            phrase = " ".join(words[:n])
            if phrase and phrase not in names:
                names.append(phrase)

        # The first clause before a comma/semicolon is often the cleanest
        # human-readable summary of a long sentence.
        lead = line.split(",")[0].strip()
        if lead and lead != line and lead not in names:
            names.append(lead)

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

    # The query is the bookmarked line PLUS nearby context: a single line is
    # often too little signal ("}" or "return"), while the surrounding block
    # carries the intent.  The line itself is repeated so it dominates.
    ctx = [str(c)[:MAX_LINE_CHARS] for c in context[:context_lines]]
    query = " ".join([line, line] + ctx)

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
        results = [
            {"name": names[i], "score": float(sims[i])}
            for i in order
            if float(sims[i]) > 0.0
        ]
        json.dump({"results": results}, sys.stdout)
    except Exception as exc:  # pragma: no cover - defensive
        _fail(f"scoring failed: {exc}")


if __name__ == "__main__":
    main()
