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

# Neural Bookmarks

When you save a bookmark, Neovim asks for a **name**. Historically that was a
bare text prompt. It is now a Snacks picker pre-populated with **ranked
suggestions**: candidate names are scored by semantic similarity against the
code under the cursor, best first. Typing filters the list; pressing Enter on a
non-matching entry uses whatever you typed verbatim, so free-form names still
work exactly as before.

## How it works

```
  cursor line + N lines of context
             │
             ▼
   ┌──────────────────────┐    candidates: existing bookmark names
   │ bookmark_suggest.py  │◄── + noun phrases / clauses from the line
   └──────────────────────┘
             │  cosine similarity (static embeddings, CPU)
             ▼
   ranked names ──► filtered by `noise_threshold` ──► Snacks picker
```

The model is **`minishlab/potion-base-8M`** — a *static* embedding model
(Model2Vec). There is **no neural network at inference time**: a token is
looked up in a table, the vectors are averaged, and the result is L2-normalised.
That is why it runs comfortably on the CPU in ~90 ms.

## Why the flake has to be built

The script needs Python with `numpy`, `tokenizers` and `safetensors`. All three
are packaged in nixpkgs, but **`model2vec` itself is not** — so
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

- **`context_lines = 66`** — a single line is often too little signal (`}`, or
  `return`). A screenful of surrounding code carries the actual intent. In
  testing, adding context moved an unrelated guess (`deduplication`) from noise
  to **0.645**. The cursor line is double-weighted in the query, so more context
  cannot drown it out.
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
  above the threshold, and always includes the raw line, so the picker is never
  empty and never shows duplicates.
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
| Suggestion script | `lua/config/neural_bookmarks/bookmark_suggest.py` |
| Module + options | `lua/config/neural_bookmarks/` |
| Nix environment | `flake.nix` (this repo) → `devShells.bookmarks` + `packages.bookmarks-python` |

The model is downloaded **once** on first use and then read from the local
HuggingFace cache; nothing is sent anywhere afterwards.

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
| `test_suggest.lua` | Cursor-word extraction, candidate generation, existing names entering the vocabulary, and every degradation path (disabled / no python / no candidates) returning `nil` instead of raising. |

`harness.lua` holds the shared assertions and an `H.sandbox()` helper that
redirects `stdpath("data")`/`stdpath("cache")` into a temp directory, so the
suite never touches your real `bookmarks.json`.

## Known limits

The model ranks *candidates* — it cannot invent a name. For a line with no
semantic content (`x = x + 1`, a lone `}`), no suggestion will clear the
threshold, and you will simply see the raw line as the only entry to edit. That
is the intended behaviour, not a failure.
