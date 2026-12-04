-- =============================================================================
--  tests/lua/kill_line_spec.lua — C-k = Emacs kill-line
--
--  Spec: press 1 kills to end of line, KEEPING the newline; press 2 (cursor at
--  end of line) kills the newline and joins the next line with NO space.
--  Also checks the C-k binding and that bare G / gg are disabled.
-- =============================================================================

local H = require("helpers")
local MA = require("config.mark_actions")

local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

return {
  name = "kill_line (C-k)",
  tests = {
    {
      name = "mid-line, one press: deletes to end of line, keeps newline",
      fn = function(t)
        H.buffer({ "hello world", "next" }, { row = 1, col = 5 })
        MA.kill_line()
        t:eq(vim.deep_equal(lines(), { "hello", "next" }), true, "lines after press 1")
      end,
    },
    {
      name = "at start of line: leaves a blank line (newline kept)",
      fn = function(t)
        H.buffer({ "hello world", "next" }, { row = 1, col = 0 })
        MA.kill_line()
        t:eq(vim.deep_equal(lines(), { "", "next" }), true, "blank line kept")
      end,
    },
    {
      name = "at end of line: joins next line with no space",
      fn = function(t)
        H.buffer({ "hello", "next" }, { row = 1, col = 4 })
        MA.kill_line()
        t:eq(vim.deep_equal(lines(), { "hellonext" }), true, "joined, no space")
      end,
    },
    {
      name = "two presses mid-line: first deletes text, second joins",
      fn = function(t)
        H.buffer({ "hello world", "next" }, { row = 1, col = 5 })
        MA.kill_line()
        t:eq(vim.deep_equal(lines(), { "hello", "next" }), true, "after press 1")
        MA.kill_line()
        t:eq(vim.deep_equal(lines(), { "hellonext" }), true, "after press 2")
      end,
    },
    {
      name = "C-k is bound to kill_line (emacs-native) in normal mode",
      fn = function(t)
        pcall(require, "config.keymaps")
        local m = vim.fn.maparg("<C-k>", "n", false, true)
        t:eq(m.desc, "emacs-native", "C-k desc")
        t:truthy(m.callback == MA.kill_line, "C-k runs MA.kill_line")
      end,
    },
    {
      name = "bare G and gg are disabled in every mode",
      fn = function(t)
        pcall(require, "config.keymaps")
        for _, lhs in ipairs({ "G", "gg" }) do
          for _, mode in ipairs({ "n", "i", "v", "x", "o" }) do
            local m = vim.fn.maparg(lhs, mode, false, true)
            t:eq(m.desc, "custom", lhs .. " disabled in " .. mode)
          end
        end
      end,
    },
  },
}
