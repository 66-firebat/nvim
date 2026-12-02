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
> 5. The `desc` field of every binding must state **`emacs-native`** (a
>    standard Emacs binding) or **`custom`** (a bespoke helper we wrote). No
>    other desc labels.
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
| `C-f` | forward one character | `emacs-native` | `map(EMACS_MODES, "<C-f>", "<Right>", { desc = "emacs-native" })` |
| `C-b` | backward one character | `emacs-native` | `map(EMACS_MODES, "<C-b>", "<Left>", { desc = "emacs-native" })` |
| `C-n` | next line | `emacs-native` | `map(EMACS_MODES, "<C-n>", "j", { desc = "emacs-native" })` |
| `C-p` | previous line | `emacs-native` | `map(EMACS_MODES, "<C-p>", "k", { desc = "emacs-native" })` |
| `C-a` | beginning of line | `emacs-native` | `map(EMACS_MODES, "<C-a>", "^", { desc = "emacs-native" })` |
| `C-e` | end of line | `emacs-native` | `map(EMACS_MODES, "<C-e>", "g_", { desc = "emacs-native" })` |
| `M-<` | beginning of buffer | `emacs-native` | `map(EMACS_MODES, "<M-<>", "gg", { desc = "emacs-native" })` |
| `M->` | end of buffer | `emacs-native` | `map(EMACS_MODES, "<M->>", "G", { desc = "emacs-native" })` |
| `C-Home` | beginning of buffer (GUI) | `emacs-native` | `map(EMACS_MODES, "<C-Home>", "gg", { desc = "emacs-native" })` |
| `C-End` | end of buffer (GUI) | `emacs-native` | `map(EMACS_MODES, "<C-End>", "G", { desc = "emacs-native" })` |
| `M-g M-g` | go to line number | `emacs-native` | `map(EMACS_MODES, "<M-g><M-g>", M.goto_line, { desc = "emacs-native" })` |
| `M-g Tab` | go to column | `emacs-native` | `map(EMACS_MODES, "<M-g><Tab>", M.goto_column, { desc = "emacs-native" })` |
| `M-f` | forward one word | `emacs-native` | `map(EMACS_MODES, "<M-f>", "w", { desc = "emacs-native" })` |
| `M-b` | backward one word | `emacs-native` | `map(EMACS_MODES, "<M-b>", "b", { desc = "emacs-native" })` |
| `M-}` | forward one paragraph | `emacs-native` | `map(EMACS_MODES, "<M-}>", "}", { desc = "emacs-native" })` |
| `M-{` | backward one paragraph | `emacs-native` | `map(EMACS_MODES, "<M-{>", "{", { desc = "emacs-native" })` |
| `M-e` | forward one sentence | `emacs-native` | `map(EMACS_MODES, "<M-e>", "g)", { desc = "emacs-native" })` |
| `M-a` | backward one sentence | `emacs-native` | `map(EMACS_MODES, "<M-a>", "g(", { desc = "emacs-native" })` |
| `C-v` | scroll window up (page down) | `emacs-native` | `map(EMACS_MODES, "<C-v>", "<C-d>", { desc = "emacs-native" })` |
| `M-v` | scroll window down (page up) | `emacs-native` | `map(EMACS_MODES, "<M-v>", "<C-u>", { desc = "emacs-native" })` |
| `C-l` | recenter top/bottom (cycle) | `emacs-native` | `map(EMACS_MODES, "<C-l>", M.recenter_top_bottom, { desc = "emacs-native" })` |
| `C-M-l` | reposition window (disabled) | `custom` | `map(EMACS_MODES, "<C-M-l>", M.disable_keybind, { desc = "custom" })` |
| `C-s` | incremental search forward (flash) | `emacs-native` | `map(EMACS_MODES, "<C-s>", function() require("flash").jump() end, { desc = "emacs-native" })` |
| `C-r` | incremental search backward (disabled) | `custom` | `map(EMACS_MODES, "<C-r>", M.disable_keybind, { desc = "custom" })` |
| `C-M-s` | search current buffer lines (Snacks lines picker) | `custom` | `map(EMACS_MODES, "<C-M-s>", M.search_line_jump, { desc = "custom" })` |
| `M-i` | buffer picker (MRU) | `custom` | `map(EMACS_MODES, "<M-i>", function() require("config.mru").pick_buffers() end, { desc = "custom" })` |
| `C-;` | statuscolumn static-label line jump | `custom` | `map(EMACS_MODES, "<C-;>", function() require("config.statuscolumn").jump() end, { desc = "custom" })` |
| `;` | literal `;` (no mapping) | `custom` | *no binding — leave `;` unmapped so it inserts a literal `;`* |

### Table 1b — Emacs `C-x` prefix bindings (named functions, `desc = "emacs-native"`)

> These use explicit named functions defined in
> `lua/config/reusable_functions.lua`. The `vim.keymap.set` calls belong in
> `lua/config/keymaps.lua`. Like the movement binds, they are enabled in ALL
> modes via `EMACS_MODES` (rule #4). They intentionally live under the `C-x`
> prefix so the old Vim-native single-chord bindings (`C-n`, `C-a`, `C-l`,
> `C-v`, etc.) are fully released for Emacs movement.

| emacs-keybind | action | nvim-keybind |
| :--- | :--- | :--- |
| `C-x b` | switch to previous buffer | `map(EMACS_MODES, "<C-x>b", M.switch_to_prev_buffer, { desc = "emacs-native", silent = true })` |
| `C-x C-w` | write CWD to state file | `map(EMACS_MODES, "<C-x><C-w>", M.write_cwd, { desc = "emacs-native", silent = true })` |
| `C-x h` | select all (mark whole buffer) | `map(EMACS_MODES, "<C-x>h", M.mark_whole_buffer, { desc = "emacs-native", silent = true })` |
| `C-x <right>` | next buffer | `map(EMACS_MODES, "<C-x><right>", M.next_buffer, { desc = "emacs-native", silent = true })` |
| `C-x SPC` | blockwise/rectangle selection | `map(EMACS_MODES, "<C-x><Space>", M.visual_block_mode, { desc = "emacs-native", silent = true })` |

### Table 1c — Emacs mark & kill-ring (PENDING implementation)

> [!WARNING]
> **These bindings are NOT yet decided.** The cells are deliberately left as
> *pending* so the implementation of each can be discussed and agreed before
> anything is written. Emacs mark/kill-ring semantics do not map 1:1 onto
> Neovim (which has no mark ring, no *active* mark, and no kill ring), so every
> row needs a design decision and likely a helper in `reusable_functions.lua`.
>
> Emacs concepts these rely on (see notes §below):
> - **The mark** is a single buffer position, separate from point, which can be
>   *active* (region highlighted) or *deactivated*.
> - **The kill ring** is a global, multi-entry clipboard history (`C-w`/`M-w`
>   push onto it; `C-y` yanks the most recent; `M-y` cycles older entries).
> - **The mark ring** is a per-buffer ring of past mark positions; *global mark*
>   ring is across buffers.

| emacs-keybind | action | nvim-keybind |
| :--- | :--- | :--- |
| `C-SPC` / `C-@` | set mark (activate region) | *pending — no nvim active-mark concept; likely custom mark + visual* |
| `C-g` | cancel selection / deactivate mark | *pending* |
| `C-x C-x` | exchange point and mark | *pending* |
| `C-w` | kill region (cut) | *pending — verify vs nvim native `C-w` (delete word / window prefix)* |
| `M-w` | copy region (kill-ring save) | *pending — COLLIDES with `<M-w>` = smart-other-window in keymaps.lua* |
| `C-y` | paste (yank) | *pending — maps to kill-ring yank, not vim `p`/`P`* |
| `M-@` | mark word | *pending* |
| `C-M-@` | mark S-expression | *pending — treesitter textobject candidate* |
| `M-h` | mark paragraph | *pending* |
| `C-M-h` | mark defun (function) | *pending — treesitter function textobject candidate* |
| `C-x C-p` | mark page | *pending* |
| `C-x h` | mark whole buffer | `map(EMACS_MODES, "<C-x>h", M.mark_whole_buffer, { desc = "emacs-native", silent = true })` (already in Table 1b) |
| `C-SPC C-SPC` | set deactivated mark (push mark, no activate) | *pending* |
| `C-u C-SPC` | jump to previous mark (mark ring) | *pending — needs a per-buffer mark ring* |
| `C-x C-SPC` | jump to previous global mark | *pending — needs a global mark ring* |

#### Notes (Table 1c)
- **Existing nvim infrastructure** we can build on:
  - `statuscolumn.set_mark()` / `M.jump_to_mark(mode)` already implement named
    (a-z/A-Z) marks with a recency list and a gutter display
    (`config/statuscolumn.lua`). These are *named* marks, NOT the Emacs
    anonymous "the mark".
  - `config.jumplist.lua` is a custom global jump ring — a possible basis for a
    **mark ring**, but it is jump-history, not mark-history.
  - `yanky.nvim` is installed (`lua/plugins/yanky-nvim.lua`) — it provides a
    **yank history / ring**, the natural backend for the **kill ring** (`C-w`,
    `M-w`, `C-y`, `M-y`).
- **Key Hyprland check:** `C-w` and `M-w`/`C-y` etc. must be verified against
  the post-migration Hyprland binds (only `ALT+Tab`, `SUPER+F/P/N` remain), so
  these are free at the WM layer. (`M-w` is free in Hyprland but currently
  used by nvim's smart-other-window.)
- **`C-w` caveat:** in nvim, `C-w` is the window-command prefix and also
  `delete-word` in insert mode. Emacs `C-w` = kill region. This is a real
  conflict to resolve.
- **`M-w` caveat:** currently bound to `M.smart_other_window`. Per the
  "Emacs always wins" rule, `M-w` = copy region; smart-other-window must move.
- **Mark vs region model:** Emacs keeps a persistent *mark* with point; nvim's
  visual selection is transient. A faithful port likely needs a custom mark
  module (store lnum/col, expose activate/deactivate/exchange) rather than
  abusing visual mode.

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
- `M.recenter_top_bottom()` is implemented: it cycles middle → top → bottom
  across successive `C-l` presses, but ONLY advances the cycle on consecutive
  `C-l` presses. Any other keypress resets it, so the next `C-l` always
  recenters (middle) first — mirroring Emacs's `last-command` guard.
  Mapped to `C-l` with `desc = "emacs-native"`.
  - **Last-command detection uses `vim.on_key`.** Neovim has no `v:last_command`,
    but `vim.on_key`'s second argument is the keystroke AFTER mapping, and
    `vim.fn.keytrans()` turns it into the exact mapping lhs ("<C-L>", "<C-F>",
    …). We store `prev_key`/`current_key` and compare `prev_key == "<C-L>"`.
    `M.setup_recenter()` installs the `on_key` hook; called from `init.lua`.
    (Verified: cycling yields middle, top, bottom, middle, …; an intervening
    non-`C-l` key resets to middle.)
- `M.visual_block_mode()` is implemented and mapped to `C-x SPC`; blockwise
  visual is now on `C-x SPC` (Table 1b).
  - **Known issue:** after `C-v` is remapped to Emacs scroll, `M.visual_block_mode`'s
    `normal! <C-v>` will be captured by our own `C-v` mapping (feedback loop) and
    scroll instead of entering block-visual. Fix during implementation by feeding
    the raw control char (`vim.cmd("normal! \22")`, i.e. `^V`/`\x16`) or via
    `nvim_feedkeys` with a built-in guard. Flagged so it is not missed.
- `M-e` oil toggle (`<M-e>` in `keymaps.lua`) is REMOVED; `M-e` now belongs to
  forward-sentence.
- `C-M-l` (reposition window) is deliberately DISABLED — bound to
  `M.disable_keybind` (`desc = "custom"`) so pressing it notifies
  `"keybind-disabled"`.
- The old single-chord vim binds are **fully released**, not relocated: their
  functions are re-homed under `C-x` (Table 1b) or disabled. There is no
  remaining Vim-native single-chord fallback.
- `M.goto_line()` is implemented (prompt for a line, clamp into range, center
  with `zz`, notify WARN on non-numeric input). `M.goto_column()` is
  implemented (prompt for a character column, clamp, `normal! <n>|`, WARN on
  non-numeric).
- `C-s` is bound directly to `require("flash").jump()` (`desc = "emacs-native"`).
  Flash's native jump flow (labels + incremental search) is used as-is; no
  custom next/prev stepping was implemented after prototyping showed it would
  require fighting flash's internal cursor controller.
- `C-r` (incremental search backward) is deliberately DISABLED — bound to
  `M.disable_keybind` (`desc = "custom"`), notifying `"keybind-disabled"`.
  May be revisited later.
- **`C-;` replaces the old terminal-exit binding.** The current config binds
  `t`-mode `<C-;>` to `exit_terminal_mode` (`keymaps.lua`). That binding is
  REMOVED in the new scheme; `C-;` now maps ONLY to
  `require("config.statuscolumn").jump()` in all modes.
- **The `t`-mode `<Esc>` → `exit_terminal_mode` binding is ALSO removed.**
  Both terminal-exit maps (`t`-mode `<C-;>` and `t`-mode `<Esc>`) are dropped.
  Consequence: `exit_terminal_mode` (and its cursor-colour restore) is deleted;
  terminal buffers are left in their default nvim behaviour. `ESC` is therefore
  forwarded to the terminal's job (via the existing `n`-mode `<Esc>` forward
  bind in `terminal_autocmds.lua`), NOT used to leave terminal mode. ⚠️ Ensure
  terminal buffers can still be exited/left through other means (e.g. native
  `C-\ C-n` / `:stopinsert`), since both custom exit maps are gone.
  - ⚠️ **Cursor-colour caveat:** `exit_terminal_mode` was the ONLY place that
    called `cursor.apply("n")` (via `config.cursor`) to restore the normal-mode
    cursor colour when leaving terminal mode. With it removed, exiting terminal
    mode through nvim's native path (e.g. `<C-\><C-n>`) will NOT restore the
    normal-mode cursor colour — `config/cursor.lua`'s `ModeChanged` handler
    cannot do it because nvim reports both terminal-job and terminal-normal mode
    as `"nt"` (this is why `exit_terminal_mode` existed in the first place).
    The cursor colour may therefore stay stuck on the INSERT/terminal colour
    after leaving a terminal. Accepted for now; revisit if it becomes
    distracting.
- **`;` is now unmapped**, so it inserts a literal `;` (Emacs behavior: a bare
  non-prefixed key is written directly). The old `;` → statuscolumn jump moved
  to `C-;`.

---

## Directive 2 — Hyprland keybinds (`hyprland/keymaps.lua`)

> [!IMPORTANT]
> **Scope:** reduce the Hyprland config to **only the four binds below**, and
> migrate the whole scheme from `ALT` to `SUPER`. **All other binds are
> removed.** The ONE exception to the `SUPER` prefix is spinner6, which stays
> on **`ALT+Tab`** (see rule 4).
>
> **Rules:**
> 1. `mainMod = "SUPER"` (was `"ALT"`). Everything is `SUPER`-prefixed EXCEPT
>    spinner6's open bind, which remains `ALT+Tab`.
> 2. Keep **exactly** the four binds in Table 2. Delete/comment every other
>    `hl.bind` in the file (terminal launch, darkwindow, float/expand, pin,
>    pseudo, focus, workspace switching/moving, clipboard, swapmaster, floaty,
>    hyprsphere, screenshots, recording, volume, mouse drag/resize, etc.).
> 3. Take the exact Lua from the `hyprland-lua` column. Reuse the existing
>    `SPINNER6_QML` / `SPINNER6_QML_EARLY` local path variables already defined
>    in the file.
> 4. **spinner6 stays on `ALT+Tab`** (NOT `SUPER+Tab`). Because it is still an
>    ALT-held switcher, its submap's release-commit binds **stay**
>    `Alt_L`/`Alt_R` (do NOT change them to Super). Keep the `Escape` cancel
>    bind. This is the deliberate exception to the `SUPER` migration.
> 5. The hyprsphere submap and its `SUPER+Tab` open bind are **removed**
>    (hyprsphere is not in the keep list).

### Table 2 — Hyprland keybinds (the only four)

| hyprland-keybind | action | hyprland-lua |
| :--- | :--- | :--- |
| `ALT+Tab` | spinner6 window switcher (ALT exception) | `hl.bind("ALT + Tab", function() hl.dispatch(hl.dsp.submap("spinner6")); hl.dispatch(hl.dsp.exec_cmd("qs ipc --path " .. SPINNER6_QML .. " call spinner6 toggle")) end)` |
| `SUPER+F` | spinner6-pair (pair current + previous window) | `hl.bind(mainMod .. " + F", function() hl.dispatch(hl.dsp.exec_cmd("qs ipc --path " .. SPINNER6_QML_EARLY .. " call spinner6 altf")) end)` |
| `SUPER+P` | dms screen-capture toolbar | `hl.bind("SUPER + P", hl.dsp.exec_cmd("dms ipc call screenCaptureToolbar toggle"))` |
| `SUPER+N` | cycle active window to next monitor | `hl.bind("SUPER + N", function() … move({ monitor = next_monitor }) … end)` |

#### Notes (Directive 2)
- The full `SUPER+N` monitor-cycle function body (monitor enumeration, wrap,
  notify) already exists in `keymaps.lua` — preserve it verbatim; the cell above
  is abbreviated.
- **spinner6 is the sole `ALT` bind.** Its open bind is `ALT+Tab` and its
  submap release-commit binds STAY `Alt_L`/`Alt_R` (hold ALT to commit). Do not
  convert spinner6 to Super.
- The spinner6-pair bind (`SUPER+F`) is a separate, SUPER-prefixed bind that
  invokes `spinner6 altf`; it is unrelated to the `ALT+Tab` open bind.
