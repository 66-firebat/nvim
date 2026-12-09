-- =============================================================================
--  neural_bookmarks/glyphs.lua — status glyphs + file-existence cache
-- =============================================================================
--  The four status glyphs a bookmark row can carry, and the cached check for
--  "does this file still exist on disk?".
--
--  GLYPHS (Nerd Font codepoints, written numerically so they cannot be
--  corrupted in transit):
--      OK       U+F012C   verifies cleanly
--      MOVED    U+F0055   still there, different line
--      CHANGED  U+F03EB   line was edited in place
--      STALE    U+F0156   file is gone
--
--  These are the same codepoints used by the statuscolumn gutter for the
--  ordinary bookmark marks (U+F00C0 single / U+F0E15 multi), kept separate so
--  "this is a bookmark" and "this bookmark has a problem" never look alike.
-- =============================================================================

local M = {}

local api = vim.api

local Store = require("config.neural_bookmarks.store")

M.GLYPH_STALE = vim.fn.nr2char(0xF0156)

-- Status glyph for a bookmark whose anchored line no longer holds the text it
-- was created on (the file was edited / restructured).  Nerd Font `󰏫` (pencil).
-- Deliberately DIFFERENT from the stale-file glyph: a stale file means "delete
-- this", a changed line means "check this still points where you think".
M.GLYPH_CHANGED = vim.fn.nr2char(0xF03EB)

-- Status glyph for a bookmark the file shifted out from under: the anchored text
-- still exists, just on a different line.  Nerd Font `󰁕` (arrow-right-bold /
-- "moved").  Informational, not a warning — this one still WORKS, it is merely
-- no longer where it was recorded.
M.GLYPH_MOVED = vim.fn.nr2char(0xF0055)

-- Status glyph for a bookmark that verifies cleanly (anchor still on its line).
-- Nerd Font `󰄬` (MDI check, U+F012C) — the same family as the other status
-- glyphs, so `ok` reads as a positive tick alongside 󰏫 / 󰁕 / 󰅖.
M.GLYPH_OK = vim.fn.nr2char(0xF012C)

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
      local ok, key = pcall(Store.key, buf)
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

--- Nothing to install (the existence cache is invalidated lazily by the
--- picker finder); present so init.lua's setup() reads symmetrically.
function M.setup() end

return M
