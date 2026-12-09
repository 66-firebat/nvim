-- =============================================================================
--  neural_bookmarks/mutate.lua — create, toggle, rename and jump to bookmarks
-- =============================================================================
--  The user-facing operations.  All persistence goes through store.lua, all
--  "is this still valid?" questions through verify.lua, and name suggestion
--  through suggest.lua; this module only orchestrates them.
--
--  Naming: when no name is supplied, `add()` opens the neural suggestion picker
--  (suggest.lua), which falls back to a plain prompt if python is unavailable.
-- =============================================================================

local M = {}

local api = vim.api

local Store = require("config.neural_bookmarks.store")
local Verify = require("config.neural_bookmarks.verify")
local Suggest = require("config.neural_bookmarks.suggest")

local prompt_name = Suggest.prompt

function M._at_cursor()
  local buf = api.nvim_get_current_buf()
  local lnum = api.nvim_win_get_cursor(0)[1]
  local found = {}
  for _, bm in ipairs(Store.for_buf(buf)) do
    local bl = Verify.mark_lnum(buf, bm.name)
    if bl == nil then
      bl = bm.lnum -- not loaded from an extmark yet
    end
    if bl == lnum then
      found[#found + 1] = bm
    end
  end
  return found
end


-- ── Neural name suggestions ─────────────────────────────────────────────────
--  See the README section "Neural Bookmarks".  In short:
--  bookmark_suggest.py (sibling module) ranks CANDIDATE names by cosine
--  similarity (static Model2Vec embeddings, CPU only).  The QUERY is the word
--  under the cursor plus `query_context_words` either side.  The candidates
--  are your existing bookmark names plus the noun phrases / clauses that the
--  scorer extracts from the cursor line.
--
--  Everything here is best-effort: any failure (no python, no model, bad JSON,
--  timeout) falls back to the plain text prompt, so bookmarks never break
--  because the ML side is unhappy.

--- Current neural-bookmark settings, tolerant of `g:neural_bookmarks` being
--- unset (options.lua not loaded, tests, -u NONE).  Defaults mirror
--- lua/config/options.lua so the module behaves identically either way.
---@return table
function M.add(name, buf)
  buf = buf or api.nvim_get_current_buf()
  local key = Store.key(buf)
  if not key then
    vim.notify("bookmarks: buffer is not a file", vim.log.levels.WARN)
    return
  end
  local lnum, col = unpack(api.nvim_win_get_cursor(0))
  local line = api.nvim_get_current_line()

  -- Everything below is a closure so it can run either immediately (an explicit
  -- name) or from the picker's confirm callback.  The picker is asynchronous —
  -- it does NOT return a name — so writing straight-line code here would save
  -- nothing (that was the bug: `pick_name()` returned nil, so no bookmark, no
  -- glyph, nothing in the list).
  local function commit(chosen)
    if not chosen or chosen == "" then
      return
    end
    local list = Store.ensure_list(key)

    -- Capture the surrounding lines too: a single line is ambiguous ("}" or ""
    -- appears everywhere), so verification later needs neighbours to tell
    -- whether a match really is this bookmark or a coincidence.
    local all = api.nvim_buf_get_lines(buf, 0, -1, false)
    local anchor, ctx = Verify.make_fingerprint(all, lnum)
    -- Store the RAW line as `line` (shown in the picker) but keep the normalised
    -- anchor for comparison, so re-indentation never reads as a change.
    local record = {
      name = chosen,
      lnum = lnum,
      col = col,
      line = line,
      anchor = anchor,
      ctx = ctx,
    }

    -- Replace an existing bookmark of the same name in this file.
    for i, bm in ipairs(list) do
      if bm.name == chosen then
        list[i] = record
        Verify.invalidate(buf)
        Store.save()
        M.refresh()
        return
      end
    end

    list[#list + 1] = record
    Verify.invalidate(buf)
    Store.save()
    M.refresh()
  end

  if name and name ~= "" then
    return commit(name)
  end

  -- No name given: open the neural suggestion picker.  `commit` runs from its
  -- confirm callback, after the float has closed.
  Suggest.pick_name(line:match("^%s*(.-)%s*$"), function(chosen)
    -- The picker closes first; run the write on the next tick so the float is
    -- fully gone before we redraw the gutter.
    vim.schedule(function()
      commit(chosen)
    end)
  end)
end

--- Toggle a bookmark on the cursor line.  With no name, removes every bookmark
--- on the line if any exist, otherwise prompts for a name to add one.
--- Mirrors the Emacs `bookmark-set` / `bookmark-delete` pair.
function M.toggle(name)
  local buf = api.nvim_get_current_buf()
  local key = Store.key(buf)
  if not key then
    vim.notify("bookmarks: buffer is not a file", vim.log.levels.WARN)
    return
  end

  local existing = M._at_cursor()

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
  local key = Store.key(buf)
  if not key or not Store.records(key) then
    return
  end
  local list = Store.records(key)
  for i = #list, 1, -1 do
    if list[i].name == name then
      table.remove(list, i)
    end
  end
  if #list == 0 then
    Store.drop_path(key)
  end
  Verify.invalidate(buf)
  Store.save()
  M.refresh()
end

--- Delete the bookmark(s) on the cursor line in the current buffer.
function M.delete_at_cursor()
  local found = M._at_cursor()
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
  local found = M._at_cursor()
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
  local key = Store.key(buf)
  if not key then
    return
  end
  for _, bm in ipairs(Store.records(key) or {}) do
    if bm.name == old then
      bm.name = new
    end
  end
  Verify.invalidate(buf)
  Store.save()
  M.refresh()
end

-- ── Jumping ─────────────────────────────────────────────────────────────────

--- Open PATH at LNUM/COL.  Reuses the current window (like `:edit`).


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
    local found = M._at_cursor()
    if #found == 1 then
      name = found[1].name
    else
      local choices = {}
      for _, bm in ipairs(Store.for_buf(buf)) do
        local l = Verify.mark_lnum(buf, bm.name) or bm.lnum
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

  for _, bm in ipairs(Store.for_buf(buf)) do
    if bm.name == name then
      local lnum = Verify.mark_lnum(buf, name) or bm.lnum
      M.open(api.nvim_buf_get_name(buf), lnum, bm.col or 0)
      return
    end
  end

  -- Not in this file: search globally.
  for _, bm in ipairs(Store.all()) do
    if bm.name == name then
      M.open(bm.path, bm.lnum, bm.col)
      return
    end
  end
  vim.notify("bookmarks: no bookmark named " .. name, vim.log.levels.WARN)
end

--- List every bookmark (all files) via `vim.ui.select`.
function M.list()
  local items = Store.all()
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

return M
