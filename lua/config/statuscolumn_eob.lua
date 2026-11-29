-- =============================================================================
--  statuscolumn_eob.lua — keep the statuscolumn drawn on EVERY screen row
--
--  Neovim only evaluates `statuscolumn` for rows that exist in the buffer, so a
--  file shorter than the window leaves the gutter blank below EOF.  This module
--  draws the missing rows with an EXTMARK (never touching the file) using
--  `virt_lines` on the last buffer line.  The gutter for each padded row comes
--  from the same renderer (config.statuscolumn), converted from statusline
--  markup into plain text + highlight chunks.
-- =============================================================================

local M = {}

local ns = vim.api.nvim_create_namespace("statuscolumn_eob")

--- Screen rows in WIN that are past the last buffer line.
local function rows_past_eof(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local line_count = vim.api.nvim_buf_line_count(buf)
  local height = vim.api.nvim_win_get_height(win)
  local top = vim.fn.line("w0", win)
  local used = math.max(line_count - top + 1, 0)
  return math.max(height - used, 0)
end

--- Convert a statusline-markup string into {text, hl} chunks for virt_lines.
local function markup_to_chunks(win, markup)
  local r = vim.api.nvim_eval_statusline(markup, { winid = win, maxwidth = 40, highlights = true })
  local str = r.str
  local chunks = {}
  local spans = r.highlights or {}
  for i, span in ipairs(spans) do
    local from = span.start
    local to = (spans[i + 1] and spans[i + 1].start) or #str
    local text = str:sub(from + 1, to)
    if text ~= "" then
      chunks[#chunks + 1] = { text, span.group }
    end
  end
  if #chunks == 0 then
    chunks[1] = { str, "Normal" }
  end
  return chunks
end

--- Refresh the padding extmark for WIN's buffer.
local function refresh(win)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.bo[buf].buftype ~= "" then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  local pad = rows_past_eof(win)
  if pad == 0 then
    return
  end
  local last = vim.api.nvim_buf_line_count(buf) - 1
  local SC = require("config.statuscolumn")
  local virt = {}
  for i = 1, pad do
    -- Same gutter as a real row (the renderer's markup), converted to chunks.
    local markup = SC.gutter_segment({ lnum = last + 1 + i, virtnum = 0, relnum = 0 })
    virt[#virt + 1] = markup_to_chunks(win, markup)
  end
  vim.api.nvim_buf_set_extmark(buf, ns, last, 0, {
    virt_lines = virt,
    virt_lines_above = false,
  })
end

function M.setup()
  local group = vim.api.nvim_create_augroup("StatuscolumnEob", { clear = true })
  vim.api.nvim_create_autocmd(
    { "BufWinEnter", "WinEnter", "WinResized", "WinScrolled", "TextChanged", "TextChangedI", "BufEnter" },
    {
      group = group,
      callback = function()
        refresh(vim.api.nvim_get_current_win())
      end,
    }
  )
end

return M
