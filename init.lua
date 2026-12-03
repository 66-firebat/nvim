-- THIS WILL FORCE THE RTP OF THE INIT.LUA PARENT DIRECTORY TO BE ADDED TO NVIM RUNTIME PATH
--[[ local current_file = debug.getinfo(1).source:sub(2)

local parent_dir = vim.fn.fnamemodify(current_file, ":p:h:h")

vim.opt.rtp:prepend(parent_dir)

print("Config path: " .. vim.fn.stdpath("config")) ]]

vim.g.mapleader = " "					-- change leader to a space
vim.g.maplocalleader = " "				-- change localleader to a space

-- Disable unused providers (was previously injected via programs.neovim).
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_python3_provider = 0
require("core.lazy")
require("config.options")
require("config.keymaps")
require("config.autocmds")
require("config.terminal_autocmds").setup()
-- Global persisted jump ring (C-o/C-i) + its VimLeavePre save hook.
require("config.jump_actions").setup()
-- Global MRU buffer list (single source of truth for tab + picker numbering).
require("config.mru").setup()
-- Per-mode terminal cursor colour/shape via OSC 12 + DECSCUSR (Ghostty).
require("config.cursor").setup()
-- Per-window grouped MRU tab bar (port of emacs/MRU-tabs.el).
require("config.tabs").setup()
-- Statuscolumn (direct render, no statuscol.nvim caching layer).
require("config.statuscolumn").setup()
-- Emacs C-l recenter cycle: reset on any cursor move / mode change.
require("config.reusable_functions").setup_recenter()

-- designates the pynvim provider to be used based on a shell variable IF a shell variable exists. This allows nvim to reference a different python executable when in a nix shell that defines the python3_host_prog environment variable
if vim.env.python3_host_prog then
    vim.g.python3_host_prog = vim.env.python3_host_prog
end

-- =============================================================================
--  EMACSIFICATION: insert-first / modeless architecture
--
--  Neovim is started in INSERT mode and expected to stay there; bare keys
--  self-insert (Emacs behaviour) and all Emacs chords work in every mode via
--  EMACS_MODES.  See emacsification.md.
-- =============================================================================
local function enter_insert()
    -- Don't force insert while a cmdline/filter is active (avoids fighting
    -- pickers/terminals that manage their own mode).
    if vim.fn.mode() == "c" then
        return
    end
    -- Non-editable buffers (terminals, pickers) manage their own mode, EXCEPT
    -- the Snacks dashboard: it is buftype=nofile, so the old guard skipped
    -- insert and nvim started in normal mode. Allow it explicitly.
    if vim.bo.buftype ~= "" and vim.bo.filetype ~= "snacks_dashboard" then
        return
    end
    vim.cmd("startinsert")
end

vim.api.nvim_create_autocmd("VimEnter", {
    callback = function()
        -- defer one tick so plugins/UI have settled before entering insert.
        vim.schedule(function()
            -- No dashboard: a launch with no file arguments drops you into a
            -- terminal (in cwd). Launches with files open those files normally.
            if vim.fn.argc() == 0 and vim.api.nvim_buf_get_name(0) == "" then
                require("config.reusable_functions").spawn_terminal()
                return
            end
            enter_insert()
        end)
    end,
})

-- require("core.mason-path")
-- require("core.lsp")
-- require("config.mason-verify")
-- require("config.health-check")
--[[ -- Define a function to open Oil in the current working directory
local function open_oil_on_startup()
    -- Check if Neovim started without any file arguments
    if #vim.api.nvim_list_bufs() == 1 and vim.bo.buftype == "" and vim.fn.argc() == 0 then
        -- The first buffer is an empty, unlisted buffer, so open Oil
        -- require("Fyler").open()
        vim.cmd("Fyler")
    end
end

-- Execute the function after Neovim has finished starting up
vim.api.nvim_create_autocmd("VimEnter", {
    callback = open_oil_on_startup,
}) ]]
