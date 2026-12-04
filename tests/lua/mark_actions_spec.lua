-- =============================================================================
--  tests/lua/mark_actions_spec.lua — starter spec (pattern reference)
--
--  Each test confirms a binding's behavior matches the emacsification spec.
--  These exercise the REAL functions in lua/config/mark_actions.lua.
-- =============================================================================

local H = require("helpers")

local mark = require("config.mark_actions")
local R = require("config.reusable_functions") -- kill_ring_save lives here

return {
  name = "mark_actions",
  tests = {
    {
      name = "set_mark enters visual and records local+global rings",
      fn = function(t)
        H.buffer({ "line1", "line2", "line3" }, { row = 2, col = 0 })
        mark.set_mark()
        t:eq(vim.fn.mode(), "v", "mode after C-SPC")
        t:truthy(mark.get_local_ring():len() >= 1, "local ring populated")
        t:truthy(mark.get_global_ring():len() >= 1, "global ring populated")
        vim.cmd("normal! \27") -- leave visual for the next test
      end,
    },
    {
      name = "deactivate_mark leaves visual",
      fn = function(t)
        H.buffer({ "a", "b" }, { row = 1, col = 0 })
        vim.cmd("normal! v")
        mark.deactivate_mark()
        t:neq(vim.fn.mode(), "v", "not in visual after C-g")
      end,
    },
    {
      name = "kill_region deletes the visual selection and fills unnamed reg",
      fn = function(t)
        H.buffer({ "hello world" }, { row = 1, col = 0 })
        vim.cmd("normal! v4l") -- select "hello" (5 chars incl. cursor)
        mark.kill_region()
        t:eq(H.lines()[1], " world", "text after C-w")
        t:eq(vim.fn.getreg('"'), "hello", "kill ring head")
      end,
    },
    {
      name = "kill_ring_save copies without deleting",
      fn = function(t)
        H.buffer({ "hello world" }, { row = 1, col = 0 })
        vim.cmd("normal! v4l")
        R.kill_ring_save()
        t:eq(H.lines()[1], "hello world", "text unchanged after M-w")
        t:eq(vim.fn.getreg('"'), "hello", "reg holds copy")
      end,
    },
    {
      name = "yank pastes the unnamed register",
      fn = function(t)
        H.buffer({ "hello " }, { row = 1, col = 6 })
        vim.fn.setreg('"', "world", "v")
        mark.yank()
        t:eq(H.lines()[1], "hello world", "after C-y")
      end,
    },
  },
}
