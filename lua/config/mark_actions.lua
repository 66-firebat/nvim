-- =============================================================================
--  mark_actions.lua — Emacs mark / region / kill-ring ACTIONS
--
--  Emacs keeps a MARK (a saved buffer position separate from point) and a
--  REGION (the text between point and mark, with an active/inactive state).
--  Neovim has no such thing, but visual mode plus `gv` (reselect last visual)
--  and `o` (swap active end in visual) model it closely:
--
--    * setting the mark    -> enter visual mode at point   (C-SPC)
--    * deactivated mark    -> push mark, stay out of visual (C-SPC C-SPC)
--    * cancelling          -> leave visual mode            (C-g)
--    * exchange point/mark -> `o` in visual (swap ends)    (C-x C-x)
--
--  Because our Emacs chords are active in EVERY mode (EMACS_MODES), the user
--  can keep moving inside the visual selection with the normal Emacs motion
--  chords (`C-f`, `C-n`, `M-f`, ...) — the selection grows/shrinks with them.
--
--  RING STORAGE + NAVIGATION lives in `mark_ring_actions.lua` (two pointer
--  rings: per-buffer local + global).  This module only holds the ACTIONS and
--  delegates ring work there.  Bindings live in keymaps.lua.
-- =============================================================================

local mark_ring = require("config.mark_ring_actions")

local M = {}

-- Emacs `set-mark-command-repeat-pop`: after a `C-u C-SPC`, a following plain
-- `C-SPC` continues walking the ring.  We track that here and guard it with
-- vim.on_key so any other keypress disarms it (Emacs's last-command guard).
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
    if key ~= "<C-SPC>" then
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
--  §2  Set / cancel mark (Emacs C-SPC, C-SPC C-SPC, C-g)
-- =============================================================================

--- Set the mark and activate the region: push to the local + global rings and
--- enter charwise visual mode at point.  Emacs `set-mark-command` (C-SPC).
function M.set_mark()
  -- Repeat-pop: a `C-SPC` immediately after a `C-u C-SPC` continues walking.
  if M._consume_repeat_pop() then
    return M.jump_to_previous_mark()
  end
  -- Record the position in both rings before activating.
  mark_ring.local_push()
  mark_ring.global_push()
  -- Leave insert and enter charwise visual (the active region).
  vim.cmd("stopinsert")
  if not in_visual() then
    vim.cmd("normal! v")
  end
end

--- Set the mark WITHOUT activating the region.  Emacs `C-SPC C-SPC`: push the
--- mark to the rings but do NOT highlight.
function M.set_deactivated_mark()
  mark_ring.local_push()
  mark_ring.global_push()
  if in_visual() then
    vim.cmd("normal! \27")
  end
  vim.cmd("startinsert")
end

--- Cancel the selection / deactivate the mark.  Emacs `keyboard-quit` (C-g).
function M.deactivate_mark()
  if in_visual() then
    vim.cmd("normal! \27")
  end
  vim.cmd("startinsert")
end

-- =============================================================================
--  §3  Exchange point and mark (Emacs C-x C-x)
-- =============================================================================

--- Exchange point and mark.  Emacs `exchange-point-and-mark` (C-x C-x).
function M.exchange_point_and_mark()
  if in_visual() then
    vim.cmd("normal! o") -- swap the two ends
  else
    vim.cmd("normal! gv") -- reselect last visual (the mark)
  end
end

-- =============================================================================
--  §4  Mark ring navigation (Emacs C-u C-SPC, C-x C-SPC)
-- =============================================================================

--- Walk the LOCAL mark ring back one step.  Emacs `C-u C-SPC`: pops the
--- buffer's mark ring and jumps WITHOUT highlighting.  Arms repeat-pop so an
--- immediately-following `C-SPC` continues the walk.
function M.jump_to_previous_mark()
  if in_visual() then
    vim.cmd("normal! \27")
  end
  local entry = mark_ring.local_jump_previous()
  if not entry then
    vim.notify("mark ring is empty", vim.log.levels.INFO)
    return
  end
  vim.cmd("stopinsert")
  M._arm_repeat_pop()
end

--- Walk the GLOBAL mark ring back one step across buffers.  Emacs
--- `C-x C-SPC` (`pop-global-mark`).
function M.jump_to_previous_global_mark()
  if in_visual() then
    vim.cmd("normal! \27")
  end
  local entry = mark_ring.global_jump_previous()
  if not entry then
    vim.notify("global mark ring is empty", vim.log.levels.INFO)
    return
  end
  vim.cmd("stopinsert")
  M._arm_repeat_pop()
end

-- =============================================================================
--  §5  Kill ring (Emacs C-w kill-region, M-w kill-ring-save, C-y yank)
--
--  yanky.nvim hooks TextYankPost and auto-pushes every yank to its ring, so
--  these functions only need to yank/delete text; the ring fills itself.
--  All three operate on the VISUAL selection (the active mark).
-- =============================================================================

--- Kill (cut) the active region: yank to the kill ring AND delete it.
--- Emacs `kill-region` (C-w).
function M.kill_region()
  if in_visual() then
    vim.cmd("normal! d") -- yanks (TextYankPost -> ring) + deletes
  else
    vim.cmd("normal! db") -- no region: kill previous word
  end
  vim.cmd("startinsert")
end

--- Save the active region to the kill ring WITHOUT deleting it.
--- Emacs `kill-ring-save` (M-w).
function M.kill_ring_save()
  if in_visual() then
    vim.cmd("normal! y")
    vim.cmd("normal! \27")
  else
    vim.cmd("normal! yb")
  end
  vim.cmd("startinsert")
end

--- Yank (paste) the most recent kill-ring entry.  Emacs `yank` (C-y).
--- The unnamed register always holds the most recent kill (the ring head); we
--- paste it directly, honoring its type (char/line/block).
function M.yank()
  vim.cmd("stopinsert")
  local content = vim.fn.getreg('"', 1, true)
  local regtype = vim.fn.getregtype('"')
  local kind = regtype:sub(1, 1)
  if content and #content > 0 and not (kind == "v" and content[1] == "") then
    pcall(vim.api.nvim_put, content, kind, true, true)
  end
  vim.cmd("startinsert")
end

return M
