-- =============================================================================
--  tests/lua/count_prefix_spec.lua — M-<digit> numeric prefix (Emacs C-u analog)
-- =============================================================================

local H = require("helpers")
local M = require("config.reusable_functions")

return {
  name = "count prefix (M-<digit>)",
  tests = {
    {
      name = "digit_argument accumulates multi-digit counts",
      fn = function(t)
        M.clear_count()
        M.digit_argument(1)
        M.digit_argument(2)
        t:eq(M._pending_count, 12, "12 after M-1 M-2")
        M.clear_count()
      end,
    },
    {
      name = "take_count returns count and clears it",
      fn = function(t)
        M.clear_count()
        M.digit_argument(3)
        t:eq(M.take_count(), 3, "consumes 3")
        t:eq(M.take_count(), 1, "then defaults to 1")
      end,
    },
    {
      name = "take_count with no prefix is 1",
      fn = function(t)
        M.clear_count()
        t:eq(M.take_count(), 1, "default count")
      end,
    },
    {
      name = "M.motion applies the pending count",
      fn = function(t)
        H.buffer({ "one two three four five six" }, { row = 1, col = 0 })
        M.clear_count()
        M.digit_argument(3)
        M.motion("w")() -- what M-f does
        t:eq(H.cursor()[2], 14, "3 words forward lands on 'four'")
      end,
    },
    {
      name = "M.motion with no count moves one",
      fn = function(t)
        H.buffer({ "one two three" }, { row = 1, col = 0 })
        M.clear_count()
        M.motion("w")()
        t:eq(H.cursor()[2], 4, "one word forward")
      end,
    },
  },
}
