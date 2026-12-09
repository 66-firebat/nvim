-- =============================================================================
--  neural_bookmarks/picker.lua — the Snacks picker over every bookmark
-- =============================================================================
--  Lists bookmarks across ALL files as two aligned columns:
--
--      󰄬 name ............................. ~/proj/file.lua:42
--      ^ status glyph + name                ^ file:line, right-aligned
--
--  Status glyphs come from glyphs.lua / verify.lua (ok / moved / changed /
--  stale).  `dd` and `<C-d>` delete the selected rows — multi-select aware,
--  matching the buffer picker's conventions in config/mru.lua.
-- =============================================================================

local M = {}

local api = vim.api

local Store = require("config.neural_bookmarks.store")
local Verify = require("config.neural_bookmarks.verify")
local Glyphs = require("config.neural_bookmarks.glyphs")
local Mutate = require("config.neural_bookmarks.mutate")

function M.finder(_, _)
  -- Re-verify from scratch every time the picker (re)runs its finder, so a
  -- file changed since the last open is re-read instead of reusing a verdict.
  Glyphs.invalidate_status()
  local items = {}
  for _, bm in ipairs(Store.all()) do
    local short = vim.fn.fnamemodify(bm.path, ":~:.")
    local status, resolved = Verify.verify(bm.path, bm.lnum, bm.line, bm.ctx, bm.anchor)

    local flags = {}
    if status == Verify.STATUS_MISSING then
      flags[#flags + 1] = "stale"
    elseif status == Verify.STATUS_CHANGED then
      flags[#flags + 1] = "changed"
    elseif status == Verify.STATUS_MOVED then
      flags[#flags + 1] = "moved"
    end

    local text_parts = { bm.name, short, bm.line or "" }
    vim.list_extend(text_parts, flags)

    items[#items + 1] = {
      -- `text` is what the fuzzy filter matches on: name AND path, so a query
      -- like "config" or "bug" both work.  The status words are searchable too,
      -- so typing `changed` (or `stale` / `moved`) isolates them.
      text = table.concat(text_parts, "  "),
      file = bm.path,
      -- Jump to where the bookmark ACTUALLY is when verification located it.
      pos = { resolved or bm.lnum, bm.col or 0 },
      -- Extra fields available to format/confirm/delete.
      bookmark_name = bm.name,
      bookmark_path = bm.path, -- canonical store key, used by action_delete
      bookmark_file = short,
      bookmark_line = bm.line,
      bookmark_status = status,
      bookmark_lnum = bm.lnum,
      bookmark_resolved = resolved,
      bookmark_stale = status == Verify.STATUS_MISSING,
      bookmark_changed = status == Verify.STATUS_CHANGED,
      bookmark_moved = status == Verify.STATUS_MOVED,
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
  -- Left column.  A non-OK entry is PREPENDED with its status glyph and its
  -- name tinted, so problems stand out without being hidden (a silently hidden
  -- bookmark is one you never notice is broken):
  --   stale   -> 󰅖  file is gone                    (red)
  --   changed -> 󰏫  anchored text is gone/ambiguous   (amber)
  --   moved   -> 󰁕  text still there, different line  (blue/cyan)
  --   ok      -> (no glyph)
  local status = item.bookmark_status or Verify.STATUS_OK
  local glyph, glyph_hl, name_hl
  if status == Verify.STATUS_MISSING then
    glyph, glyph_hl, name_hl = Glyphs.GLYPH_STALE, "BookmarksStale", "BookmarksStaleName"
  elseif status == Verify.STATUS_CHANGED then
    glyph, glyph_hl, name_hl = Glyphs.GLYPH_CHANGED, "BookmarksChanged", "BookmarksChangedName"
  elseif status == Verify.STATUS_MOVED then
    glyph, glyph_hl, name_hl = Glyphs.GLYPH_MOVED, "BookmarksMoved", "BookmarksMovedName"
  else
    -- Healthy bookmark: show a check so every row carries a status glyph and
    -- the column reads consistently (rather than leaving `ok` blank).
    glyph, glyph_hl, name_hl = Glyphs.GLYPH_OK, "BookmarksOk", "BookmarksOkName"
  end

  local ret = {}
  if glyph then
    ret[#ret + 1] = { glyph .. " ", glyph_hl }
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
      -- For a MOVED bookmark, show where it used to be so the drift is visible
      -- at a glance: "file.lua:42 (was 37)".
      { item.bookmark_moved and item.bookmark_lnum and (" (was " .. item.bookmark_lnum .. ")") or "",
        "BookmarksMoved" },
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
        M.action_delete(picker)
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
---@param path string canonical store key (bm.path from Store.all())
---@param name string
function M.delete_record(path, name)
  local list = Store.records(path)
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
    Store.drop_path(path)
  end
  -- Drop the extmark for whichever loaded buffer owns this file.
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and Store.key(buf) == path then
      Verify.invalidate(buf)
    end
  end
  Store.save()
  Mutate.refresh()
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
    if path and name and Store.records(path) then
      local list = Store.records(path)
      for i = #list, 1, -1 do
        if list[i].name == name then
          table.remove(list, i)
          removed = removed + 1
        end
      end
      if #list == 0 then
        Store.drop_path(path)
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
        Verify.invalidate(buf)
      end
    end
  end

  Glyphs.invalidate_status()
  Store.save()
  Mutate.refresh()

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

return M
