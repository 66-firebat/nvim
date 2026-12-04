-- =============================================================================
--  mark_actions.lua — Emacs mark / region / kill-ring (rings + actions)
--
--  Emacs keeps a MARK (a saved buffer position separate from point) and a
--  REGION (the text between point and mark, with an active/inactive state).
--  Neovim has no such thing, but visual mode plus `gv` (reselect last visual)
--  and `o` (swap active end in visual) model it closely:
--
--    * setting the mark    -> enter visual mode at point    (M-SPC)
--    * deactivated mark    -> push mark, stay out of visual (M-SPC M-SPC)
--    * cancelling          -> leave visual mode             (C-g)
--    * exchange point/mark -> `o` in visual (swap ends)     (C-x C-x)
--
--  Because our Emacs chords are active in EVERY mode (EMACS_MODES), the user
--  can keep moving inside the visual selection with the normal Emacs motion
--  chords (`C-f`, `C-n`, `M-f`, ...) — the selection grows/shrinks with them.
--
--  MARK RINGS (this module owns BOTH storage and actions):
--    * LOCAL  (`mark-ring`)        — per-buffer history. `C-u C-SPC` walks it.
--    * GLOBAL (`global-mark-ring`) — cross-buffer history. `C-x C-SPC` walks it.
--  Both are instances of `config.ring_definition` (the shared MRU pointer-ring
--  framework) — ONE navigation model (pointer, no rotate), symmetric/lossless.
--  LOCAL rings are PER-BUFFER: `local_rings[bufnr]` is lazily created.
--  Persistence: in-memory only (`persist = false`) for both (Emacs default).
--
--  NOTE: This module holds FUNCTIONS ONLY. Bindings live in keymaps.lua.
-- =============================================================================

local ring_definition = require("config.ring_definition")

local M = {}

-- Schema shared by both local and global mark rings.
local MARK_SCHEMA = { "bufnr", "line", "col", "file" }
local MARK_RING_MAX = 16

-- Emacs `set-mark-command-repeat-pop`: after a `C-u C-SPC`, a following plain
-- `C-SPC` continues walking the ring.  Guarded by vim.on_key so any other
-- keypress disarms it (Emacs's last-command guard).
local repeat_pop_active = false
local repeat_pop_onkey_installed = false

local function install_repeat_pop_guard()
  if repeat_pop_onkey_installed then
    return
  end
  repeat_pop_onkey_installed = true
  vim.on_key(function(_, mapped)
    if not repeat_pop_active or not mapped or mapped == "" then
      return
    end
    local key = vim.fn.keytrans(mapped)
    if key ~= "<M-Space>" then
      repeat_pop_active = false
    end
  end)
end

function M._arm_repeat_pop()
  install_repeat_pop_guard()
  repeat_pop_active = true
end

function M._consume_repeat_pop()
  local was = repeat_pop_active
  repeat_pop_active = false
  return was
end

local function in_visual()
  local m = vim.fn.mode()
  return m == "v" or m == "V" or m == "\22"
end

-- =============================================================================
--  §1  Mark ring storage (entries, restore, local + global rings)
-- =============================================================================

local function norm_path(p)
  if not p or p == "" then
    return ""
  end
  return vim.fn.fnamemodify(p, ":p")
end

--- True when the cursor currently sits exactly on a ring entry (so a walk can
--- continue from the tracked pointer). If the cursor is OFF every entry, the
--- next pop should start fresh at the NEWEST mark.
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

-- LOCAL ring registry: { [bufnr] = ring }, created lazily per buffer.
local local_rings = {}

local function local_ring(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not local_rings[bufnr] or not vim.api.nvim_buf_is_valid(bufnr) then
    local_rings[bufnr] = ring_definition.new({
      name = "mark_local_" .. bufnr,
      schema = MARK_SCHEMA,
      max_length = MARK_RING_MAX,
      persist = false,
    })
  end
  return local_rings[bufnr]
end

-- GLOBAL ring: single shared instance.
local GLOBAL_RING = ring_definition.new({
  name = "mark_global",
  schema = MARK_SCHEMA,
  max_length = MARK_RING_MAX,
  persist = false,
})

--- Push the current position onto the CURRENT BUFFER's local mark ring.
function M.local_push()
  local_ring():push(current_mark_entry())
end

--- Push the current position onto the GLOBAL mark ring.
function M.global_push()
  GLOBAL_RING:push(current_mark_entry())
end

--- Walk the current buffer's local mark ring one step back (Emacs `C-u C-SPC`).
--- Lands on the NEWEST mark first when the cursor is off every entry.
function M.local_jump_previous()
  local ring = local_ring()
  if ring:len() == 0 then
    return nil
  end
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

--- Walk the GLOBAL mark ring one step back (Emacs `C-x C-SPC`), skipping the
--- current buffer (Emacs jumps to a DIFFERENT buffer).
function M.global_jump_previous()
  if GLOBAL_RING:len() == 0 then
    return nil
  end
  if not cursor_on_entry(GLOBAL_RING) then
    GLOBAL_RING:reset_pointer()
  end
  local cur_buf = vim.api.nvim_get_current_buf()
  while true do
    local entry = GLOBAL_RING:step(-1)
    if not entry then
      return nil
    end
    if
      entry.bufnr ~= cur_buf
      or (entry.file and norm_path(entry.file) ~= norm_path(vim.api.nvim_buf_get_name(cur_buf)))
    then
      restore(entry)
      return entry
    end
  end
end

--- Return the current buffer's local mark ring (inspection / display).
function M.get_local_ring()
  return local_ring()
end

--- Return the global mark ring (inspection / display).
function M.get_global_ring()
  return GLOBAL_RING
end

-- =============================================================================
--  §2  Set / cancel mark (Emacs C-SPC, C-SPC C-SPC, C-g)
-- =============================================================================

--- Set the mark and activate the region: push to local + global rings and enter
--- charwise visual mode at point.  Emacs `set-mark-command` (C-SPC).
--- Terminal buffers cannot run `normal!` or re-enter normal mode from job mode
--- (E5108). Mark/kill/yank are text-editing actions, so they are no-ops in a
--- terminal. Returns true when the caller should stop.
--- After an edit, return to insert ONLY for normal text buffers. In a terminal,
--- `startinsert` enters terminal-job (char mode) and drops the user out of the
--- line mode they chose, so a terminal stays in whatever mode it is in.
local function restore_edit_mode()
  if vim.bo.buftype ~= "terminal" then
    vim.cmd("startinsert")
  end
end
M.restore_edit_mode = restore_edit_mode

-- Terminal CHAR mode (terminal-job, `t`) belongs to the shell: keys are sent to
-- it, so these commands must not run. Terminal LINE mode (`n` inside a terminal)
-- is an ordinary editable buffer, like Emacs term line mode, so they DO work.
local function in_terminal()
  if vim.fn.mode() == "t" then
    vim.notify("mark/kill/yank: switch to line mode (C-c C-j) first", vim.log.levels.INFO)
    return true
  end
  return false
end

function M.set_mark()
  if in_terminal() then return end
  -- Repeat-pop: a `C-SPC` immediately after a `C-u C-SPC` continues walking.
  if M._consume_repeat_pop() then
    return M.jump_to_previous_mark()
  end
  M.local_push()
  M.global_push()
  if not in_visual() then
    vim.cmd("normal! v")
  end
end

--- Set the mark WITHOUT activating the region.  Emacs `C-SPC C-SPC`.
function M.set_deactivated_mark()
  if in_terminal() then return end
  M.local_push()
  M.global_push()
  if in_visual() then
    vim.cmd("normal! \27")
  end
  restore_edit_mode()
end

--- Cancel the selection / deactivate the mark.  Emacs `keyboard-quit` (C-g).
function M.deactivate_mark()
  if in_terminal() then return end
  if in_visual() then
    vim.cmd("normal! \27")
  end
  restore_edit_mode()
end

-- =============================================================================
--  §3  Exchange point and mark (Emacs C-x C-x)
-- =============================================================================

--- Exchange point and mark.  Emacs `exchange-point-and-mark` (C-x C-x).
function M.exchange_point_and_mark()
  if in_terminal() then return end
  if in_visual() then
    vim.cmd("normal! o") -- swap the two ends
  else
    vim.cmd("normal! gv") -- reselect last visual (the mark)
  end
end

-- =============================================================================
--  §3b Named-mark jump (Emacs `jump-to-register` / vim mark jump)
-- =============================================================================

--- Jump to a mark (global or local), recording the pre-jump position in the
--- global jump ring so C-o returns here.  `mode` is "`" (exact column) or
--- "'" (line start).
--- Emacs: jumping to a mark records to the `evil-jump` list.
--- Used by the `'` / `"` mark jumps AND by the `C-x r j` register jump.
function M.jump_to_mark(mode)
  if in_terminal() then return end
  -- Read the target mark character (a-z / A-Z).
  local ch = vim.fn.nr2char(vim.fn.getchar())
  if ch == "\27" or ch == "" then
    return
  end
  -- Record current position before the jump.
  local ok, jump = pcall(require, "config.jump_actions")
  if ok and jump and jump.push then
    jump.push()
  end
  -- Perform the mark jump: ` for exact column, ' for line start.
  vim.cmd("normal! " .. mode .. ch)
  -- Record the destination we arrived at.
  if ok and jump and jump.arrive then
    jump.arrive()
  end
end

-- =============================================================================
--  §4  Mark ring navigation entry points (Emacs C-u C-SPC, C-x C-SPC)
-- =============================================================================

--- Walk the LOCAL mark ring back one step.  Emacs `C-u C-SPC`: jumps WITHOUT
--- highlighting.  Arms repeat-pop so an immediately-following `C-SPC` continues.
function M.jump_to_previous_mark()
  if in_terminal() then return end
  if in_visual() then
    vim.cmd("normal! \27")
  end
  local entry = M.local_jump_previous()
  if not entry then
    vim.notify("mark ring is empty", vim.log.levels.INFO)
    return
  end
  M._arm_repeat_pop()
end

--- Walk the GLOBAL mark ring back one step across buffers.  Emacs `C-x C-SPC`.
function M.jump_to_previous_global_mark()
  if in_terminal() then return end
  if in_visual() then
    vim.cmd("normal! \27")
  end
  local entry = M.global_jump_previous()
  if not entry then
    vim.notify("global mark ring is empty", vim.log.levels.INFO)
    return
  end
  M._arm_repeat_pop()
end

-- =============================================================================
--  §5  Kill ring (Emacs C-w kill-region, M-w kill-ring-save, C-y yank)
--
--  yanky.nvim hooks TextYankPost and auto-pushes every yank to its ring, so
--  these functions only need to yank/delete text; the ring fills itself.
--  All three operate on the VISUAL selection (the active mark).
-- =============================================================================

--- Mirror the unnamed register (the kill-ring head) into the SYSTEM clipboard
--- (+). `unnamedplus` syncs lazily, so do it explicitly: a kill must reach the
--- clipboard whether or not the UI has flushed the provider yet.
function M.mirror_to_clipboard()
  local content = vim.fn.getreg('"', 1, true)
  local kind = vim.fn.getregtype('"')
  if content and #content > 0 then
    pcall(vim.fn.setreg, '+', content, kind)
  end
end

--- Kill (cut) the active region: yank to the kill ring AND delete it.
--- Emacs `kill-region` (C-w).
function M.kill_region()
  if in_terminal() then return end
  if in_visual() then
    vim.cmd("normal! d") -- yanks (TextYankPost -> ring) + deletes
  else
    vim.cmd("normal! db") -- no region: kill previous word
  end
  M.mirror_to_clipboard()
end

--- Kill from point to the end of the current sentence (Emacs `kill-sentence`,
--- M-k). Yanks to the kill ring and deletes. Runs inside the window so the
--- current mode (insert/terminal/normal) is left untouched (modeless rule).
function M.kill_sentence()
  if in_terminal() then return end
  vim.api.nvim_win_call(0, function()
    -- `d)` deletes from the cursor up to (not including) the next sentence
    -- start. At the very end of a sentence this is a no-op, matching Emacs.
    vim.cmd("normal! d)")
  end)
end


--- Kill from point to end of line (Emacs `kill-line`, C-k).
--- Press 1: deletes text up to (not including) the newline, keeps the newline.
--- Press 2 (cursor already at end of line): deletes the newline, joining the
--- next line up.  Killed text goes to the kill ring via TextYankPost.
--- Runs inside the window so the current mode is left untouched (modeless rule).
function M.kill_line()
  if in_terminal() then return end
  vim.api.nvim_win_call(0, function()
    local line = vim.api.nvim_get_current_line()
    local col = vim.api.nvim_win_get_cursor(0)[2]
    -- Normal-mode cursor sits ON the last char, so "at end of line" means
    -- there is nothing after the cursor: col >= #line - 1 (empty lines too).
    local at_eol = col >= #line - 1
    if not at_eol then
      -- Delete from cursor to end of line, keeping the newline.
      vim.cmd("normal! d$")
    elseif vim.fn.line(".") < vim.fn.line("$") then
      -- At end of line: `gJ` joins the next line with NO inserted space
      -- (`J` adds one) and removes the newline, so it is killed too.
      vim.cmd("normal! gJ")
    end
  end)
end

--- Yank (paste) the most recent kill-ring entry.  Emacs `yank` (C-y).
--- The unnamed register holds the most recent kill (the ring head); paste it
--- directly, honoring its type (char/line/block).
--- The text C-y should paste, and its register type: system clipboard (+)
--- first, then the unnamed reg. Returns content (list of lines), kind (v/V/block).
local function yank_source()
  local reg = "+"
  local content = vim.fn.getreg(reg, 1, true)
  if not content or #content == 0 or (#content == 1 and content[1] == "") then
    reg = '"'
    content = vim.fn.getreg(reg, 1, true)
  end
  return content, vim.fn.getregtype(reg):sub(1, 1)
end

function M.yank()
  -- Terminal CHAR mode: the paste goes to the SHELL as typed input (chansend),
  -- not into the buffer. The mode does not change.
  if vim.fn.mode() == "t" then
    local job = vim.b.terminal_job_id
    local content = yank_source()
    local text = table.concat(content, "\n")
    if job and #text > 0 then
      vim.api.nvim_chan_send(job, text)
    end
    return
  end
  if in_terminal() then return end
  -- No stopinsert/startinsert: the mode must never change (modeless rule).
  local content, kind = yank_source()
  if content and #content > 0 and not (kind == "v" and content[1] == "") then
    pcall(vim.api.nvim_put, content, kind, true, true)
  end
end

return M
