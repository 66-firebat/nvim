-- =============================================================================
--  bookmarks.lua — persistent named bookmarks + statuscolumn glyphs
--
--  Port of emacs/bookmarks/bookmarks.el to Neovim.
--
--  WHAT THIS IS:
--    A bookmark store (named, persistent, per-file line positions) plus the
--    mapping from bookmarks -> statuscolumn glyph.  Rendering happens in
--    config/statuscolumn.lua `gutter_segment`, exactly like the Emacs plugin
--    (which only supplies `bookmarks-line-glyph` to statuscolumn.el).  Key
--    bindings live in keymaps.lua.
--
--  WHY IT IS MUCH SMALLER THAN THE EMACS VERSION:
--    bookmarks.el exists mainly to WORK AROUND Emacs' static bookmark model:
--    a bookmark record stores a plain integer `position`, not a live marker,
--    so the plugin keeps its own markers per buffer and writes positions back
--    on `after-save-hook` (`bookmarks-sync-positions`).
--
--    Neovim extmarks move with the text natively and persist their positions
--    as we edit, so both of those mechanisms are unnecessary here.  That drops
--    the marker cache, the save hook, and the invalidation advice.
--
--  STORAGE MODEL (mirrors the Emacs alist shape):
--    { ["<canonical file path>"] = {
--        { name = "bug", lnum = 42, col = 0, line = "<snapshot text>" },
--        ...
--    } }
--
--    * Keyed by canonical (symlink-resolved) absolute path, matching the
--      Emacs plugin's `bookmarks--same-file-p` via `file-truename`.  This is
--      why symlinked buffers resolve to the same bookmark set.
--    * `line` is a text snapshot used to re-find the position if extmarks are
--      lost (file rewritten outside a buffer, extmark dropped, etc.).
--    * A live extmark per bookmark per loaded buffer is the source of truth
--      for the CURRENT line number; `lnum` in the store is only a fallback.
--
--    Written as JSON to `stdpath("data")/bookmarks.json` on every mutation,
--    and loaded once at setup.
--
--  GLYPHS (codepoints, written numerically so they cannot be corrupted):
--    * one bookmark on a line   -> U+F00C0 (same as bookmarks-glyph-single)
--    * two or more on a line    -> U+F0E15 (same as bookmarks-glyph-multi)
--
--  Public API:
--    M.setup()                    -- load store + register autocmds
--    M.toggle(name?)              -- toggle a bookmark on the cursor line
--    M.rename(name)               -- rename the bookmark under the cursor
--    M.delete_at_cursor()         -- delete bookmark(s) on the cursor line
--    M.delete_by_name(name)       -- delete a named bookmark anywhere
--    M.jump(name)                 -- jump to a bookmark (prompts if omitted)
--    M.list()                     -- jump via the generic UI (fallback)
--    M.line_glyph(lnum)           -- statuscolumn hook: glyph or nil
--    M.line_count(lnum)           -- bookmarks on a line (for tests/debug)
--    M.picker()                   -- open the snacks picker source
--    M.all()                      -- flat list of every bookmark
--    M.invalidate(buf?)           -- drop extmark cache for a buffer / all
-- =============================================================================

local M = {}

local api = vim.api

-- ── Glyphs (identical to bookmarks.el) ──────────────────────────────────────

M.GLYPH_SINGLE = vim.fn.nr2char(0xF00C0) -- one bookmark on the line
M.GLYPH_MULTI = vim.fn.nr2char(0xF0E15) -- 2+ bookmarks on the line

-- ── Highlight groups ───────────────────────────────────────────────────────
-- Colours match the firebat theme accent used across statuscolumn.lua so the
-- bookmark glyph reads as part of the same gutter.

local function ensure_highlights()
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

local ns = api.nvim_create_namespace("config.bookmarks")

--- buf -> { [name] = extmark_id }
local marks = {}

--- buf -> { [name] = true } for bookmarks whose stored line text no longer
--- matches what is actually at the anchored line.  Rebuilt with the extmarks.
local changed = {}

--- Normalise a line for comparison: collapse runs of whitespace and trim.
---
--- Bookmarks should not be flagged `changed` merely because a line was
--- re-indented, re-wrapped, or had trailing spaces stripped — those are
--- cosmetic and the bookmark still points at the right code.  Only a real
--- TEXT change is reported.
---@param s string?
---@return string
local function normalise(s)
  s = s or ""
  s = s:gsub("%s+", " ")
  return vim.trim(s)
end

--- True when BUF's line LNUM (1-based) no longer matches the stored snapshot.
---@param buf integer
---@param lnum integer
---@param snapshot string?
---@return boolean
local function line_changed(buf, lnum, snapshot)
  -- `nil` means NO snapshot was recorded (a bookmark written by an older build
  -- of this module).  We cannot prove a change, so never false-positive.
  --
  -- NOTE: "" is NOT the same thing — it is a legitimate snapshot for a bookmark
  -- placed on a BLANK line.  Treating it like `nil` made blank-line bookmarks
  -- permanently unverifiable, so it must be compared like any other text.
  if snapshot == nil then
    return false
  end
  if lnum < 1 or lnum > api.nvim_buf_line_count(buf) then
    return false
  end
  local ok, actual = pcall(api.nvim_buf_get_lines, buf, lnum - 1, lnum, false)
  if not ok or not actual or not actual[1] then
    return false
  end
  return normalise(actual[1]) ~= normalise(snapshot)
end

local function ensure_marks(buf)
  local m = marks[buf]
  if m then
    return m
  end
  m = {}
  local ch = {}
  for _, bm in ipairs(M.for_buf(buf)) do
    local lnum = math.max(0, math.min((bm.lnum or 1) - 1, api.nvim_buf_line_count(buf) - 1))
    local ok, id = pcall(api.nvim_buf_set_extmark, buf, ns, lnum, bm.col or 0, {
      end_col = 0,
      right_gravity = false,
    })
    if ok then
      m[bm.name] = id
      if line_changed(buf, lnum + 1, bm.line) then
        ch[bm.name] = true
      end
    end
  end
  marks[buf] = m
  changed[buf] = ch
  return m
end

--- True when BUF's bookmark NAME has drifted off its recorded line.
---@param buf integer
---@param name string
---@return boolean
function M.is_changed(buf, name)
  ensure_marks(buf)
  return (changed[buf] or {})[name] == true
end

--- True when the bookmark (PATH, NAME, SNAPSHOT) no longer sits on the text it
--- was created on.
---
--- Works for the picker, which lists bookmarks across ALL files:
---   * if PATH is open in a loaded buffer -> compare against that buffer
---   * otherwise                          -> read the line off disk
--- A missing file is NOT "changed" (that is reported separately as `stale`),
--- and an unreadable file is treated as not-changed so we never false-positive.
---@param path string canonical store key
---@param lnum integer 1-based line recorded with the bookmark
---@param snapshot string? recorded line text
---@return boolean
function M.path_line_changed(path, lnum, snapshot)
  -- `nil` = no snapshot recorded -> unverifiable.  "" = a blank bookmarked line
  -- and must be compared normally (see line_changed).
  if snapshot == nil or not lnum or lnum < 1 then
    return false
  end

  -- Prefer a loaded buffer: it reflects unsaved edits too.
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      local ok, key = pcall(M.key, buf)
      if ok and key == path then
        return line_changed(buf, lnum, snapshot)
      end
    end
  end

  -- Not open: peek at the single line on disk.
  local ok, fd = pcall(io.open, path, "r")
  if not ok or not fd then
    return false
  end
  local actual
  local n = 0
  for line in fd:lines() do
    n = n + 1
    if n == lnum then
      actual = line
      break
    end
  end
  fd:close()
  -- Line no longer exists (file shrunk): that IS a change.
  if actual == nil then
    return true
  end
  return normalise(actual) ~= normalise(snapshot)
end

--- Drop the extmark cache for BUF, or for every buffer when nil.
function M.invalidate(buf)
  if buf then
    marks[buf] = nil
    changed[buf] = nil
  else
    marks = {}
    changed = {}
  end
end

--- Current 1-based line of a live bookmark in BUF, or nil.
local function mark_lnum(buf, name)
  local m = ensure_marks(buf)
  local id = m[name]
  if not id then
    return nil
  end
  local ok, pos = pcall(api.nvim_buf_get_extmark_by_id, buf, ns, id, {})
  if not ok or not pos or not pos[1] then
    m[name] = nil -- extmark was dropped (undo/delete); forget it
    return nil
  end
  return pos[1] + 1
end

-- ── Line map: the statuscolumn hook (port of `bookmarks--line-bookmarks`) ───

--- Return { [lnum] = count } of bookmarks in BUF, resolved from live extmarks.
---@param buf? integer
---@return table<integer, integer>
function M.line_map(buf)
  buf = buf or api.nvim_get_current_buf()
  local out = {}
  local m = ensure_marks(buf)
  for name in pairs(m) do
    local lnum = mark_lnum(buf, name)
    if lnum then
      out[lnum] = (out[lnum] or 0) + 1
    end
  end
  return out
end

--- Number of bookmarks on the given 1-based line.
function M.line_count(lnum, buf)
  return M.line_map(buf)[lnum] or 0
end

--- The statuscolumn glyph for a line, or nil.  Port of `bookmarks-line-glyph`.
--- Returns a string AND the highlight group name to use for it.
---@param lnum integer
---@param buf? integer
---@return string? glyph, string? hl
function M.line_glyph(lnum, buf)
  local count = M.line_count(lnum, buf)
  if count == 0 then
    return nil
  end
  if count == 1 then
    return M.GLYPH_SINGLE, "BookmarksSingle"
  end
  return M.GLYPH_MULTI, "BookmarksMulti"
end

-- ── Staleness ───────────────────────────────────────────────────────────────

-- Status glyph for a bookmark whose target file no longer exists.
-- Nerd Font MDI `file-cancel`/`cancel`.  Distinct from the bookmark glyphs
-- (U+F00C0 single / U+F0E15 multi) so it reads as "problem", not "bookmark".
M.GLYPH_STALE = vim.fn.nr2char(0xF0156)

-- Status glyph for a bookmark whose anchored line no longer holds the text it
-- was created on (the file was edited / restructured).  Nerd Font `󰏫` (pencil).
-- Deliberately DIFFERENT from the stale-file glyph: a stale file means "delete
-- this", a changed line means "check this still points where you think".
M.GLYPH_CHANGED = vim.fn.nr2char(0xF03EB)

--- Per-path existence cache.  Keyed by canonical path -> true|false.
---
--- NOTE: this is deliberately NOT the per-buffer marker cache from the Emacs
--- plugin (bookmarks.el).  That existed there to work around Emacs' static
--- bookmark positions; extmarks already solve that here.  This cache holds a
--- single boolean per FILE PATH and exists only to avoid an fs_stat per row on
--- every redraw/refresh of the picker.
local exists_cache = {}

--- Drop the existence cache so the next check re-stats every file.
--- Called whenever the picker opens and after any mutation.
function M.invalidate_status()
  exists_cache = {}
end

--- True when PATH no longer exists on disk.
---@param path string
---@return boolean stale
function M.is_stale(path)
  local cached = exists_cache[path]
  if cached ~= nil then
    return not cached
  end
  -- A buffer holding this file counts as "exists" even if the file was
  -- renamed/deleted under us, otherwise every unsaved-but-loaded bookmark
  -- would be flagged the moment the file hits disk-less state.
  local loaded = false
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      local ok, key = pcall(M.key, buf)
      if ok and key == path then
        loaded = true
        break
      end
    end
  end
  local exists = loaded
  if not exists then
    local stat = vim.uv.fs_stat(path)
    exists = stat ~= nil
  end
  exists_cache[path] = exists
  return not exists
end

-- ── Mutations ───────────────────────────────────────────────────────────────

--- Find the bookmark record under the cursor (same line, any name).
local function at_cursor()
  local buf = api.nvim_get_current_buf()
  local lnum = api.nvim_win_get_cursor(0)[1]
  local found = {}
  for _, bm in ipairs(M.for_buf(buf)) do
    local bl = mark_lnum(buf, bm.name)
    if bl == nil then
      bl = bm.lnum -- not loaded from an extmark yet
    end
    if bl == lnum then
      found[#found + 1] = bm
    end
  end
  return found
end

--- Prompt for a name, defaulting to the current name (or the line's text).
local function prompt_name(default)
  return vim.fn.input({
    prompt = "Bookmark name: ",
    default = default or "",
  })
end

--- Add a bookmark at the cursor line under NAME.
function M.add(name, buf)
  buf = buf or api.nvim_get_current_buf()
  local key = M.key(buf)
  if not key then
    vim.notify("bookmarks: buffer is not a file", vim.log.levels.WARN)
    return
  end
  local lnum, col = unpack(api.nvim_win_get_cursor(0))
  local line = api.nvim_get_current_line()

  if not name or name == "" then
    name = prompt_name(line:match("^%s*(.-)%s*$"))
    if not name or name == "" then
      return
    end
  end

  data[key] = data[key] or {}
  local list = data[key]

  -- Replace an existing bookmark of the same name in this file.
  for i, bm in ipairs(list) do
    if bm.name == name then
      list[i] = { name = name, lnum = lnum, col = col, line = line }
      M.invalidate(buf)
      M.save()
      M.refresh()
      return
    end
  end

  list[#list + 1] = { name = name, lnum = lnum, col = col, line = line }
  M.invalidate(buf)
  M.save()
  M.refresh()
end

--- Toggle a bookmark on the cursor line.  With no name, removes every bookmark
--- on the line if any exist, otherwise prompts for a name to add one.
--- Mirrors the Emacs `bookmark-set` / `bookmark-delete` pair.
function M.toggle(name)
  local buf = api.nvim_get_current_buf()
  local key = M.key(buf)
  if not key then
    vim.notify("bookmarks: buffer is not a file", vim.log.levels.WARN)
    return
  end

  local existing = at_cursor()

  -- Explicit name: toggle just that one.
  if name and name ~= "" then
    for _, bm in ipairs(existing) do
      if bm.name == name then
        return M.delete_by_name(name)
      end
    end
    return M.add(name)
  end

  -- No name: if the line is bookmarked, clear it; else add (prompting).
  if #existing > 0 then
    for _, bm in ipairs(existing) do
      M.delete_by_name(bm.name)
    end
    vim.notify("bookmarks: removed " .. #existing, vim.log.levels.INFO)
    return
  end
  return M.add()
end

--- Delete every bookmark with NAME in the current buffer.
---@param name string
---@param buf? integer
function M.delete_by_name(name, buf)
  buf = buf or api.nvim_get_current_buf()
  local key = M.key(buf)
  if not key or not data[key] then
    return
  end
  local list = data[key]
  for i = #list, 1, -1 do
    if list[i].name == name then
      table.remove(list, i)
    end
  end
  if #list == 0 then
    data[key] = nil
  end
  M.invalidate(buf)
  M.save()
  M.refresh()
end

--- Delete the bookmark(s) on the cursor line in the current buffer.
function M.delete_at_cursor()
  local found = at_cursor()
  if #found == 0 then
    vim.notify("bookmarks: nothing on this line", vim.log.levels.INFO)
    return
  end
  for _, bm in ipairs(found) do
    M.delete_by_name(bm.name)
  end
end

--- Rename the bookmark under the cursor.
function M.rename(name)
  local found = at_cursor()
  if #found == 0 then
    vim.notify("bookmarks: nothing on this line", vim.log.levels.INFO)
    return
  end
  local old = found[1].name
  local new = name or prompt_name(old)
  if not new or new == "" or new == old then
    return
  end
  local buf = api.nvim_get_current_buf()
  local key = M.key(buf)
  if not key then
    return
  end
  for _, bm in ipairs(data[key] or {}) do
    if bm.name == old then
      bm.name = new
    end
  end
  M.invalidate(buf)
  M.save()
  M.refresh()
end

-- ── Jumping ─────────────────────────────────────────────────────────────────

--- Open PATH at LNUM/COL.  Reuses the current window (like `:edit`).
function M.open(path, lnum, col)
  vim.cmd("edit " .. vim.fn.fnameescape(path))
  local line_count = api.nvim_buf_line_count(0)
  lnum = math.max(1, math.min(lnum or 1, line_count))
  pcall(api.nvim_win_set_cursor, 0, { lnum, math.max(0, col or 0) })
  vim.cmd("normal! zv")
end

--- Jump to a named bookmark.  With no name, act on the cursor line; with no
--- bookmark there, prompt via `vim.ui.select` over the current buffer's list.
function M.jump(name)
  local buf = api.nvim_get_current_buf()

  if not name or name == "" then
    local found = at_cursor()
    if #found == 1 then
      name = found[1].name
    else
      local choices = {}
      for _, bm in ipairs(M.for_buf(buf)) do
        local l = mark_lnum(buf, bm.name) or bm.lnum
        choices[#choices + 1] = { name = bm.name, lnum = l, line = bm.line }
      end
      if #choices == 0 then
        vim.notify("bookmarks: none in this buffer", vim.log.levels.INFO)
        return
      end
      vim.ui.select(choices, {
        prompt = "Bookmark",
        format_item = function(c)
          return string.format("%d: %s  %s", c.lnum, c.name, c.line or "")
        end,
      }, function(choice)
        if choice then
          M.open(api.nvim_buf_get_name(buf), choice.lnum, 0)
        end
      end)
      return
    end
  end

  for _, bm in ipairs(M.for_buf(buf)) do
    if bm.name == name then
      local lnum = mark_lnum(buf, name) or bm.lnum
      M.open(api.nvim_buf_get_name(buf), lnum, bm.col or 0)
      return
    end
  end

  -- Not in this file: search globally.
  for _, bm in ipairs(M.all()) do
    if bm.name == name then
      M.open(bm.path, bm.lnum, bm.col)
      return
    end
  end
  vim.notify("bookmarks: no bookmark named " .. name, vim.log.levels.WARN)
end

--- List every bookmark (all files) via `vim.ui.select`.
function M.list()
  local items = M.all()
  if #items == 0 then
    vim.notify("bookmarks: none", vim.log.levels.INFO)
    return
  end
  vim.ui.select(items, {
    prompt = "Bookmarks",
    format_item = function(bm)
      return string.format("%s:%d  %s  %s", vim.fn.fnamemodify(bm.path, ":~:."), bm.lnum, bm.name, bm.line or "")
    end,
  }, function(choice)
    if choice then
      M.open(choice.path, choice.lnum, choice.col)
    end
  end)
end

-- ── Redraw ──────────────────────────────────────────────────────────────────

--- Force the gutter to redraw so glyph edits show immediately.
function M.refresh()
  pcall(vim.cmd, "redrawstatus")
end

-- ── Snacks picker source ────────────────────────────────────────────────────

--- Finder for `Snacks.picker.pick({ source = "bookmarks" })`.
--- Returns items in the shape snacks expects: {buf, file, text, pos, ...} so
--- jumping, preview and filtering all work natively.
---
--- Two extra fields drive the two-column layout in `M.format`:
---   bookmark_name -> left column  (the name you saved)
---   bookmark_file -> right column (the file it lives in)
--- `text` carries BOTH so typing filters on either one.
---@type snacks.picker.finder
function M.finder(_, _)
  -- Re-check file existence every time the picker (re)runs its finder, so a
  -- file deleted since the last open is flagged, and a recreated one clears.
  M.invalidate_status()
  local items = {}
  for _, bm in ipairs(M.all()) do
    local short = vim.fn.fnamemodify(bm.path, ":~:.")
    local stale = M.is_stale(bm.path)
    -- A missing file is `stale`, not `changed` — don't double-report.
    local changed_line = not stale and M.path_line_changed(bm.path, bm.lnum, bm.line)
    local flags = {}
    if stale then
      flags[#flags + 1] = "stale"
    end
    if changed_line then
      flags[#flags + 1] = "changed"
    end
    items[#items + 1] = {
      -- `text` is what the fuzzy filter matches on: name AND path, so a query
      -- like "config" or "bug" both work.  "stale"/"changed" are searchable
      -- too, so you can type either to isolate the problem entries.
      text = table.concat(
        { bm.name, short, bm.line or "", table.concat(flags, "  ") },
        "  "
      ),
      file = bm.path,
      pos = { bm.lnum, bm.col or 0 },
      -- Extra fields available to format/confirm/delete.
      bookmark_name = bm.name,
      bookmark_path = bm.path, -- canonical store key, used by action_delete
      bookmark_file = short,
      bookmark_line = bm.line,
      bookmark_stale = stale,
      bookmark_changed = changed_line,
    }
  end
  return items
end

--- Two-column row renderer for the bookmarks picker:
---
---   <name> ..................... <file>:<line>
---   ^ left column (free width)  ^ right-aligned column
---
--- The name is the LEFT column and the filename the RIGHT, so the two line up
--- vertically no matter how long either is.  `virt_text_pos = "right_align"`
--- is how snacks pins text to the right edge, which is what makes it a real
--- column rather than a variable-width suffix.
---
--- `text` still holds name + path + line, so the fuzzy filter matches on any of
--- them regardless of how the columns are drawn.
---
--- OVERLAP GUARD: `right_align` is an overlay on the same row, so a name longer
--- than the available space would run INTO the right column and the two would
--- be illegible.  The name is therefore capped at NAME_MAX and the path is
--- shortened from the LEFT (keeping the basename, which is the useful part) so
--- both columns always stay readable.
local NAME_MAX = 28
local PATH_MAX = 44

--- Shorten PATH from the left, keeping the basename visible.
--- "/a/b/c/d/file.py" -> "…/c/d/file.py" (never drops the basename).
local function shorten_path(path, max)
  if #path <= max then
    return path
  end
  local tail = path:sub(-(max - 1))
  -- Prefer cutting at a path separator so it reads as a path, not a word slice.
  local slash = tail:find("/", 1, true)
  if slash and slash < #tail then
    tail = tail:sub(slash)
  end
  return "…" .. tail
end

function M.format(item, _)
  local name = item.bookmark_name or ""
  if #name > NAME_MAX then
    name = name:sub(1, NAME_MAX - 1) .. "…"
  end
  local stale = item.bookmark_stale
  local changed = item.bookmark_changed

  -- Left column.  A problem entry is PREPENDED with its status glyph and its
  -- name tinted, so broken entries stand out without being hidden (a silently
  -- hidden bookmark is one you never notice is broken).
  --   stale   -> 󰅖  file is gone            (red)
  --   changed -> 󰏫  line text no longer matches (amber)
  -- `stale` wins when both apply: a missing file subsumes a text mismatch.
  local ret = {}
  if stale then
    ret[#ret + 1] = { M.GLYPH_STALE .. " ", "BookmarksStale" }
  elseif changed then
    ret[#ret + 1] = { M.GLYPH_CHANGED .. " ", "BookmarksChanged" }
  end
  local name_hl
  if stale then
    name_hl = "BookmarksStaleName"
  elseif changed then
    name_hl = "BookmarksChangedName"
  else
    name_hl = "SnacksPickerLabel"
  end
  ret[#ret + 1] = { name, name_hl }

  -- Right-aligned second column: the file the bookmark lives in, plus its line
  -- number so two bookmarks in one file are still distinguishable.
  local path = shorten_path(item.bookmark_file or "", PATH_MAX)
  local path_hl = stale and "BookmarksStalePath" or "SnacksPickerDir"
  ret[#ret + 1] = {
    col = 0,
    virt_text = {
      { path, path_hl },
      { ":", "SnacksPickerDelim" },
      { tostring(item.pos and item.pos[1] or ""), "SnacksPickerRow" },
      { " ", "SnacksPickerDelim" },
    },
    virt_text_pos = "right_align",
    hl_mode = "combine",
  }
  return ret
end

--- Open the bookmarks picker.  The two-column layout lives in `M.format`,
--- which the snacks source config wires up (see lua/plugins/snacks.lua).
function M.picker()
  local ok, Snacks = pcall(require, "snacks")
  if not ok or not Snacks.picker then
    return M.list()
  end
  Snacks.picker.pick({
    source = "bookmarks",
    -- Delete the selected bookmark(s).  `dd` + `<C-d>` match the buffer
    -- picker (config/mru.lua) so deletion feels the same across pickers.
    -- The action re-runs the finder, so the deleted row disappears.
    actions = {
      bookmark_delete = function(picker)
        require("config.bookmarks").action_delete(picker)
      end,
    },
    win = {
      input = {
        keys = {
          ["dd"] = "bookmark_delete",
          ["<c-d>"] = { "bookmark_delete", mode = { "n", "i" } },
        },
      },
      list = { keys = { ["dd"] = "bookmark_delete", ["<c-d>"] = "bookmark_delete" } },
    },
  })
end

--- Delete a bookmark by (path, name) regardless of which buffer is current.
--- The picker lists bookmarks across ALL files, so deleting from it must not
--- assume the entry belongs to the buffer being edited.
---@param path string canonical store key (bm.path from M.all())
---@param name string
function M.delete_record(path, name)
  local list = data[path]
  if not list then
    return false
  end
  local removed = false
  for i = #list, 1, -1 do
    if list[i].name == name then
      table.remove(list, i)
      removed = true
    end
  end
  if not removed then
    return false
  end
  if #list == 0 then
    data[path] = nil
  end
  -- Drop the extmark for whichever loaded buffer owns this file.
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and M.key(buf) == path then
      M.invalidate(buf)
    end
  end
  M.save()
  M.refresh()
  return true
end

--- Picker action: delete every selected bookmark, then re-render the list.
--- Wired to `dd` and `<C-d>` in `M.picker()` (matching the buffer picker's
--- conventions in config/mru.lua).
---@param picker snacks.Picker
function M.action_delete(picker)
  -- `picker:selected({ fallback = true })` returns EVERY multi-selected item
  -- when a selection exists (Tab / <C-a> / mouse), and otherwise falls back to
  -- the item under the cursor.  That is what makes bulk delete work.
  local items = picker:selected({ fallback = true })
  if not items or #items == 0 then
    return
  end

  -- Delete from the in-memory store first, then save + refresh ONCE.  Calling
  -- delete_record() per item would rewrite the JSON file and redraw the gutter
  -- for every single bookmark, which gets slow on a large multi-select.
  local removed = 0
  local touched_paths = {}
  for _, item in ipairs(items) do
    local path, name = item.bookmark_path, item.bookmark_name
    if path and name and data[path] then
      local list = data[path]
      for i = #list, 1, -1 do
        if list[i].name == name then
          table.remove(list, i)
          removed = removed + 1
        end
      end
      if #list == 0 then
        data[path] = nil
      end
      touched_paths[path] = true
    end
  end

  if removed == 0 then
    return
  end

  -- Drop extmarks for whichever loaded buffers hold those files.
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      local ok, key = pcall(M.key, buf)
      if ok and key and touched_paths[key] then
        M.invalidate(buf)
      end
    end
  end

  M.invalidate_status()
  M.save()
  M.refresh()

  vim.notify(
    string.format("bookmarks: deleted %d", removed),
    vim.log.levels.INFO
  )

  -- Clear the multi-select set so the surviving rows are not still marked
  -- "selected" after the refresh (otherwise a second <C-d> would target items
  -- that no longer exist).
  pcall(function()
    picker.list:set_selected({})
  end)
  pcall(function()
    picker:refresh()
  end)
end

-- ── Setup ───────────────────────────────────────────────────────────────────

--- Load the store and install the autocmds.  Call once (from init.lua).
function M.setup()
  ensure_highlights()
  if not loaded then
    M.load()
  end

  local group = api.nvim_create_augroup("config.bookmarks", { clear = true })

  -- Re-seat extmarks when a buffer is (re)loaded from disk: extmarks are
  -- dropped by `:edit!` / reload, so rebuild them from the saved line numbers.
  api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(ev)
      M.invalidate(ev.buf)
    end,
  })

  -- Forget a buffer's extmarks when it is wiped so the cache cannot grow.
  api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
      M.invalidate(ev.buf)
    end,
  })

  -- Keep `lnum` in the store reasonably fresh so a bookmark survives a case
  -- where its extmark is lost.  This is the cheap replacement for the Emacs
  -- plugin's `after-save-hook` -> `bookmarks-sync-positions`.
  api.nvim_create_autocmd({ "BufWritePost" }, {
    group = group,
    callback = function(ev)
      local key = M.key(ev.buf)
      if not key or not data[key] then
        return
      end
      local changed = false
      for _, bm in ipairs(data[key]) do
        local lnum = mark_lnum(ev.buf, bm.name)
        if lnum and lnum ~= bm.lnum then
          bm.lnum = lnum
          changed = true
        end
      end
      if changed then
        M.save()
      end
    end,
  })
end

return M
