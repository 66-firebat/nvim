-- =============================================================================
--  neural_bookmarks/store.lua — the persistent bookmark store
-- =============================================================================
--  Owns the on-disk JSON (stdpath("data")/bookmarks.json) and the in-memory
--  mirror `data`, keyed by canonical (symlink-resolved) file path.
--
--    data = { ["/abs/path.lua"] = {
--        { name = "bug", lnum = 42, col = 0, line = "<snapshot>",
--          anchor = "<normalised line>", ctx = {"<neighbour>", ...} },
--        ...
--    } }
--
--  PROFILE NOTE: this is the ONLY module that touches the disk.  Everything
--  else (verify, glyphs, picker, mutate) goes through these functions, so the
--  storage format can change in one place.
-- =============================================================================

local M = {}

local api = vim.api

-- ── Glyphs (identical to bookmarks.el) ──────────────────────────────────────

M.GLYPH_SINGLE = vim.fn.nr2char(0xF00C0) -- one bookmark on the line
M.GLYPH_MULTI = vim.fn.nr2char(0xF0E15) -- 2+ bookmarks on the line

-- ── Highlight groups ───────────────────────────────────────────────────────
-- Colours match the firebat theme accent used across statuscolumn.lua so the
-- bookmark glyph reads as part of the same gutter.

function M.ensure_highlights()
  local defs = {
    BookmarksSingle = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    BookmarksMulti = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    -- Stale bookmark: its target file no longer exists.  Red-ish so it reads as
    -- a problem at a glance, distinct from the orange bookmark glyphs.
    BookmarksStale = { fg = "#e06c75", bg = "#2b2b2b", bold = true },
    BookmarksStaleName = { fg = "#e06c75", bg = "#2b2b2b", bold = true },
    BookmarksStalePath = { fg = "#e06c75", bg = "#2b2b2b" },
    -- Changed line: the anchored text no longer matches the snapshot.  Amber
    -- rather than red — it is a "check this" not a "this is broken".
    BookmarksChanged = { fg = "#e5c07b", bg = "#2b2b2b", bold = true },
    BookmarksChangedName = { fg = "#e5c07b", bg = "#2b2b2b", bold = true },
    -- Moved: still valid, just at a different line.  Cool blue = informational.
    BookmarksMoved = { fg = "#61afef", bg = "#2b2b2b", bold = true },
    BookmarksMovedName = { fg = "#61afef", bg = "#2b2b2b", bold = true },
    -- OK: verifies cleanly.  Green tick; the NAME keeps the normal label colour
    -- so healthy rows stay quiet and only the glyph marks them.
    BookmarksOk = { fg = "#98c379", bg = "#2b2b2b", bold = true },
    BookmarksOkName = { fg = "#d4d4d4", bg = "#2b2b2b" },
  }
  for name, opts in pairs(defs) do
    vim.api.nvim_set_hl(0, name, opts)
  end
end

-- ── Store ───────────────────────────────────────────────────────────────────

--- Absolute, symlink-resolved path used as the store key for a buffer.
--- Returns nil for non-file buffers (they are intentionally not bookmarked;
--- the Emacs plugin matches those by `buffer-name`, which has no stable
--- equivalent worth persisting here).
---@param buf? integer
---@return string?
function M.key(buf)
  buf = buf or api.nvim_get_current_buf()
  if not api.nvim_buf_is_valid(buf) then
    return nil
  end
  local name = api.nvim_buf_get_name(buf)
  if name == "" then
    return nil
  end
  -- buftype "" is a normal file; terminals/help/prompt are not bookmarkable.
  if vim.bo[buf].buftype ~= "" then
    return nil
  end
  local abs = vim.fn.fnamemodify(name, ":p")
  -- Resolve symlinks so two paths to the same file share one bookmark set
  -- (cf. `bookmarks--same-file-p` in bookmarks.el).
  local real = vim.uv.fs_realpath(abs)
  return real or abs
end

--- `data` is the on-disk mirror: key -> array of bookmark records.
local data = {}

local loaded = false

local function path()
  return vim.fn.stdpath("data") .. "/bookmarks.json"
end

--- Read the JSON store into `data`.  Silently starts empty on any error.
function M.load()
  local file = path()
  local ok, stat = pcall(vim.uv.fs_stat, file)
  if not ok or not stat then
    data = {}
    loaded = true
    return
  end
  local fd = io.open(file, "r")
  if not fd then
    data = {}
    loaded = true
    return
  end
  local raw = fd:read("*a")
  fd:close()
  local okd, decoded = pcall(vim.json.decode, raw)
  if okd and type(decoded) == "table" then
    data = decoded
  else
    data = {}
  end
  loaded = true
end

--- Persist `data` to disk atomically (write temp + rename).
function M.save()
  local file = path()
  local encoded = vim.json.encode(data)
  local tmp = file .. ".tmp"
  local fd = io.open(tmp, "w")
  if not fd then
    vim.notify("bookmarks: cannot write " .. file, vim.log.levels.ERROR)
    return
  end
  fd:write(encoded)
  fd:close()
  local ok, err = pcall(vim.uv.fs_rename, tmp, file)
  if not ok then
    vim.notify("bookmarks: save failed: " .. tostring(err), vim.log.levels.ERROR)
  end
end

--- All bookmark records for a buffer (or the current one).
---@param buf? integer
---@return table[] records (possibly empty)
function M.for_buf(buf)
  local key = M.key(buf)
  if not key then
    return {}
  end
  return data[key] or {}
end

--- Flat list of every bookmark across every file.
---@return {name:string, path:string, lnum:integer, col:integer, line:string, buf?:integer}[]
function M.all()
  local out = {}
  for key, list in pairs(data) do
    for _, bm in ipairs(list) do
      out[#out + 1] = {
        name = bm.name,
        path = key,
        lnum = bm.lnum,
        col = bm.col or 0,
        line = bm.line or "",
        -- Verification fingerprint.  `anchor` is the normalised anchored line;
        -- `ctx` the normalised neighbours.  Bookmarks written before this
        -- existed have neither -> verify() degrades gracefully.
        anchor = bm.anchor,
        ctx = bm.ctx,
      }
    end
  end
  -- Stable order: file, then line, then name (matches the picker's default).
  table.sort(out, function(a, b)
    if a.path ~= b.path then
      return a.path < b.path
    end
    if a.lnum ~= b.lnum then
      return a.lnum < b.lnum
    end
    return a.name < b.name
  end)
  return out
end

-- ── Live extmarks (the source of truth for line numbers) ────────────────────


--- Raw record list for a canonical path (nil when none).  Mutating the
--- returned table mutates the store — callers must `save()` afterwards.
---@param path string
---@return table[]?
function M.records(path)
  return data[path]
end

--- Return the (possibly empty) record list for PATH, creating it if needed.
--- Mutations to the returned table affect the store — call `save()` after.
---@param path string
---@return table[]
function M.ensure_list(path)
  data[path] = data[path] or {}
  return data[path]
end

--- Drop PATH from the store entirely (used when its last record is removed).
---@param path string
function M.drop_path(path)
  data[path] = nil
end

return M
