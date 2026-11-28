-- =============================================================================
--  jumplist.lua — global persisted jump ring (port of emacs/jumpring.el)
--
--  A SINGLE jump history shared by ALL windows and buffers (unlike Neovim's
--  native per-window jumplist).  Records jumps in every buffer type — normal
--  files, terminals, oil, help — by hooking the explicit jump commands
--  (`f` flash, `;` statuscolumn jump, `s`/`S` search) via `jump.push()`.
--
--  `C-o` / `C-i` navigate the ring backwards/forwards (bind these yourself).
--  The ring is persisted across sessions to a JSON file under
--  `vim.fn.stdpath("state")`, mirroring Emacs' savehist for `evil-jumps-history`.
--
--  API:
--      require("config.jumplist").push()       -- record current position
--      require("config.jumplist").backward()   -- step back  (C-o)
--      require("config.jumplist").forward()    -- step forward (C-i)
-- =============================================================================

local M = {}

-- State file location.  stdpath("state") is ~/.local/state/nvim by default.
local function state_path()
  return vim.fn.stdpath("state") .. "/jumplist.json"
end

-- The ring: a list of entries, newest FIRST.
-- Each entry: { bufnr = <number>, line = <number>, col = <number>, file = <string> }
M.ring = {}

-- Index into M.ring (1-based) of the NEXT entry to jump to when navigating.
-- `M.pos` tracks where we are in the ring during back/forward traversal.
M.pos = 0

-- The "home" position (where the cursor was before we started navigating
-- back with C-o).  Forward (C-i) returns here when pos reaches 0 again.
M.destination = nil

-- Max ring length (Emacs evil-jumps-max-length defaults to 100).
M.max_length = 100

-- =============================================================================
--  Serialization (JSON via vim.json)
-- =============================================================================

local function serialize()
  local data = vim.json.encode(M.ring)
  local ok, err = pcall(function()
    local f = io.open(state_path(), "w")
    if f then
      f:write(data)
      f:close()
    end
  end)
  if not ok then
    vim.notify("jumplist: failed to save: " .. tostring(err), vim.log.levels.WARN)
  end
end

local function deserialize()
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
    M.ring = decoded
  end
end

-- =============================================================================
--  Entry construction + filtering
-- =============================================================================

-- A per-process session id.  Entries record the originating window id
-- (`win`), but window ids are RECYCLED across Neovim sessions — so on restore we
-- only trust `win` when the entry was created in THIS session (`sid` matches).
-- Persisted entries carry a stale `sid` and fall back to the current window.
local SESSION_ID = tostring(vim.uv.hrtime()) .. ":" .. tostring(vim.fn.getpid())

--- Build an entry for the current cursor position.
--- Mirrors emacs `evil--jumps-current-file-name`: for non-file buffers (terminal,
--- oil, dired-analog) we fall back to the buffer name, so terminal/oil jumps are
--- preserved (the exact gap emacs patched `evil--jumps-push` to fix).
function M.current_entry()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))

  local name = vim.api.nvim_buf_get_name(bufnr)
  local file
  if name and name ~= "" then
    file = name
  else
    -- Non-file buffer: use buffer name (e.g. terminal://..., oil://...).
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

--- Drop entries whose file/path no longer exists (mirrors emacs
--- `evil--jumps-savehist-sync` which filters dead files before saving).
--- Normalize a buffer name / path for comparison.
local function norm_path(p)
  if not p or p == "" then
    return ""
  end
  return vim.fn.fnamemodify(p, ":p")
end

--- Return true if BUFNR CURRENTLY refers to the file recorded in ENTRY (by
--- path).  This guards against Neovim RECYCLING buffer numbers across sessions:
--- a persisted `bufnr` may still be `nvim_buf_is_valid` in a new session yet
--- point at an unrelated buffer, so we must compare the actual name.
local function bufnr_matches_entry(bufnr, entry)
  if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
    return false
  end
  local ef = entry.file or ""
  if ef:match("^buffer#") then
    -- Unnamed buffer: only the live bufnr can identify it (not persistable).
    return true
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return ef == ""
  end
  return norm_path(name) == norm_path(ef)
end

--- Drop entries whose file no longer exists AND whose bufnr no longer refers to
--- that file (mirrors emacs `evil--jumps-savehist-sync`).  Crucially, a live
--- bufnr is accepted ONLY if it still names the recorded file (rejects a
--- recycled bufnr from a previous session).
local function filter_dead()
  local live = {}
  for _, e in ipairs(M.ring) do
    if e and e.file and e.file ~= "" then
      if bufnr_matches_entry(e.bufnr, e) then
        -- Loaded buffer that still identifies the recorded file.
        table.insert(live, e)
      elseif vim.fn.filereadable(e.file) == 1 or vim.fn.isdirectory(e.file) == 1 then
        -- On-disk file: resolvable by path later (restore() opens it).
        table.insert(live, e)
      end
    end
  end
  M.ring = live
end

-- =============================================================================
--  Core API
-- =============================================================================

--- Record the current position onto the ring (newest first).
--- Called before a jump (`f`, `;`, `s`, `S`) so `C-o` can return here.
function M.push()
  M.push_entry(M.current_entry())
end

--- Push a SPECIFIC recorded position (an entry built by `current_entry()`).
--- Used to record the jump ORIGIN only after a jump actually happens (e.g. so a
--- cancelled flash does not leave a phantom entry).
---@param entry { bufnr: number, line: number, col: number, file: string }
function M.push_entry(entry)
  if not entry then
    return
  end
  -- Avoid duplicate consecutive entries (same buffer+line+col).
  if M.ring[1]
    and M.ring[1].bufnr == entry.bufnr
    and M.ring[1].line == entry.line
    and M.ring[1].col == entry.col
  then
    return
  end

  table.insert(M.ring, 1, entry)
  if #M.ring > M.max_length then
    M.ring[#M.ring] = nil
  end
  -- After a jump, the cursor sits at the DESTINATION (not in the ring).  The
  -- ring's newest entry is where we came FROM, so pos=0 means "at destination".
  -- backward() then advances to pos=1 (ring[1] = origin) first.
  M.pos = 0
end

--- Restore cursor to the given entry, recreating/opening its buffer if needed.
local restore

--- Step backward through the ring (Emacs `C-o` / `evil-jump-backward`).
function M.backward()
  if M.pos >= #M.ring then
    vim.notify("No previous jump", vim.log.levels.INFO)
    return
  end
  -- On the first backward step, remember the current (destination) position so
  -- that C-i can later return to it.
  if M.pos == 0 then
    M.destination = M.current_entry()
  end
  -- Advance to the next-older entry and jump to it.
  M.pos = M.pos + 1
  M.jump_to(M.ring[M.pos])
end

--- Step forward through the ring (Emacs `C-i` / `evil-jump-forward`).
function M.forward()
  if M.pos <= 0 then
    vim.notify("No next jump", vim.log.levels.INFO)
    return
  end
  M.pos = M.pos - 1
  if M.pos == 0 then
    -- Return to the destination we started from.
    if M.destination then
      restore(M.destination)
    else
      vim.notify("No next jump", vim.log.levels.INFO)
    end
    return
  end
  M.jump_to(M.ring[M.pos])
end

--- Restore cursor to the given entry, recreating/opening its buffer if needed.
--- Resolves the target by NAME/PATH first (NOT raw bufnr) so persisted jumps
--- don't land in the wrong buffer after a restart (bufnrs are recycled).
restore = function(entry)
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
  -- the current tabpage, and not a floating window; otherwise use the current
  -- window.  (Persisted entries have a stale `sid`, so their `win` is ignored.)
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
--  Session persistence
-- =============================================================================

--- Load the ring from disk on startup, filtering out dead files.
function M.load()
  deserialize()
  filter_dead()
  -- After load, cursor is at "current" (destination), ring holds past positions.
  M.pos = 0
end

--- Save the ring to disk (filter dead files first).
function M.save()
  filter_dead()
  serialize()
end

--- Set up autocmds: restore on VimEnter, save on VimLeavePre.
function M.setup()
  local group = vim.api.nvim_create_augroup("Jumplist", { clear = true })
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    callback = function()
      M.load()
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      M.save()
    end,
  })
end

return M
