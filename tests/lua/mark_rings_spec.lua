-- =============================================================================
--  tests/lua/mark_rings_spec.lua — Table 1c mark-ring navigation
-- =============================================================================

local H = require("helpers")
local mark = require("config.mark_actions")

return {
  name = "mark rings (Table 1c)",
  tests = {
    {
      name = "C-SPC C-SPC sets a deactivated mark (no visual mode)",
      fn = function(t)
        H.buffer({ "a", "b", "c" }, { row = 2, col = 0 })
        mark.set_deactivated_mark()
        t:neq(vim.fn.mode(), "v", "not in visual")
        t:truthy(mark.get_local_ring():len() >= 1, "local ring pushed")
      end,
    },
    {
      name = "C-u C-SPC pops newest mark first, then walks older",
      fn = function(t)
        H.buffer({ "L1", "L2", "L3", "L4", "L5", "L6" })
        vim.api.nvim_win_set_cursor(0, { 2, 0 })
        mark.set_deactivated_mark()
        vim.api.nvim_win_set_cursor(0, { 4, 0 })
        mark.set_deactivated_mark()
        vim.api.nvim_win_set_cursor(0, { 6, 0 })
        mark.jump_to_previous_mark()
        t:eq(H.cursor()[1], 4, "first pop -> newest mark (L4)")
        mark.jump_to_previous_mark()
        t:eq(H.cursor()[1], 2, "second pop -> older mark (L2)")
      end,
    },
    {
      name = "C-u C-SPC leaves no visual selection (pure jump)",
      fn = function(t)
        H.buffer({ "a", "b", "c" }, { row = 1, col = 0 })
        mark.set_deactivated_mark()
        vim.api.nvim_win_set_cursor(0, { 3, 0 })
        mark.jump_to_previous_mark()
        t:neq(vim.fn.mode(), "v", "no visual after mark-ring jump")
      end,
    },
    {
      name = "C-g deactivates mark / leaves visual",
      fn = function(t)
        H.buffer({ "a", "b" }, { row = 1, col = 0 })
        vim.cmd("normal! v")
        mark.deactivate_mark()
        t:neq(vim.fn.mode(), "v", "left visual")
      end,
    },
    {
      name = "C-x C-x in visual swaps ends (o)",
      fn = function(t)
        H.buffer({ "hello" }, { row = 1, col = 0 })
        vim.cmd("normal! v4l") -- select, cursor at col 4
        local before = H.cursor()[2]
        mark.exchange_point_and_mark()
        t:eq(H.cursor()[2], 0, "swapped to other end (col 0, was " .. before .. ")")
      end,
    },
    {
      name = "global mark ring populates and jumps across buffers",
      fn = function(t)
        -- buffer 1: mark at line 3
        H.buffer({ "a", "b", "c", "d" }, { row = 3, col = 0 })
        mark.set_deactivated_mark()
        local buf1 = vim.api.nvim_get_current_buf()
        -- buffer 2: mark at line 1
        vim.cmd("enew!")
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { "x", "y" })
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        mark.set_deactivated_mark()
        -- jump back to the OTHER buffer's mark
        mark.jump_to_previous_global_mark()
        t:eq(vim.api.nvim_get_current_buf(), buf1, "jumped to other buffer")
        t:eq(H.cursor()[1], 3, "landed on that buffer's mark line")
      end,
    },
  },
}
