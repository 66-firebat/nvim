-- =============================================================================
--  tests/lua/bindings_spec.lua — TDD GATE: every directive keybind is wired
--
--  This spec asserts that each Emacs chord from the directive's tables is an
--  ACTUAL mapping in the running config (i.e. after `require("config.keymaps")`).
--
--  ⚠️  These will FAIL until Phase 2 wires the bindings into keymaps.lua.
--      That is intentional: it is the conformance gate from directive rule #10.
--  As each binding lands, its case here flips green.
--
--  We check the mapping exists and, where cheap, its `desc`. We do NOT re-test
--  behavior here (that lives in the per-area specs).
-- =============================================================================

local H = require("helpers")

-- Load the real keymaps (safe: does not pull in the colorscheme).
-- Snacks global is required by some keymap closures at CALL time, not load
-- time, so requiring keymaps headlessly is fine.
local ok_keymaps = pcall(require, "config.keymaps")

--- Return true if `lhs` is mapped in `mode`.
local function mapped(lhs, mode)
  local m = vim.fn.maparg(lhs, mode or "n", false, true)
  return m ~= nil and m.lhs ~= nil and m.lhs ~= ""
end

--- Build a test case that asserts `lhs` is mapped in at least one of `modes`.
local function expect_map(desc, lhs, modes)
  return {
    name = "mapped: " .. desc .. " (" .. lhs .. ")",
    fn = function(t)
      if not ok_keymaps then
        t:truthy(false, "config.keymaps failed to load")
      end
      modes = modes or { "n", "i", "x", "o", "t", "c", "s", "v" }
      local found = false
      for _, m in ipairs(modes) do
        if mapped(lhs, m) then
          found = true
          break
        end
      end
      t:truthy(found, "expected " .. lhs .. " to be mapped")
    end,
  }
end

return {
  name = "bindings wired (TDD gate — fails until Phase 2)",
  tests = {
    -- Table 1 — movement
    expect_map("C-f forward char", "<C-f>"),
    expect_map("C-b backward char", "<C-b>"),
    expect_map("C-n next line", "<C-n>"),
    expect_map("C-p previous line", "<C-p>"),
    expect_map("C-a bol", "<C-a>"),
    expect_map("C-e eol", "<C-e>"),
    expect_map("M-< bob", "<M-<>"),
    expect_map("M-> eob", "<M->>"),
    expect_map("M-f word", "<M-f>"),
    expect_map("M-b back word", "<M-b>"),
    expect_map("M-} paragraph", "<M-}>"),
    expect_map("M-{ back paragraph", "<M-{>"),
    expect_map("M-e sentence", "<M-e>"),
    expect_map("M-a back sentence", "<M-a>"),
    expect_map("C-v scroll down", "<C-v>"),
    expect_map("M-v scroll up", "<M-v>"),
    expect_map("C-l recenter", "<C-l>"),
    expect_map("C-s flash", "<C-s>"),
    expect_map("M-i buffer picker", "<M-i>"),
    expect_map("C-; statuscolumn jump", "<C-;>"),

    -- Table 1b — C-x prefix
    expect_map("C-x b prev buffer", "<C-x>b"),
    expect_map("C-x C-o other window", "<C-x><C-o>"),
    expect_map("C-x C-b buffer picker", "<C-x><C-b>"),
    expect_map("C-x C-w write cwd", "<C-x><C-w>"),
    expect_map("C-x d explorer (dired)", "<C-x>d"),
    expect_map("C-x k kill buffer", "<C-x>k"),
    expect_map("M-k kill-sentence", "<M-k>"),
    expect_map("C-x h mark whole buffer", "<C-x>h"),
    expect_map("C-x <right> next buffer", "<C-x><right>"),
    expect_map("C-x SPC block visual", "<C-x><Space>"),

    -- Table 1c — mark & kill ring
    expect_map("C-SPC set mark", "<C-SPC>"),
    expect_map("C-g deactivate mark", "<C-g>"),
    expect_map("C-x C-x exchange", "<C-x><C-x>"),
    expect_map("C-w kill region", "<C-w>"),
    expect_map("M-w kill-ring-save", "<M-w>"),
    expect_map("C-y yank", "<C-y>"),
    expect_map("C-u C-SPC mark ring pop", "<C-u><C-SPC>"),
    expect_map("C-x C-SPC global mark pop", "<C-x><C-SPC>"),

    -- Table 1d — registers & bookmarks
    expect_map("C-x r SPC register set", "<C-x>r<Space>"),
    expect_map("C-x r j register jump", "<C-x>rj"),
    expect_map("C-x r m bookmark set", "<C-x>rm"),
    expect_map("C-x r b bookmark jump", "<C-x>rb"),
    expect_map("C-x r l bookmark list", "<C-x>rl"),

    -- Vim-features-rebuilt
    expect_map("C-d delete char", "<C-d>"),
    expect_map("M-x command history", "<M-x>"),
    expect_map("C-/ undo", "<C-/>"),
    expect_map("C-? redo", "<C-?>"),
  },
}
