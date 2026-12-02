-- =============================================================================
--  tests/lua/recenter_spec.lua — Table 1 C-l recenter-top-bottom cycling
-- =============================================================================

local H = require("helpers")
local M = require("config.reusable_functions")

return {
  name = "recenter (Table 1 C-l)",
  tests = {
    {
      name = "C-l recenters (zz) on first press, then cycles top/bottom",
      fn = function(t)
        local lines = {}
        for i = 1, 200 do
          lines[i] = "line " .. i
        end
        H.buffer(lines, { row = 100, col = 0 })
        M.reset_recenter_cycle()
        -- We can't easily read the viewport top in headless, but the function
        -- must run without error and remain on the same cursor line.
        local before = H.cursor()[1]
        M.recenter_top_bottom() -- middle
        M.recenter_top_bottom() -- top
        M.recenter_top_bottom() -- bottom
        t:eq(H.cursor()[1], before, "cursor line unchanged by recenter")
      end,
    },
    {
      name = "recenter cycle state resets via reset_recenter_cycle",
      fn = function(t)
        M.reset_recenter_cycle()
        -- smoke: calling it must not error and must not move the cursor.
        H.buffer({ "a", "b", "c" }, { row = 2, col = 0 })
        local ok = pcall(M.recenter_top_bottom)
        t:truthy(ok, "recenter_top_bottom runs")
        t:eq(H.cursor()[1], 2, "cursor unchanged")
      end,
    },
  },
}
