-- =============================================================================
--  tests/lua/mode_stability_spec.lua — modeless rule
--
--  Keys that edit text or move the cursor must NOT change the mode. Each test
--  spies on the mode-changing vim.cmd calls (stopinsert / startinsert) and
--  asserts none were made. This catches the alternation bug (C-y, C-d, C-/...).
--  Region keys (M-SPC, C-g, C-x C-x) change visual mode on purpose and are
--  checked separately.
-- =============================================================================

local H = require("helpers")

-- Run `fn` while recording every vim.cmd call; return the list of commands run.
local function record_cmds(fn)
  local real = vim.cmd
  local seen = {}
  vim.cmd = function(c, ...)
    if type(c) == "string" then table.insert(seen, c) end
    return real(c, ...)
  end
  local ok, err = pcall(fn)
  vim.cmd = real
  return seen, ok, err
end

local function mode_changers(cmds)
  local bad = {}
  for _, c in ipairs(cmds) do
    if c:find("stopinsert") or c:find("startinsert") then table.insert(bad, c) end
  end
  return bad
end

local MA = require("config.mark_actions")
local R = require("config.reusable_functions")

return {
  name = "mode stability (modeless rule)",
  tests = {
    {
      name = "yank (C-y) never calls stopinsert/startinsert",
      fn = function(t)
        H.buffer({ "hello " }, { row = 1, col = 6 })
        vim.fn.setreg("+", "world", "v")
        local cmds, ok, err = record_cmds(function() MA.yank() end)
        t:truthy(ok, "yank raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "kill_region (C-w) never calls stopinsert/startinsert",
      fn = function(t)
        H.buffer({ "one two" }, { row = 1, col = 0 })
        vim.cmd("normal! v2e")
        local cmds, ok, err = record_cmds(function() MA.kill_region() end)
        t:truthy(ok, "kill_region raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "kill_ring_save (M-w) never calls stopinsert/startinsert",
      fn = function(t)
        H.buffer({ "four five" }, { row = 1, col = 0 })
        vim.cmd("normal! v3e")
        local cmds, ok, err = record_cmds(function() R.kill_ring_save() end)
        t:truthy(ok, "kill_ring_save raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "kill_line (C-k) never calls stopinsert/startinsert",
      fn = function(t)
        H.buffer({ "hello world", "next" }, { row = 1, col = 5 })
        local cmds, ok, err = record_cmds(function() MA.kill_line() end)
        t:truthy(ok, "kill_line raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "C-d (delete char) never calls stopinsert/startinsert",
      fn = function(t)
        pcall(require, "config.keymaps")
        H.buffer({ "hello" }, { row = 1, col = 0 })
        local m = vim.fn.maparg("<C-d>", "i", false, true)
        local cmds, ok, err = record_cmds(function() m.callback() end)
        t:truthy(ok, "C-d raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "C-/ undo never calls stopinsert/startinsert",
      fn = function(t)
        pcall(require, "config.keymaps")
        H.buffer({ "hello" }, { row = 1, col = 0 })
        local m = vim.fn.maparg("<C-/>", "i", false, true)
        local cmds, ok, err = record_cmds(function() m.callback() end)
        t:truthy(ok, "C-/ raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "C-? redo never calls stopinsert/startinsert",
      fn = function(t)
        pcall(require, "config.keymaps")
        H.buffer({ "hello" }, { row = 1, col = 0 })
        local m = vim.fn.maparg("<C-?>", "i", false, true)
        local cmds, ok, err = record_cmds(function() m.callback() end)
        t:truthy(ok, "C-? raised: " .. tostring(err))
        t:eq(#mode_changers(cmds), 0, "mode-changing cmds: " .. table.concat(mode_changers(cmds), ", "))
      end,
    },
    {
      name = "G and gg are NOT mapped in terminal char mode (reach the shell)",
      fn = function(t)
        pcall(require, "config.keymaps")
        for _, lhs in ipairs({ "G", "gg" }) do
          t:falsy(vim.fn.maparg(lhs, "t", false, true).lhs, lhs .. " must not be mapped in t")
        end
      end,
    },
    {
      name = "disable_keybind requires an explicit mode list",
      fn = function(t)
        local ok = pcall(R.disable_keybind)
        t:falsy(ok, "disable_keybind() with no modes must error")
      end,
    },
  },
}
