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

## Current state (Phase 0 complete)

| spec | what it covers | status |
|---|---|---|
| `ring_definition_spec.lua` | MRU pointer-ring framework (schema, dedupe, step, trim, persist) | ✅ green |
| `mark_actions_spec.lua` | C-SPC/C-g/C-w/M-w/C-y actions | ✅ green |
| `mark_rings_spec.lua` | C-SPC C-SPC, C-u C-SPC walk, C-x C-x, C-x C-SPC | ✅ green |
| `movement_spec.lua` | Table 1 motions, goto_line/goto_column | ✅ green |
| `recenter_spec.lua` | C-l recenter cycle | ✅ green |
| `bookmarks_spec.lua` | C-x r m/b/l bookmarks + JSON persistence | ✅ green |
| `bindings_spec.lua` | **TDD gate** — every directive chord is mapped in `keymaps.lua` | 🔴 red until Phase 2 |

`bindings_spec.lua` is intentionally failing: no binding counts as implemented
until it is wired into `keymaps.lua` (directive rule #10). Each phase flips its
cases green.
