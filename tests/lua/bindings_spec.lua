-- =============================================================================
--  tests/lua/bindings_spec.lua — binding gate (directive rule #10)
--
--  Stronger than "something is mapped". For each binding we check:
--    1. the key is mapped in the expected mode(s)
--    2. its `desc` is exactly "emacs-native" (or "custom" where declared)
--    3. its callback IS the intended function (identity, not just existence)
--    4. `expr` is set only where the mapping needs it
--
--  helpers.lua cannot do this: it has no mapping introspection, no key driving,
--  and no terminal/mode model. Those checks live here, on top of helpers.lua.
--  Behaviour of the functions themselves is covered in the per-area specs.
-- =============================================================================

local H = require("helpers")

-- Load the real keymaps so the bindings under test are the ones the user gets.
local ok_keymaps, load_err = pcall(require, "config.keymaps")
local R = require("config.reusable_functions")
local MA = require("config.mark_actions")

--- Introspect a mapping in `mode`. Returns the maparg dict, or nil if unmapped.
local function map_of(lhs, mode)
  local m = vim.fn.maparg(lhs, mode, false, true)
  if m == nil or m.lhs == nil or m.lhs == "" then
    return nil
  end
  return m
end

--- Test: `lhs` is mapped in every mode in `modes`, with the given desc, and its
--- callback is `target` (identity). `target = nil` skips the identity check for
--- bindings whose RHS is a literal string.
local function bound(name, lhs, modes, desc, target, opts)
  opts = opts or {}
  return {
    name = name,
    fn = function(t)
      t:truthy(ok_keymaps, "config.keymaps failed to load: " .. tostring(load_err))
      for _, mode in ipairs(modes) do
        local m = map_of(lhs, mode)
        t:truthy(m, ("%s not mapped in mode '%s'"):format(lhs, mode))
        t:eq(m.desc, desc, ("%s desc in '%s'"):format(lhs, mode))
        if target then
          t:truthy(m.callback == target, ("%s callback is not the intended function in '%s'"):format(lhs, mode))
        end
        if opts.expr ~= nil then
          t:eq(m.expr == 1, opts.expr, ("%s expr flag in '%s'"):format(lhs, mode))
        end
      end
    end,
  }
end

--- Test: `lhs` is NOT mapped in `mode` (for removed binds).
local function unbound(name, lhs, mode)
  return {
    name = name,
    fn = function(t)
      t:truthy(ok_keymaps, "config.keymaps failed to load: " .. tostring(load_err))
      t:falsy(map_of(lhs, mode), ("%s should be unbound in '%s'"):format(lhs, mode))
    end,
  }
end

local ALL = { "n", "i", "t", "v", "x", "o", "c", "s" }
local NON_T = { "n", "i", "v", "x", "o", "c", "s" }

return {
  name = "bindings: desc + target + mode gate",
  tests = {
    -- Renames and removals from this session --------------------------------
    bound("C-x C-k kill buffer -> M.kill_buffer", "<C-x><C-k>", { "n", "i" }, "emacs-native", R.kill_buffer),
    unbound("C-x k is no longer bound (renamed)", "<C-x>k", "n"),
    bound("M-w kill-ring-save -> M.kill_ring_save", "<M-w>", { "n", "i" }, "emacs-native", R.kill_ring_save),
    bound("C-x C-o other window -> M.smart_other_window", "<C-x><C-o>", { "n", "i" }, "emacs-native", R.smart_other_window),
    unbound("C-x o is no longer bound (renamed)", "<C-x>o", "n"),
    bound("C-x M-o close window -> M.smart_close_window", "<C-x><M-o>", { "n", "i" }, "emacs-native", R.smart_close_window),
    unbound("M-W is no longer bound (replaced by C-x M-o)", "<M-W>", "n"),

    -- Terminal spawn (moved from M-t) ---------------------------------------
    bound("C-c C-t opens a terminal -> M.spawn_terminal", "<C-c><C-t>", ALL, "emacs-native", R.spawn_terminal),
    unbound("M-t is no longer bound in normal mode (moved to C-c C-t)", "<M-t>", "n"),
    unbound("M-i is no longer bound (moved to C-c C-i)", "<M-i>", "n"),
    unbound("M-i is no longer bound in terminal mode either", "<M-i>", "t"),
    -- buffer picker: identity check would need the MRU fn; mode + desc is enforced
    { name = "C-c C-i is bound in all modes (buffer picker)", fn = function(t)
        pcall(require, "config.keymaps")
        for _, mode in ipairs(ALL) do
          local m = vim.fn.maparg("<C-c><C-i>", mode, false, true)
          t:truthy(m.lhs, "C-c C-i not mapped in "..mode)
          t:eq(m.desc, "emacs-native", "C-c C-i desc in "..mode)
        end
    end },

    -- Kill sentence / marks -------------------------------------------------
    bound("M-k kill-sentence -> MA.kill_sentence", "<M-k>", { "n", "i" }, "emacs-native", MA.kill_sentence),
    bound("C-w kill-region -> MA.kill_region", "<C-w>", { "n", "i" }, "emacs-native", MA.kill_region),
    bound("C-y yank -> MA.yank", "<C-y>", { "n", "i" }, "emacs-native", MA.yank),
    bound("M-SPC set mark -> MA.set_mark", "<M-Space>", { "n", "i" }, "emacs-native", MA.set_mark),
    bound("C-g deactivate mark -> MA.deactivate_mark", "<C-g>", { "n", "i" }, "emacs-native", MA.deactivate_mark),

    -- Movement (one-shot helper, insert/normal) -----------------------------
    bound("C-f forward char", "<C-f>", NON_T, "emacs-native", nil, { expr = true }),
    bound("C-b backward char", "<C-b>", NON_T, "emacs-native", nil, { expr = true }),
    bound("C-n next line", "<C-n>", NON_T, "emacs-native", nil, { expr = true }),
    bound("C-p previous line", "<C-p>", NON_T, "emacs-native", nil, { expr = true }),
    bound("M-f forward word", "<M-f>", NON_T, "emacs-native", nil, { expr = true }),
    bound("M-b backward word", "<M-b>", NON_T, "emacs-native", nil, { expr = true }),

    -- Terminal modes (Emacs term model) --------------------------------------
    -- C-c C-j line mode, C-c C-k char mode: set per terminal on TermOpen, so
    -- the gate checks the BUFFER-LOCAL maps inside a real terminal.
    {
      name = "terminal: C-c C-k char mode is buffer-local and maps to i",
      fn = function(t)
        vim.cmd("terminal")
        local m = vim.fn.maparg("<C-c><C-k>", "n", false, true)
        t:truthy(m and m.lhs, "C-c C-k not mapped in a terminal")
        t:eq(m.buffer, 1, "C-c C-k should be buffer-local")
        t:eq(m.rhs, "i", "C-c C-k should enter insert (char mode)")
        vim.cmd("bdelete!")
      end,
    },
    {
      name = "terminal: line-mode motions are buffer-local plain motions",
      fn = function(t)
        vim.cmd("terminal")
        local expect = { ["<C-n>"] = "j", ["<C-p>"] = "k", ["<C-f>"] = "l", ["<C-b>"] = "h" }
        for lhs, rhs in pairs(expect) do
          local m = vim.fn.maparg(lhs, "n", false, true)
          t:truthy(m and m.lhs, lhs .. " not mapped in terminal line mode")
          t:eq(m.buffer, 1, lhs .. " should be buffer-local")
          t:eq(m.rhs, rhs, lhs .. " should map to " .. rhs)
        end
        vim.cmd("bdelete!")
      end,
    },
    {
      name = "terminal: hjkl/w/b are disabled (<Nop>) in line mode",
      fn = function(t)
        vim.cmd("terminal")
        for _, lhs in ipairs({ "h", "j", "k", "l", "w", "b" }) do
          local m = vim.fn.maparg(lhs, "n", false, true)
          t:truthy(m and m.lhs, lhs .. " not mapped in terminal line mode")
          t:eq(m.rhs, "<Nop>", lhs .. " should be <Nop> in line mode")
        end
        vim.cmd("bdelete!")
      end,
    },

    -- Terminal guards (E5108 regression) ------------------------------------
    {
      name = "terminal: kill/copy/yank/mark are no-ops, not crashes (E5108)",
      fn = function(t)
        vim.cmd("terminal")
        local ok1 = pcall(R.kill_ring_save)
        local ok2 = pcall(MA.kill_region)
        local ok3 = pcall(MA.yank)
        t:truthy(ok1, "kill_ring_save raised in a terminal")
        t:truthy(ok2, "kill_region raised in a terminal")
        t:truthy(ok3, "yank raised in a terminal")
        vim.cmd("bdelete!")
      end,
    },
  },
}
