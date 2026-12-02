-- =============================================================================
--  tests/helpers.lua — minimal, dependency-free assertion + runner helpers
--
--  No plugins (plenary/busted) required: these run under a plain
--  `nvim --headless -l tests/run.lua` (or `-c 'luafile ...'`).
--
--  A test file returns a table: { name = "<suite name>", tests = { {name, fn},
--  ... } }. `fn` receives a `t` object with assertion methods. Assertions
--  raise on failure; the runner catches and records them.
-- =============================================================================

local H = {}

--- Create a fresh buffer with `lines` (replacing current buffer contents),
--- put the cursor at `{row=1, col=0}` by default, and return the bufnr.
---@param lines string[]
---@param cursor? { row: number, col: number }
function H.buffer(lines, cursor)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines or { "" })
  local c = cursor or { row = 1, col = 0 }
  vim.api.nvim_win_set_cursor(0, { c.row, c.col })
  return vim.api.nvim_get_current_buf()
end

--- Assertion object handed to each test.
local Assert = {}
Assert.__index = Assert

function H.new_assert(ctx)
  return setmetatable({ _ctx = ctx }, Assert)
end

function Assert:eq(actual, expected, msg)
  if not vim.deep_equal(actual, expected) then
    error(
      ("%s: expected %s, got %s"):format(
        msg or "eq",
        vim.inspect(expected),
        vim.inspect(actual)
      ),
      2
    )
  end
end

function Assert:neq(actual, unexpected, msg)
  if vim.deep_equal(actual, unexpected) then
    error(("%s: did NOT expect %s"):format(msg or "neq", vim.inspect(unexpected)), 2)
  end
end

function Assert:truthy(v, msg)
  if not v then
    error(("%s: expected truthy, got %s"):format(msg or "truthy", vim.inspect(v)), 2)
  end
end

function Assert:falsy(v, msg)
  if v then
    error(("%s: expected falsy, got %s"):format(msg or "falsy", vim.inspect(v)), 2)
  end
end

-- Convenience: cursor position as {line, col}.
function H.cursor()
  local c = vim.api.nvim_win_get_cursor(0)
  return { c[1], c[2] }
end

-- Convenience: the current buffer's lines.
function H.lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

return H
