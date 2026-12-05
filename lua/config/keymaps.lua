-- =============================================================================
--  keymaps.lua — key bindings ONLY
--
--  This file contains ONLY `vim.keymap.set(...)` bind lines.  Every custom Lua
--  function lives in `lua/config/reusable_functions.lua` (module `M`), plus the
--  dedicated modules `statuscolumn.lua`, `jumplist.lua`, and `tabs.lua`.
--
--  To bind a new function, require it here and add a bind line; do NOT inline
--  function bodies.
-- =============================================================================

-- Reusable general-purpose functions.
local M = require("config.reusable_functions")

local opts = { noremap = true, silent = true }
local map = vim.keymap.set

-- Global jump ring (C-o back / C-i forward) — port of emacs/jumpring.el
local jump = require("config.jump_actions")
vim.keymap.set("n", "<C-o>", jump.backward, { desc = "Jump back (jumplist)" })
vim.keymap.set("n", "<C-i>", jump.forward, { desc = "Jump forward (jumplist)" })

-- Set a mark, cleaning up any prior mark with the same name first.
local SC = require("config.statuscolumn")
vim.keymap.set("n", "m", SC.set_mark, { desc = "Set mark (clean)" })

-- Fast saving and quitting
-- map("n", "<leader>w", ":write!<CR>", { silent = false, desc = "Save file" })
-- map("n", "<leader>q", ":q!<CR>", opts)

-- 't' will perform the BUILT-IN 'f' behavior, ignoring any other 'f' maps
vim.keymap.set({ "n", "x", "o" }, "t", "f", { remap = false, desc = "Built-in forward search" })
-- 'T' will perform the BUILT-IN 'F' behavior
vim.keymap.set({ "n", "x", "o" }, "T", "F", { remap = false, desc = "Built-in backward search" })

-- better indenting
map("v", "<", "<gv")
map("v", ">", ">gv")

-- paste over currently selected text without yanking it
map("v", "p", '"_dp')
map("v", "P", '"_dP')

-- Move to start/end of line
map({ "n", "x", "o" }, "H", "^", opts)
map({ "n", "x", "o" }, "L", "g_", opts)

-- Select all
-- NOTE (emacsification): <C-a> is now Emacs beginning-of-line; select-all
-- moved to C-x h (mark-whole-buffer). Old binding removed.

-- write file in current directory
-- NOTE (emacsification): <C-n> is now Emacs next-line; the write-cwd helper is
-- still available as M.write_cwd (bind it elsewhere if wanted). Old removed.

-- Get highlighted line numbers in visual mode
map("v", "<leader>ln", ':lua require("config.utils").get_highlighted_line_numbers()<CR>', opts)

map("n", "<leader>rl", function()
  vim.cmd("w")
  vim.cmd("SlimeSendCurrentLine")
end, { desc = "[vim-slime]: send current line" })

map("n", "<leader>L", ":cd %:h<CR>", {
  desc = "[L]ocate file in system",
})

-- Send motion (paragraph) to Slime, and move the cursor to the end of it
map("n", "<leader>rr", "<Plug>SlimeMotionSend}}", {
  silent = true,
  desc = '[vim-slime]: send motion "}" ',
})

-- FILE MANAGEMENT
-- map('n', '<leader>e', "<cmd>Fyler<cr>", { desc = 'Open Oil' })

-- Toggle Oil at the current file's directory (Emacs M-e).
-- In an oil buffer it closes it and returns to the buffer oil was spawned from;
-- otherwise it opens oil rooted at the focused file's directory.
-- (broot toggle kept commented for reference)
-- map({ "n", "t" }, "<M-e>", M.broot_toggle, { desc = "Toggle broot at file dir" })
-- NOTE (emacsification): <M-e> oil toggle REMOVED; M-e is now Emacs
-- forward-sentence.

-- Zoxide directory travel (Emacs M-z / my/zoxide-travel-dispatch).
-- NORMAL mode only: the picker needs a normal-mode context, and in a terminal
-- buffer you reach normal mode with <Esc> first.
--   terminal buffer -> cd's that terminal's shell
--   anything else   -> opens oil at the chosen directory
map("n", "<M-z>", M.zoxide_travel, { desc = "Zoxide travel" })

-- Open a terminal from the current Oil directory (oil buffer only)
map("n", "<leader>cd", M.oil_open_terminal, { desc = "[oil]: open terminal in current directory" })

-- Delete word using CTRL+BKSPC
map("n", "<C-BS>", "diw", { noremap = true, silent = true })

-- <C-d> / <C-u> left at their NATIVE behaviour (plain half-page scroll).
-- They were previously mapped to "<C-d>zz" / "<C-u>zz" to keep the cursor
-- centered, but that breaks HOLDING the key: each key-repeat scrolled and then
-- `zz` re-centered the viewport, so the view oscillated (scroll up a bit, snap
-- back, scroll up a bit...) instead of scrolling smoothly.  `zz` is a
-- do-it-once operation and does not compose with repetition.
-- (Use `zz` by hand when you want a centred jump.)

-- Move selected line down (J) and up (K)
map("v", "J", ":m '>+1<CR>gv=gv", opts)
map("v", "K", ":m '<-2<CR>gv=gv", opts)

-- Sets flash utility to f key and saves position to the jump list
-- Flash jump on `f` in normal/visual (search-sync via the shared `/` register).
vim.keymap.set({ "n", "x" }, "f", M.flash_jump_f, { desc = "Flash Jump (Search Sync Fixed)" })
-- Operator-pending flash motion on `f` (df/yf/cf jump to a flash target).
vim.keymap.set("o", "f", M.flash_motion, { desc = "Flash motion (operator-pending)" })

-- Disable any LSP in the current buffer
vim.keymap.set("n", "<leader>lx", function()
  local clients = vim.lsp.get_clients({ bufnr = 0 })
  if #clients == 0 then
    print("No active LSP clients to stop.")
    return
  end
  local client_names = {}
  for _, client in ipairs(clients) do
    table.insert(client_names, client.name)
    vim.lsp.stop_client(client.id)
  end
  print("Stopped LSP client(s): " .. table.concat(client_names, ", "))
end, { desc = "Stop LSP for current buffer with info" })

-- Remap \ to repeat search (;)
vim.keymap.set({ "n", "x", "o" }, "\\", ";", { noremap = true, desc = "Repeat last f/t/F/T search" })

-- Use the static single-char labels to jump to a line in the statuscolumn.
-- (Replaces the old vai.nvim jump; see lua/config/statuscolumn.lua)
vim.keymap.set({ "n", "x", "v" }, ";", function()
  require("config.statuscolumn").jump()
end, { noremap = true, desc = "[statuscolumn]: static-label line jump" })

-- Jumps to marks (respecting mark column positions), recording to jumplist
vim.keymap.set("n", "'", function()
  require("config.mark_actions").jump_to_mark("`")
end, { desc = "Jump to exact mark column" })
vim.keymap.set("n", '"', function()
  require("config.mark_actions").jump_to_mark("'")
end, { desc = "Jump to mark line start" })

-- Pipes zoxide output to an oil buffer
-- NOTE (emacsification): <M-f> is now Emacs forward-word (Table 1). The old
-- zoxide->oil pipe was removed from M-f; M-z (zoxide_travel) still covers it.

-- =============================================================================
--  Terminal modes, as in Emacs `term` (explicit switching, no auto-return)
--    C-c C-j  -> LINE mode  : buffer behaves like a normal buffer (terminal-normal,
--                             `nt`). Motions move the cursor and you STAY there.
--    C-c C-k  -> CHAR mode  : keys go straight to the shell (terminal-job, `t`).
-- =============================================================================
vim.keymap.set("t", "<C-c><C-j>", [[<C-\><C-N>]], { desc = "emacs-native: term line mode", silent = true })
-- LINE mode (terminal-normal) Emacs motions: PLAIN normal motions that keep you
-- in line mode. Buffer-local to terminals (TermOpen). No one-shot return here:
-- the cursor should stay in line mode until C-c C-k.
local LINE_MOTIONS = {
  ["<C-n>"] = "j", ["<C-p>"] = "k", ["<C-f>"] = "l", ["<C-b>"] = "h",
  ["<M-f>"] = "w", ["<M-b>"] = "b",
}
-- Vim motion keys are DISABLED in terminal line mode (no-op), so the Emacs
-- motions are the only cursor movement there. Letters are still typed in char
-- mode (C-c C-k).
-- `i` is a Vim insert-entry key, not an Emacs one; in line mode it would drop
-- into char mode. Disabled here; char mode is entered with C-c C-k.
local VIM_MOTION_KEYS = { "h", "j", "k", "l", "w", "b", "i" }
vim.api.nvim_create_autocmd("TermOpen", {
  group = vim.api.nvim_create_augroup("TermLineMotions", { clear = true }),
  callback = function(ev)
    for lhs, motion in pairs(LINE_MOTIONS) do
      vim.keymap.set("n", lhs, motion, {
        buffer = ev.buf, remap = false, silent = true, desc = "emacs-native: line-mode motion",
      })
    end
    for _, lhs in ipairs(VIM_MOTION_KEYS) do
      vim.keymap.set("n", lhs, "<Nop>", {
        buffer = ev.buf, silent = true, desc = "disabled in terminal line mode",
      })
    end
  end,
})

-- Char-mode key must be BUFFER-LOCAL to each terminal, so set it on TermOpen
-- (a top-level buffer=true map would only attach to the current scratch buffer).
vim.api.nvim_create_autocmd("TermOpen", {
  group = vim.api.nvim_create_augroup("TermCharModeKey", { clear = true }),
  callback = function(ev)
    vim.keymap.set("n", "<C-c><C-k>", "i", {
      buffer = ev.buf, desc = "emacs-native: term char mode", silent = true,
    })
  end,
})

-- NOTE (emacsification): terminal <C-l> below stays (terminal-local cursor
-- right); the NORMAL/INSERT C-l binds further down were removed so C-l is
-- Emacs recenter everywhere.
-- NOTE (emacsification): all terminal-exit maps (t-mode <C-;> and <Esc> ->
-- exit_terminal_mode) and the normal/insert <C-h>/<C-l> buffer-nav/cursor
-- binds are REMOVED so C-; = statuscolumn jump and C-l = recenter everywhere.
-- exit_terminal_mode is deleted; terminal buffers leave via native <C-\><C-n>.
-- (Known caveat: normal-mode cursor colour is not restored on that path.)

-- Forward ESC to the terminal's job when in a terminal buffer's NORMAL mode
-- (the counterpart to the ESC-in-terminal-mode map above).  Installed once per
-- terminal via TermOpen by config/terminal_autocmds.lua; buffer-local so it
-- only fires in terminal buffers and never touches regular file buffers.

-- NOTE (emacsification): normal <C-l> = bnext and insert <C-h>/<C-l> cursor
-- moves were REMOVED; C-l is Emacs recenter everywhere. Buffer nav is on
-- C-x <right>/C-x b (Table 1b); insert cursor moves use arrow keys / C-f/C-b.

-- Opens a vsplit terminal (current buffer left, terminal right).
map({ "n", "t" }, "<M-T>", M.terminal_vsplit, { desc = "Terminal in vsplit (right)" })

-- Opens a terminal (C-c C-t).

-- NOTE (emacsification): <M-w> smart-other-window moved to C-x o (Table 1b);
-- M-w is now Emacs kill-ring-save (copy region). Old binding removed.

-- Smart close window (Emacs M-W): close the current window; no-op if it is the
-- last window in the tab.

-- Buffer picker (Alt-i) — global MRU order + MRU ranks, shared with the tab
-- bar.  Lives in config/mru.lua so the numbering stays in one place.
map({ "n", "t" }, "<M-i>", function()
  require("config.mru").pick_buffers()
end, { desc = "Buffers (MRU)" })

-- Recent files (Alt-r) — also available in terminal mode.
map({ "n", "t" }, "<M-r>", function()
  Snacks.picker.recent()
end, { desc = "Recent" })

-- Copilot panel open.  Owned by the copilot.lua plugin (i-mode, key="<M-CR>"
-- in its panel config).  Kept here, commented, for reference only — do not
-- enable or you'll double-bind it.
-- vim.keymap.set("i", "<M-CR>", function() vim.cmd("Copilot panel") end, { desc = "Copilot panel" })


-- NOTE (emacsification): <C-b> alternate-buffer REMOVED; C-b is Emacs
-- backward-char. Alternate-buffer is available via C-x b (previous buffer).

-- Snacks picker spell checker
vim.keymap.set("n", "z=", function()
  local current_file = vim.api.nvim_buf_get_name(0)
  Snacks.picker.spelling({
    ---@param item snacks.Picker.Item
    transform = function(item)
      item.file = current_file
      return item
    end,
    preview = "file",
    layout = { preset = "vertical" },
  })
end, { desc = "Spelling Suggestions with File Preview" })

-- Close all other buffers
vim.keymap.set("n", "<leader>bo", M.close_other_buffers, { desc = "Close all other buffers" })

-- Render the equation under the cursor to a PNG (doubled density 768,
-- transparent) and open it in satty (fullscreen, scroll/zoom/annotate).
vim.keymap.set("n", "<leader>J", M.math_image_buffer, { desc = "Math -> satty equation image" })

-- Modes for the Alt+g git chords below: normal, visual, insert, terminal.
local GIT_CHORD_MODES = { "n", "v", "i", "t" }

-- Git status picker (Snacks): one entry per `git status --porcelain` line.
-- Enter = state-aware fugitive diff, Shift+Enter = edit file.  See
-- lua/plugins/snacks.lua (picker.sources.git_status).
-- If the repo is clean, show the normal `git status` output; if not a git
-- repo, notify instead of opening an empty picker.
vim.keymap.set(GIT_CHORD_MODES, "<M-g>s", function()
  local rev = vim.fn.system({ "git", "rev-parse", "--is-inside-work-tree" })
  if vim.v.shell_error ~= 0 then
    vim.notify("not a git repo", vim.log.levels.WARN)
    return
  end
  local out = vim.fn.systemlist({ "git", "status", "--porcelain" })
  if #out == 0 then
    vim.cmd("Git status")
    return
  end
  Snacks.picker.git_status()
end, { desc = "Git Status" })

-- Git pickers / tools (moved here from lua/plugins/snacks.lua so all keymaps
-- live in one place).  Snacks loads eagerly (lazy = false), so Snacks.* is safe.
-- all = true adds `--all` to `git branch`, so remote-tracking branches
-- (origin/*, etc.) are listed alongside local ones.  Snacks defaults to local only.
vim.keymap.set(GIT_CHORD_MODES, "<M-g>b", function() Snacks.picker.git_branches({ all = true }) end, { desc = "Git Branches (local + remote)" })
vim.keymap.set(GIT_CHORD_MODES, "<M-g>l", function() Snacks.picker.git_log() end, { desc = "Git Log" })
vim.keymap.set("n", "<leader>gL", function() Snacks.picker.git_log_line() end, { desc = "Git Log Line" })
vim.keymap.set("n", "<leader>gS", function() Snacks.picker.git_stash() end, { desc = "Git Stash" })
vim.keymap.set("n", "<leader>gd", function() Snacks.picker.git_diff() end, { desc = "Git Diff (Hunks)" })
vim.keymap.set("n", "<leader>gf", function() Snacks.picker.git_log_file() end, { desc = "Git Log File" })
vim.keymap.set({ "n", "v" }, "<leader>gB", function() Snacks.gitbrowse() end, { desc = "Git Browse" })
vim.keymap.set("n", "<leader>gg", function() Snacks.lazygit() end, { desc = "Lazygit" })

-- =============================================================================
--  EMACSIFICATION LAYER — Emacs keybindings (see emacsification.md)
--
--  Modeless: every bind is enabled across ALL modes via EMACS_MODES. Neovim is
--  started in insert mode (init.lua), bare keys self-insert, and these chords
--  drive movement / marks / kill-ring / registers. `desc` is "emacs-native"
--  (a standard Emacs chord) or "custom" (a bespoke helper).
--
--  NOTE: motions currently map to native vim motions (plain strings). The
--  count-aware M-<digit> wrappers land in a later phase (see directive).
-- =============================================================================

-- All modes the Emacs layer covers. ("l"/lang-arg is not a valid keymap mode.)
local EMACS_MODES = { "n", "v", "x", "s", "o", "i", "c", "t" }
-- Every EMACS_MODES bind EXCEPT terminal-job: movement in `t` is owned by TERM_MOVES.
local NON_TERM_MODES = { "n", "v", "x", "s", "o", "i", "c" }

local MA = require("config.mark_actions")
local BM = require("config.bookmarks")

-- Kill the current buffer — bound to C-x C-k (Emacs kill-buffer). Was M-k.
-- Snacks.bufdelete handles terminals + last-window cases cleanly.
-- C-x C-k: kill current buffer (named function M.kill_buffer in reusable_functions.lua).
map(EMACS_MODES, "<C-x><C-k>", M.kill_buffer, { desc = "emacs-native", silent = true })

-- M-k = Emacs kill-sentence (kills to end of sentence into the kill ring).
map(EMACS_MODES, "<M-k>", MA.kill_sentence, { desc = "emacs-native" })

-- -----------------------------------------------------------------------------
--  Table 1 — movement
-- -----------------------------------------------------------------------------
-- Count-aware motions: `M-3 M-f` moves 3 words. Each bind calls M.oneshot(), which
-- returns the mode's one-shot-normal key (<C-O> insert / <C-\\><C-O> terminal) so the
-- caller's mode is preserved. ONE set of binds for every mode.
-- which consumes the pending count (set by M-<digit>) and stays in insert mode.
map(NON_TERM_MODES, "<C-f>", M.oneshot("l"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<C-b>", M.oneshot("h"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<C-n>", M.oneshot("j"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<C-p>", M.oneshot("k"), { desc = "emacs-native", expr = true })
map(EMACS_MODES, "<C-a>", "<Home>", { desc = "emacs-native" })
map(EMACS_MODES, "<C-e>", "<End>", { desc = "emacs-native" })
map(EMACS_MODES, "<M-<>", "<Cmd>normal! gg<CR>", { desc = "emacs-native" })
map(EMACS_MODES, "<M->>", "<Cmd>normal! G<CR>", { desc = "emacs-native" })
-- C-k = Emacs kill-line (delete to end of line; a second press kills the newline).
map(EMACS_MODES, "<C-k>", MA.kill_line, { desc = "emacs-native" })

-- Bare G / gg are native Vim and are not part of the Emacs model: disabled in
-- every mode. Emacs beginning/end of buffer stays on M-< / M-> and C-Home/C-End.
map(NON_TERM_MODES, "G", M.disable_keybind(NON_TERM_MODES), { desc = "custom" })
map(NON_TERM_MODES, "gg", M.disable_keybind(NON_TERM_MODES), { desc = "custom" })

map(EMACS_MODES, "<C-Home>", "<Cmd>normal! gg<CR>", { desc = "emacs-native" })
map(EMACS_MODES, "<C-End>", "<Cmd>normal! G<CR>", { desc = "emacs-native" })
map(NON_TERM_MODES, "<M-f>", M.oneshot("w"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<M-b>", M.oneshot("b"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<M-}>", M.oneshot("}"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<M-{>", M.oneshot("{"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<M-e>", M.oneshot(")"), { desc = "emacs-native", expr = true })
map(NON_TERM_MODES, "<M-a>", M.oneshot("("), { desc = "emacs-native", expr = true })
map(EMACS_MODES, "<C-v>", "<C-d>", { desc = "emacs-native" })
map(EMACS_MODES, "<M-v>", "<C-u>", { desc = "emacs-native" })

-- M-<digit> = digit-argument (numeric prefix). M-0..M-9 append to the count.
for d = 0, 9 do
  map(EMACS_MODES, "<M-" .. d .. ">", function() M.digit_argument(d) end, { desc = "emacs-native" })
end
-- goto line / column (custom helpers prompt for input)
map(EMACS_MODES, "<M-g><M-g>", M.goto_line, { desc = "emacs-native" })
map(EMACS_MODES, "<M-g><Tab>", M.goto_column, { desc = "emacs-native" })
-- recenter top/bottom cycle (custom)
map(EMACS_MODES, "<C-l>", M.recenter_top_bottom, { desc = "emacs-native" })
-- disabled / custom
map(EMACS_MODES, "<C-M-l>", M.disable_keybind(EMACS_MODES), { desc = "custom" })
map(EMACS_MODES, "<C-r>", M.disable_keybind(EMACS_MODES), { desc = "custom" })
map(EMACS_MODES, "<C-s>", function() require("flash").jump() end, { desc = "emacs-native" })
map(EMACS_MODES, "<C-M-s>", M.search_line_jump, { desc = "custom" })
map(EMACS_MODES, "<M-i>", function() require("config.mru").pick_buffers() end, { desc = "custom" })
map(EMACS_MODES, "<C-;>", function() require("config.statuscolumn").jump() end, { desc = "custom" })

-- -----------------------------------------------------------------------------
--  Table 1b — C-x prefix
-- -----------------------------------------------------------------------------
-- C-x d = dired analogue: Snacks explorer rooted at the current buffer's own
-- shell directory (OSC 7 -> vim.b.osc7_dir), falling back to the global cwd.
map(EMACS_MODES, "<C-x>d", function()
  local dir = vim.b.osc7_dir
  if dir and dir ~= "" and vim.fn.isdirectory(dir) == 1 then
    Snacks.explorer({ cwd = dir })
  else
    Snacks.explorer()
  end
end, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x>b", M.switch_to_prev_buffer, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x><M-o>", M.smart_close_window, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x><C-o>", M.smart_other_window, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x><C-b>", function() require("config.mru").pick_buffers() end, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x><C-w>", M.write_cwd, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x>h", M.mark_whole_buffer, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x><right>", M.next_buffer, { desc = "emacs-native", silent = true })
map(EMACS_MODES, "<C-x><Space>", M.visual_block_mode, { desc = "emacs-native", silent = true })

-- -----------------------------------------------------------------------------
--  Table 1c — mark & kill-ring
-- -----------------------------------------------------------------------------
-- Set mark. Moved from C-SPC: the terminal sends Ctrl-Space as NUL (^@), which
-- Neovim never dispatches to a mapping (verified: set_mark called 0 times).
-- Open a terminal (moved from M-t). Below EMACS_MODES: load-order requirement.
map(EMACS_MODES, "<C-c><C-t>", M.spawn_terminal, { desc = "emacs-native" })
map(EMACS_MODES, "<M-Space>", MA.set_mark, { desc = "emacs-native" })
map(EMACS_MODES, "<M-Space><M-Space>", MA.set_deactivated_mark, { desc = "emacs-native" })
map(EMACS_MODES, "<C-g>", MA.deactivate_mark, { desc = "emacs-native" })
map(EMACS_MODES, "<C-x><C-x>", MA.exchange_point_and_mark, { desc = "emacs-native" })
map(EMACS_MODES, "<C-w>", MA.kill_region, { desc = "emacs-native" })
map(EMACS_MODES, "<M-w>", M.kill_ring_save, { desc = "emacs-native" })
map(EMACS_MODES, "<C-y>", MA.yank, { desc = "emacs-native" })
map(EMACS_MODES, "<M-@>", M.disable_keybind(EMACS_MODES), { desc = "custom" })
map(EMACS_MODES, "<C-M-@>", M.disable_keybind(EMACS_MODES), { desc = "custom" })
map(EMACS_MODES, "<M-h>", M.disable_keybind(EMACS_MODES), { desc = "custom" })
map(EMACS_MODES, "<C-M-h>", M.disable_keybind(EMACS_MODES), { desc = "custom" })
map(EMACS_MODES, "<C-u><M-Space>", MA.jump_to_previous_mark, { desc = "emacs-native" })
map(EMACS_MODES, "<C-x><M-Space>", MA.jump_to_previous_global_mark, { desc = "emacs-native" })

-- -----------------------------------------------------------------------------
--  Table 1d — registers & bookmarks (C-x r prefix)
-- -----------------------------------------------------------------------------
map(EMACS_MODES, "<C-x>r<Space>", function() require("config.statuscolumn").set_mark() end, { desc = "custom" })
map(EMACS_MODES, "<C-x>rj", function() MA.jump_to_mark("`") end, { desc = "custom" })
map(EMACS_MODES, "<C-x>rm", BM.set, { desc = "emacs-native" })
map(EMACS_MODES, "<C-x>rb", BM.jump, { desc = "emacs-native" })
map(EMACS_MODES, "<C-x>rl", BM.list, { desc = "emacs-native" })

-- -----------------------------------------------------------------------------
--  Vim features rebuilt the Emacs way
-- -----------------------------------------------------------------------------
-- Mode is never changed: run the edit inside the window (no stopinsert/startinsert).
map(EMACS_MODES, "<C-d>", function()
  vim.api.nvim_win_call(0, function() vim.cmd("normal! x") end)
end, { desc = "emacs-native" })
map(EMACS_MODES, "<M-x>", function() Snacks.picker.command_history() end, { desc = "emacs-native" })
map(EMACS_MODES, "<C-/>", function()
  vim.api.nvim_win_call(0, function() vim.cmd("undo") end)
end, { desc = "emacs-native" })
map(EMACS_MODES, "<C-?>", function()
  vim.api.nvim_win_call(0, function() vim.cmd("redo") end)
end, { desc = "emacs-native" })
