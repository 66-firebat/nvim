# tests/ — keybind conformance tests

Every Emacs keybind in `emacsification.md` MUST have a test here proving it works
**exactly to spec**. No binding is "implemented" until its test passes.

## Run

From the repo root:

```
nvim --headless -l tests/run.lua
```

Exit code `0` = all pass, `1` = failures (CI-friendly).

## Layout

```
tests/
  run.lua                 # headless runner: discovers and runs *_spec.lua
  helpers.lua             # tiny dependency-free assertion helpers
  lua/
    <area>_spec.lua       # one file per area (mark_actions, movement, ...)
  fixtures/               # sample files for buffer/position tests (optional)
```

## Writing a spec

A spec returns a table:

```lua
local H = require("helpers")
local mod = require("config.<module>")   -- ONLY the module under test

return {
  name = "my_area",
  tests = {
    {
      name = "C-f moves one char forward",
      fn = function(t)
        H.buffer({ "hello" }, { row = 1, col = 0 })
        -- ... apply the binding/action ...
        t:eq(H.cursor(), { 1, 1 }, "cursor after C-f")
      end,
    },
  },
}
```

Assertions available on `t`: `eq`, `neq`, `truthy`, `falsy`.

## Principles

- **Hermetic:** a spec requires only the module it exercises — NOT
  `config.options` / the full config (that pulls in the colorscheme/plugins).
  If a spec needs keymaps applied, it `require`s `config.keymaps` itself.
- **Exact post-conditions:** assert the real outcome (cursor, buffer text,
  register, mode, ring contents) from the spec tables — not just that a mapping
  exists.
- **One case per behavior**, named after the Emacs chord/action it covers.

## Current state

| spec | what it covers | status |
|---|---|---|
| `ring_definition_spec.lua` | MRU pointer-ring framework (schema, dedupe, step, trim, persist) | ✅ green |
| `mark_actions_spec.lua` | C-SPC / C-g / C-w / M-w / C-y actions | ✅ green |
| `mark_rings_spec.lua` | C-SPC C-SPC, C-u C-SPC walk, C-x C-x, C-x C-SPC | ✅ green |
| `movement_spec.lua` | Table 1 motions, goto_line / goto_column | ✅ green |
| `recenter_spec.lua` | C-l recenter cycle | ✅ green |
| `bookmarks_spec.lua` | C-x r m/b/l bookmarks + JSON persistence | ✅ green |
| `count_prefix_spec.lua` | M-<digit> numeric prefix (digit_argument/take_count/motion) | ✅ green |
| `bindings_spec.lua` | **TDD gate** — every directive chord is mapped in `keymaps.lua` | ✅ green (Phase 2) |

The suite runs fully headless and asserts behavior, but a few things **cannot be
tested headlessly** (see below) and must be checked by hand in an interactive
Neovim.

## Manual verification checklist (NOT covered by headless tests)

These require a real, interactive Neovim run. Do them by hand after the
emacsification work is complete:

- [ ] **Snacks picker insert-return.** Open a picker (e.g. `M-i` buffer picker,
      or `M-x` command history), then close it (`Esc` / a selection). Confirm
      you are returned to **INSERT mode** and can type immediately.
      *Why manual:* Snacks pickers do not render under `--headless`, so the
      `DeModeification` (`WinClosed`) autocmd path can't be exercised in CI.
      (The float-close path is smoke-tested with a synthetic float; the mode-restore result must be confirmed by hand.)
- [ ] **Picker list navigation.** In a picker, confirm plain characters filter
      the list, and `C-n` / `C-p` move the selection down / up (Snacks maps
      these itself in insert mode).
- [ ] **Terminal buffers.** Open a terminal; confirm `C-;` / `Esc` no longer
      exit terminal mode (native `<C-\><C-n>` still does), and note whether the
      cursor colour fails to restore on that path (known caveat).
- [ ] **Modeless typing.** Start nvim and confirm you are in INSERT mode and
      bare keys (`h`, `j`, `w`, …) self-insert, while Emacs chords drive
      movement.
- [ ] **M-<digit> prefix.** `M-3 M-f` moves three words; then a plain `M-f`
      moves one (count was consumed).
- [ ] **Hyprland binds (separate repo `hyprland`, branch `emacsification`).**
      After reloading Hyprland: `ALT+Tab` opens spinner6 and hold-ALT commits;
      `SUPER+F` (spinner6-pair), `SUPER+P` (screenshot), `SUPER+C` (clipboard),
      `SUPER+N` (monitor cycle) act as specified; nothing else is bound.

### DeModeification (mode restore) — manual checks

The `DeModeification` autocmd restores each buffer's own remembered mode. It
cannot be confirmed headlessly, so check these by hand:

- [ ] **Float close, no normal flash.** Open the picker (`M-i`), press `C-g`. You
      land back in insert with no visible normal-mode frame.
- [ ] **Buffer switch keeps mode.** In insert in file A, switch to file B via the
      buffer picker. You are in insert in B. Type a letter: it self-inserts.
- [ ] **Terminal buffer stays terminal.** Switch to a terminal buffer, then back
      to a file, then back to the terminal. The terminal re-enters terminal-job
      mode; the file re-enters insert.
- [ ] **Esc inside a picker is inert** (no close, no normal drop).
