# Emacsification — Development Objective

This repo is migrating Neovim away from Vim-style movement and toward **full
Emacs parity**. The file is organized as two independent, self-contained
directives — one per table — so each can be implemented in isolation by a
different agent (nvim config vs. Hyprland config).

> [!NOTE]
> `mainMod` in the Hyprland config is now **`SUPER`** (was `ALT`). Only the
> four binds in Table 2 remain; everything else is removed.

---

---

## Keybind tables (by prefix, as bound in the live config)

> Every row is checked against `lua/config/keymaps.lua`. Modes: `n` normal, `i`
> insert, `v` visual, `t` terminal-job, `c` command. `desc` is `emacs-native`
> unless marked `custom` or `disabled`. Terminal line/char binds are per-buffer
> (set on `TermOpen`), listed in their own table.

### Raw movement (no prefix)
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `C-f` / `C-b` | forward / backward char | emacs-native | n i v c |
| `C-n` / `C-p` | next / previous line | emacs-native | n i v c |
| `C-a` / `C-e` | beginning / end of line | emacs-native | n i v t c |
| `M-f` / `M-b` | forward / backward word | emacs-native | n i v c |
| `M-e` / `M-a` | forward / backward sentence (`)` / `(`) | emacs-native | n i v c (terminal line mode `n` too, char mode goes to the shell) |
| `M-{` / `M-}` | backward / forward paragraph | emacs-native | n i v c |
| `M-<` / `M->` | beginning / end of buffer | emacs-native | n i v t c |
| `C-v` / `M-v` | scroll down / up (`C-v` is native `C-d`) | emacs-native | n i v t c |
| `C-l` | recenter (cycles) | emacs-native | n i v t c |
| `C-s` | flash jump | emacs-native | n i v t c |
| `M-0` … `M-9` | digit argument (count prefix) | emacs-native | n i v t c |

### Raw editing (no prefix)
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `C-w` | kill region (cut); copies to the kill ring AND the system clipboard (`+`) | emacs-native | n i v t c |
| `M-w` | kill-ring-save (copy); needs an active region, otherwise a no-op; mirrors to `+` | emacs-native | n i v t c |
| `M-k` | kill sentence | emacs-native | n i v t c |
| `C-y` | yank; pastes the SYSTEM clipboard (`+`), falls back to the unnamed register. In terminal char mode it is sent to the shell as input (mode unchanged) | emacs-native | n i v t c |
| `C-k` | kill to end of line (press 1 keeps newline; press 2 at EOL joins next line, no space); killed text goes to the kill ring | emacs-native | n i v t c |
| `C-/` | undo | emacs-native | n i v t c |
| `C-?` | redo | emacs-native | n i v t c |
| `C-g` | deactivate mark / quit | emacs-native | n i v t c |
| `M-x` | command (command history) | emacs-native | n i v t c |
| `C-c C-i` | buffer picker (MRU) (moved from `M-i`) | emacs-native | n i v t c |
| `M-r` | recent files | custom | n t |
| `M-z` | zoxide travel | custom | n |
| `C-c C-t` | open a terminal (moved from `M-t`) | emacs-native | n i v t c |
| `M-T` | terminal in vsplit | custom | n t |
| `M-h` | disabled placeholder | disabled | n i v t c |
| `M-@` | disabled placeholder (mark word) | disabled | n i v t c |
| `C-r` | disabled placeholder | disabled | n i v t c |
| `C-;` | statuscolumn jump | custom | n i v t c |
| `C-M-s` | line search (buffer lines) | custom | n i v t c |
| `C-M-h` / `C-M-l` / `C-M-@` | disabled placeholders | disabled | n i v t c |

### `M-SPC` / `C-u` / `C-x` mark bindings

> **Why `M-SPC`, not `C-SPC`:** terminals send Ctrl-Space as the NUL byte (`^@`).
> Neovim does not dispatch that key to a mapping in this setup (verified: the
> mapped function was called 0 times on real input), so `C-SPC` never worked.
> `M-SPC` (Alt-Space, `^[ `) does dispatch and was confirmed working in the
> terminal. The `C-u`/`C-x` pop-to-mark binds moved to `M-SPC` for the same reason.
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `M-SPC` | set mark / start region (charwise visual) | emacs-native | n i v t c |
| `M-SPC M-SPC` | set deactivated mark | emacs-native | n i v t c |

### `C-u` prefix
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `C-u M-SPC` | jump to previous mark | emacs-native | n i v t c |

### `C-x` prefix (buffers, windows, files, marks)
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `C-x b` | switch to previous buffer | emacs-native | n i v t c |
| `C-x C-b` | switch buffer (MRU picker) | emacs-native | n i v t c |
| `C-x <Right>` | next buffer | emacs-native | n i v t c |
| `C-x C-k` | kill current buffer | emacs-native | n i v t c |
| `C-x C-o` | other window (smart) | emacs-native | n i v t c |
| `C-x M-o` | close window | emacs-native | n i v t c |
| `C-x C-w` | write CWD to state file | emacs-native | n i v t c |
| `C-x d` | file explorer at buffer's directory (dired analogue) | emacs-native | n i v t c |
| `C-x h` | mark whole buffer | emacs-native | n i v t c |
| `C-x C-x` | exchange point and mark | emacs-native | n i v t c |
| `C-x M-SPC` | jump to previous global mark | emacs-native | n i v t c |
| `C-x <Space>` | rectangle / block select | emacs-native | n i v t c |

### `C-x r` prefix (registers & bookmarks)
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `C-x r m` | bookmark set | emacs-native | n i v t c |
| `C-x r b` | bookmark jump | emacs-native | n i v t c |
| `C-x r l` | bookmark list | emacs-native | n i v t c |
| `C-x r <Space>` | point to register | custom | n i v t c |
| `C-x r j` | jump to register | custom | n i v t c |

### `M-g` prefix (goto)
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `M-g M-g` | go to line | emacs-native | n i v t c |
| `M-g Tab` | go to column | emacs-native | n i v t c |

### `C-o` / `C-i` (jump ring, normal mode only)
| key | action | desc | modes |
| :--- | :--- | :--- | :--- |
| `C-o` / `C-i` | jump back / forward (jumplist) | custom | n |

### Terminal (per terminal buffer, set on `TermOpen`)
Emacs `term` model: **char mode** = terminal-job (`t`, keys go to the shell);
**line mode** = terminal-normal (`n` inside a terminal, the cursor moves and stays).

| key | action | desc | where |
| :--- | :--- | :--- | :--- |
| `C-c C-j` | switch to line mode | emacs-native | t (global) |
| `C-c C-k` | switch to char mode (`i`) | emacs-native | n (buffer-local) |
| `C-n` / `C-p` | move down / up a line | emacs-native | n (line mode) |
| `C-f` / `C-b` | move right / left a char | emacs-native | n (line mode) |
| `M-f` / `M-b` | move forward / back a word | emacs-native | n (line mode) |
| `h j k l w b` | disabled (`<Nop>`) | disabled | n (line mode) |

### Removed this session (for reference)
- `M-k` previously killed the buffer; now kill-sentence.
- `C-x k` → `C-x C-k`; `C-x o` → `C-x C-o`; `M-W` → `C-x M-o`.
- `<leader>e` (explorer) → `C-x d`.
- Bare normal-mode keys removed for the modeless rule: `k j + _ = - n N * # g* g# X s S YY`. Each needs its own Emacs chord (see TODO.md #8).
- `:` freed so it self-inserts; command history is `M-x`.


---

# Directives (design rationale)

## Directive 1 — Neovim movement (`keymaps.lua` + `reusable_functions.lua` + `mark_actions.lua` + `jump_actions.lua` + `ring_definition.lua`)

> **Module map (implemented code):**
> - `lua/config/keymaps.lua` — bindings only.
> - `lua/config/reusable_functions.lua` — general key functions (`M.*`).
> - `lua/config/mark_actions.lua` — mark/region/kill **rings + actions**
>   (`MA.*`): the per-buffer LOCAL mark ring and the GLOBAL mark ring (both
>   built on `ring_definition`), plus set-mark / deactivate / cancel / exchange /
>   kill-region / kill-ring-save / yank. Navigation for `C-u C-SPC` / `C-x C-SPC`.
> - `lua/config/jump_actions.lua` — the jump RING (`C-o`/`C-i`), built on
>   `ring_definition`; persisted to disk.
> - `lua/config/bookmarks.lua` — persistent multi-word NAMED locations
>   (`C-x r m`/`b`/`l`), JSON at `stdpath("state")/bookmarks.json`. Positions
>   only for now (rectangle support TODO).
> - `lua/config/ring_definition.lua` — generic MRU **pointer-ring** framework
>   (schema + optional JSON persistence). ONE navigation model (pointer); no
>   rotate. Any future ring (recent files, etc.) instantiates this.

> [!IMPORTANT]
> **Scope:** implement Emacs-standard movement in the Neovim config, replacing
> Vim movement.
>
> **Architecture — insert-mode-first, fully modeless (Emacs style):**
> Neovim is started in **insert mode** and is expected to STAY there. Normal
> mode is not used as a command grammar. Bare keys self-insert natively (that is
> exactly what insert mode already does — no per-key mappings are needed). All
> Emacs commands are available in **every** mode via `EMACS_MODES`, so mode
> scoping never affects the user's keymaps. Vim's operator model (`d`/`c`/`y`
> + motion, registers, `.` and macros) is REPLACED by the Emacs mark/kill-ring
> model (Table 1c and §Vim-features-rebuilt).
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
> 6. **Vim motion keys are NOT disabled** (`h/j/k/l`, `w/b/e`, `0/$`,
>    `gg/G`, `{`/`}`, `(`/`)`, `f/t/F/T`, …). Because neovim STARTS in insert
>    mode and stays there, these bare keys simply **self-insert** — exactly the
>    Emacs behaviour. No `disable_keybind` "neutralize" mappings are used for
>    motion keys. (The former "disabled Vim binds" table is therefore removed.)
> 7. Cells marked *pending* or *TBD* require a helper in
>    `lua/config/reusable_functions.lua` or user sign-off; do **not** invent a
>    binding for them.
> 8. **Plugins that enter normal mode** (pickers, oil, trouble, git, terminal,
>    etc.) must return the user to **insert mode** when they close/exit, so the
>    modeless contract is preserved. IMPLEMENTED via a `WinClosed` autocmd in
>    `config/autocmds.lua` (`DeModeification`, formerly `EmacsInsertReturn`): when a FLOATING window closes
>    and we land in a normal editable buffer, re-enter insert. This covers all
>    float-based UIs (Snacks, oil, trouble) without per-plugin hooks. (Verified
>    with a synthetic float; Snacks pickers don't render headless.)
> 9. **`timeoutlen` must be set to a reasonable value.** The current config has
>    `vim.opt.timeoutlen = 666666` (~11 min), which makes multi-key Emacs
>    sequences (e.g. `C-SPC C-SPC`, `C-x C-w`, `M-g M-g`) hang waiting for the
>    second key after each prefix. Change it to **`vim.opt.timeoutlen = 300`**
>    (300 ms) in `lua/config/options.lua`. Sequences like `C-SPC C-SPC` and
>    `C-u C-SPC` then work normally, and single-key chords feel responsive.
>    (`ttimeoutlen` may be left at default; it governs keycode timing only.)
> 10. **Every keybind MUST have a test proving it works EXACTLY to spec.**
>    No binding is considered implemented until a corresponding test in
>    `tests/lua/<area>_spec.lua` passes. Tests run headlessly with:
>
>    ```
>    nvim --headless -l tests/run.lua
>    ```
>
>    The runner (`tests/run.lua`) discovers `tests/lua/*_spec.lua`, uses the
>    dependency-free helpers in `tests/helpers.lua`, prints pass/fail per case,
>    and exits non-zero on any failure. Each spec `require`s ONLY the module it
>    exercises (not the full config), so tests stay hermetic. A test must assert
>    the exact post-condition from this document's tables (cursor line/col,
>    buffer text, register contents, mode, ring state) — not merely that a
>    keymap exists.

### Shared mode-list constant (paste near the top of `keymaps.lua`)

```lua
-- Every Emacs bind is enabled across the full set of nvim modes by default.
-- (`l` / lang-arg mode is NOT a valid keymap mode, so it is omitted.)
local EMACS_MODES = { "n", "v", "x", "s", "o", "i", "c", "t" }
```

### Table 1 — Emacs ↔ Neovim movement

> [!IMPORTANT]
> **Insert-safe motion targets.** Because every bind is active in INSERT mode
> too (EMACS_MODES), a motion rhs must NOT be a bare normal-mode key (`j`, `w`,
> `gg`, ...) — in insert mode that would type a literal character. Instead:
> - single-line moves use real keys: `<Right>`/`<Left>`/`<Up>`/`<Down>`/
>   `<Home>`/`<End>`;
> - anything else uses `<Cmd>normal! <motion><CR>` (runs the motion without
>   leaving insert or inserting text).
> Verified: in insert mode `M-f` (`<Cmd>normal! w<CR>`) moves the cursor and
> inserts nothing; `C-e` (`<End>`) moves to line end. The count-aware
> `M-<digit>` wrappers (later phase) build on this same pattern.

| emacs-keybind | action | desc | nvim-keybind |
| :--- | :--- | :--- | :--- |
| `C-f` | forward one character | `emacs-native` | `map(EMACS_MODES, "<C-f>", "<Right>", { desc = "emacs-native" })` |
| `C-b` | backward one character | `emacs-native` | `map(EMACS_MODES, "<C-b>", "<Left>", { desc = "emacs-native" })` |
| `C-n` | next line | `emacs-native` | `map(EMACS_MODES, "<C-n>", "<Down>", { desc = "emacs-native" })` |
| `C-p` | previous line | `emacs-native` | `map(EMACS_MODES, "<C-p>", "<Up>", { desc = "emacs-native" })` |
| `C-a` | beginning of line | `emacs-native` | `map(EMACS_MODES, "<C-a>", "<Home>", { desc = "emacs-native" })` |
| `C-e` | end of line | `emacs-native` | `map(EMACS_MODES, "<C-e>", "<End>", { desc = "emacs-native" })` |
| `M-<` | beginning of buffer | `emacs-native` | `map(EMACS_MODES, "<M-<>", "<Cmd>normal! gg<CR>", { desc = "emacs-native" })` |
| `M->` | end of buffer | `emacs-native` | `map(EMACS_MODES, "<M->>", "<Cmd>normal! G<CR>", { desc = "emacs-native" })` |
| `C-Home` | beginning of buffer (GUI) | `emacs-native` | `map(EMACS_MODES, "<C-Home>", "<Cmd>normal! gg<CR>", { desc = "emacs-native" })` |
| `C-End` | end of buffer (GUI) | `emacs-native` | `map(EMACS_MODES, "<C-End>", "<Cmd>normal! G<CR>", { desc = "emacs-native" })` |
| `M-g M-g` | go to line number | `emacs-native` | `map(EMACS_MODES, "<M-g><M-g>", M.goto_line, { desc = "emacs-native" })` |
| `M-g Tab` | go to column | `emacs-native` | `map(EMACS_MODES, "<M-g><Tab>", M.goto_column, { desc = "emacs-native" })` |
| `M-f` | forward one word | `emacs-native` | `map(EMACS_MODES, "<M-f>", "<Cmd>normal! w<CR>", { desc = "emacs-native" })` |
| `M-b` | backward one word | `emacs-native` | `map(EMACS_MODES, "<M-b>", "<Cmd>normal! b<CR>", { desc = "emacs-native" })` |
| `M-}` | forward one paragraph | `emacs-native` | `map(EMACS_MODES, "<M-}>", "<Cmd>normal! }<CR>", { desc = "emacs-native" })` |
| `M-{` | backward one paragraph | `emacs-native` | `map(EMACS_MODES, "<M-{>", "<Cmd>normal! {<CR>", { desc = "emacs-native" })` |
| `M-e` | forward one sentence (`)`) | `emacs-native` | `map(NON_TERM_MODES, "<M-e>", M.oneshot(")"), { desc = "emacs-native", expr = true })` |
| `M-a` | backward one sentence (`(`) | `emacs-native` | `map(NON_TERM_MODES, "<M-a>", M.oneshot("("), { desc = "emacs-native", expr = true })` |
| `C-v` | scroll window up (page down) | `emacs-native` | `map(EMACS_MODES, "<C-v>", "<C-d>", { desc = "emacs-native" })` |
| `M-v` | scroll window down (page up) | `emacs-native` | `map(EMACS_MODES, "<M-v>", "<C-u>", { desc = "emacs-native" })` |
| `C-l` | recenter top/bottom (cycle) | `emacs-native` | `map(EMACS_MODES, "<C-l>", M.recenter_top_bottom, { desc = "emacs-native" })` |
| `C-M-l` | reposition window (disabled) | `custom` | `map(EMACS_MODES, "<C-M-l>", M.disable_keybind, { desc = "custom" })` |
| `C-s` | incremental search forward (flash) | `emacs-native` | `map(EMACS_MODES, "<C-s>", function() require("flash").jump() end, { desc = "emacs-native" })` |
| `C-r` | incremental search backward (disabled) | `custom` | `map(EMACS_MODES, "<C-r>", M.disable_keybind, { desc = "custom" })` |
| `C-M-s` | search current buffer lines (Snacks lines picker) | `custom` | `map(EMACS_MODES, "<C-M-s>", M.search_line_jump, { desc = "custom" })` |
| `C-c C-i` | buffer picker (MRU) | `emacs-native` | `map(EMACS_MODES, "<C-c><C-i>", function() require("config.mru").pick_buffers() end, { desc = "emacs-native" })` |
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
| `C-x C-o` | switch to other window (smart: split if one window) | `map(EMACS_MODES, "<C-x><C-o>", M.smart_other_window, { desc = "emacs-native", silent = true })` |
| `C-x C-b` | switch to buffer (MRU picker) | `map(EMACS_MODES, "<C-x><C-b>", function() require("config.mru").pick_buffers() end, { desc = "emacs-native", silent = true })` |
| `C-x d` | dired analogue: file explorer at current buffer's directory (was `<leader>e`) | `map(EMACS_MODES, "<C-x>d", function() ... Snacks.explorer({ cwd = vim.b.osc7_dir }) ... end, { desc = "emacs-native", silent = true })` |
| `C-x C-k` | kill current buffer (was `M-k`) | `map(EMACS_MODES, "<C-x><C-k>", M.kill_buffer, { desc = "emacs-native", silent = true })` |
| `C-x C-w` | write CWD to state file | `map(EMACS_MODES, "<C-x><C-w>", M.write_cwd, { desc = "emacs-native", silent = true })` |
| `C-x h` | select all (mark whole buffer) | `map(EMACS_MODES, "<C-x>h", M.mark_whole_buffer, { desc = "emacs-native", silent = true })` |
| `C-x <right>` | next buffer | `map(EMACS_MODES, "<C-x><right>", M.next_buffer, { desc = "emacs-native", silent = true })` |
| `C-x SPC` | blockwise/rectangle selection | `map(EMACS_MODES, "<C-x><Space>", M.visual_block_mode, { desc = "emacs-native", silent = true })` |

### Table 1c — Emacs mark & kill-ring

> [!NOTE]
> **Implementation status:** the mark/kill-ring core is IMPLEMENTED in
> **`lua/config/mark_actions.lua`** (see the notes below the table). The
> four text-object marks (`M-@`, `C-M-@`, `M-h`, `C-M-h`) are DISABLED via
> `M.disable_keybind`; `C-x C-p` (mark page) is dropped.
>
> Emacs mark/kill-ring semantics do not map 1:1 onto Neovim (which has no mark
> ring, no *active* mark, and no kill ring), so the design leans on visual mode
> + `gv`/`o` as the mark/region model (see notes).
>
> Emacs concepts these rely on (see notes §below):
> - **The mark** is a single buffer position, separate from point, which can be
>   *active* (region highlighted) or *deactivated*.
> - **The kill ring** is a global, multi-entry clipboard history (`C-w`/`M-w`
>   push onto it; `C-y` yanks the most recent; `M-y` cycles older entries).
> - **The mark ring** is a per-buffer ring of past mark positions; *global mark*
>   ring is across buffers.
>
> **Implementation home:** mark/region/kill logic — BOTH the ring storage and the
> actions — lives in **`lua/config/mark_actions.lua`** (rings built on
> `config.ring_definition`). Keybindings stay in `keymaps.lua`. In the table
> below, **`MA` = `require("config.mark_actions")`**.
>
> **Mark rings (VERIFIED approach):** `mark_actions.lua` keeps a per-buffer
> LOCAL mark ring (registry `{ [bufnr] = ring }`, `max = 16`) and a single GLOBAL
> ring across buffers (`max = 16`), mirroring Emacs `mark-ring` /
> `global-mark-ring`. BOTH are instances of the `ring_definition` pointer-ring
> framework — one navigation model only (pointer, no rotate). `persist = false`
> (in-memory) for both. `C-u C-SPC` walks the local ring; `C-x C-SPC` walks the
> global ring (skipping the current buffer), consistent with Emacs.
>
> **Mark ≈ visual mode (VERIFIED):** setting the mark maps onto entering a
> **visual selection** — once in visual mode, our `EMACS_MODES` chords remain
> active (verified: `C-SPC` → visual, then `C-f`/`C-e` chords fire and extend
> the selection). NOTE: Emacs region is *linear* (point↔mark), which is
> **charwise/linewise visual (`v`/`V`)**, NOT block visual (`^V`, which is
> *rectangular*). Emacs's rectangular selection is `C-x SPC` → already mapped
> to block visual in Table 1b. So `C-SPC` enters **charwise visual (`v`)**.
>
> **Evil-mode primitives (VERIFIED):** `gv` reselects the last visual
> selection, and `o` in visual mode swaps the active cursor end. These are the
> building blocks for `C-x C-x` (exchange point/mark) and reselect-after-leave.
>
> **Precedence:** Emacs wins over nvim. `C-w`, `M-w`, `C-y` REPLACE their
> existing nvim meanings (nvim `C-w` window prefix / insert delete-word;
> `<M-w>` = smart-other-window, which moved to `C-x o`; `C-y`).
>
> **Kill ring & clipboard (implemented):** `C-w` (`MA.kill_region`) yanks+deletes
> the visual selection; `M-w` (`R.kill_ring_save`) copies it. Both then mirror the
> unnamed register into the system clipboard `+` (`MA.mirror_to_clipboard`), so
> a kill reaches other apps even before Neovim syncs `unnamedplus`. `C-y`
> (`MA.yank`) reads the SYSTEM clipboard `+` first, so text copied outside
> Neovim is pasteable; it falls back to the unnamed register when `+` is empty.
> `M-w` with NO active region is a no-op (Emacs behaviour), not a Vim word-yank.
> **Mode is never changed by these keys.** `C-y`, `C-w`, `M-w`, `C-k`, and
> `M-SPC`/`C-u M-SPC`/`C-x M-SPC` leave the buffer in whatever mode you were in
> (insert stays insert, terminal line mode stays line mode). They previously
> called `stopinsert`, which made repeated presses alternate modes. Regression
> spec: `yank never calls stopinsert`. The only mode change left is the region
> itself: `M-SPC` starts charwise visual, and `M-w`/`C-w` end it.
>
> **Deactivated mark (implemented):** `C-SPC C-SPC` (set_deactivated_mark)
> pushes point to the mark ring WITHOUT entering visual mode — pure mark set,
> no highlight.
>
> **Mark-ring walk (implemented):** `C-u C-SPC` (jump_to_previous_mark) pops the
> buffer mark ring, jumps WITHOUT highlighting, rotates the ring (current point
> pushed to the oldest end) so repeated pops walk monotonically backward, and
> arms `set-mark-command-repeat-pop` so an immediately-following `C-SPC`
> continues the walk (guarded by `vim.on_key` so any other key disarms it).
> `C-x C-SPC` (jump_to_previous_global_mark) does the same across buffers via
> the global mark ring, skipping same-buffer entries.
>
> **Text-object marks are DISABLED:** `M-@` (mark word), `C-M-@` (mark sexp),
> `M-h` (mark paragraph), `C-M-h` (mark defun) are bound to `M.disable_keybind`
> (`desc = "custom"`). `C-x C-p` (mark page) is DROPPED entirely.

| emacs-keybind | action | nvim-keybind |
| :--- | :--- | :--- |
| `M-SPC` | set mark (activate region) | `map(EMACS_MODES, "<M-Space>", MA.set_mark, { desc = "emacs-native" })` |
| `C-g` | cancel selection / deactivate mark | `map(EMACS_MODES, "<C-g>", MA.deactivate_mark, { desc = "emacs-native" })` |
| `M-k` | kill-sentence (point to end of sentence into kill ring) | `map(EMACS_MODES, "<M-k>", MA.kill_sentence, { desc = "emacs-native" })` |
| `C-x C-x` | exchange point and mark | `map(EMACS_MODES, "<C-x><C-x>", MA.exchange_point_and_mark, { desc = "emacs-native" })` |
| `C-w` | kill region (cut) | `map(EMACS_MODES, "<C-w>", MA.kill_region, { desc = "emacs-native" })` |
| `M-w` | copy region (kill-ring save) | `map(EMACS_MODES, "<M-w>", MA.kill_ring_save, { desc = "emacs-native" })` |
| `C-y` | paste (yank) | `map(EMACS_MODES, "<C-y>", MA.yank, { desc = "emacs-native" })` |
| `M-@` | mark word (disabled) | `map(EMACS_MODES, "<M-@>", M.disable_keybind, { desc = "custom" })` |
| `C-M-@` | mark S-expression (disabled) | `map(EMACS_MODES, "<C-M-@>", M.disable_keybind, { desc = "custom" })` |
| `M-h` | mark paragraph (disabled) | `map(EMACS_MODES, "<M-h>", M.disable_keybind, { desc = "custom" })` |
| `C-M-h` | mark defun (disabled) | `map(EMACS_MODES, "<C-M-h>", M.disable_keybind, { desc = "custom" })` |
| `C-x h` | mark whole buffer | `map(EMACS_MODES, "<C-x>h", M.mark_whole_buffer, { desc = "emacs-native", silent = true })` (already in Table 1b) |
| `M-SPC M-SPC` | set deactivated mark (push mark, no activate) | `map(EMACS_MODES, "<M-Space><M-Space>", MA.set_deactivated_mark, { desc = "emacs-native" })` |
| `C-u M-SPC` | jump to previous mark (mark ring) | `map(EMACS_MODES, "<C-u><M-Space>", MA.jump_to_previous_mark, { desc = "emacs-native" })` |
| `C-x M-SPC` | jump to previous global mark | `map(EMACS_MODES, "<C-x><M-Space>", MA.jump_to_previous_global_mark, { desc = "emacs-native" })` |

#### Notes (Table 1c)
- **Existing nvim infrastructure** we can build on:
  - `statuscolumn.set_mark()` / `mark_actions.jump_to_mark(mode)` already
    implement named (a-z/A-Z) marks with a recency list and a gutter display
    (`statuscolumn.lua` + `mark_actions.lua`). These are *named* marks, NOT the Emacs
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

### Table 1d — Emacs registers & bookmarks (`C-x r` prefix)

> **Registers** = single-char POSITION registers (`C-x r SPC` / `C-x r j`).
> They REUSE the existing mark store (same functions as `m` / `` ` ``;
> `statuscolumn.lua` is NOT modified): `C-x r SPC` = `statuscolumn.set_mark`,
> `C-x r j` = `MA.jump_to_mark` (in `mark_actions.lua`).
>
> [!NOTE]
> **Registers follow VIM MARK scope, NOT Emacs's "all registers are global".**
> This is a deliberate, accepted deviation. Because registers piggyback on vim
> marks:
> - lowercase `a-z` registers are **buffer-local** (NOT global),
> - uppercase `A-Z` registers are **global** (cross-buffer, persisted in shada).
>
> So a lowercase register only resolves within the buffer it was set in. Use
> uppercase for cross-buffer/cross-file register jumps. (Emacs would treat
> `a` and `A` both as global; here they differ. This is documented, not a bug.)
>
> **Bookmarks** = multi-word NAMED, persistent locations (`C-x r m` / `C-x r b`
> / `C-x r l`). Vim marks are physically single-char (E474), so bookmarks use a
> dedicated store: **`lua/config/bookmarks.lua`** (JSON at
> `stdpath("state")/bookmarks.json`). Positions only for now — see TODO.md for
> future rectangle/region support.

| emacs-keybind | action | desc | nvim-keybind |
| :--- | :--- | :--- | :--- |
| `C-x r SPC` | point-to-register (save point to a char register) | `custom` | `map(EMACS_MODES, "<C-x>r<Space>", function() require("config.statuscolumn").set_mark() end, { desc = "custom" })` |
| `C-x r j` | jump-to-register (jump to a char register) | `custom` | `map(EMACS_MODES, "<C-x>rj", function() MA.jump_to_mark("\`") end, { desc = "custom" })` |
| `C-x r m` | bookmark-set (named, persistent) | `emacs-native` | `map(EMACS_MODES, "<C-x>rm", require("config.bookmarks").set, { desc = "emacs-native" })` |
| `C-x r b` | bookmark-jump | `emacs-native` | `map(EMACS_MODES, "<C-x>rb", require("config.bookmarks").jump, { desc = "emacs-native" })` |
| `C-x r l` | list-bookmarks (manage / delete) | `emacs-native` | `map(EMACS_MODES, "<C-x>rl", require("config.bookmarks").list, { desc = "emacs-native" })` |

#### Notes (Table 1d)
- Registers store **positions only** (Emacs registers can hold text/rects/numbers;
  out of scope — the kill ring handles text).
- **Register scope = vim mark scope** (see the NOTE above): `a-z` buffer-local,
  `A-Z` global. Not Emacs-global. Accepted deviation.
- **Function location (avoid confusion):** the mark SETTER
  (`statuscolumn.set_mark`) lives in `statuscolumn.lua`, but its partner the
  mark JUMPER (`reusable_functions.jump_to_mark`) lives in
  `reusable_functions.lua`. Both are used by `C-x r SPC`/`C-x r j` AND by the
  plain `m` / `` ` `` / `'` binds. They are the same mark store.
- **Do NOT confuse `C-x r j` with `C-;`.** `C-x r j` = jump to a saved
  MARK/register position. `C-;` (Table 1) = `statuscolumn.jump()` = a
  static-label LINE LEAP (leap UI), an unrelated feature that merely lives in
  the same `statuscolumn.lua` module. Different mechanisms, no overlap.
- Bookmarks store **positions only** for now; rectangle/region support is a
  TODO (see TODO.md).
- `C-x r j` takes the next typed char as the register name (same as native `` ` ``).
- `bookmarks.lua` uses `vim.ui.input`/`vim.ui.select` prompts (no picker
  dependency); can be upgraded to a Snacks picker later.

### Vim motion keys — no longer disabled

> Because neovim STARTS in **insert mode** and stays there, bare Vim motion
> keys (`h`, `j`, `k`, `l`, `w`, `b`, `e`, `ge`, `0`, `$`, `^`, `g_`, `gg`,
> `G`, `{`, `}`, `(`, `)`, `f`, `t`, `F`, `T`, …) are **not bound at all**. In
> insert mode they simply self-insert their own character — exactly Emacs's
> behaviour. Exception: `G` and `gg` ARE disabled (`disable_keybind`) in every
> mode EXCEPT terminal char mode (`NON_TERM_MODES`), so they still reach the
> shell there. `disable_keybind(modes)` takes the mode list explicitly and errors
> if it is missing.
>
> The old "disabled Vim binds" table is removed. `disable_keybind` remains in
> `reusable_functions.lua` only for keys we *explicitly* choose to disable for
> other reasons (e.g. `C-r`, `C-M-l`).

### §Vim-features-rebuilt — Vim features replaced by Emacs equivalents

> These are NOT keybinds to port one-by-one; they are Vim *features* that the
> insert-mode-first, modeless design replaces with Emacs equivalents. Each row
> is listed so the user can vet what replaces what. Implementation is the
> "text manipulation" phase (next).

| Vim feature | Vim default | Emacs replacement | nvim-keybind |
| :--- | :--- | :--- | :--- |
| Delete operator | `d` + motion | kill region | see Table 1c `C-w` (`MA.kill_region`) |
| Change operator | `c` + motion | kill region then type | see Table 1c `C-w` (`MA.kill_region`) |
| Yank operator | `y` + motion | kill-ring save | see Table 1c `M-w` (`MA.kill_ring_save`) |
| Put / paste | `p` / `P` | yank from kill ring | see Table 1c `C-y` (`MA.yank`) |
| Visual selection | `v` / `V` / `C-v` | set mark + region | see Table 1c `C-SPC` (`MA.set_mark`) |
| Undo | `u` | `C-/` undo (linear) | `map(EMACS_MODES, "<C-/>", function() vim.cmd("stopinsert"); vim.cmd("undo"); vim.cmd("startinsert") end, { desc = "emacs-native" })` |
| Redo | `C-r` | `C-?` redo (linear) | `map(EMACS_MODES, "<C-?>", function() vim.cmd("stopinsert"); vim.cmd("redo"); vim.cmd("startinsert") end, { desc = "emacs-native" })` |
| Delete char | `x` | `C-d` (delete char forward, mode unchanged) | `map(EMACS_MODES, "<C-d>", function() vim.api.nvim_win_call(0, function() vim.cmd("normal! x") end) end, { desc = "emacs-native" })` |
| Replace char | `r` | DROPPED (typing overwrites; `r` self-inserts) | *N/A — dropped* |
| Repeat last | `.` | DROPPED (Emacs has no dot-repeat; `.` self-inserts) | *N/A — dropped* |
| Macros | `q` / `@` | keyboard macros `C-x (` / `C-x )` / `C-x e` | *DEFERRED — see TODO.md; nvim forbids `q`/`@` remap, needs a custom `vim.on_key` recorder* |
| Registers | `"a` etc. | DROPPED (single kill ring, no named text registers) | *N/A — dropped; see Table 1d for POSITION registers* |
| Ex command line | `:` | `M-x` → Snacks command-history picker (what `:` maps to today) | `map(EMACS_MODES, "<M-x>", function() Snacks.picker.command_history() end, { desc = "emacs-native" })` |
| Count prefix | `3j` etc. | `M-<digit>` = digit-argument (pending count consumed by the next motion) | `map(EMACS_MODES, "<M-<digit>>", function() M.digit_argument(<d>) end, {...})` + motions via `M.motion("<motion>")` |

#### Notes (Directive 1)
- **Undo/redo (RESOLVED):** linear chords **`C-/` = undo**, **`C-?` = redo**
  (`desc = "emacs-native"`), re-entering insert after. The branching undo-TREE
  UI is handled by **`Snacks.picker.undo()`** (already at `<leader>su`), which is
  insert-friendly — so **`mbbill/undotree` (`<leader>GU`) is DROPPED** (it is a
  normal-mode TUI panel that fights the modeless goal). Use the Snacks picker
  for tree navigation/undo-jumps.
- **`M-x` = what `:` currently maps to.** `:` is presently bound (in
  `lua/plugins/snacks.lua`) to `Snacks.picker.command_history()`. `M-x` takes
  that same function (`desc = "emacs-native"`).
  - ⚠️ **`:` must be FREED**: once `M-x` owns command-history, the bare `:`
    binding is removed so `:` inserts a literal `:` (Emacs behaviour). `:`
    currently lives in `snacks.lua`'s `keys`, not `keymaps.lua` — remove/repoint
    it during implementation.
- **Count prefix (`M-<digit>`, NOT `C-u`):** a PROMPT-based `C-u` (ask the
  user for a number) is NOT feasible — nvim's typeahead counts must be
  immediately followed by their motion, so a blocking prompt swallows the next
  keys and feeding a bare count deadlocks the loop (all three prototyped and
  failed). INSTEAD use an **Emacs-style pending-count register** (IMPLEMENTED — `M.digit_argument` / `M.take_count` / `M.motion` in reusable_functions.lua):
  - `M-<digit>` (`digit-argument`) appends the digit to a Lua `pending_count`
    var (`pending = pending*10 + digit`, supports multi-digit).
  - Each Emacs MOTION wrapper calls `take_count()` (returns pending count or 1,
    then clears it) and applies it, e.g. `normal! <n>w`.
  - VERIFIED to work with SEPARATE keypresses (M-3, pause, M-f => 3 words),
    unlike nvim's native count prefix which deadlocks when fed without its motion.
  - Requires every Emacs motion (`M-f`, `M-b`, `C-f`, `C-n`, `M-}>`, ...) to
    route through a count-aware wrapper (they are already custom mappings, so
    mechanical). Bind `M-<0>`..`M-<9>` similarly.
  - `C-u` is left FREE (so `C-u C-SPC` mark-ring works cleanly); `C-u` is NOT
    the count mechanism and keeps no special meaning (it self-inserts / native).
- **Macros (`C-x (`, `C-x )`, `C-x e`) — DEFERRED (user decision).**
  nvim FORBIDS remapping macro control: per `:h complex-repeat`, `q` (record)
  "doesn't work inside a mapping and :normal" and `@` has similar constraints.
  PROTOTYPED: mapping a key to `normal! qq` starts recording but the STOP key
  itself gets recorded, and `q`/`@` inside mappings are disabled. So Emacs
  keyboard macros CANNOT be a thin remap; they need a **custom `vim.on_key`
  recorder** (capture while recording, replay via `nvim_feedkeys`). DEFERRED
  until after core connect-everything; tracked in TODO.md.
- **Startup:** `init.lua` runs `vim.cmd("startinsert")` on `VimEnter` (and
  re-enters insert after plugin/picker closes — see rule 8) so nvim is modeless
  from the first keystroke.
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
- The old single-chord vim binds are **fully released, not neutralized**: with
  nvim starting in insert mode, bare motion keys self-insert; their former
  normal-mode functions are re-homed under `C-x` (Table 1b) or replaced by the
  Emacs mark/kill-ring model (§Vim-features-rebuilt). There is no
  `disable_keybind` motion layer.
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
> **Scope:** reduce the Hyprland config to **only the five binds below**, and
> migrate the whole scheme from `ALT` to `SUPER`. **All other binds are
> removed.** The ONE exception to the `SUPER` prefix is spinner6, which stays
> on **`ALT+Tab`** (see rule 4).
>
> **Rules:**
> 1. `mainMod = "SUPER"` (was `"ALT"`). Everything is `SUPER`-prefixed EXCEPT
>    spinner6's open bind, which remains `ALT+Tab`.
> 2. Keep **exactly** the five binds in Table 2. Delete/comment every other
>    `hl.bind` in the file (terminal launch, darkwindow, float/expand, pin,
>    pseudo, focus, workspace switching/moving, swapmaster, floaty,
>    hyprsphere, screenshots, recording, volume, mouse drag/resize, etc. —
>    NOTE clipboard is now KEPT, see Table 2).
> 3. Take the exact Lua from the `hyprland-lua` column. Reuse the existing
>    `SPINNER6_QML` / `SPINNER6_QML_EARLY` local path variables already defined
>    in the file.
> 4. **spinner6 stays on `ALT+Tab`** (NOT `SUPER+Tab`). Because it is still an
>    ALT-held switcher, its submap's release-commit binds **stay**
>    `Alt_L`/`Alt_R` (do NOT change them to Super). Keep the `Escape` cancel
>    bind. This is the deliberate exception to the `SUPER` migration.
> 5. The hyprsphere submap and its `SUPER+Tab` open bind are **removed**
>    (hyprsphere is not in the keep list).

### Table 2 — Hyprland keybinds (the only five)

| hyprland-keybind | action | hyprland-lua |
| :--- | :--- | :--- |
| `ALT+Tab` | spinner6 window switcher (ALT exception) | `hl.bind("ALT + Tab", function() hl.dispatch(hl.dsp.submap("spinner6")); hl.dispatch(hl.dsp.exec_cmd("qs ipc --path " .. SPINNER6_QML .. " call spinner6 toggle")) end)` |
| `SUPER+F` | spinner6-pair (pair current + previous window) | `hl.bind(mainMod .. " + F", function() hl.dispatch(hl.dsp.exec_cmd("qs ipc --path " .. SPINNER6_QML_EARLY .. " call spinner6 altf")) end)` |
| `SUPER+P` | dms screen-capture toolbar | `hl.bind("SUPER + P", hl.dsp.exec_cmd("dms ipc call screenCaptureToolbar toggle"))` |
| `SUPER+N` | cycle active window to next monitor | `hl.bind("SUPER + N", function() … move({ monitor = next_monitor }) … end)` |
| `SUPER+C` | DMS clipboard utility | `hl.bind(mainMod .. " + c", hl.dsp.exec_cmd("dms ipc call clipboard toggle"))` |

#### Notes (Directive 2)
- The full `SUPER+N` monitor-cycle function body (monitor enumeration, wrap,
  notify) already exists in `keymaps.lua` — preserve it verbatim; the cell above
  is abbreviated.
- **spinner6 is the sole `ALT` bind.** Its open bind is `ALT+Tab` and its
  submap release-commit binds STAY `Alt_L`/`Alt_R` (hold ALT to commit). Do not
  convert spinner6 to Super.
- The spinner6-pair bind (`SUPER+F`) is a separate, SUPER-prefixed bind that
  invokes `spinner6 altf`; it is unrelated to the `ALT+Tab` open bind.
