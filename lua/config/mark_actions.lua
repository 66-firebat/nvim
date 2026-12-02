-- =============================================================================
--  mark_actions.lua — Emacs mark / region / kill-ring support
--
--  Emacs keeps a MARK (a saved buffer position separate from point) and a
--  REGION (the text between point and mark, with an active/inactive state).
--  Neovim has no such thing, but visual mode plus `gv` (reselect last visual)
--  and `o` (swap active end in visual) model it closely:
--
--    * setting the mark  -> enter visual mode at point   (C-SPC)
--    * cancelling        -> leave visual mode            (C-g)
--    * exchange point/mark -> `o` in visual (swap ends)  (C-x C-x)
--    * reselect          -> `gv`                          (C-x C-x when inactive)
--
--  Because our Emacs chords are active in EVERY mode (EMACS_MODES), the user
--  can keep moving inside the visual selection with the normal Emacs motion
--  chords (`C-f`, `C-n`, `M-f`, ...) — the selection grows/shrinks with them.
--
--  The MARK RING is a per-buffer history of mark positions, plus a GLOBAL ring
--  across buffers, mirroring Emacs `mark-ring` / `global-mark-ring`.
--
--  NOTE: This module holds FUNCTIONS ONLY. Bindings live in keymaps.lua.
-- =============================================================================

local M = {}

-- =============================================================================
--  §1  Mark ring state
-- =============================================================================

-- Per-buffer mark ring: { [bufnr] = { {lnum, col}, {lnum, col}, ... } }.
-- Most-recent mark is at the END of the list (like Emacs, where (car mark-ring)
-- is the most recent; we push_back and pop from the end).
local mark_ring = {}

-- Global mark ring across buffers: { {bufnr, lnum, col}, ... }.
local global_mark_ring = {}

-- Maximum ring lengths (Emacs defaults: mark-ring-max = 16,
-- global-mark-ring-max = 16).
local MARK_RING_MAX = 16
local GLOBAL_MARK_RING_MAX = 16

--- Trim a ring list to its max length, dropping the OLDEST (front) entries.
local function trim(list, max)
  while #list > max do
    table.remove(list, 1)
  end
end

--- Push the current cursor position onto the current buffer's mark ring.
--- Emacs: pushes the OLD mark onto the ring when a new mark is set.
function M.push_mark()
  local buf = vim.api.nvim_get_current_buf()
  local pos = vim.api.nvim_win_get_cursor(0) -- {lnum, col}
  mark_ring[buf] = mark_ring[buf] or {}
  table.insert(mark_ring[buf], { pos[1], pos[2] })
  trim(mark_ring[buf], MARK_RING_MAX)

  -- Also record it in the GLOBAL ring so `C-x C-SPC` can cross buffers.
  table.insert(global_mark_ring, { buf, pos[1], pos[2] })
  trim(global_mark_ring, GLOBAL_MARK_RING_MAX)
end

--- Return the current buffer's mark ring (most-recent at the end).
function M.get_mark_ring()
  local buf = vim.api.nvim_get_current_buf()
  return mark_ring[buf] or {}
end

--- Return the global mark ring (most-recent at the end).
function M.get_global_mark_ring()
  return global_mark_ring
end

-- =============================================================================
--  §2  Set / cancel mark (Emacs C-SPC, C-g)
-- =============================================================================

--- Set the mark: enter charwise visual mode at point, and push the position
--- onto the mark ring.  Emacs `set-mark-command` (C-SPC).
---
--- Entering visual mode is the nvim analogue of an ACTIVE region.  Because all
--- Emacs chords are bound in every mode, motions continue to work and extend
--- the selection.
function M.set_mark()
  -- Emacs `set-mark-command-repeat-pop`: if the previous command was a
  -- `C-u C-SPC` / `C-x C-SPC` pop, a following `C-SPC` continues walking the
  -- ring instead of setting a fresh mark.
  if M._consume_repeat_pop() then
    return M.jump_to_previous_mark()
  end
  -- Push the mark before activating, so the ring records where we started.
  M.push_mark()
  -- Leave insert (modeless start) and enter charwise visual.
  vim.cmd("stopinsert")
  -- `v` enters charwise visual at the current cursor.  If already in visual,
  -- re-entering would toggle it off, so only enter when NOT already visual.
  local mode = vim.fn.mode()
  if mode ~= "v" and mode ~= "V" and mode ~= "\22" then
    vim.cmd("normal! v")
  end
end

--- Set the mark WITHOUT activating the region.  Emacs `C-SPC C-SPC`
--- (`set-mark-command` with a prefix: pushes point to the mark ring but does
--- NOT highlight).  Stores the mark position for exchange/region use, but
--- leaves the user in insert mode with no visual selection.
function M.set_deactivated_mark()
  -- Record the current position as the mark (and push it to the rings), but do
  -- NOT enter visual mode.
  M.push_mark()
  -- Leave any active selection, returning to insert (modeless).
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" or mode == "\22" then
    vim.cmd("normal! \27")
  end
  vim.cmd("startinsert")
end

--- Cancel the selection / deactivate the mark.  Emacs `keyboard-quit` (C-g).
function M.deactivate_mark()
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" or mode == "\22" then
    vim.cmd("normal! \27") -- leave visual
  end
  -- Return to insert mode (modeless contract).
  vim.cmd("startinsert")
end

-- =============================================================================
--  §3  Exchange point and mark (Emacs C-x C-x)
-- =============================================================================

--- Exchange point and mark.  Emacs `exchange-point-and-mark` (C-x C-x).
---
--- In visual mode, `o` swaps the active end; leaving and re-entering via `gv`
--- preserves the selection.  When NOT in visual mode, `gv` re-enters the last
--- selection (the "mark"), so the cursor lands on the other end.
function M.exchange_point_and_mark()
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" or mode == "\22" then
    -- Active region: swap the two ends.
    vim.cmd("normal! o")
  else
    -- Inactive: reselect the last visual (the mark) — gv lands on the far end.
    vim.cmd("normal! gv")
  end
end

-- =============================================================================
--  §4  Mark ring navigation (Emacs C-u C-SPC, C-x C-SPC)
-- =============================================================================

-- Emacs `set-mark-command-repeat-pop`: after a `C-u C-SPC`, repeated plain
-- `C-SPC` continues walking back through the mark ring.  We track that here.
local repeat_pop_active = false

-- Ensure the repeat-pop flag only survives to the IMMEDIATELY following
-- `C-SPC`.  Any other keypress clears it (Emacs's last-command guard).  We use
-- vim.on_key, whose `mapped` arg decodes (via keytrans) to the mapping lhs.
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
    -- Keep the flag only for a following C-SPC (continue the walk).
    if key ~= "<C-SPC>" then
      repeat_pop_active = false
    end
  end)
end

--- Mark a `C-u C-SPC` / `C-x C-SPC` as the last action, enabling repeat-pop so
--- the NEXT `C-SPC` continues popping instead of setting a new mark.
function M._arm_repeat_pop()
  install_repeat_pop_guard()
  repeat_pop_active = true
end

--- Consume the repeat-pop flag.  Returns true if this `C-SPC` should continue
--- the ring walk (and resets the flag so it only applies to the immediate next
--- `C-SPC`).  `set_mark` calls this at its start.
function M._consume_repeat_pop()
  local was = repeat_pop_active
  repeat_pop_active = false
  return was
end

--- Jump to the previous (older) mark in the current buffer's mark ring.
--- Emacs `set-mark-command` with a raw prefix arg / `C-u C-SPC`:
---   * pops the buffer's mark ring and moves point to the popped position
---   * does NOT highlight the region (pure navigation, region inactive)
---   * rotates the ring so the next pop steps further back
---   * arms repeat-pop so a following `C-SPC` continues the walk
function M.jump_to_previous_mark()
  local buf = vim.api.nvim_get_current_buf()
  local ring = mark_ring[buf]
  if not ring or #ring == 0 then
    vim.notify("mark ring is empty", vim.log.levels.INFO)
    return
  end
  -- Leave any active selection first (result must be an inactive region).
  local mode = vim.fn.mode()
  if mode == "v" or mode == "V" or mode == "\22" then
    vim.cmd("normal! \27")
  end
  -- Pop the most recent (older) mark and jump to it.  To make repeated pops
  -- walk monotonically BACKWARD (like Emacs), push the position we are leaving
  -- onto the FRONT (oldest end) of the ring, so the next pop returns the next
  -- older mark rather than bouncing back here.
  local here = vim.api.nvim_win_get_cursor(0)
  local target = table.remove(ring) -- pop newest
  if target then
    table.insert(ring, 1, { here[1], here[2] }) -- push current to oldest end
    trim(ring, MARK_RING_MAX)
    vim.cmd("stopinsert")
    vim.api.nvim_win_set_cursor(0, target)
  end
  -- Arm repeat-pop so an immediate `C-SPC` walks further back.
  M._arm_repeat_pop()
end

--- Jump to the previous mark in the GLOBAL mark ring (across buffers).
--- Emacs `global-mark-ring` / `pop-global-mark` (C-x C-SPC).
function M.jump_to_previous_global_mark()
  if #global_mark_ring == 0 then
    vim.notify("global mark ring is empty", vim.log.levels.INFO)
    return
  end
  -- Push the position we are LEAVING onto the FRONT (oldest end) of the global
  -- ring, so repeated `C-x C-SPC` walks monotonically backward across buffers
  -- instead of bouncing between the same two entries.
  local buf = vim.api.nvim_get_current_buf()
  local pos = vim.api.nvim_win_get_cursor(0)
  table.insert(global_mark_ring, 1, { buf, pos[1], pos[2] })
  trim(global_mark_ring, GLOBAL_MARK_RING_MAX)

  -- Pop until we find a mark in a DIFFERENT buffer (Emacs skips the current
  -- buffer) or the ring is exhausted.
  local target
  while #global_mark_ring > 0 do
    target = table.remove(global_mark_ring)
    if target and target[1] ~= buf then
      break
    end
    target = nil
  end
  if not target then
    return
  end
  local tbuf, lnum, col = target[1], target[2], target[3]
  if vim.api.nvim_buf_is_valid(tbuf) then
    vim.api.nvim_set_current_buf(tbuf)
    vim.cmd("stopinsert")
    vim.api.nvim_win_set_cursor(0, { lnum, col })
  end
  -- Arm repeat-pop so a following `C-SPC` continues walking.
  M._arm_repeat_pop()
end

-- =============================================================================
--  §5  Kill ring (Emacs C-w kill-region, M-w kill-ring-save, C-y yank)
--
--  yanky.nvim hooks TextYankPost and auto-pushes every yank to its ring, so
--  these functions only need to yank/delete text; the ring fills itself.
--  All three work from VISUAL mode (the "active mark" is a visual selection).
--  Because Emacs chords are active in every mode, the selection is extended
--  with the normal Emacs motion chords before these fire.
-- =============================================================================

--- True when currently in a visual selection.
local function in_visual()
  local m = vim.fn.mode()
  return m == "v" or m == "V" or m == "\22"
end

--- Kill (cut) the active region: yank to the kill ring AND delete it.
--- Emacs `kill-region` (C-w).  Emacs always kills from point to mark, so this
--- operates on the visual selection.  If NO selection is active, fall back to
--- killing the word before point (Emacs would error, but this is more useful in
--- an insert-first nvim).
function M.kill_region()
  if in_visual() then
    -- `d` in visual mode: yanks to register (TextYankPost -> yanky ring) + deletes.
    vim.cmd("normal! d")
  else
    -- No active region: kill the previous word (Emacs `backward-kill-word` is
    -- normally M-DEL, but a bare C-w with no mark is otherwise a no-op).
    vim.cmd("normal! db")
  end
  -- Return to insert mode (modeless contract).
  vim.cmd("startinsert")
end

--- Save the active region to the kill ring WITHOUT deleting it.
--- Emacs `kill-ring-save` (M-w).  Copies the visual selection.
function M.kill_ring_save()
  if in_visual() then
    vim.cmd("normal! y")
    -- Leave visual after copying, returning to insert (Emacs keeps point put).
    vim.cmd("normal! \27")
  else
    -- No active region: copy the previous word as a convenience.
    vim.cmd("normal! yb")
  end
  vim.cmd("startinsert")
end

--- Yank (paste) the most recent kill-ring entry.  Emacs `yank` (C-y).
---
--- The unnamed register always holds the most recent kill/yank (Emacs's kill
--- ring *head*), so we paste it directly. This is reliable and does not depend
--- on yanky being set up; yanky still maintains the deeper ring history (used
--- later for cycling). Type (char/line/block) is honored.
function M.yank()
  vim.cmd("stopinsert")
  local content = vim.fn.getreg('"', 1, true) -- list of lines
  local regtype = vim.fn.getregtype('"')
  local kind = regtype:sub(1, 1) -- 'v' char, 'V' line, 0x16 block
  if content and #content > 0 and not (kind == "v" and content[1] == "") then
    pcall(vim.api.nvim_put, content, kind, true, true)
  end
  vim.cmd("startinsert")
end

return M
