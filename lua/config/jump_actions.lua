-- =============================================================================
--  jump_ring_actions.lua — global persisted jump history (port of
--  emacs/jumpring.el)
--
--  A SINGLE jump history shared by ALL windows and buffers (unlike Neovim's
--  native per-window jumplist).  Records jumps in every buffer type — normal
--  files, terminals, oil, help — by hooking the explicit jump commands
--  (`f` flash, `;` statuscolumn jump, `s`/`S` search, mark jumps).
--
--  BACKED BY `ring_definition.lua` (generic MRU pointer-ring framework):
--  the jump ring is just a ring with a rich schema, persisted to disk, walked
--  with the shared pointer logic.  `C-o` = step(-1) (older), `C-i` = step(+1)
--  (newer).  The list is NEVER reordered by navigation, so back/forward are
--  symmetric and lossless.
--
--  Persistence: `persist = true` → `<stdpath("state")>/jump_ring_actions.json`.
--
--  API (unchanged from the old jumplist.lua so callers keep working):
--      require("config.jump_actions").push()        -- record current pos
--      require("config.jump_actions").push_entry(e) -- record captured pos
--      require("config.jump_actions").arrive()      -- record destination
--      require("config.jump_actions").backward()    -- step older (C-o)
--      require("config.jump_actions").forward()     -- step newer (C-i)
--      require("config.jump_actions").current_entry()
--      require("config.jump_actions").jump_to(entry)
-- =============================================================================

local ring_definition = require("config.ring_definition")

local M = {}

-- A per-process session id.  Entries record the originating window id
-- (`win`), but window ids are RECYCLED across sessions — so on restore we only
-- trust `win` when the entry was created in THIS session (`sid` matches).
local SESSION_ID = tostring(vim.uv.hrtime()) .. ":" .. tostring(vim.fn.getpid())

-- The ring. Rich schema so jumps survive across sessions (path-resolved).
local RING = ring_definition.new({
  name = "jump_ring_actions",
  schema = { "bufnr", "line", "col", "file", "win", "sid" },
  max_length = 66,
  persist = true,
  -- Dedupe on position only (ignore win/sid so the same spot isn't stored twice
  -- just because it was reached from a different window/session).
  dedupe = function(a, b)
    return a.bufnr == b.bufnr and a.line == b.line and a.col == b.col
  end,
})

-- Expose the underlying ring (for compatibility / inspection).
M.ring = RING

-- =============================================================================
--  Entry construction + restoration
-- =============================================================================

--- Build an entry for the current cursor position.
--- Mirrors emacs `evil--jumps-current-file-name`: for non-file buffers
--- (terminal, oil, dired-analog) we fall back to the buffer name, so terminal
--- and oil jumps are preserved.
function M.current_entry()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))

  local name = vim.api.nvim_buf_get_name(bufnr)
  local file
  if name and name ~= "" then
    file = name
  else
    file = vim.api.nvim_buf_get_name(bufnr)
    if not file or file == "" then
      file = vim.api.nvim_buf_is_valid(bufnr) and "buffer#" .. bufnr or "?"
    end
  end

  return {
    bufnr = bufnr,
    line = row,
    col = col,
    file = file,
    win = vim.api.nvim_get_current_win(),
    sid = SESSION_ID,
  }
end

--- Normalize a buffer name / path for comparison.
local function norm_path(p)
  if not p or p == "" then
    return ""
  end
  return vim.fn.fnamemodify(p, ":p")
end

--- Return true if BUFNR CURRENTLY refers to the file recorded in ENTRY (by
--- path). Guards against Neovim recycling buffer numbers across sessions.
local function bufnr_matches_entry(bufnr, entry)
  if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
    return false
  end
  local ef = entry.file or ""
  if ef:match("^buffer#") then
    return true
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return ef == ""
  end
  return norm_path(name) == norm_path(ef)
end

--- Restore cursor to the given entry, recreating/opening its buffer if needed.
--- Resolves the target by NAME/PATH first (NOT raw bufnr) so persisted jumps
--- don't land in the wrong buffer after a restart.
local function restore(entry)
  if not entry then
    return false
  end
  local ef = entry.file or ""
  local target

  -- 1) An already-loaded buffer whose name matches the recorded file.
  if ef ~= "" and not ef:match("^buffer#") then
    local want = norm_path(ef)
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if vim.api.nvim_buf_is_loaded(b) then
        local n = vim.api.nvim_buf_get_name(b)
        if n ~= "" and norm_path(n) == want then
          target = b
          break
        end
      end
    end
  end

  -- 2) The recorded bufnr, but ONLY if it still refers to the same file.
  if not target and bufnr_matches_entry(entry.bufnr, entry) then
    target = entry.bufnr
  end

  -- 3) Load the file into a buffer WITHOUT touching any window yet.
  if not target and ef ~= "" and vim.fn.filereadable(ef) == 1 then
    target = vim.fn.bufadd(ef)
    vim.fn.bufload(target)
  end

  if not target then
    return false
  end

  -- Prefer the ORIGINATING window when it is still valid in THIS session, on
  -- the current tabpage, and not floating; otherwise use the current window.
  local win = vim.api.nvim_get_current_win()
  if
    entry.sid == SESSION_ID
    and entry.win
    and vim.api.nvim_win_is_valid(entry.win)
    and vim.api.nvim_win_get_tabpage(entry.win) == vim.api.nvim_get_current_tabpage()
    and vim.api.nvim_win_get_config(entry.win).relative == ""
  then
    win = entry.win
  end

  vim.api.nvim_set_current_win(win)
  vim.api.nvim_win_set_buf(win, target)

  -- Clamp line AND column to the (possibly edited) buffer.
  local line_count = math.max(vim.api.nvim_buf_line_count(target), 1)
  local line = math.min(math.max(entry.line or 1, 1), line_count)
  local text = vim.api.nvim_buf_get_lines(target, line - 1, line, false)[1] or ""
  local col = math.min(math.max(entry.col or 0, 0), #text)
  vim.api.nvim_win_set_cursor(win, { line, col })
  return true
end

M.jump_to = restore

-- =============================================================================
--  Core API (records + pointer navigation via ring_definition)
-- =============================================================================

--- Record the current cursor position (as a jump origin).
function M.push()
  RING:push(M.current_entry())
end

--- Record a SPECIFIC captured position (a jump origin).
function M.push_entry(entry)
  if entry then
    RING:push(entry)
  end
end

--- Record the current cursor position as a jump DESTINATION (arrival).
--- Call AFTER a jump completes, so `C-i` can walk forward to it.
function M.arrive()
  RING:push(M.current_entry())
end

--- Step OLDER through the ring (Emacs `C-o` / `evil-jump-backward`).
--- Pointer-only: never reorders the list.
function M.backward()
  if RING:len() == 0 then
    vim.notify("No previous jump", vim.log.levels.INFO)
    return
  end
  local entry = RING:step(-1)
  if not entry then
    vim.notify("No previous jump", vim.log.levels.INFO)
    return
  end
  restore(entry)
end

--- Step NEWER through the ring (Emacs `C-i` / `evil-jump-forward`).
--- Pointer-only: never reorders the list.
function M.forward()
  if RING:len() == 0 then
    vim.notify("No next jump", vim.log.levels.INFO)
    return
  end
  local entry = RING:step(1)
  if not entry then
    vim.notify("No next jump", vim.log.levels.INFO)
    return
  end
  restore(entry)
end

-- =============================================================================
--  Lifecycle
-- =============================================================================

--- The ring auto-loads in `ring_definition.new` when persist=true; the pointer
--- starts nil (unknown cursor relation), so the first `C-o` lands on newest.
function M.load()
  -- no-op: handled at construction via persist=true
end

--- Save the ring to disk (also auto-saved on every push/step).
function M.save()
  RING:save()
end

--- Set up autocmds: save on exit (load already done at construction).
function M.setup()
  local group = vim.api.nvim_create_augroup("JumpRing", { clear = true })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      M.save()
    end,
  })
end

return M
