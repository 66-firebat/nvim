-- =============================================================================
--  statuscolumn_eob.lua — keep the statuscolumn drawn on EVERY screen row
--
--  Neovim only evaluates `statuscolumn` for rows that exist in the buffer, so
--  a file shorter than the window leaves the gutter blank below EOF.  This
--  module pads each real-buffer window with virtual lines (extmark
--  `virt_lines` on the last buffer line) whose gutter text is produced by the
--  same renderer (config.statuscolumn), so the bar runs to the bottom with
--  accessible, real rows.
-- =============================================================================

local M = {}

local ns = vim.api.nvim_create_namespace("statuscolumn_eob")

--- Number of screen rows that are past the end of the buffer in WIN.
local function rows_past_eof(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local line_count = vim.api.nvim_buf_line_count(buf)
  local height = vim.api.nvim_win_get_height(win)
  local top = vim.fn.line("w0", win)
  -- Screen rows occupied by buffer lines from `top` to EOF (ignoring wrap).
  local used = math.max(line_count - top + 1, 0)
  return math.max(height - used, 0)
end

--- Refresh the padding virtual lines for WIN.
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
    -- Gutter text for the padded row, drawn with the same renderer.
    local text = SC.gutter_segment({ lnum = last + 1 + i, virtnum = 0, relnum = 0 })
    virt[#virt + 1] = { { text, "Normal" } }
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
