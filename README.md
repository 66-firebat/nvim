# Todo

# Notes
- Resetting Neovim
	- Neovim has a number of potential complications when attempting to reset the neovim state. The ~/.cache/nvim directory caches LuaJIT compilations of neovim plugins, and may need to be manually removed in order to force neovim to refresh and recompile its plugins
	- We noticed an issue with snack image renderer (when opening explorer/picker), when invoking treesitter parsers. The solution was to update the snacks plugin from the Lazy deashboard.

- Blame a particular line in a file (must be tracked in a git repo)
`:lua require("gitsigns").blame_line()`

- Since the migration to the main branch, nvim-treesitter has been reconfigured. Parsers were initially loaded based on the filetype, but now this has been disabled due to popups on the UI. In order to install parsers, visit the plugin file and alter the .update() method to .install() accordingly AFTER the language has been inserted into the language table

- Keymap peculiarities:
	- If a keymap such as <leader>t also is in the space of another keymap such as <leader>th, the user will need to press ENTER after the former in order to execute the keymap that anticipates a followup
	- The keymap to open oil from within a neovim text buffer and from a neovim terminal buffer are different. The latter requires "nvim .", and the <nvim> command can be substituted with the custom "nv" command to allow for oil buffer relocations

- MdMath

MdMath has to be rebuilt after installing the necessary dependnecies (imagemagick, librsvg, nodejs includes npm) via the :MdMath build. DO NOT place document code notation (```) prior to mdmath notation or it will not render

- Snacks
	- Shows keymaps installed in Snacks picker. Snacks.picker.keymaps() utilizes the stored reference that Neovim designates for a function associated with a keymap. The debug.getinfo() function is used under the hood to identify the location in the neovim config filesystem where that function is defined.

	`:lua Snacks.picker.keymaps()`
	- Shows commands installed in Snacks picker
  `:lua Snacks.picker.commands()`

- Text manipulation:
	- Designates the <C-j> and <C-h> lateral movements in visual mode (not in normal mode)
	- Not sure where this comes from, but in insert mode, <C-h/j> appears to delete words in the direction of the movement

- nvim-treesitter
	- Nvim treesitters refactor to main requires a new lazy configuration.
	- https://github.com/nvim-lua/kickstart.nvim/pull/1748#issuecomment-3740311930
  - https://www.reddit.com/r/neovim/comments/1q2rnnl/i_just_installed_kickstart_and_getting_this_error/
	- Use :TSInstall <langauge> to manually install parsers for specific languages

- Add 'nowait' so it fires immediately even if other maps exist
`local <code>opts</code> = { noremap = true, silent = true, nowait = true }`

- Cut a line
`X (Capital x)`

- Wrap content with html tags (nvim-surround, prompt will appear to enter tag name)
`ysiw + t + "tag name"`

- Delete two words backwards (inclusive, the command without v is exclusive)
dv2b

- The flash.nvim plugin has been implemented to replace the f key with the flash jump plugin. Values are maintained in the extra.lua file

- In V-BLOCK mode, using o and O keys will move the cursor to the outer corners of the block, which is useful when attempting to expand the boundaries of the block

- The comma key is the partner to the semicolon key, and it can be used to move in the opposite direction of the search character. However, this configuration of neovim disables use of the comma and instead favors the flash movements

- <leader>sw will search for all instances of the word under the cursor</leader>, in VISUAL mode

- Setting a config function in lazy.nvim lua files will disable the opts table from registering it's values. Additionally, the setup require function should only be called once in order to avoid overwriting the M table with blank values


- oil buffer write function:

```
-- required function for opening directories in terminal from oil
local function save_cwd_to_file()
	local cwd = require("oil").get_current_dir()
	local file = io.open(os.getenv("TMPDIR") .. "/.nvim_last_dir", "w")
	if file then
		file:write(cwd)
		file:close()
	end
	vim.cmd("qa")
end

-- Open directory in terminal from oil buffer
map('n', '<leader>cd', save_cwd_to_file, { desc = '[oil]: open directory' })
```

- Spelling
	- Dictionary is located @ ~/.local/share/nvim/site/spell/en.utf-8.add

- Folding
- Default folding behavior is defined in the nvim-treesitter plugin

- oil-git.nvim
	- In order to access the git branch feature, the feat/show-current-branch must be checked out https://github.com/malewicz1337/oil-git.nvim/issues/9#issuecomment-4506670468

# Custom Pickers

Every picker in this config opens through one shared definition,
`lua/config/snacks_picker_definition.lua`. Nothing opens a snacks picker
directly any more.

## Why it exists

Snacks pickers are configurable, but each call site was configuring them
differently. That caused three real problems:

- **Inconsistent keys.** Some pickers deleted with `dd`, some with `<C-d>`,
  some not at all. Now `<C-d>` is the only delete key, and a picker with no
  delete notifies `<C-d> unmapped for this picker` instead of doing nothing
  silently.
- **Inconsistent layout and mode.** Some pickers opened in normal mode, some
  in insert mode, and each had its own layout. Now every picker shares one
  stacked layout and opens in insert mode, from any origin mode.
- **Settings that a caller could silently break.** A caller overriding `win`
  would drop built-in keys, so the definition has to merge into `win` rather
  than replace it.

Centralising this means a fix lands in every picker at once, and a new picker
gets the correct behaviour without re-deriving it.

## The entry points

| Function | Use it for |
|---|---|
| `open(spec)` | A custom picker: you supply `source`/`finder`, `format`, `confirm`, and optionally `delete`. |
| `open_source(name, extra)` | A built-in snacks source (`recent`, `git_status`, `git_branches`, `git_log`, `undo`, `command_history`). The source keeps its own finder, format, preview and keys. |

Both apply the same shared behaviour. Callers never pass `layout`, and the
prompt is always the shared one.

## What the definition guarantees

- **Stacked layout**: preview on top, list in the middle, search bar last,
  full editor height. Fixed; no caller can change it.
- **Shared prompt**: one `picker_prompt(label)` template for every picker.
- **Insert mode on open**, from any origin mode (see below).
- **`<C-d>` is the only delete key.** A picker that supplies `delete` gets it;
  otherwise `<C-d>` notifies `<C-d> unmapped for this picker`. `dd` is never
  bound.
- **Built-in keys are kept.** `open()` merges its `<C-d>` binding into the
  caller's `win` keys, so `git_status`'s `<Tab>`/`<c-r>` and `undo`'s
  `<C-y>`/`<C-S-y>` still work.

## The terminal-mode problem

This is the one non-obvious thing the definition has to handle.

Opening a picker while the current buffer is a **terminal** left the picker's
input window in **normal** mode, so the search bar never reached insert.

The cause: the picker's input window inherits the terminal's mode `t`. Snacks'
own `BufEnter` handler then schedules `startinsert!`, and that loses to the
terminal's leave-terminal transition, leaving the window in normal mode.

What does not work:

- `vim.schedule(startinsert)`: the picker still ends in normal mode.
- A nested second schedule, or re-asserting insert on the input's `BufEnter`:
  both still ended in normal mode.
- `stopinsert` alone: it only queues the exit, and the exit runs too late.

What works: `open()` checks `vim.fn.mode() == "t"` **before** opening, and if
so sends `<C-\><C-n>` synchronously with `feedkeys(..., "nx")`, then calls
`Snacks.picker.pick`. Normal and visual origins are untouched.

Because this lives in the definition, every picker gets it. No picker should
call `stopinsert` or send `<C-\><C-n>` itself.

## Adding a picker

1. Built-in source: `open_source("<source>", { ...overrides })`. Do not call
   `Snacks.picker.<name>()` directly.
2. Custom picker: `open({ title = ..., finder = ..., format = ..., confirm = ...,
   delete = function(picker) ... end })`, omitting `delete` if there is no
   delete.
3. Never pass `layout`, and never bind `dd`.

## Known limits

- **`undo` lists the current buffer's history.** From a terminal buffer there
  is no history to show, so it opens nothing. The original `Snacks.picker.undo()`
  behaves the same way; this is undo's behaviour, not the definition's.

# Neural Bookmarks

## Overview

Bookmarks are named positions in a file that persist across sessions. They are
set and used from these keys (these work in every mode listed in `ALT_MODES`,
including normal, visual, insert and terminal):

| Key | Action |
|---|---|
| `<M-m>m` | Toggle a bookmark on the cursor line. Adding one opens the naming picker. |
| `<M-m><M-m>` | Browse every bookmark in the picker. |
| `<C-d>` (in the picker) | Delete the selected bookmark(s). |

When you add a bookmark, the naming picker opens in insert mode with **ranked
name suggestions** drawn from the code under the cursor. Typing filters the
list, and Enter accepts the highlighted name, or whatever you typed if nothing
matches. The suggestions are computed in the background: the picker opens
immediately, and the ranked list refreshes in place when it is ready. Settings live in
`lua/config/neural_bookmarks/options.lua`, and the store is `bookmarks.json`
in the Neovim data directory.

The detail below covers the ranking model, the Nix environment, and the tuning
parameters.

## Naming

When you save a bookmark, Neovim asks for a **name**. Historically that was a
bare text prompt. It is now a Snacks picker pre-populated with **ranked
suggestions**: candidate names are scored by semantic similarity against the
code under the cursor, best first. Typing filters the list; pressing Enter on a
non-matching entry uses whatever you typed verbatim, so free-form names still
work exactly as before.

## How it works

```
  word under the cursor (± `query_context_words`)
             │
   ┌─────────┴──────────────────────────────────────────────────────────┐
   │                        bookmark_suggest.py                         │
   │                                                                    │
   │  QUERY   = cursor word + N words either side                       │
   │                                                                    │
   │  CANDIDATES                                                        │
   │    1. spaCy noun chunks     "web-based dashboard"   ← prose units  │
   │    2. clause split          "monitoring platform"   ← no-NLP path  │
   │    3. existing bookmark names                       ← your prior   │
   │                                                                    │
   │  SCORE   = cosine(candidate, query) via static embeddings          │
   └─────────┬──────────────────────────────────────────────────────────┘
             ▼
   ranked, filtered by `noise_threshold`, capped at `max_results`
             ▼
        Snacks picker (score first, source line in the preview)
```

**Two independent models are involved, and they do different jobs:**

| Stage | Model | Job | Cost |
|---|---|---|---|
| candidate extraction | **spaCy** `en_core_web_sm` | find grammatical noun phrases | ~100–150 ms |
| ranking | **Model2Vec** `potion-base-8M` | score each candidate against the query | ~90 ms |

Neither is a generative LLM. spaCy *labels* words (this is a noun, this phrase
is a noun chunk); Model2Vec *looks up* vectors in a table. Together they can
only re-arrange words you already wrote — they never invent a name.

The model is **`minishlab/potion-base-8M`** — a *static* embedding model
(Model2Vec). There is **no neural network at inference time**: a token is
looked up in a table, the vectors are averaged, and the result is L2-normalised.
That is why it runs comfortably on the CPU in ~90 ms.

## Why the flake has to be built

The script needs Python with `numpy`, `tokenizers`, `safetensors`, `spacy` and
the `en_core_web_sm` model. All five are packaged in nixpkgs, but
**`model2vec` itself is not** — so
`lua/config/neural_bookmarks/bookmark_suggest.py` re-implements the ~20-line forward pass directly:

```python
ids = [i for i in tok.encode(text).ids if i not in (101, 102)]  # drop [CLS]/[SEP]
vec = emb[ids].mean(axis=0)
vec / np.linalg.norm(vec)
```

This was verified against the real `model2vec` package for
`potion-base-8M`: **cosine 1.000000**. (The `[CLS]`/`[SEP]` filter is the
non-obvious part — without it the result drifts to cosine 0.953.)

The environment lives in **`flake.nix` at the root of THIS repo** (the nvim
config), standalone — it depends on nothing outside nixpkgs:

```bash
nix develop                        # interactive shell (== .#bookmarks)
nix build .#bookmarks-python       # the directly-executable python env
```

`flake.nix` is dev-shells-only: it builds no packages and no NixOS modules.
It exists solely so this one feature has its Python, keeping the config
self-contained rather than reaching into the enclosing dotfiles repo.

Neovim resolves the interpreter in this order:

1. `neural_bookmarks.python` in `neural_bookmarks/options.lua` (explicit path)
2. `stdpath("cache")/bookmark_python.txt` — written after the first build
3. `nix build <this-repo>#bookmarks-python` — **slow, once per machine**. The
   resulting store path is cached in (2), so later sessions start instantly.

`nix build .#bookmarks-python` is used rather than `nix develop` because
`mkShell` produces a *file*, not a runnable environment; the
`python3.withPackages` derivation is directly executable. Both are declared in
`flake.nix` from a single `python` definition so they cannot drift apart.

> If the ML side is unavailable for any reason (no Nix, no model, timeout,
> bad JSON), the picker silently falls back to the plain text prompt. Bookmarks
> never depend on this feature working.

## spaCy integration

Candidate names come from **spaCy** (`en_core_web_sm`), which parses the line
and hands back its **noun chunks**:

```
"Students will design and integrate sensor interfaces, develop data analytics"
    ↓ noun_chunks
"sensor interfaces", "data analytics capabilities"
```

That is the whole reason spaCy is here. The obvious alternative — "take the
first N words of the line" — can only ever produce **prefixes**, so a 160-word
paragraph yielded five candidates that were the same opening sentence cut at
five different lengths. One candidate, rendered five times. Noun chunks are the
grammatical units a person actually names things after, and they can come from
anywhere in the paragraph.

### Why both spaCy and Model2Vec

They are not redundant and neither replaces the other:

| | spaCy | Model2Vec |
|---|---|---|
| question answered | *what are the noun phrases?* | *which phrase matches the query?* |
| output | spans of the input text | a 256-dim vector per phrase |
| can invent words | no | no |

spaCy produces the **candidates**; Model2Vec **orders** them. Removing either
breaks the feature.

### It is optional at runtime

`_get_nlp()` returns `None` if the import or the model fails, and
`_line_candidates()` then falls back to **clause splitting** on `, ; : — ( )`.
That path needs no model at all and still produces usable names — just coarser
ones. A one-line warning goes to stderr:

```
bookmark_suggest: spaCy unavailable (...); using clauses
```

Consequence worth knowing: **a broken spaCy does not raise an error you will
notice.** The picker keeps working, the suggestions are merely worse. If
candidates suddenly look like raw comma slices, check the version:

```bash
P=$(cat ~/.cache/nvim/bookmark_python.txt)/bin/python3
$P -c "import spacy; print(spacy.__version__)"
```

### Where it is declared — TWO places

Both must be kept in sync, because they serve different consumers:

| File | Consumer |
|---|---|
| `flake.nix` (this repo) | Neovim at runtime — what actually gets imported |
| `../../../modules/packages.nix` (NixOS dotfiles) | your interactive shell / system profile |

`flake.nix` is the one that matters for the feature. `packages.nix` is for you
to poke at it by hand.

### The cache-staleness trap (important)

`stdpath("cache")/bookmark_python.txt` stores the interpreter path. Adding
spaCy produced a **different** Nix store path while the old one stayed valid and
executable — so a plain `executable()` check happily reused the pre-spaCy
environment, `import spacy` failed, and the suggester silently degraded. That
actually happened.

`_cached_path_is_current_async()` asks Nix what the path *should* be and compares.
It runs through `vim.system`, so the naming picker never waits on it: the picker
opens immediately, and the ranked suggestions refresh once the check finishes.
On mismatch the cache file is deleted and rebuilt. If you ever edit `flake.nix` while debugging and the
suggestions look wrong, this is the mechanism to suspect — and deleting the
cache file always forces a clean re-resolve:

```bash
rm ~/.cache/nvim/bookmark_python.txt
```

### Limits

- **English only** — `en_core_web_sm` is an English model.
- **Trained on prose, not code.** On `local x = foo(bar)` noun chunks are
  meaningless; the clause fallback is not much better. This feature is aimed at
  documents (Markdown, LaTeX, notes), not source files.
- **LaTeX markup is not stripped.** `\textbf{Aqua Insights}` may chunk oddly.
  Deliberate for now — the raw line is what gets parsed.
- **`sm` is the small model.** `md`/`lg` would be more accurate at 3–15× the
  size and load time; `sm` keeps the picker responsive.

## Module layout

The feature lives entirely under `lua/config/neural_bookmarks/` — code, options
and tests together:

| File | Responsibility |
|---|---|
| `init.lua` | Public facade. Callers `require("config.neural_bookmarks")` and never need to know about the split. |
| `store.lua` | The on-disk JSON + in-memory records. **The only module that touches the disk.** |
| `verify.lua` | The `ok` / `moved` / `changed` / `missing` decision engine. Pure logic. |
| `glyphs.lua` | Status glyph codepoints + the file-existence cache. |
| `suggest.lua` | Neural name ranking (Python, best-effort). |
| `mutate.lua` | `add` / `toggle` / `rename` / `delete` / `jump` / `list`. |
| `picker.lua` | The Snacks picker over every bookmark. |
| `options.lua` | The settings below. |
| `tests/` | Headless test suite (see below). |

## Configurable parameters

All in `lua/config/neural_bookmarks/options.lua`. That file is **sourced
explicitly** from `lua/config/options.lua`:

```lua
require("config.neural_bookmarks.options")
```

It pushes the values to `vim.g.neural_bookmarks`, which is what the Lua modules
read at runtime. Edit them in the neural_bookmarks folder, not in
`config/options.lua`.

| Parameter | Default | What it does |
|---|---|---|
| `enabled` | `true` | Master switch. `false` = plain text prompt, no Python at all. |
| `context_lines` | `66` | Lines of buffer context (split above/below the cursor) fed to the model alongside the cursor line. |
| `query_context_words` | `3` | Words either side of the cursor word that form the search query. `0` = word alone, `-1` = whole line. |
| `noise_threshold` | `0.35` | Minimum cosine score for a suggestion to be shown. |
| `max_results` | `6` | How many suggestions the picker offers. |
| `max_name_chars` | `70` | Longest suggestion, in characters (truncated in the scorer with `…`). `0` = no limit. |
| `python` | `""` | Explicit interpreter path. Empty = auto-detect (see above). |

### Why these defaults

- **`context_lines = 66`** — lines of surrounding buffer sent as extra context.
  Note this now only affects the QUERY, and only when `query_context_words` is
  `-1` (whole-line mode): the normal query is built from the cursor word, not
  from the buffer. It stays because whole-line mode is still reachable and some
  lines genuinely need the paragraph around them.
- **`query_context_words = 3`** — the query is the WORD UNDER THE CURSOR
  plus this many words either side, not the whole line. A 160-word
  paragraph mentions twenty topics, so a whole-line query dilutes the
  signal and every candidate scores mediocre. Naming is a local
  decision: put the cursor on `dashboard` and name that. Three words
  either side is enough to disambiguate a short word like `system`
  without pulling in unrelated clauses.
- **`noise_threshold = 0.35`** — measured clusters: related names score
  **0.50–0.75**, unrelated ones **0.04–0.20**. `0.35` sits in the empty gap
  between them, so genuine matches survive and noise is dropped.
- **`max_results = 6`** — enough to cover the plausible namings for a line
  without becoming a wall of low-confidence noise. It is an upper bound: the
  list is topped up from your existing bookmark names when the model scores few
  above the threshold, so it is usually full. It is a **hard cap** on the whole
  list, enforced in the scorer as well as in Lua.
- **`max_name_chars = 70`** — a candidate built from a long paragraph can run
  to hundreds of characters. That is unreadable in a picker row and, worse,
  hides the difference between similar names: two names sharing a 100-char
  prefix look identical once the row is clipped by the window width.
  Truncation happens in the scorer so the name you see is the name stored.

## Where the data lives

| What | Path |
|---|---|
| Bookmark store (names + positions) | `stdpath("data")/bookmarks.json` |
| Cached Python interpreter path | `stdpath("cache")/bookmark_python.txt` |
| Embedding model (~30 MB) | HuggingFace cache, e.g. `~/.cache/huggingface/hub/models--minishlab--potion-base-8M/` |
| spaCy English model (~12 MB) | the Nix store, pulled in by `flake.nix`; no separate download |
| spaCy / Model2Vec Python env | `/nix/store/…-python3-3.14.10-env`, resolved as described above |
| Suggestion script | `lua/config/neural_bookmarks/bookmark_suggest.py` |
| Module + options | `lua/config/neural_bookmarks/` |
| Nix environment | `flake.nix` (this repo) → `devShells.bookmarks` + `packages.bookmarks-python` |

The Model2Vec model is downloaded **once** on first use and then read from the
local HuggingFace cache; nothing is sent anywhere afterwards. The spaCy model is
not downloaded at all — it is a Nix store path baked into the interpreter
environment.

Everything here is local: no API keys, no network calls after the first run.

## Tests

```bash
cd lua/config/neural_bookmarks/tests
./run.sh              # all tests
./run.sh verify       # only files whose name matches "verify"
```

Plain headless Neovim scripts — no framework, no dependencies. Each
`test_*.lua` exits non-zero on failure; `run.sh` aggregates them.

| Test | Covers |
|---|---|
| `test_verify.lua` | The full `ok`/`moved`/`changed`/`missing` matrix (14 cases), including reindent-only and whole-file-rewrite. |
| `test_store.lua` | Add → save → reload round-trip; fingerprint capture; path dropped when its last record is deleted. |
| `test_glyphs.lua` | Glyph codepoints are exactly U+F012C / U+F0055 / U+F03EB / U+F0156 and mutually distinct; existence-cache lifecycle (loaded buffer suppresses staleness, wiped buffer does not). |
| `test_suggest.lua` | `cursor_word()` including the nearest-word-to-the-left fallback; existing names entering the vocabulary; ranking still works with an EMPTY vocabulary (line chunks come from the scorer); every degradation path returning `nil` instead of raising. |

`harness.lua` holds the shared assertions and an `H.sandbox()` helper that
redirects `stdpath("data")`/`stdpath("cache")` into a temp directory, so the
suite never touches your real `bookmarks.json`.

## Known limits

**Neither model can invent a name.** spaCy extracts spans of your own text and
Model2Vec only scores them, so a line with no semantic content (`x = x + 1`, a
lone `}`, a bare `return`) yields no candidate worth showing. When that happens
the picker falls back to your existing bookmark names, and if those are few the
list is simply short.

That is intended, not a failure — and it is why **typing works**: press Enter
with any string in the search box and it becomes the bookmark name, even if no
row matches. The suggester is a convenience, not a gate.
