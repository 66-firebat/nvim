-- =============================================================================
--  bookmarks.lua — persistent named locations (Emacs bookmarks)
--
--  Emacs bookmarks are NAMED, multi-word locations that persist across restarts
--  and are listable. They differ from:
--    * single-char MARKS (`statuscolumn.lua` / vim marks) — one character,
--      stored in vim's native mark store (shada). Vim marks are physically
--      limited to a SINGLE character (`:h mark` / E474), so they cannot hold a
--      multi-word bookmark name.
--    * POSITION REGISTERS (`C-x r SPC` / `C-x r j`) — single-char, also backed
--      by vim marks (see `statuscolumn.set_mark` / `jump_to_mark`).
--
--  This module stores bookmarks as `{ [name] = { file, line, col } }` in a JSON
--  file under `stdpath("state")`, so names can be any string and survive
--  restarts. Positions only for now (see TODO.md: rectangle support later).
--
--  API (bound under the `C-x r` prefix in keymaps.lua):
--    C-x r m  -> M.set()        bookmark-set       (prompt for name)
--    C-x r b  -> M.jump()       bookmark-jump      (pick + jump, opens file)
--    C-x r l  -> M.list()       list-bookmarks     (manage / delete)
--
--  NOTE: functions ONLY. Bindings live in keymaps.lua.
-- =============================================================================

local M = {}

local function state_path()
  return vim.fn.stdpath("state") .. "/bookmarks.json"
end

-- In-memory mirror: { [name] = { file = string, line = number, col = number } }.
local bookmarks = {}

-- =============================================================================
--  Persistence
-- =============================================================================

local function load()
  bookmarks = {}
  local f = io.open(state_path(), "r")
  if not f then
    return
  end
  local raw = f:read("*a")
  f:close()
  if not raw or raw == "" then
    return
  end
  local ok, decoded = pcall(vim.json.decode, raw)
  if ok and type(decoded) == "table" then
    bookmarks = decoded
  end
end

local function save()
  local ok, encoded = pcall(vim.json.encode, bookmarks)
  if not ok then
    vim.notify("bookmarks: encode failed", vim.log.levels.WARN)
    return
  end
  local f = io.open(state_path(), "w")
  if f then
    f:write(encoded)
    f:close()
  end
end

-- =============================================================================
--  Helpers
-- =============================================================================

local function norm_path(p)
  if not p or p == "" then
    return ""
  end
  return vim.fn.fnamemodify(p, ":p")
end

--- Save a bookmark under `name` at the current position (or a given file).
---@param name string
local function set_named(name, file)
  if not name or name == "" then
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  file = file or vim.api.nvim_buf_get_name(buf)
  bookmarks[name] = {
    bufnr = buf,
    file = file,
    line = row,
    col = col,
  }
  save()
  vim.notify(("Bookmark '%s' set"):format(name), vim.log.levels.INFO)
end

--- Resolve a bookmark's file to a live buffer (opening it if needed) and move
--- the cursor there.
local function restore(entry)
  if not entry then
    return false
  end
  -- Unnamed buffer with a live bufnr in THIS session: jump by bufnr.
  if (not entry.file or entry.file == "") and entry.bufnr and vim.api.nvim_buf_is_valid(entry.bufnr) then
    vim.api.nvim_set_current_buf(entry.bufnr)
    local lc = math.max(vim.api.nvim_buf_line_count(entry.bufnr), 1)
    local line = math.min(math.max(entry.line or 1, 1), lc)
    local text = vim.api.nvim_buf_get_lines(entry.bufnr, line - 1, line, false)[1] or ""
    local col = math.min(math.max(entry.col or 0, 0), #text)
    vim.api.nvim_win_set_cursor(0, { line, col })
    return true
  end
  if not entry.file or entry.file == "" then
    return false
  end
  local want = norm_path(entry.file)
  local target
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) and norm_path(vim.api.nvim_buf_get_name(b)) == want then
      target = b
      break
    end
  end
  if not target and vim.fn.filereadable(entry.file) == 1 then
    target = vim.fn.bufadd(entry.file)
    vim.fn.bufload(target)
  end
  if not target or not vim.api.nvim_buf_is_valid(target) then
    vim.notify("bookmarks: file not found: " .. tostring(entry.file), vim.log.levels.WARN)
    return false
  end
  vim.api.nvim_set_current_buf(target)
  local line_count = math.max(vim.api.nvim_buf_line_count(target), 1)
  local line = math.min(math.max(entry.line or 1, 1), line_count)
  local text = vim.api.nvim_buf_get_lines(target, line - 1, line, false)[1] or ""
  local col = math.min(math.max(entry.col or 0, 0), #text)
  vim.api.nvim_win_set_cursor(0, { line, col })
  return true
end

-- =============================================================================
--  Public actions (bookmark-set / bookmark-jump / list-bookmarks)
-- =============================================================================

--- `bookmark-set` (C-x r m): prompt for a name (default = current file name)
--- and save the current position under it.
function M.set()
  local default = vim.fn.expand("%:t")
  if default == "" then
    default = ""
  end
  vim.ui.input({ prompt = "Bookmark name: ", default = default }, function(input)
    if not input or input == "" then
      return
    end
    set_named(input)
  end)
end

--- `bookmark-jump` (C-x r b): pick a bookmark by name and jump to it.
--- Uses a simple completion prompt (no picker dependency).
function M.jump()
  local names = vim.tbl_keys(bookmarks)
  if #names == 0 then
    vim.notify("bookmarks: none defined", vim.log.levels.INFO)
    return
  end
  table.sort(names)
  vim.ui.input({ prompt = "Jump to bookmark: ", completion = "customlist", completion_list = names }, function(input)
    if not input or input == "" then
      return
    end
    local entry = bookmarks[input]
    if not entry then
      vim.notify("bookmarks: no such bookmark: " .. input, vim.log.levels.WARN)
      return
    end
    restore(entry)
  end)
end

--- `list-bookmarks` (C-x r l): show bookmarks and allow deleting one.
--- Simple list + delete prompt (can be swapped for a Snacks picker later).
function M.list()
  local names = vim.tbl_keys(bookmarks)
  if #names == 0 then
    vim.notify("bookmarks: none defined", vim.log.levels.INFO)
    return
  end
  table.sort(names)
  local lines = {}
  for _, name in ipairs(names) do
    local e = bookmarks[name]
    lines[#lines + 1] = ("%-24s  %s:%d"):format(name, vim.fn.fnamemodify(e.file or "", ":~"), e.line or 0)
  end
  vim.ui.select(lines, { prompt = "Bookmarks (select to DELETE):" }, function(choice)
    if not choice then
      return
    end
    local name = vim.trim(choice:match("^(%S+)"))
    if name and bookmarks[name] then
      bookmarks[name] = nil
      save()
      vim.notify(("Bookmark '%s' deleted"):format(name), vim.log.levels.INFO)
    end
  end)
end

--- Return the raw bookmark table (inspection / display).
function M.all()
  return bookmarks
end

-- Load once at module load so the store is ready.
load()

return M
