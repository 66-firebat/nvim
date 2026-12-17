-- =============================================================================
--  snacks_picker_definition.lua — the ONE definition every custom picker uses
-- =============================================================================
--  Every picker opened through `M.open` shares:
--
--    * the stacked layout (preview on top, list, search bar last) — fixed, no
--      caller may override it;
--    * insert mode on open, from ANY mode (set explicitly, not left to Snacks);
--    * `<C-d>` as the ONLY delete key (`dd` is never bound).  A picker that
--      supplies `delete` gets it; a picker that does not gets an INFO notify
--      with the exact text below.  Every picker MUST have one or the other.
--
--  A caller supplies only what is genuinely its own: finder, format, confirm,
--  its own actions, and optionally `delete`.
-- =============================================================================

local M = {}

-- Exact text required when a picker has no delete.
M.NO_DELETE_MSG = "<C-d> unmapped for this picker"

local DELETE_ACTION = "delete_selected"

-- Fixed stacked layout: preview (top 50%), list (bottom 50%), search bar last.
-- Full height, row 1 (row 0 is the tabline).  Identical for every picker.
local function stacked_layout()
  return {
    reverse = false,
    preview = true,
    layout = {
      backdrop = false,
      relative = "editor",
      width = 0,
      -- Full editor height from row 0 (no tabline/winbar margin), matching the
      -- approved global picker layout in lua/plugins/snacks.lua.
      height = function()
        return vim.o.lines
      end,
      row = 0,
      col = 0,
      border = "none",
      box = "vertical",
      { win = "preview", height = 0.5, border = { "", "-", "", "", "", "", "", "" } },
      {
        win = "list",
        border = { "", "-", "", "", "", "", "", "" },
        wo = {
          number = false,
          signcolumn = "no",
          statuscolumn = "%!v:lua.require('config.neural_bookmarks.neural_interface').render()",
        },
      },
      -- Search bar: no top dashed line (matches the approved global layout).
      { win = "input", height = 1, border = { "", "", "", "", "", "", "", "" } },
    },
  }
end

--- Search-bar prompt, the same template snacks.lua uses for every picker.
local function prompt(label)
  return "%#PickerPrompt# 󰣕 %#PickerPromptStartCap# %#PickerPromptLabel#" .. label .. "%#PickerPromptEndCap#█ : %*"
end

--- Default `<C-d>` body: a picker with no real delete just notifies.  Every
--- consumer that has a real delete overrides this by passing `delete`.
function M.default_delete(_picker)
  vim.notify(M.NO_DELETE_MSG, vim.log.levels.INFO)
end

--- Open a picker from the shared definition.
---@param spec table  caller-owned fields (`title`, `source`, `finder`, `format`,
---                   `confirm`, `items`, `transform`, ...), plus optionally
---                   `delete = function(picker)` to override the default body.
---@return snacks.Picker
function M.open(spec)
  spec = spec or {}
  local Snacks = require("snacks")

  -- `<C-d>` body: the caller's `delete`, or the shared INFO notify.
  local delete = spec.delete or M.default_delete

  local opts = vim.tbl_extend("force", {}, spec, {
    delete = nil,
    layout = stacked_layout(),
    prompt = prompt(spec.title or spec.source or "picker"),
    win = {
      input = {
        keys = {
          ["<c-d>"] = {
            function()
              delete(Snacks.picker.get()[1])
            end,
            mode = { "n", "i" },
          },
        },
      },
      list = {
        keys = {
          ["<c-d>"] = function()
            delete(Snacks.picker.get()[1])
          end,
        },
      },
    },
  })

  local picker = Snacks.picker.pick(opts)

  -- Insert mode on open, from ANY mode.  Deferred so it runs after Snacks has
  -- focused the input; `i` is queued so it is not dropped mid-settle.
  vim.schedule(function()
    if picker and picker.input and picker.input.win and picker.input.win:valid() then
      picker:focus("input")
      vim.cmd("startinsert")
    end
  end)

  return picker
end

return M
