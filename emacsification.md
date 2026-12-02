# Emacsification — Development Objective

This repo is migrating Neovim away from Vim-style movement and toward **full
Emacs parity**. The file is organized as two independent, self-contained
directives — one per table — so each can be implemented in isolation by a
different agent (nvim config vs. Hyprland config).

> [!NOTE]
> `mainMod` in the Hyprland config is now **`SUPER`** (was `ALT`). Only the
> four binds in Table 2 remain; everything else is removed.

---

## Directive 1 — Neovim movement (`lua/config/keymaps.lua` + `reusable_functions.lua`)

> [!IMPORTANT]
> **Scope:** implement Emacs-standard movement in the Neovim config, replacing
> Vim movement.
>
> **Rules:**
> 1. **Emacs meaning always wins.** Where an Emacs chord collides with an
>    existing Vim/plugin bind, keep the Emacs bind and remove/relocate the
>    Vim/plugin bind. **We do not care about preserving Vim-native binds** —
>    they are either rewritten, disabled, or given a custom implementation as
>    part of converting to Emacs style.
> 2. Take the exact Lua from the `nvim-keybind` column of Table 1 and place it
>    in `lua/config/keymaps.lua`, using the repo's existing `map`/`opts`
>    convention (`local map = vim.keymap.set`).
> 3. Bindings target `n` (normal), `x` (visual), and `o` (operator-pending)
>    modes so they compose with `d`/`y`/`c` operators, unless the cell says
>    otherwise.
> 4. **Every binding we build is enabled for ALL known nvim modes** unless a
>    cell explicitly narrows it. That means: normal (`n`), visual (`v`),
>    visual-block (`x`), select (`s`), operator-pending (`o`), insert (`i`),
>    command-line (`c`), and terminal (`t`) — every mode
>    `vim.keymap.set` accepts. Use a shared mode-list constant (below) so all
>    Emacs binds inherit full coverage by default.
> 5. The `desc` field of every binding must state **`native`** (a standard
>    Emacs binding) or **`custom`** (a bespoke helper we wrote). No other desc
>    labels.
> 6. Vim motion keys (`h/j/k/l`, `w/b/e`, `0/$`, `gg/G`, `{`/`}`, `(`/`)`,
>    `f/t/F/T` as motion) are **neutralized** by binding them to
>    `require("config.reusable_functions").disable_keybind` (which notifies
>    `"keybind-disabled"` and does nothing else) — unless listed as a
>    deliberate "survivor" in the Notes.
> 7. Cells marked *pending* or *TBD* require a helper in
>    `lua/config/reusable_functions.lua` or user sign-off; do **not** invent a
>    binding for them.

### Shared mode-list constant (paste near the top of `keymaps.lua`)

```lua
-- Every Emacs bind is enabled across the full set of nvim modes by default.
-- (`l` / lang-arg mode is NOT a valid keymap mode, so it is omitted.)
local EMACS_MODES = { "n", "v", "x", "s", "o", "i", "c", "t" }
```

### Table 1 — Emacs ↔ Neovim movement

| emacs-keybind | action | desc | nvim-keybind |
| :--- | :--- | :--- | :--- |
| `C-f` | forward one character | `native` | `map(EMACS_MODES, "<C-f>", "<Right>", { desc = "native" })` |
| `C-b` | backward one character | `native` | `map(EMACS_MODES, "<C-b>", "<Left>", { desc = "native" })` |
| `C-n` | next line | `native` | `map(EMACS_MODES, "<C-n>", "j", { desc = "native" })` |
| `C-p` | previous line | `native` | `map(EMACS_MODES, "<C-p>", "k", { desc = "native" })` |
| `C-a` | beginning of line | `native` | `map(EMACS_MODES, "<C-a>", "^", { desc = "native" })` |
| `C-e` | end of line | `native` | `map(EMACS_MODES, "<C-e>", "g_", { desc = "native" })` |
| `M-<` | beginning of buffer | `native` | `map(EMACS_MODES, "<M-<>", "gg", { desc = "native" })` |
| `M->` | end of buffer | `native` | `map(EMACS_MODES, "<M->>", "G", { desc = "native" })` |
| `C-Home` | beginning of buffer (GUI) | `native` | `map(EMACS_MODES, "<C-Home>", "gg", { desc = "native" })` |
| `C-End` | end of buffer (GUI) | `native` | `map(EMACS_MODES, "<C-End>", "G", { desc = "native" })` |
| `M-g M-g` | go to line number | `custom` | *pending — helper `M.goto_line()`* |
| `M-g Tab` | go to column | `custom` | *pending — helper `M.goto_column()`* |
| `M-f` | forward one word | `native` | `map(EMACS_MODES, "<M-f>", "w", { desc = "native" })` |
| `M-b` | backward one word | `native` | `map(EMACS_MODES, "<M-b>", "b", { desc = "native" })` |
| `M-}` | forward one paragraph | `native` | `map(EMACS_MODES, "<M-}>", "}", { desc = "native" })` |
| `M-{` | backward one paragraph | `native` | `map(EMACS_MODES, "<M-{>", "{", { desc = "native" })` |
| `M-e` | forward one sentence | `native` | `map(EMACS_MODES, "<M-e>", "g)", { desc = "native" })` |
| `M-a` | backward one sentence | `native` | `map(EMACS_MODES, "<M-a>", "g(", { desc = "native" })` |
| `C-v` | scroll window up (page down) | `native` | `map(EMACS_MODES, "<C-v>", "<C-d>", { desc = "native" })` |
| `M-v` | scroll window down (page up) | `native` | `map(EMACS_MODES, "<M-v>", "<C-u>", { desc = "native" })` |
| `C-l` | recenter line | `native` | `map(EMACS_MODES, "<C-l>", "zz", { desc = "native" })` |
| `C-M-l` | reposition window | `native` | *pending — decide Emacs-exact behavior* |
| `C-s` | incremental search forward | `custom` | *pending — custom function, pairing with user* |
| `C-r` | incremental search backward | `custom` | *pending — custom function, pairing with user* |

### Table 1b — Emacs `C-x` prefix bindings (named functions, `desc = "native"`)

> These use explicit named functions defined in
> `lua/config/reusable_functions.lua`. The `vim.keymap.set` calls belong in
> `lua/config/keymaps.lua`. Like the movement binds, they are enabled in ALL
> modes via `EMACS_MODES` (rule #4). They intentionally live under the `C-x`
> prefix so the old Vim-native single-chord bindings (`C-n`, `C-a`, `C-l`,
> `C-v`, etc.) are fully released for Emacs movement.

| emacs-keybind | action | nvim-keybind |
| :--- | :--- | :--- |
| `C-x b` | switch to previous buffer | `map(EMACS_MODES, "<C-x>b", M.switch_to_prev_buffer, { desc = "native", silent = true })` |
| `C-x C-w` | write CWD to state file | `map(EMACS_MODES, "<C-x><C-w>", M.write_cwd, { desc = "native", silent = true })` |
| `C-x h` | select all (mark whole buffer) | `map(EMACS_MODES, "<C-x>h", M.mark_whole_buffer, { desc = "native", silent = true })` |
| `C-x <right>` | next buffer | `map(EMACS_MODES, "<C-x><right>", M.next_buffer, { desc = "native", silent = true })` |
| `C-x SPC` | blockwise/rectangle selection | `map(EMACS_MODES, "<C-x><Space>", M.visual_block_mode, { desc = "native", silent = true })` |

### Disabled / reloc-  Vim binds (bind to `disable_keybind`, `desc = "custom"`)

| old vim bind | action | nvim-keybind |
| :--- | :--- | :--- |
| `h` / `j` / `k` / `l` | (neutralized) | `map(EMACS_MODES, "<key>", M.disable_keybind, { desc = "custom" })` |
| `w` / `b` / `e` / `ge` | (neutralized) | `map(EMACS_MODES, "<key>", M.disable_keybind, { desc = "custom" })` |
| `0` / `$` / `^` / `g_` | (neutralized) | `map(EMACS_MODES, "<key>", M.disable_keybind, { desc = "custom" })` |
| `gg` / `G` | (neutralized) | `map(EMACS_MODES, "<key>", M.disable_keybind, { desc = "custom" })` |
| `{` / `}` (`(` / `)`) | (neutralized) | `map(EMACS_MODES, "<key>", M.disable_keybind, { desc = "custom" })` |
| `f` / `t` / `F` / `T` | (neutralized as motion) | `map(EMACS_MODES, "<key>", M.disable_keybind, { desc = "custom" })` |

#### Notes (Directive 1)
- `M.disable_keybind`, `M.switch_to_prev_buffer`, `M.write_cwd`,
  `M.mark_whole_buffer`, `M.next_buffer`, and `M.visual_block_mode` live in
  `lua/config/reusable_functions.lua`; the `vim.keymap.set` lines live in
  `lua/config/keymaps.lua`.
- `C-v` overrides nvim's native blockwise-visual entry (approved). Blockwise
  visual is now on `C-x SPC` (Table 1b).
  - **Known issue:** after `C-v` is remapped to Emacs scroll, `M.visual_block_mode`'s
    `normal! <C-v>` will be captured by our own `C-v` mapping (feedback loop) and
    scroll instead of entering block-visual. Fix during implementation by feeding
    the raw control char (`vim.cmd("normal! \22")`, i.e. `^V`/`\x16`) or via
    `nvim_feedkeys` with a built-in guard. Flagged so it is not missed.
- `M-e` oil toggle (`<M-e>` in `keymaps.lua`) is REMOVED; `M-e` now belongs to
  forward-sentence.
- The old single-chord vim binds are **fully released**, not relocated: their
  functions are re-homed under `C-x` (Table 1b) or disabled. There is no
  remaining Vim-native single-chord fallback.
- `M.goto_line()` / `M.goto_column()` go in `lua/config/reusable_functions.lua`
  and prompt via `vim.ui.input`. TBD.
- `C-s`/`C-r` need a custom incremental-search function; user is co-designing.

---

## Directive 2 — Hyprland keybinds (`hyprland/keymaps.lua`)

> [!IMPORTANT]
> **Scope:** reduce the Hyprland config to **only the four binds below**, and
> migrate the whole scheme from `ALT` to `SUPER`. **All other binds are
> removed.**
>
> **Rules:**
> 1. `mainMod = "SUPER"` (was `"ALT"`).
> 2. Keep **exactly** the four binds in Table 2. Delete/comment every other
>    `hl.bind` in the file (terminal launch, darkwindow, float/expand, pin,
>    pseudo, focus, workspace switching/moving, clipboard, swapmaster, floaty,
>    hyprsphere, screenshots, recording, volume, mouse drag/resize, etc.).
> 3. Take the exact Lua from the `hyprland-lua` column. Reuse the existing
>    `SPINNER6_QML` / `SPINNER6_QML_EARLY` local path variables already defined
>    in the file.
> 4. Update the spinner6 submap's release-commit binds from `Alt_L`/`Alt_R` to
>    `Super_L`/`Super_R` (do NOT leave them watching raw Alt), and keep the
>    `Escape` cancel bind.
> 5. The hyprsphere submap and its `SUPER+Tab` open bind are **removed**
>    (hyprsphere is not in the keep list).

### Table 2 — Hyprland keybinds (the only four)

| hyprland-keybind | action | hyprland-lua |
| :--- | :--- | :--- |
| `SUPER+Tab` | spinner6 window switcher | `hl.bind(mainMod .. " + Tab", function() hl.dispatch(hl.dsp.submap("spinner6")); hl.dispatch(hl.dsp.exec_cmd("qs ipc --path " .. SPINNER6_QML .. " call spinner6 toggle")) end)` |
| `SUPER+F` | spinner6-pair (pair current + previous window) | `hl.bind(mainMod .. " + F", function() hl.dispatch(hl.dsp.exec_cmd("qs ipc --path " .. SPINNER6_QML_EARLY .. " call spinner6 altf")) end)` |
| `SUPER+P` | dms screen-capture toolbar | `hl.bind("SUPER + P", hl.dsp.exec_cmd("dms ipc call screenCaptureToolbar toggle"))` |
| `SUPER+N` | cycle active window to next monitor | `hl.bind("SUPER + N", function() … move({ monitor = next_monitor }) … end)` |

#### Notes (Directive 2)
- The full `SUPER+N` monitor-cycle function body (monitor enumeration, wrap,
  notify) already exists in `keymaps.lua` — preserve it verbatim; the cell above
  is abbreviated.
- The spinner6 submap `Alt_L`/`Alt_R` release-commit binds MUST become
  `Super_L`/`Super_R` (hold SUPER to commit). ⚠️ This changes the window
  switcher's commit modifier from Alt to Super.
