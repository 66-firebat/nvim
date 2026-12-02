-- =============================================================================
--  mark_ring_actions.lua — Emacs mark rings (local per-buffer + global)
--
--  Emacs keeps TWO mark rings:
--    * LOCAL  (`mark-ring`)        — per-buffer history of mark positions.
--                                    `C-u C-SPC` walks it (stays in one buffer).
--    * GLOBAL (`global-mark-ring`) — cross-buffer history of marks.
--                                    `C-x C-SPC` walks it (may switch buffers).
--
--  Both are backed by `ring_definition.lua` (the shared MRU pointer-ring
--  framework), so BOTH use the SAME pointer navigation logic — there is no
--  second "rotate" model anywhere.  Back/forward are symmetric and lossless.
--
--  LOCAL rings are PER-BUFFER: `local_rings[bufnr]` is lazily created on first
--  use and holds that buffer's own mark history.  The GLOBAL ring is a single
--  shared instance.
--
--  Persistence: both are in-memory only (`persist = false`) — Emacs does not
--  persist the mark ring by default.
--
--  NOTE: this module is STORAGE + NAVIGATION.  The user-facing actions
--  (set-mark / cancel / exchange / kill / yank) live in `mark_actions.lua`,
--  which calls into here.
-- =============================================================================

local ring_definition = require("config.ring_definition")

local M = {}

-- Schema shared by both local and global mark rings.  `bufnr` is tracked in the
-- local ring too (harmless — it is always the buffer that owns the ring).
local MARK_SCHEMA = { "bufnr", "line", "col", "file" }

local MARK_RING_MAX = 16

-- =============================================================================
--  Restore (shared with jump restore semantics, path-resolved)
-- =============================================================================

local function norm_path(p)
  if not p or p == "" then
    return ""
  end
  return vim.fn.fnamemodify(p, ":p")
end

--- True when the cursor currently sits exactly on a ring entry (so a walk can
--- continue from the tracked pointer). If the user has moved the cursor OFF
--- every entry, the next pop should start fresh at the NEWEST mark.
local function cursor_on_entry(ring)
  local cur = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  for _, e in ipairs(ring:all()) do
    if e.bufnr == cur and e.line == row and e.col == col then
      return true
    end
  end
  return false
end

--- Build a mark entry for the current cursor position.
local function current_mark_entry()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local name = vim.api.nvim_buf_get_name(bufnr)
  return {
    bufnr = bufnr,
    line = row,
    col = col,
    file = (name and name ~= "") and name or "",
  }
end

--- Move the cursor to a mark entry, switching buffers if needed.
local function restore(entry)
  if not entry then
    return false
  end
  local target = entry.bufnr
  -- Resolve by path if the recorded bufnr no longer refers to that file.
  if entry.file and entry.file ~= "" then
    local want = norm_path(entry.file)
    local live = vim.api.nvim_buf_is_valid(target) and vim.api.nvim_buf_get_name(target) or ""
    if live == "" or norm_path(live) ~= want then
      for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(b) and norm_path(vim.api.nvim_buf_get_name(b)) == want then
          target = b
          break
        end
      end
      if not vim.api.nvim_buf_is_valid(target) and vim.fn.filereadable(entry.file) == 1 then
        target = vim.fn.bufadd(entry.file)
        vim.fn.bufload(target)
      end
    end
  end
  if not vim.api.nvim_buf_is_valid(target) then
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
--  LOCAL mark ring (per-buffer)
-- =============================================================================

-- Registry: { [bufnr] = ring }. Created lazily per buffer.
local local_rings = {}

local function local_ring(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not local_rings[bufnr] or not vim.api.nvim_buf_is_valid(bufnr) then
    local_rings[bufnr] = ring_definition.new({
      name = "mark_local_" .. bufnr,
      schema = MARK_SCHEMA,
      max_length = MARK_RING_MAX,
      persist = false, -- in-memory only
    })
  end
  return local_rings[bufnr]
end

--- Push the current position onto the CURRENT BUFFER's local mark ring.
function M.local_push()
  local_ring():push(current_mark_entry())
end

--- Walk the current buffer's local mark ring one step back (Emacs `C-u C-SPC`).
--- Returns the entry jumped to, or nil if at the start / empty.
---
--- Emacs `C-u C-SPC` always lands on the NEWEST mark first (regardless of where
--- the cursor sits), then walks older. Our ring's pointer tracks a walked
--- position, so when the cursor is NOT on a ring entry we re-anchor the pointer
--- to "just past the newest" so the first step lands on the newest mark.
function M.local_jump_previous()
  local ring = local_ring()
  if ring:len() == 0 then
    return nil
  end
  -- Emacs pops the NEWEST mark first. If the cursor is not on a tracked entry,
  -- forget the stale pointer so step(-1) lands on the newest mark.
  if not cursor_on_entry(ring) then
    ring:reset_pointer()
  end
  local entry = ring:step(-1)
  if entry then
    restore(entry)
  end
  return entry
end

--- Walk the current buffer's local mark ring one step forward.
--- (Possible now that both rings use the pointer model.)
function M.local_jump_next()
  local ring = local_ring()
  if ring:len() == 0 then
    return nil
  end
  local entry = ring:step(1)
  if entry then
    restore(entry)
  end
  return entry
end

--- Return the current buffer's local mark ring (for inspection / display).
function M.get_local_ring()
  return local_ring()
end

-- =============================================================================
--  GLOBAL mark ring (single shared instance)
-- =============================================================================

local GLOBAL_RING = ring_definition.new({
  name = "mark_global",
  schema = MARK_SCHEMA,
  max_length = MARK_RING_MAX,
  persist = false, -- in-memory only
})

--- Push the current position onto the GLOBAL mark ring.
function M.global_push()
  GLOBAL_RING:push(current_mark_entry())
end

--- Walk the GLOBAL mark ring one step back (Emacs `C-x C-SPC` = pop-global-mark).
--- Skips entries in the CURRENT buffer (Emacs jumps to a DIFFERENT buffer).
--- Returns the entry jumped to, or nil.
function M.global_jump_previous()
  if GLOBAL_RING:len() == 0 then
    return nil
  end
  if not cursor_on_entry(GLOBAL_RING) then
    GLOBAL_RING:reset_pointer()
  end
  local cur_buf = vim.api.nvim_get_current_buf()
  -- Step back repeatedly until we land in a different buffer or exhaust the ring.
  while true do
    local entry = GLOBAL_RING:step(-1)
    if not entry then
      return nil
    end
    if entry.bufnr ~= cur_buf or (entry.file and norm_path(entry.file) ~= norm_path(vim.api.nvim_buf_get_name(cur_buf))) then
      restore(entry)
      return entry
    end
  end
end

--- Return the global mark ring (for inspection / display).
function M.get_global_ring()
  return GLOBAL_RING
end

return M
