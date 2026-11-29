-- =============================================================================
--  toggles.lua — picker-based feature toggle menu
--
--  `<leader>t` opens a snacks picker that lists every registered
--  `Snacks.toggle` (registered in lua/plugins/snacks.lua's init).  Each row
--  shows a state icon plus an `Enable <Name>` / `Disable <Name>` label;
--  confirming a row flips that feature and the picker refreshes IN PLACE, so
--  you can toggle several without reopening it.
--
--  Icons (Nerd Font):
--    U+F10C  empty circle  -> feature OFF  -> row reads "Enable  <Name>"
--    U+F111  filled circle -> feature ON   -> row reads "Disable <Name>"
-- =============================================================================

local M = {}

-- Explicit UTF-8 byte escapes for the two circle glyphs, so the file's
-- encoding can never mangle them.
local ICON_OFF = "\239\132\140" -- U+F10C  (circle outline)
local ICON_ON = "\239\132\145" -- U+F111  (circle filled)

--- All registered toggles, sorted alphabetically by display name.
---@return snacks.toggle.Class[]
local function registered()
  local out = {}
  for _, toggle in pairs(Snacks.toggle.toggles or {}) do
    out[#out + 1] = toggle
  end
  table.sort(out, function(a, b)
    return (a.opts.name or "") < (b.opts.name or "")
  end)
  return out
end

--- Build one picker item for a toggle, capturing its CURRENT state.
---@param toggle snacks.toggle.Class
---@return table
local function make_item(toggle)
  local on = toggle:get()
  local label = (on and "Disable " or "Enable ") .. (toggle.opts.name or "?")
  return {
    toggle = toggle,
    on = on,
    -- `text` is what the fuzzy matcher searches against (readable label only).
    text = label,
    -- `display` is what actually gets rendered (icon + label).
    display = (on and ICON_ON or ICON_OFF) .. " " .. label,
  }
end

--- Open the toggle picker.  The finder is re-run on `picker:refresh()`, so it
--- recomputes every toggle's state and the row you just flipped updates.
function M.open()
  Snacks.picker.pick({
    title = "Toggles",
    preview = "none",
    format = function(it)
      return { { it.display } }
    end,
    finder = function()
      local items = {}
      for _, toggle in ipairs(registered()) do
        items[#items + 1] = make_item(toggle)
      end
      return items
    end,
    confirm = function(picker, it)
      if it and it.toggle then
        it.toggle:toggle() -- also fires the usual "Enabled/Disabled X" notify
        picker:refresh() -- re-run finder -> updated icons/labels, in place
      end
    end,
  })
end

return M
