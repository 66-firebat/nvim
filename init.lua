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
-- Global persisted jump ring (C-o/C-i) + its VimEnter/VimLeavePre hooks.
require("config.jumplist").setup()
-- Persistent named bookmarks + statuscolumn glyphs + neural name suggestions
-- (port of emacs/bookmarks, extended).  Code, options and tests all live under
-- lua/config/neural_bookmarks/ — see the README section "Neural Bookmarks".
require("config.neural_bookmarks").setup()
-- Global MRU buffer list (single source of truth for tab + picker numbering).
require("config.mru").setup()
-- Per-mode terminal cursor colour/shape via OSC 12 + DECSCUSR (Ghostty).
require("config.cursor").setup()
-- NOTE: the per-window grouped MRU tab bar (config/tabs.lua, a port of
-- emacs/MRU-tabs.el) has been REMOVED.  It drew into `vim.wo.winbar`, which
-- cost every window a header row and forced the snacks pickers to start at
-- row 1 to avoid covering it — which is what clipped the top row of their
-- preview pane.  Buffer navigation is now via the MRU buffer picker (<M-i>)
-- and the tag-free statusline.
-- Statuscolumn (direct render, no statuscol.nvim caching layer).
require("config.neural_bookmarks.neural_interface").setup()

-- Open a terminal on startup (instead of the default NVIM intro screen) whenever
-- nvim starts with no file arguments and no named buffer.  This covers both the
-- Ghostty launcher (which does `nvim --server <sock>`) and a plain `nvim`.
--
-- REMOVED: a previous version gated this on `GHOSTTY_NVIM_TERMINAL == "1"`,
-- expecting the ghostty launcher to set it -- but the launcher never did, so the
-- guard always returned early and the intro screen showed despite a terminal
-- being spawned on the headless server (which is never visible to the client).
-- Spawning here in the attaching client is what makes it visible.
vim.api.nvim_create_autocmd("UIEnter", {
  once = true,
  callback = function()
    if vim.fn.argc() ~= 0 then
      return
    end
    if vim.bo.buftype == "terminal" or vim.api.nvim_buf_get_name(0) ~= "" then
      return
    end
    pcall(require("config.general_functions").spawn_terminal)
  end,
})

-- designates the pynvim provider to be used based on a shell variable IF a shell variable exists. This allows nvim to reference a different python executable when in a nix shell that defines the python3_host_prog environment variable
if vim.env.python3_host_prog then
    vim.g.python3_host_prog = vim.env.python3_host_prog
end

-- LSP is set up by require("config.native-lsp") inside config/options.lua.
-- There is no mason and no nvim-lspconfig here: server binaries come from
-- nixos-dotfiles/modules/packages.nix. Use :NativeLsp / :checkhealth vim.lsp.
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
