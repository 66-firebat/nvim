-- =============================================================================
--  snacks_picker_definition.lua — the ONE definition every custom picker uses
-- =============================================================================
--  Every picker opened through `M.open` shares:
--
--    * the split layout (preview left 50%, list right 50% + search bar) — fixed, no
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

-- Fixed split layout: preview on the LEFT (50% width), list on the RIGHT (50%
-- width) with the search bar under the list.  Identical for every picker.
-- The preview's right edge is a vertical divider (`╎`, the config's `vert`
-- fillchar).
local function split_layout()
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
      box = "horizontal",
      { win = "preview", width = 0.5, border = { "", "", "", "╎", "", "", "", "" } },
      {
        box = "vertical",
        {
          win = "list",
          border = { "", "", "", "", "", "", "", "" },
          wo = {
            number = false,
            signcolumn = "no",
            statuscolumn = "%!v:lua.require('config.neural_bookmarks.neural_interface').render()",
          },
        },
        -- Search bar under the list, no border.
        { win = "input", height = 1, border = { "", "", "", "", "", "", "", "" } },
      },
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

  -- Our `<C-d>` binding, merged INTO whatever `win` keys the caller (or a
  -- built-in source) already defines.  Overwriting `win` would silently drop
  -- keys such as git_status' <Tab>/<c-r> or undo's <c-y>.
  local win = vim.deepcopy(spec.win or {})
  win.input = win.input or {}
  win.input.keys = vim.tbl_extend("force", win.input.keys or {}, {
    ["<c-d>"] = {
      function()
        delete(Snacks.picker.get()[1])
      end,
      mode = { "n", "i" },
    },
  })
  win.list = win.list or {}
  win.list.keys = vim.tbl_extend("force", win.list.keys or {}, {
    ["<c-d>"] = function()
      delete(Snacks.picker.get()[1])
    end,
  })

  local opts = vim.tbl_extend("force", {}, spec, {
    delete = nil,
    layout = split_layout(),
    prompt = prompt(spec.title or spec.source or "picker"),
    win = win,
  })

  -- Leave terminal mode BEFORE opening.  Opening from a terminal buffer makes
  -- the picker's input window inherit mode `t`, and Snacks' BufEnter handler
  -- then leaves it in normal mode, so the picker never reaches insert.
  -- `<C-\><C-n>` is applied synchronously here (stopinsert alone only queues
  -- the exit, too late).  Normal and visual origins are untouched.
  if vim.fn.mode() == "t" then
    vim.cmd("stopinsert")
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-\\><C-n>", true, false, true), "nx", false)
  end

  local picker = Snacks.picker.pick(opts)

  -- Insert mode on open, from ANY mode.  Deferred so it runs after Snacks has
  -- focused the input; `i` is queued so it is not dropped mid-settle.
  local function enter_insert()
    if picker and picker.input and picker.input.win and picker.input.win:valid() then
      picker:focus("input")
      vim.cmd("startinsert")
    end
  end
  vim.schedule(enter_insert)

  -- Some sources (the explorer) load their items asynchronously, and the
  -- finished load moves focus to the list after the insert above.  If a
  -- matcher task is still running, re-assert insert once it completes.
  local task = picker and picker.matcher and picker.matcher.task
  if task and task:running() then
    task:on("done", vim.schedule_wrap(enter_insert))
  end

  return picker
end

--- Open a BUILT-IN snacks source (recent, git_status, git_branches, git_log,
--- undo, ...) through the shared definition.  The source keeps its own finder,
--- format, preview, confirm and win keys; the definition adds the shared
--- layout, prompt, insert-on-open and `<C-d>` (INFO unless `extra.delete`).
---@param source string  snacks source name, e.g. "recent" or "git_status"
---@param extra? table   per-call overrides (e.g. `{ all = true }`, `main`)
---@return snacks.Picker
function M.open_source(source, extra)
  local spec = vim.tbl_extend("force", { source = source, title = source }, extra or {})
  return M.open(spec)
end

return M
