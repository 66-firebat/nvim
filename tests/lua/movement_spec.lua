-- =============================================================================
--  tests/lua/movement_spec.lua — Table 1 movement bindings
--
--  Confirms each Emacs movement chord produces the exact cursor/buffer result
--  the directive specifies. Most of these are thin mappings to native motions,
--  so we test the UNDERLYING motion result (the mapping is verified separately
--  in bindings_spec.lua once wired into keymaps.lua).
--
--  NOTE: functions like M.goto_line / M.goto_column / M.recenter_top_bottom /
--  M.search_line_jump live in reusable_functions.lua (require pulls it in).
--  That module references the global `Snacks` at call-time only, so requiring
--  it headlessly is safe.
-- =============================================================================

local H = require("helpers")
local M = require("config.reusable_functions")

return {
  name = "movement (Table 1)",
  tests = {
    {
      -- Regression: C-f returned "<C-O>1l" in NORMAL mode, and <C-O> there is
      -- jumplist-back, so the cursor never moved right. Normal mode must return
      -- the bare motion; insert mode keeps its one-shot <C-O> prefix.
      name = "C-f in normal mode returns the bare motion (no <C-O> prefix)",
      fn = function(t)
        pcall(require, "config.keymaps")
        H.buffer({ "hello world" }, { row = 1, col = 0 })
        local m = vim.fn.maparg("<C-f>", "n", false, true)
        local ret = m.callback()
        t:eq(ret, "1l", "normal-mode C-f returns 1l")
      end,
    },
    {
      name = "C-f forward char = Right",
      fn = function(t)
        H.buffer({ "hello" }, { row = 1, col = 0 })
        vim.cmd("normal! l") -- what <Right> does
        t:eq(H.cursor(), { 1, 1 }, "cursor after C-f")
      end,
    },
    {
      name = "C-b backward char = Left",
      fn = function(t)
        H.buffer({ "hello" }, { row = 1, col = 3 })
        vim.cmd("normal! h")
        t:eq(H.cursor(), { 1, 2 }, "cursor after C-b")
      end,
    },
    {
      name = "C-n next line = j",
      fn = function(t)
        H.buffer({ "a", "b", "c" }, { row = 1, col = 0 })
        vim.cmd("normal! j")
        t:eq(H.cursor()[1], 2, "line after C-n")
      end,
    },
    {
      name = "C-p previous line = k",
      fn = function(t)
        H.buffer({ "a", "b", "c" }, { row = 3, col = 0 })
        vim.cmd("normal! k")
        t:eq(H.cursor()[1], 2, "line after C-p")
      end,
    },
    {
      name = "C-a beginning of line = ^",
      fn = function(t)
        H.buffer({ "    indented text" }, { row = 1, col = 10 })
        vim.cmd("normal! ^")
        t:eq(H.cursor()[2], 4, "col after C-a (first non-blank)")
      end,
    },
    {
      name = "C-e end of line = g_",
      fn = function(t)
        H.buffer({ "hello world" }, { row = 1, col = 0 })
        vim.cmd("normal! g_")
        t:eq(H.cursor()[2], 10, "col after C-e (last non-blank)")
      end,
    },
    {
      name = "M-< beginning of buffer = gg",
      fn = function(t)
        H.buffer({ "a", "b", "c", "d" }, { row = 4, col = 0 })
        vim.cmd("normal! gg")
        t:eq(H.cursor()[1], 1, "line after M-<")
      end,
    },
    {
      name = "M-> end of buffer = G",
      fn = function(t)
        H.buffer({ "a", "b", "c", "d" }, { row = 1, col = 0 })
        vim.cmd("normal! G")
        t:eq(H.cursor()[1], 4, "line after M->")
      end,
    },
    {
      name = "M-f forward word = w",
      fn = function(t)
        H.buffer({ "one two three" }, { row = 1, col = 0 })
        vim.cmd("normal! w")
        t:eq(H.cursor()[2], 4, "col after M-f")
      end,
    },
    {
      name = "M-b backward word = b",
      fn = function(t)
        H.buffer({ "one two three" }, { row = 1, col = 8 })
        vim.cmd("normal! b")
        t:eq(H.cursor()[2], 4, "col after M-b")
      end,
    },
    {
      -- Regression: M-e / M-a used g) / g( which DO NOT move the cursor. The
      -- sentence motions are ) and (. The old tests only checked the cursor was
      -- on "a valid line", which is always true, so they could not fail.
      name = "M-e moves forward to the next sentence (cursor really moves)",
      fn = function(t)
        pcall(require, "config.keymaps")
        H.buffer({ "First sentence here. Second one follows. Third ends it." }, { row = 1, col = 0 })
        local m = vim.fn.maparg("<M-e>", "n", false, true)
        local ret = m.callback()
        t:eq(ret, "1)", "M-e returns the ) sentence motion")
        vim.api.nvim_feedkeys("", "x", false)
        vim.cmd("normal! " .. ret)
        t:eq(H.cursor()[2], 21, "cursor lands on 'Second' (col 21)")
      end,
    },
    {
      name = "M-a moves backward to the previous sentence (cursor really moves)",
      fn = function(t)
        pcall(require, "config.keymaps")
        H.buffer({ "First sentence here. Second one follows. Third ends it." }, { row = 1, col = 40 })
        local m = vim.fn.maparg("<M-a>", "n", false, true)
        local ret = m.callback()
        t:eq(ret, "1(", "M-a returns the ( sentence motion")
        vim.cmd("normal! " .. ret)
        t:eq(H.cursor()[2], 21, "cursor lands on 'Second' (col 21)")
      end,
    },
    {
      name = "M-g M-g goto_line jumps and centers",
      fn = function(t)
        local lines = {}
        for i = 1, 50 do
          lines[i] = "line " .. i
        end
        H.buffer(lines, { row = 1, col = 0 })
        -- goto_line prompts via vim.ui.input; stub it for the test.
        local orig = vim.ui.input
        vim.ui.input = function(_, cb)
          cb("25")
        end
        M.goto_line()
        vim.ui.input = orig
        t:eq(H.cursor()[1], 25, "line after M-g M-g")
      end,
    },
    {
      name = "M-g Tab goto_column moves to a character column",
      fn = function(t)
        H.buffer({ "abcdefghij" }, { row = 1, col = 0 })
        local orig = vim.ui.input
        vim.ui.input = function(_, cb)
          cb("5")
        end
        M.goto_column()
        vim.ui.input = orig
        t:eq(H.cursor()[2], 4, "col after M-g Tab (1-based 5 => 0-based 4)")
      end,
    },
    {
      name = "goto_line clamps out-of-range to last line",
      fn = function(t)
        H.buffer({ "a", "b", "c" }, { row = 1, col = 0 })
        local orig = vim.ui.input
        vim.ui.input = function(_, cb)
          cb("999")
        end
        M.goto_line()
        vim.ui.input = orig
        t:eq(H.cursor()[1], 3, "clamped to last line")
      end,
    },
    {
      name = "goto_line rejects non-numeric (cursor unchanged)",
      fn = function(t)
        H.buffer({ "a", "b", "c" }, { row = 2, col = 0 })
        local orig = vim.ui.input
        local notified = false
        local orig_note = vim.notify
        vim.notify = function() notified = true end
        vim.ui.input = function(_, cb)
          cb("abc")
        end
        M.goto_line()
        vim.ui.input = orig
        vim.notify = orig_note
        t:eq(H.cursor()[1], 2, "cursor unchanged")
        t:truthy(notified, "warned on non-numeric")
      end,
    },
  },
}
