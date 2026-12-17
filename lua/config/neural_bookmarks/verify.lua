-- =============================================================================
--  neural_bookmarks/verify.lua — does a bookmark still point where you think?
-- =============================================================================
--  Answers one question per bookmark: is the anchored line still there, has it
--  shifted, was it edited, or is it gone?  Returns one of the STATUS_* values
--  below plus, when known, where the bookmark actually is now.
--
--  METHOD (why this is not just "compare the line at lnum"):
--    A single line at a single line number is fragile — insert one line above
--    and `lnum` points at unrelated text.  So each bookmark stores:
--      * `anchor` — a whitespace-normalised copy of the line it was made on
--      * `ctx`    — the normalised neighbouring lines
--    Verification degrades through several signals:
--      ok      the anchored line still matches
--      moved   the text still exists, but at a different line
--      changed the line was edited in place (similar, see config/fuzzy.lua)
--      missing the text is gone entirely
--
--  Relies on store.lua for the records; owns no persistence itself.
-- =============================================================================

local M = {}

local api = vim.api

local Store = require("config.neural_bookmarks.store")
local Fuzzy = require("config.fuzzy")
local Glyphs = require("config.neural_bookmarks.glyphs")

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
-- Line normalisation lives in config/fuzzy.lua (shared with the scorer).
local normalise = Fuzzy.normalise
-- Does LINE look like an edited version of ANCHOR rather than a different line?
-- Coverage >= Fuzzy.THRESHOLD means "same line, edited" (see config/fuzzy.lua).
local function similar(line, anchor)
  return Fuzzy.similar(anchor, line)
end

-- =============================================================================
--  Verification engine
-- =============================================================================
--  WHY THIS IS NOT JUST "compare the line at lnum":
--
--  Comparing a single line at a single line number is inherently fragile.  If
--  any line above the bookmark is inserted or deleted, `lnum` now points at
--  unrelated text — and if that unrelated text happens to be similar (blank
--  lines, closing braces, repeated boilerplate) a naive compare misses it
--  entirely.  That is exactly the class of bug reported in practice: "I deleted
--  lines above the bookmark and nothing was flagged".
--
--  So verification uses the ANCHORED LINE plus CONTEXT and degrades through
--  several signals, in order of confidence:
--
--    1. `ok`      - the anchored line still matches, and it is unique enough
--                   that no ambiguity exists.
--    2. `moved`   - the anchored text still exists in the file, but at a
--                   different line number (shifted by inserts/deletes above).
--                   Still resolvable -> NOT reported as broken.
--    3. `changed` - the anchored text is gone or ambiguous.  This is the
--                   warning state.
--
--  The anchor is a NORMALISED whole-line hash, not a prefix, so re-indentation
--  and whitespace churn never trigger a false warning, while any real edit to
--  the text does.
-- =============================================================================

--- Bookmarks that resolve cleanly; `M.verify` returns this.
M.STATUS_OK = "ok"
--- Bookmark text still exists but sits on another line (file shifted above it).
M.STATUS_MOVED = "moved"
--- Bookmark text is gone (deleted or edited beyond recognition).
M.STATUS_CHANGED = "changed"
--- The file itself is missing.
M.STATUS_MISSING = "missing"

--- How many neighbouring lines are captured as context.  2 above + 2 below
--- gives enough signal to disambiguate in real files without turning every
--- nearby edit into a false positive.
local CONTEXT = 2

--- Build the context fingerprint stored alongside a bookmark.
---@param lines string[]
---@param lnum integer 1-based
---@return string|nil normalised anchor, string[] neighbours
function M.make_fingerprint(lines, lnum)
  local anchor = normalise(lines[lnum])
  local ctx = {}
  for i = 1, CONTEXT do
    ctx[#ctx + 1] = normalise(lines[lnum - i])
    ctx[#ctx + 1] = normalise(lines[lnum + i])
  end
  return anchor, ctx
end

--- Read every line of PATH from disk.  Returns nil when unreadable.
---@param path string
---@return string[]?
local function read_lines(path)
  local ok, fd = pcall(io.open, path, "r")
  if not ok or not fd then
    return nil
  end
  local lines = {}
  local okr, err = pcall(function()
    for line in fd:lines() do
      lines[#lines + 1] = line
    end
  end)
  pcall(fd.close, fd)
  if not okr then
    return nil
  end
  return lines
end

--- Lines of PATH from a loaded buffer when possible, else from disk.
--- A loaded buffer wins because it reflects unsaved edits.
---@param path string
---@return string[]? lines
---@return integer? buf
local function lines_for(path)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      local ok, key = pcall(M.key, buf)
      if ok and key == path then
        local ok2, lines = pcall(api.nvim_buf_get_lines, buf, 0, -1, false)
        if ok2 and lines then
          return lines, buf
        end
      end
    end
  end
  return read_lines(path), nil
end

--- Find every line whose normalised text equals ANCHOR.
---@param lines string[]
---@param anchor string
---@return integer[] 1-based line numbers
local function find_anchor(lines, anchor)
  local hits = {}
  if anchor == "" then
    -- A blank line matches almost anything; it is only meaningful when the
    -- recorded line number still points at a blank line.
    return hits
  end
  for i, line in ipairs(lines) do
    if normalise(line) == anchor then
      hits[#hits + 1] = i
    end
  end
  return hits
end

--- Score how well the context around SKIP matches the recorded neighbours.
---@param lines string[]
---@param lnum integer candidate 1-based line
---@return integer score
local function context_score(lines, lnum, ctx)
  local score = 0
  local k = 1
  for i = 1, CONTEXT do
    for _, idx in ipairs({ lnum - i, lnum + i }) do
      local want = ctx[k]
      k = k + 1
      if want and want ~= "" and lines[idx] and normalise(lines[idx]) == want then
        score = score + 1
      end
    end
  end
  return score
end

--- Verify a bookmark against the current contents of its file.
---
---@param path string canonical path
---@param lnum integer recorded 1-based line
---@param snapshot string? recorded line text
---@param ctx string[]? recorded neighbour fingerprint
---@return string status one of M.STATUS_*
---@return integer? resolved_lnum where the bookmark really is (when known)
function M.verify(path, lnum, snapshot, ctx, anchor_override)
  -- A missing file short-circuits to MISSING; otherwise keep verifying.
  if Glyphs.is_stale(path) then
    return M.STATUS_MISSING, nil
  end

  local lines = lines_for(path)
  if not lines then
    return M.STATUS_MISSING, nil
  end
  lnum = lnum or 1
  -- Prefer the stored normalised anchor (exact, whitespace-insensitive); fall
  -- back to normalising the raw snapshot for bookmarks written before anchors
  -- were recorded.
  local anchor = (anchor_override ~= nil and anchor_override ~= "")
    and anchor_override
    or normalise(snapshot)

  -- No usable anchor: a blank line, or a bookmark written before snapshots
  -- existed.  Fall back to the weakest possible signal — is the line in range?
  if anchor == "" then
    if lnum >= 1 and lnum <= #lines then
      -- Still a blank line there => unaffected.  Anything else => an edit in
      -- place (we cannot say the bookmark's text "moved" — it has none).
      if normalise(lines[lnum]) == "" then
        return M.STATUS_OK, lnum
      end
      return M.STATUS_CHANGED, nil
    end
    return M.STATUS_MISSING, nil
  end

  -- 1. The recorded position still holds the anchor exactly: OK.
  if lnum >= 1 and lnum <= #lines and normalise(lines[lnum]) == anchor then
    -- Guard against the anchor being so common that "it matched" means
    -- nothing.  If it matches many places AND context disagrees, distrust it.
    local hits = find_anchor(lines, anchor)
    if #hits > 1 and ctx then
      local best, best_score = lnum, context_score(lines, lnum, ctx)
      for _, h in ipairs(hits) do
        local sc = context_score(lines, h, ctx)
        if sc > best_score then
          best, best_score = h, sc
        end
      end
      if best ~= lnum then
        return M.STATUS_MOVED, best
      end
    end
    return M.STATUS_OK, lnum
  end

  -- 2. Not at the recorded line.  Is the exact anchor still SOMEWHERE?
  local hits = find_anchor(lines, anchor)
  if #hits == 1 then
    return M.STATUS_MOVED, hits[1]
  elseif #hits > 1 then
    -- Ambiguous: use context to pick, but require real agreement.
    local best, best_score = nil, -1
    for _, h in ipairs(hits) do
      local sc = context_score(lines, h, ctx or {})
      if sc > best_score then
        best, best_score = h, sc
      end
    end
    if best and best_score > 0 then
      return M.STATUS_MOVED, best
    end
    -- Several identical candidates and no context agreement: the bookmark no
    -- longer means anything specific.
    return M.STATUS_CHANGED, nil
  end

  -- 3. The exact text is GONE from the file.  Distinguish the two cases that
  --    matter to the user:
  --
  --      * the line was EDITED IN PLACE  -> "changed"  (still similar)
  --      * the line was DELETED          -> "missing"  (nothing like it left)
  --
  --    Only the recorded position is considered: if some other, unrelated line
  --    happens to resemble the anchor, that is a coincidence, not evidence.
  local here = (lnum >= 1 and lnum <= #lines) and lines[lnum] or nil
  if here and similar(here, anchor) then
    return M.STATUS_CHANGED, nil
  end

  -- Nothing similar at the record position.  Before declaring it gone, check
  -- whether a NEARBY line is similar — deleting a line above shifts the text
  -- down/up by a small amount, and that is still "the same bookmark, edited".
  local NEAR = 3
  for offset = 1, NEAR do
    for _, idx in ipairs({ lnum - offset, lnum + offset }) do
      if idx >= 1 and idx <= #lines and similar(lines[idx], anchor) then
        return M.STATUS_CHANGED, nil
      end
    end
  end

  return M.STATUS_MISSING, nil
end

--- Verify a bookmark for BUF directly (avoids re-reading the file).
---@param buf integer
---@param name string
---@return string status
---@return integer? resolved_lnum
function M.verify_buf(buf, name)
  local key = Store.key(buf)
  if not key then
    return M.STATUS_OK, nil
  end
  for _, bm in ipairs(Store.for_buf(buf)) do
    if bm.name == name then
      return M.verify(key, bm.lnum, bm.line, bm.ctx, bm.anchor)
    end
  end
  return M.STATUS_OK, nil
end

--- Backwards-compatible predicate: is this bookmark no longer trustworthy?
---@param path string
---@param lnum integer
---@param snapshot string?
---@param ctx string[]?
---@return boolean
function M.path_line_changed(path, lnum, snapshot, ctx, anchor)
  local status = M.verify(path, lnum, snapshot, ctx, anchor)
  return status == M.STATUS_CHANGED or status == M.STATUS_MISSING
end

--- Drop the extmark cache for BUF, or for every buffer when nil.

--- Create the extmark for BUF's bookmarks and record which ones no longer
--- verify against their snapshot.  Cached per buffer until invalidated.
local function ensure_marks(buf)
  local m = marks[buf]
  if m then
    return m
  end
  m = {}
  local ch = {}
  local lines = nil
  for _, bm in ipairs(Store.for_buf(buf)) do
    local lnum = math.max(0, math.min((bm.lnum or 1) - 1, api.nvim_buf_line_count(buf) - 1))
    local ok, id = pcall(api.nvim_buf_set_extmark, buf, ns, lnum, bm.col or 0, {
      end_col = 0,
      right_gravity = false,
    })
    if ok then
      m[bm.name] = id
      -- Cheap in-buffer check only; the authoritative verification is
      -- M.verify (used by the picker).  This drives the gutter, where a whole
      -- file read per line would be unacceptable.
      if bm.line ~= nil then
        if not lines then
          local ok2, l = pcall(api.nvim_buf_get_lines, buf, 0, -1, false)
          lines = ok2 and l or {}
        end
        local anchor = normalise(bm.line)
        local actual = normalise(lines[lnum + 1])
        if anchor ~= "" and actual ~= anchor then
          ch[bm.name] = true
        elseif anchor == "" and actual ~= "" then
          ch[bm.name] = true
        end
      end
    end
  end
  marks[buf] = m
  changed[buf] = ch
  return m
end

--- Rebuild the gutter cache for BUF from the store.  This is the ONE choke
--- point: every mutation calls `invalidate`, which drops the old extmarks and
--- re-derives them from Store.for_buf, so the gutter can never show a bookmark
--- that the store no longer has.  The cost is paid only on change, never per
--- redraw, so line_glyph stays a cheap table lookup.
---@param buf integer
local function rebuild(buf)
  -- Drop the old extmarks for this buffer (they may belong to deleted
  -- bookmarks), then re-create them from the authoritative store.
  pcall(api.nvim_buf_clear_namespace, buf, ns, 0, -1)
  marks[buf] = nil
  changed[buf] = nil
  ensure_marks(buf)
end

function M.invalidate(buf)
  if buf then
    rebuild(buf)
  else
    for b in pairs(marks) do
      rebuild(b)
    end
    marks = {}
    changed = {}
  end
end

--- True when BUF's bookmark NAME no longer sits on the text it was made on.
---@param buf integer
---@param name string
---@return boolean
function M.is_changed(buf, name)
  ensure_marks(buf)
  return (changed[buf] or {})[name] == true
end

--- Current 1-based line of a live bookmark in BUF, or nil.
function M.mark_lnum(buf, name)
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
    local lnum = M.mark_lnum(buf, name)
    if lnum then
      out[lnum] = (out[lnum] or 0) + 1
    end
  end
  return out
end

--- Number of bookmarks on the given 1-based line.
function M.line_count(lnum, buf)
  -- Live from the store, not the extmark cache: `:delmarks`-style freshness
  -- without any invalidation.  One pass over the buffer's bookmarks per call.
  buf = buf or api.nvim_get_current_buf()
  local count = 0
  for _, bm in ipairs(Store.for_buf(buf)) do
    if bm.lnum == lnum then
      count = count + 1
    end
  end
  return count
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
    return Store.GLYPH_SINGLE, "BookmarksSingle"
  end
  return Store.GLYPH_MULTI, "BookmarksMulti"
end

-- ── Staleness ───────────────────────────────────────────────────────────────

-- Status glyph for a bookmark whose target file no longer exists.
-- Nerd Font MDI `file-cancel`/`cancel`.  Distinct from the bookmark glyphs
-- (U+F00C0 single / U+F0E15 multi) so it reads as "problem", not "bookmark".

--- Install the autocmds that keep extmarks in sync with buffers.
--- Called once from init.lua's setup().
function M.setup()
  local group = api.nvim_create_augroup("neural_bookmarks_verify", { clear = true })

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
  -- where its extmark is lost.  Cheap replacement for the Emacs plugin's
  -- `after-save-hook` -> `bookmarks-sync-positions`.
  api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(ev)
      local key = Store.key(ev.buf)
      local list = key and Store.records(key)
      if not list then
        return
      end
      local changed = false
      for _, bm in ipairs(list) do
        local lnum = M.mark_lnum(ev.buf, bm.name)
        if lnum and lnum ~= bm.lnum then
          bm.lnum = lnum
          changed = true
        end
      end
      if changed then
        Store.save()
      end
    end,
  })
end

return M
