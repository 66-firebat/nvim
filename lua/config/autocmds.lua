local api = vim.api

local opt = vim.opt
local cmd = vim.cmd
local api = vim.api
local nvim_create_autocmd = api.nvim_create_autocmd
local nvim_set_hl = api.nvim_set_hl

-- don't auto comment new line
api.nvim_create_autocmd("BufEnter", { command = [[set formatoptions-=cro]] })

-- wrap words "softly" (no carriage return) in mail buffer
api.nvim_create_autocmd("Filetype", {
  pattern = "mail",
  callback = function()
    vim.opt.textwidth = 0
    vim.opt.wrapmargin = 0
    vim.opt.wrap = true
    vim.opt.linebreak = true
    vim.opt.columns = 80
    vim.opt.colorcolumn = "80"
  end,
})

-- Highlight on yank
api.nvim_create_autocmd("TextYankPost", {
  callback = function()
    vim.highlight.on_yank()
  end,
})

-- go to last loc when opening a buffer
-- this mean that when you open a file, you will be at the last position
api.nvim_create_autocmd("BufReadPost", {
  callback = function()
    local mark = vim.api.nvim_buf_get_mark(0, '"')
    local lcount = vim.api.nvim_buf_line_count(0)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- auto close brackets
api.nvim_create_autocmd("FileType", { pattern = "man", command = [[nnoremap <buffer><silent> q :quit<CR>]] })

-- show cursor line only in active window
local cursorGrp = api.nvim_create_augroup("CursorLine", { clear = true })
api.nvim_create_autocmd({ "InsertLeave", "WinEnter" }, {
  pattern = "*",
  command = "set cursorline",
  group = cursorGrp,
})
api.nvim_create_autocmd(
  { "InsertEnter", "WinLeave" },
  { pattern = "*", command = "set nocursorline", group = cursorGrp }
)

-- Enable spell checking for certain file types
api.nvim_create_autocmd(
  { "BufRead", "BufNewFile" },
  -- { pattern = { "*.txt", "*.md", "*.tex" }, command = [[setlocal spell<cr> setlocal spelllang=en,de<cr>]] }
  {
    pattern = { "*.txt", "*.md", "*.tex" },
    callback = function()
      -- Use *local* options so spelling only affects this buffer.  Setting
      -- `vim.opt.spell` (global) leaked spelling into every buffer.
      vim.opt_local.spell = true
      vim.opt_local.spelllang = "en"
    end,
  }
)

-- vim.api.nvim_create_autocmd("ColorScheme", {
--   callback = function()
--     vim.api.nvim_set_hl(0, "FloatBorder", { link = "Normal" })
--     vim.api.nvim_set_hl(0, "LspInfoBorder", { link = "Normal" })
--     vim.api.nvim_set_hl(0, "NormalFloat", { link = "Normal" })
--   end,
-- })

-- close some filetypes with <q>
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("close_with_q", { clear = true }),
  pattern = {
    "PlenaryTestPopup",
    "help",
    "lspinfo",
    "man",
    "notify",
    "qf",
    "spectre_panel",
    "startuptime",
    "tsplayground",
    "neotest-output",
    "checkhealth",
    "neotest-summary",
    "neotest-output-panel",
  },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = event.buf, silent = true })
  end,
})

-- resize neovim split when terminal is resized
-- REMOVED: `autocmd VimResized * wincmd =` — auto-equalizing every split on
-- resize shrank the terminal split while a TUI program (e.g. the pi coding
-- agent) was mid-stream, so the program wrapped to a stale narrower width.
-- Nvim already propagates the new size to terminal ptys via SIGWINCH; forcing
-- `wincmd =` on top of that fought the intended layout.

-- fix terraform and hcl comment string
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("FixTerraformCommentString", { clear = true }),
  callback = function(ev)
    vim.bo[ev.buf].commentstring = "# %s"
  end,
  pattern = { "terraform", "hcl" },
})

vim.api.nvim_create_autocmd("LspAttach", {
  group = vim.api.nvim_create_augroup('lsp-attach', { clear = true }),
  callback = function(event)
    local map = function(keys, func, desc)
      vim.keymap.set("n", keys, func, { buffer = event.buf, desc = "LSP: " .. desc })
    end


    map("gl", vim.diagnostic.open_float, "Open Diagnostic Float")
    map("K", vim.lsp.buf.hover, "Hover Documentation")
    map("gs", vim.lsp.buf.signature_help, "Signature Documentation")
    map("gD", vim.lsp.buf.declaration, "Goto Declaration")

    map("<leader>v", "<cmd>vsplit | lua vim.lsp.buf.definition()<cr>", "Goto Definition in Vertical Split")

    local wk = require("which-key")
    wk.add({
      { "<leader>la", vim.lsp.buf.code_action,                           desc = "Code Action" },
      { "<leader>lA", vim.lsp.buf.range_code_action,                     desc = "Range Code Actions" },
      { "<leader>ls", vim.lsp.buf.signature_help,                        desc = "Display Signature Information" },
      { "<leader>lr", vim.lsp.buf.rename,                                desc = "Rename all references" },
      { "<leader>lf", vim.lsp.buf.format,                                desc = "Format" },
      { "<leader>lc", require("config.utils").copyFilePathAndLineNumber, desc = "Copy File Path and Line Number" },
      { "<leader>Wa", vim.lsp.buf.add_workspace_folder,                  desc = "Workspace Add Folder" },
      { "<leader>Wr", vim.lsp.buf.remove_workspace_folder,               desc = "Workspace Remove Folder" },
      {
        "<leader>Wl",
        function()
          print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
        end,
        desc = "Workspace List Folders",
      },
    })

    local function client_supports_method(client, method, bufnr)
      if vim.fn.has 'nvim-0.11' == 1 then
        return client:supports_method(method, bufnr)
      else
        return client.supports_method(method, { bufnr = bufnr })
      end
    end

    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client_supports_method(client, vim.lsp.protocol.Methods.textDocument_documentHighlight, event.buf) then
      local highlight_augroup = vim.api.nvim_create_augroup('lsp-highlight', { clear = false })
      vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        buffer = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.document_highlight,
      })

      vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
        buffer = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.clear_references,
      })

      vim.api.nvim_create_autocmd('LspDetach', {
        group = vim.api.nvim_create_augroup('lsp-detach', { clear = true }),
        callback = function(event2)
          vim.lsp.buf.clear_references()
          vim.api.nvim_clear_autocmds { group = 'lsp-highlight', buffer = event2.buf }
        end,
      })
    end
  end,

})

vim.api.nvim_create_autocmd("FileType", {
  callback = function()
    pcall(vim.treesitter.start)
  end,
})


-- Removed: a TermClose autocmd here tried to switch to the alternate buffer
-- and delete the broot terminal buffer, but it interfered with normal buffer
-- navigation (the `buffer #` + `bd!` chain could switch away from the user's
-- file).  Broot/terminal lifecycle is now handled in config/terminal_autocmds.lua.


nvim_create_autocmd = api.nvim_create_autocmd

nvim_create_autocmd("InsertEnter", {
  callback = function()
    opt.listchars.trail = nil
    nvim_set_hl(0, "TrailingWhitespace", { link = "Whitespace" })
  end
})

nvim_create_autocmd("InsertLeave", {
  callback = function()
    nvim_set_hl(0, "TrailingWhitespace", { link = "Error" })
  end
})

-- Optional: For new empty buffers, you might want to switch back to the global CWD
-- or the home directory. The use of 'lcd' means the window keeps its CWD 
-- even when switching to a new *empty* buffer (which has no name/path).
-- This command will revert the window's CWD to the global CWD if it's an unlisted,
-- unnamed buffer (like a new, unsaved buffer).
vim.api.nvim_create_autocmd("BufEnter", {
  pattern = { "" }, -- Matches unnamed buffers
  callback = function()
    -- Only do this if the buffer has no name and is not a terminal
    if vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) == "" then
      vim.cmd("lcd " .. vim.fn.getcwd(-1, -1)) -- Revert to global CWD
    end
  end,
})



-- Removed: a BufLeave autocmd here did `vim.cmd("bd!")` with no buffer
-- argument, which deleted the CURRENT buffer (the user's file) instead of the
-- broot terminal whenever focus left it.  We no longer auto-close broot/terminal
-- buffers on exit — quitting broot explicitly is handled by broot itself.

-- Removed: a TermClose autocmd here did `vim.cmd("bd!")` with no buffer arg
-- (same bug).  Terminal buffers close when their process exits naturally (see
-- config/terminal_autocmds.lua).


-- vim.api.nvim_create_autocmd("BufReadPre", {
--   -- Target all .tex files in any directory
--   pattern = "*.tex",
--   -- This autocommand is for the entire project
--   group = vim.api.nvim_create_augroup("VimTeXProject", { clear = true }),
--   callback = function(opts)
--     -- opts.file contains the full path of the file that is about to be read.
--     -- We are assuming that every .tex file read in the project should use 
--     -- 'main.tex' in the same directory as the currently opened file as the main file.
--     
--     -- 1. Get the directory of the file being opened (opts.file)
--     local dir = vim.fn.fnamemodify(opts.file, ":h")
--     
--     -- 2. Construct the full path to the main file
--     local main_file_path = dir .. "/main.tex"
--     
--     -- 3. Set the buffer-local variable for the current buffer
--     vim.b.vimtex_main = main_file_path
--     
--     -- Optional: Echo for confirmation
--     -- vim.api.nvim_echo({{ "Set b:vimtex_main to: " .. vim.b.vimtex_main, "Normal" }}, false, {})
--   end,
-- })




-- Set the working directory to the current buffer's file path on switch, 
-- but only for file buffers (not terminal or scratch buffers)
-- vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
--   group = "ChangeCWD",
--   callback = function()
--     local buffer_name = vim.api.nvim_buf_get_name(0)
--
--     -- Check if the buffer is a file buffer (has a path and is not a terminal buffer)
--     -- 'term://' is the filetype for Neovim's built-in terminal
--     -- 'buftype' being 'terminal' is another check for terminal buffers
--     -- The checks ensure it's a regular file buffer with a name
--     if buffer_name ~= "" and vim.bo.buftype ~= "terminal" then
--       -- Get the directory of the current buffer's file
--       -- %:p:h expands to the full path of the file, then removes the file name (head)
--       local dir = vim.fn.fnamemodify(buffer_name, ":h")
--       
--       -- Use :lcd (local change directory) to change the directory for the current window only
--       if dir ~= "" then
--         vim.cmd("lcd " .. dir)
--       end
--     end
--   end,
-- })






-- -- Define an Autocmd Group to keep things tidy
-- local augroup = vim.api.nvim_create_augroup("MyPostLoadGroup", { clear = true })
--
-- -- Create the autocmd for the VimEnter event
-- vim.api.nvim_create_autocmd("VimEnter", {
--   group = augroup,
--   callback = function()
--     if buffer_name ~= "" and buftype ~= "terminal" then
--       vim.cmd("let &statuscolumn=' %C%l%= %#StatusColumnBorder#▍%s'")
--       -- Example: Print a message
--       print("All plugins loaded. Running post-load script!")
--
--     end
--   end,
-- })
--



-- Terminal styling (filetype/signcolumn/statuscolumn sync) and the disabled
-- sign-column-hiding TermOpen autocmd now live in
-- config/terminal_autocmds.lua.


-- Changes the directory of the path to the current buffer's directory, and also reset the status columns
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
  callback = function()
    local bufnr = vim.api.nvim_get_current_buf()
    local buffer_name = vim.api.nvim_buf_get_name(bufnr)
    local buftype = vim.api.nvim_get_option_value("buftype", { buf = bufnr })
    -- Get the filetype of the current buffer
    local filetype = vim.api.nvim_get_option_value("filetype", { buf = bufnr })

    -- 1. Exclude buffers from oil.nvim (filetype == 'oil')
    if filetype == 'oil' then
      return
    end

    -- 2. Check if the buffer is a file buffer (has a path and is not a terminal buffer)
    if buffer_name ~= "" and buftype ~= "terminal" then
      -- Get the directory of the current buffer's file
      -- %:p:h expands to the full path of the file, then removes the file name (head)
      local dir = vim.fn.fnamemodify(buffer_name, ":h")

      -- Use :lcd (local change directory) to change the directory for the current window only
      if dir ~= "" then
        -- You may want to check if the directory is different from the current local directory 
        -- before executing the command to avoid unnecessary operations.
        -- vim.cmd("lcd " .. dir)
        -- Safer command execution:
        pcall(vim.cmd, "lcd " .. dir)
      end

      -- reformats the line column when entering a text buffer from a terminal buffer
      -- vim.cmd("let &statuscolumn=' %s%C%l%= %#StatusColumnBorder#▍'")
      -- vim.o.statuscolumn = '%= %{%v:lnum %} %#StatusColumnBorder#▍%s'
      -- set the line number colors each time upon entering a text buffer
      -- vim.cmd('lua require("statuscol").setup()')
      -- vim.api.nvim_set_hl(0, 'LineNr', { fg = '#2b2b2b', bg = '#80401a' })
      -- vim.api.nvim_set_hl(0, 'CursorLine', { fg = 'none', bg = '#2b2b2b'})
      -- vim.api.nvim_set_hl(0, 'CursorLineNr', { fg = '#2b2b2b', bg = '#ff6000' })
      -- vim.o.statuscolumn = "%!v:lua.require('bars.statuscolumn').render()";
    end
  end,
})

-- open help in vertical split
vim.api.nvim_create_autocmd("FileType", {
  pattern = {"help", "qf"},
  command = "wincmd L",
})




-- -- Create a dedicated augroup for easy management.
-- local qf_suppress_group = vim.api.nvim_create_augroup("SuppressQuickfix", { clear = true })
--
-- vim.api.nvim_create_autocmd("BufAdd", {
--   group = qf_suppress_group,
--   pattern = "*",
--   desc = "Immediately delete quickfix buffers upon creation.",
--   callback = function(args)
--     -- We use vim.schedule to run this check *after* the buffer has been fully initialized.
--     -- At the exact moment of BufAdd, 'buftype' may not be set to 'qf' yet.
--     vim.schedule(function()
--       local bufnr = args.buf
--
--       -- Check if the buffer is still valid before proceeding.
--       if not vim.api.nvim_buf_is_valid(bufnr) then
--         return
--       end
--
--       -- Get the buffer type.
--       local buftype = vim.api.nvim_get_option_value("buftype", { buf = bufnr })
--
--       if buftype == "qf" then
--         -- If it's a quickfix buffer, delete it immediately and silently.
--         -- This will prevent it from ever being displayed.
--         vim.cmd("silent! bdelete! " .. bufnr)
--       end
--     end)
--   end,
-- })
--
-- vim.notify("Quickfix suppression autocommand is active.", vim.log.levels.INFO)

--[[ local function save_cwd_to_file()
  local cwd = require("oil").get_current_dir()
  local file = io.open(os.getenv("TMPDIR") .. "/.nvim_last_dir", "w")
  if file then
    file:write(cwd)
    file:close()
  end
end ]]

-- vim.api.nvim_create_autocmd({ "VimLeavePre", "DirChanged" }, {
--   callback = save_cwd_to_file,
-- })

-- Disable folding and enable line wrapping in diff buffers (e.g. fugitive
-- :Gvdiffsplit).  Neovim auto-sets `foldmethod=diff` + `foldenable` when `diff`
-- mode activates, collapsing unchanged context between hunks.  Keep the full
-- files visible (no folds) and wrapped instead.
api.nvim_create_autocmd("OptionSet", {
  pattern = "diff",
  callback = function()
    if vim.wo.diff then
      vim.wo.foldmethod = "manual"
      vim.wo.foldenable = false
      vim.wo.wrap = true
      vim.wo.linebreak = true
    end
  end,
})

-- Make the snacks image math hover float track the cursor per-character:
-- re-anchor its top-left to the current cursor on every cursor move (Normal
-- mode only), and close it in any other mode (Insert/Visual).
-- Make the snacks image math hover float track the cursor per-character
-- (Normal mode only), positioning dynamically so it stays on screen:
--   * cursor in the TOP half of the window  -> float below-right (NW anchor)
--   * cursor in the BOTTOM half (inclusive) -> float above-right (SW anchor)
-- Closing on Insert/Visual mode is handled by the hover() patch in
-- lua/plugins/snacks.lua.
do
  local function reanchor()
    if vim.fn.mode() ~= "n" then
      return
    end
    local winline = vim.fn.winline() -- 1-based cursor line within the window
    local win_h = api.nvim_win_get_height(api.nvim_get_current_win())
    local lower_half = winline > math.floor(win_h / 2)

    for _, win in ipairs(api.nvim_list_wins()) do
      local buf = api.nvim_win_get_buf(win)
      if
        vim.w[win].snacks_win ~= nil
        and vim.api.nvim_buf_is_valid(buf)
        and vim.bo[buf].filetype == "snacks_win"
      then
        local cfg = api.nvim_win_get_config(win)
        if cfg.relative and cfg.relative ~= "" then
          cfg.relative = "cursor"
          cfg.col = 1
          if lower_half then
            -- Bottom half: float above-right.  The border adds a cell OUTSIDE
            -- the content corner, so `row = 0` places the visible border 1 cell
            -- above the cursor (row = -1 would be 2 above = too high).
            cfg.anchor = "SW"
            cfg.row = 0
          else
            -- Top half: float below-right.
            cfg.anchor = "NW"
            cfg.row = 1
          end
          api.nvim_win_set_config(win, cfg)
        end
        break
      end
    end
  end

  -- Smooth per-character tracking on every cursor move.
  api.nvim_create_autocmd("CursorMoved", {
    callback = reanchor,
  })

  -- Catch the float's creation: snacks creates it ASYNCHRONOUSLY
  -- (schedule_wrap(M.hover)), so a synchronous CursorMoved re-anchor runs
  -- BEFORE the window exists and leaves it at the default position until the
  -- next move (the "sometimes appears to the right" bug).  `WinNew` fires when
  -- snacks creates the float; defer one tick so the cursor is back in the
  -- source window, then re-anchor.
  api.nvim_create_autocmd("WinNew", {
    callback = function()
      vim.schedule(reanchor)
    end,
  })

  -- Positional changes that do NOT fire CursorMoved but move the cursor's
  -- SCREEN position (relative='cursor' floats do not auto-track these):
  --   * WinScrolled  -> zz / zt / zb recenter, <C-e>/<C-y>, scroll animations
  --   * WinResized   -> window resized (changes winline + the top/bottom half)
  --   * VimResized   -> whole editor resized
  -- Recompute winline() and re-anchor so the float stays glued to the cursor
  -- and flips above/below correctly when it crosses the window midpoint.
  api.nvim_create_autocmd({ "WinScrolled", "WinResized", "VimResized" }, {
    callback = function()
      vim.schedule(reanchor)
    end,
  })
end

-- React to mode changes immediately (without waiting for a cursor move):
--   * Entering Visual/Insert -> close the hover float right away.
--   * Entering Normal        -> re-open/refresh the hover float at the cursor.
api.nvim_create_autocmd("ModeChanged", {
  callback = function(ev)
    local mode = vim.fn.mode() -- current mode after the change
    local ok, doc = pcall(require, "snacks.image.doc")

    if mode ~= "n" then
      -- Entered a non-normal mode: close immediately (using snacks' own
      -- hover_close so its internal hover state is reset, not just the window).
      if ok and doc and doc.hover_close then
        pcall(doc.hover_close)
      else
        -- fallback: close raw snacks_win float windows
        for _, win in ipairs(api.nvim_list_wins()) do
          local buf = api.nvim_win_get_buf(win)
          if
            vim.w[win].snacks_win ~= nil
            and vim.api.nvim_buf_is_valid(buf)
            and vim.bo[buf].filetype == "snacks_win"
          then
            pcall(api.nvim_win_close, win, true)
            return
          end
        end
      end
    else
      -- Back to Normal: refresh so the float reappears immediately at the
      -- cursor without requiring a cursor move.
      if ok and doc and doc.hover then
        vim.schedule(function()
          pcall(doc.hover)
        end)
      end
    end
  end,
})

-- =============================================================================
--  DeModeification — get around the concept of modes.
--
--  Modeless contract: the user never has to think about or be forced into a
--  mode. Each buffer REMEMBERS the mode it was last in, and whenever we land
--  in a buffer (switching buffers, leaving a float/picker, etc.) we restore
--  THAT buffer's own mode:
--    * editable buffer last in insert   -> insert
--    * terminal buffer last in job mode -> terminal-job
--    * no record yet                    -> insert (the modeless default)
--  We never force insert over a buffer that was deliberately in something else.
--
--  Pieces:
--    1. ModeChanged records the current buffer's mode (insert / terminal-job).
--       Normal mode is NOT recorded: it is transient (pickers, <Esc> from a
--       plugin) and must not become the buffer's remembered mode.
--    2. BufEnter / WinEnter restores the entered buffer's remembered mode.
--    3. WinClosed (floats: pickers, oil, trouble) restores the landing buffer's
--       remembered mode, so closing an overlay never leaves you in normal mode.
-- =============================================================================
local DM = api.nvim_create_augroup("DeModeification", { clear = true })

-- bufnr -> "i" (insert) or "t" (terminal-job). Normal mode is intentionally absent.
local remembered_mode = {}

-- Buffers that take typed input and should start/return to insert mode:
-- normal text (buftype "") and prompt buffers (buftype "prompt"), which is
-- what every Snacks picker input uses (filetype snacks_picker_input). Without
-- "prompt" here, pickers were treated as non-editable and dropped to normal.
local function is_editable(buf)
  local bt = vim.bo[buf].buftype
  return (bt == "" or bt == "prompt") and vim.bo[buf].modifiable
end

-- Record the mode of the buffer we are currently in, when it is a mode we
-- want to remember (insert or terminal-job).
api.nvim_create_autocmd("ModeChanged", {
  group = DM,
  callback = function()
    local buf = api.nvim_get_current_buf()
    local m = vim.fn.mode()
    if m == "i" or m == "R" then
      remembered_mode[buf] = "i"
    elseif m == "t" then
      remembered_mode[buf] = "t"
    end
  end,
})

-- Restore the buffer's remembered mode (no record => insert for editable).
local function restore_mode(buf)
  if vim.fn.mode() == "c" or vim.v.exiting ~= "" then
    return
  end
  local want = remembered_mode[buf]
  if want == nil then
    want = is_editable(buf) and "i" or nil
  end
  if want == "i" and is_editable(buf) and vim.fn.mode() ~= "i" then
    vim.cmd("startinsert")
  elseif want == "t" and vim.bo[buf].buftype == "terminal" and vim.fn.mode() ~= "t" then
    vim.cmd("startinsert") -- startinsert in a terminal buffer enters terminal-job
  end
end

-- Entering a buffer/window restores that buffer's own mode.
api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
  group = DM,
  callback = function(ev)
    vim.schedule(function()
      if api.nvim_get_current_buf() == ev.buf then
        restore_mode(ev.buf)
      end
    end)
  end,
})

-- Closing a float (picker/oil/trouble) restores the landing buffer's own mode.
api.nvim_create_autocmd("WinClosed", {
  group = DM,
  callback = function(ev)
    local winid = tonumber(ev.match)
    if not winid then
      return
    end
    local ok, cfg = pcall(api.nvim_win_get_config, winid)
    if not (ok and cfg.relative ~= "") then
      return
    end
    vim.schedule(function()
      if vim.v.exiting ~= "" then
        return
      end
      restore_mode(api.nvim_get_current_buf())
    end)
  end,
})
