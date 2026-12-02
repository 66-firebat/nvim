-- =============================================================================
--  tests/lua/bookmarks_spec.lua — Table 1d bookmarks (C-x r m / b / l)
--
--  Each test uses a UNIQUE bookmark name and cleans up the JSON state file so
--  tests are independent within a single nvim run (the module keeps an
--  in-memory mirror, so we also delete from `all()` where needed).
-- =============================================================================

local H = require("helpers")
local bookmarks = require("config.bookmarks")

-- Silence the "Bookmark 'x' set" notifications during the run.
local _notify = vim.notify
vim.notify = function() end

local function state_file()
  return vim.fn.stdpath("state") .. "/bookmarks.json"
end

local function cleanup()
  pcall(os.remove, state_file())
  local all = bookmarks.all()
  for k in pairs(all) do
    all[k] = nil
  end
end

return {
  name = "bookmarks (Table 1d)",
  tests = {
    {
      name = "C-x r m sets a named bookmark at the current position",
      fn = function(t)
        cleanup()
        H.buffer({ "aaaa", "bbbb", "cccc" }, { row = 2, col = 1 })
        local orig = vim.ui.input
        vim.ui.input = function(_, cb)
          cb("bm_set")
        end
        bookmarks.set()
        vim.ui.input = orig
        local e = bookmarks.all()["bm_set"]
        t:truthy(e, "bookmark stored")
        t:eq(e.line, 2, "line == 2")
        t:eq(e.col, 1, "col == 1")
        cleanup()
      end,
    },
    {
      name = "C-x r b jumps to a bookmark (same unnamed buffer via bufnr)",
      fn = function(t)
        cleanup()
        H.buffer({ "a", "b", "c", "d" }, { row = 4, col = 0 })
        local buf = vim.api.nvim_get_current_buf()
        local orig = vim.ui.input
        vim.ui.input = function(_, cb)
          cb("bm_jump")
        end
        bookmarks.set()
        -- move away
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        vim.ui.input = function(_, cb)
          cb("bm_jump")
        end
        bookmarks.jump()
        vim.ui.input = orig
        t:eq(vim.api.nvim_get_current_buf(), buf, "same buffer")
        t:eq(H.cursor()[1], 4, "jumped back to line 4")
        cleanup()
      end,
    },
    {
      name = "bookmark persists to JSON on disk",
      fn = function(t)
        cleanup()
        H.buffer({ "x" }, { row = 1, col = 0 })
        local orig = vim.ui.input
        vim.ui.input = function(_, cb)
          cb("bm_persist")
        end
        bookmarks.set()
        vim.ui.input = orig
        local f = io.open(state_file(), "r")
        t:truthy(f ~= nil, "bookmarks.json exists")
        if f then
          local raw = f:read("*a")
          f:close()
          t:truthy(raw:find("bm_persist"), "name present in JSON")
        end
        cleanup()
      end,
    },
  },
  teardown = function() vim.notify = _notify end,
}
