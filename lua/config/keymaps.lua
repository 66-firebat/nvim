-- =============================================================================
--  keymaps.lua — key bindings ONLY
--
--  This file contains ONLY `vim.keymap.set(...)` bind lines.  Every custom Lua
--  function lives in `lua/config/general_functions.lua` (module `M`), plus the
--  dedicated modules `statuscolumn.lua`, `jumplist.lua`, and `bookmarks.lua`.
--
--  To bind a new function, require it here and add a bind line; do NOT inline
--  function bodies.
-- =============================================================================

-- Reusable general-purpose functions.
local M = require("config.general_functions")

local opts = { noremap = true, silent = true }
local map = vim.keymap.set

-- =============================================================================
--  Alt (M-) chords work in EVERY mode
-- =============================================================================
--  The `M-` bindings used to be scoped to { "n", "t" }, so Alt+<key> was dead in
--  insert/visual/select/operator-pending/command-line mode — most visibly
--  `M-i` (buffer picker) not working while typing.  Alt chords are terminal-level
--  escape sequences, so they never collide with typed text; the only reason a
--  mode was excluded is that nobody listed it.  Every M- binding below now uses
--  ALT_MODES so the set can never drift again.
--
--  Modes: n=normal, i=insert, v/x=visual+visual-block, s=select,
--         o=operator-pending, c=command-line, t=terminal.
--  `t` matters most: terminal buffers live in terminal-job mode by default
--  (DeModeification keeps them there), and `M-` must reach them too.
local ALT_MODES = { "n", "i", "v", "x", "s", "o", "c", "t" }

-- Global jump ring (C-o back / C-i forward) — port of emacs/jumpring.el
local jump = require("config.jumplist")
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

-- Remap for dealing with visual line wraps
map("n", "k", "v:count == 0 ? 'gk' : 'k'", { expr = true })
map("n", "j", "v:count == 0 ? 'gj' : 'j'", { expr = true })

-- better indenting
map("v", "<", "<gv")
map("v", ">", ">gv")

-- paste over currently selected text without yanking it
map("v", "p", '"_dp')
map("v", "P", '"_dP')

-- copy everything between { and } including the brackets
map("n", "YY", "va{Vy", opts)

-- Move to start/end of line
map({ "n", "x", "o" }, "H", "^", opts)
map({ "n", "x", "o" }, "L", "g_", opts)

-- Panes resizing
map("n", "+", ":vertical resize +5<CR>")
map("n", "_", ":vertical resize -5<CR>")
map("n", "=", ":resize +5<CR>")
map("n", "-", ":resize -5<CR>")

map("n", "n", "nzz", opts)
map("n", "N", "Nzz", opts)
map("n", "*", "*zzv", opts)
map("n", "#", "#zzv", opts)
map("n", "g*", "g*zz", opts)
map("n", "g#", "g#zz", opts)

-- Split line with X
map("n", "X", ":keeppatterns substitute/\\s*\\%#\\s*/\\r/e <bar> normal! ==^<cr>", { silent = true })

-- Select all
map("n", "<C-a>", "ggVG", opts)

-- write file in current directory
map("n", "<C-n>", ":w %:h/", opts)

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

-- Toggle a broot session at the current file's directory (Emacs `M-e`).
-- In a broot buffer it closes broot and returns to the buffer it was spawned
-- from; otherwise it spawns a full-size broot terminal there.
map(ALT_MODES, "<M-e>", M.broot_toggle, { desc = "Toggle broot at file dir" })

-- Snacks explorer, rooted at the current buffer's own shell directory.
--
-- MOVED off <M-e> so broot could take that slot; <M-E> (Alt+Shift+e) keeps it
-- in the same "explorer" family.  OSC 7 gives a per-buffer directory (stored in
-- vim.b.osc7_dir), which is what a terminal's "current directory" actually is;
-- ordinary file buffers fall back to the editor-global cwd.
map(ALT_MODES, "<M-E>", function()
  local dir = vim.b.osc7_dir
  if dir and dir ~= "" and vim.fn.isdirectory(dir) == 1 then
    Snacks.explorer({ cwd = dir })
  else
    Snacks.explorer()
  end
end, { desc = "Explorer" })

-- Toggle Oil at the current file's directory.
-- In an oil buffer it closes it and returns to the buffer oil was spawned from;
-- otherwise it opens oil rooted at the focused file's directory.
map("n", "<leader>e", M.oil_toggle, { desc = "Toggle oil at file dir" })

-- Zoxide directory travel (Emacs M-z / my/zoxide-travel-dispatch).
--   terminal buffer -> cd's that terminal's shell
--   anything else   -> opens oil at the chosen directory
--  M.zoxide_travel stops insert/mode first, because a picker needs a
--  normal-mode context (see its implementation).
map(ALT_MODES, "<M-z>", M.zoxide_travel, { desc = "Zoxide travel" })

-- `s` -> fuzzy search the current buffer's lines (Emacs `s` / consult-line).
map("n", "s", M.search_line_jump, { desc = "Search buffer lines" })
-- Alt+s -> the same search, available in EVERY Alt mode (a picker needs a
-- settled normal-mode context when launched from insert/terminal, so
-- M.search_line_jump normalises the mode itself before opening).
map(ALT_MODES, "<M-s>", M.search_line_jump, { desc = "Search buffer lines" })
-- `S` -> ripgrep the project (Emacs `S` / consult-ripgrep).
map("n", "S", M.search_ripgrep_jump, { desc = "Ripgrep project" })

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
vim.keymap.set("n", "'", function() M.jump_to_mark("`") end, { desc = "Jump to exact mark column" })
vim.keymap.set("n", '"', function() M.jump_to_mark("'") end, { desc = "Jump to mark line start" })

-- Exit terminal mode and go to the next buffer
-- Terminal mode: <C-h>/<C-l> send a real Left/Right arrow to the shell, the
-- terminal equivalent of moving the cursor in insert mode.  ESC [ D = Left,
-- ESC [ C = Right (the standard arrow-key sequences the shell reads).
vim.keymap.set("t", "<C-h>", function()
  vim.api.nvim_chan_send(vim.bo.channel, "\27[D")
end, { desc = "Terminal cursor left" })
vim.keymap.set("t", "<C-l>", function()
  vim.api.nvim_chan_send(vim.bo.channel, "\27[C")
end, { desc = "Terminal cursor right" })
-- Leave terminal mode AND restore the normal cursor appearance.
-- nvim reports both terminal-job mode and terminal-NORMAL mode as "nt", so
-- config/cursor.lua cannot tell them apart on its own; doing it here, in the
-- very mapping that performs the transition, makes the colour revert reliably.
local function exit_terminal_mode()
  vim.cmd("stopinsert")
  pcall(function()
    local cursor = require("config.cursor")
    -- Tell the ModeChanged handler to stand down for this transition, otherwise
    -- it re-applies the INSERT colour (mode is still reported as "nt") and
    -- undoes the normal colour set just below.
    if cursor.suppress_next then
      cursor.suppress_next()
    end
    cursor.apply("n")
  end)
end

vim.keymap.set("t", "<C-;>", exit_terminal_mode, { desc = "Exit terminal mode" })
-- ESC in terminal mode -> leave terminal mode (go to normal mode).
-- NOTE: this captures ESC for ALL terminal buffers, so programs that use ESC
-- (vim/less/htop/broot inside the terminal) won't receive it.  Use <C-;> if
-- you prefer to keep ESC for the program.
vim.keymap.set("t", "<Esc>", exit_terminal_mode, { desc = "Exit terminal mode" })

-- Forward ESC to the terminal's job when in a terminal buffer's NORMAL mode
-- (the counterpart to the ESC-in-terminal-mode map above).  Installed once per
-- terminal via TermOpen by config/terminal_autocmds.lua; buffer-local so it
-- only fires in terminal buffers and never touches regular file buffers.

-- Navigate buffers without centering the cursor
vim.keymap.set("n", "<C-l>", [[<Cmd>bnext<CR>]], opts)
vim.keymap.set("n", "<C-h>", [[<Cmd>bprevious<CR>]], opts)

-- Insert mode: <C-h>/<C-l> move the cursor left/right.  The native meanings are
-- <C-h> = backspace (delete) and <C-l> = insert a literal ^L (form-feed), so
-- neither moves the cursor; override both.  (<BS> still deletes.)
vim.keymap.set("i", "<C-h>", "<Left>", { desc = "Move cursor left (insert)" })
vim.keymap.set("i", "<C-l>", "<Right>", { desc = "Move cursor right (insert)" })

-- Opens a vsplit terminal (current buffer left, terminal right).
map(ALT_MODES, "<M-T>", M.terminal_vsplit, { desc = "Terminal in vsplit (right)" })

-- Opens a terminal (Emacs M-t).
map(ALT_MODES, "<M-t>", M.spawn_terminal, { desc = "Terminal" })

-- Smart other window (Emacs M-w): split right showing the alternate buffer if
-- there is only one window, otherwise focus the other window.
map(ALT_MODES, "<M-w>", M.smart_other_window, { desc = "Other window" })

-- Smart close window (Emacs M-W): close the current window; no-op if it is the
-- last window in the tab.
map(ALT_MODES, "<M-W>", M.smart_close_window, { desc = "Close window" })

-- Buffer picker (Alt-i) — global MRU order + MRU ranks, shared with the tab
-- bar.  Lives in config/mru.lua so the numbering stays in one place.
map(ALT_MODES, "<M-i>", function()
  require("config.mru").pick_buffers()
end, { desc = "Buffers (MRU)" })

-- Recent files (Alt-r).
map(ALT_MODES, "<M-r>", function()
  Snacks.picker.recent()
end, { desc = "Recent" })

-- Copilot panel open.  Owned by the copilot.lua plugin (i-mode, key="<M-CR>"
-- in its panel config).  Kept here, commented, for reference only — do not
-- enable or you'll double-bind it.
-- vim.keymap.set("i", "<M-CR>", function() vim.cmd("Copilot panel") end, { desc = "Copilot panel" })

-- Kill the current buffer (Alt-k) — every mode.
--
-- FLOATING WINDOWS (Snacks pickers/explorer, oil, trouble) ARE SPECIAL.
-- Do NOT hand those to Snacks.bufdelete: it is written for real file buffers
-- and does the following, which is wrong inside a picker:
--
--   1. looks up the most-recently-used LISTED buffer, then
--   2. `nvim_win_set_buf()`s it into every window that showed the deleted
--      buffer, and finally
--   3. `bdelete`s it.
--
-- The picker's own windows hold UNLISTED scratch buffers
-- (`nvim_create_buf(false, true)` in snacks/win.lua).  Step 2 therefore swapped
-- the picker's *list/preview* float to some random MRU file buffer, and when
-- the float closed that buffer stayed behind — which is exactly the reported
-- symptom: Alt+k closed the picker and left a stray horizontal split of an
-- unrelated buffer.
--
-- So: if the focused window is a FLOAT, just close the float.  Side-effect free.
local function kill_current_buffer()
  local win = vim.api.nvim_get_current_win()
  local cfg = vim.api.nvim_win_get_config(win)
  local is_float = cfg.relative ~= nil and cfg.relative ~= ""

  if is_float then
    -- Picker / explorer / any floating UI: closing the window is the whole
    -- operation.  Snacks tears its own picker down via WinClosed.
    pcall(vim.api.nvim_win_close, win, true)
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  -- Real (non-float) buffer: Snacks.bufdelete handles terminals and the
  -- last-window case cleanly.
  local ok = pcall(function()
    require("snacks").bufdelete({ buf = bufnr })
  end)
  if not ok then
    pcall(vim.api.nvim_buf_delete, bufnr, { force = true })
  end
end

map(ALT_MODES, "<M-k>", kill_current_buffer, { desc = "Kill current buffer" })

-- BOOKMARKS (config/neural_bookmarks — port of emacs/bookmarks/bookmarks.el)
-- `M-m` alone is bound to a no-op so the prefix is a valid, self-describing
-- mapping (which-key can label it) and an abandoned prefix does nothing at all.
map(ALT_MODES, "<M-m>", function() end, { desc = "Bookmarks (prefix)" })

-- `M-m M-m` — browse every bookmark in the Snacks picker.
map(ALT_MODES, "<M-m><M-m>", function()
  require("config.neural_bookmarks").picker()
end, { desc = "Bookmarks (picker)" })

-- `M-m m` — toggle a bookmark on the cursor line (add or remove).
map(ALT_MODES, "<M-m>m", function()
  require("config.neural_bookmarks").toggle()
end, { desc = "Bookmark toggle (line)" })

-- Switch to alternate buffer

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

-- Modes for the Alt+g git chords below: every mode, same as ALT_MODES above.
-- Kept as a named alias so the git chords read clearly at the call site.
local GIT_CHORD_MODES = ALT_MODES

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

-- Paste the unnamed register in EVERY mode (Alt+y).
-- `p` only exists in normal/visual (and there it is yanky's ring cycle); in
-- insert/terminal mode `p` just types the letter.  These route to
-- general_functions, which uses nvim_put so the behaviour is identical
-- everywhere (and defers to yanky's <Plug> puts inside n/x, keeping the ring).
map(ALT_MODES, "<M-y>", M.paste, { desc = "Paste after (all modes)" })
map(ALT_MODES, "<M-Y>", M.paste_before, { desc = "Paste before (all modes)" })
map(ALT_MODES, "<C-M-y>", M.paste_linewise, { desc = "Paste linewise after (all modes)" })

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
--  Emacs-style character / word movement (NORMAL MODE)
-- =============================================================================
--  These are set LAST in this file and guarded by a re-assert autocmd so
--  that nothing — a plugin ftplugin, a buffer-local map, a later global map —
--  can silently shadow them.  See `install_movement_guards` below.
--
--  NOTE ON NATIVE BEHAVIOUR: <C-f>/<C-b> are Neovim's page-down/page-up in
--  normal mode.  Rebinding them means page scrolling moves to <C-d>/<C-u>
--  (half page) and <C-y>/<C-e> (line), which remain untouched.
vim.keymap.set("n", "<C-f>", "l", { noremap = true, silent = true, desc = "Forward one character" })
vim.keymap.set("n", "<C-b>", "h", { noremap = true, silent = true, desc = "Backward one character" })
vim.keymap.set("n", "<M-b>", "b", { noremap = true, silent = true, desc = "Backward one word" })

--- Re-assert the movement maps so they can never be shadowed.
---
--- WHY: in Vim the LAST mapping set for a key wins, and a BUFFER-LOCAL map
--- always beats a global one.  A plugin's ftplugin could therefore silently
--- steal <C-f> in, say, a git buffer.  Binding globally here is not enough, so
--- we also stamp them buffer-locally on every BufEnter/FileType, which is the
--- only reliable way to guarantee priority for the buffers you actually use.
---
--- Kept in one place so the keys are defined exactly once.
local MOVEMENT_MAPS = {
  { "<C-f>", "l", "Forward one character" },
  { "<C-b>", "h", "Backward one character" },
  { "<M-b>", "b", "Backward one word" },
}

local function install_movement_guards()
  local group = vim.api.nvim_create_augroup("MovementMaps", { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "FileType" }, {
    group = group,
    callback = function()
      for _, m in ipairs(MOVEMENT_MAPS) do
        vim.keymap.set("n", m[1], m[2], {
          noremap = true,
          silent = true,
          buffer = 0,
          desc = m[3],
        })
      end
    end,
  })
end

install_movement_guards()

-- =============================================================================
--  Flash jump (Alt+f)
-- =============================================================================
--  FLASH MODES ONLY: normal, visual, select, operator-pending.
--
--  Flash is a jump-PROMPT UI — it reads a pattern, highlights candidate matches
--  and waits for a label.  That is meaningless (and disruptive) while typing,
--  and it cannot operate in a terminal, so it is deliberately NOT bound in
--  insert / replace / cmdline / terminal.  An earlier attempt to fake it in
--  insert mode with a word-move fallback was removed (the ESC prefix meant
--  so in insert mode the ESC was consumed first and the mapping never behaved
--  as intended.  Simpler and honest: no insert-mode binding.
--
map({ "n", "x", "s", "o" }, "<M-f>", function()
  local ok, err = pcall(M.flash_jump_f)
  if not ok then
    vim.notify("flash: " .. tostring(err), vim.log.levels.WARN)
  end
end, { desc = "Flash jump" })

-- =============================================================================
--  Insert-mode navigation
-- =============================================================================
--  Complements the existing <C-h>/<C-l> (left/right) above, giving a full
--  Ctrl+HJKL movement set while typing:
--
--      <C-h> left   <C-l> right      (already bound, see the insert section)
--      <C-b> word back
--      <C-w> word forward
--      <C-k> one line up
--      <C-j> one line down
--
--  WHAT THIS OVERRIDES (all deliberate, see notes on each):
--    * <C-b> insert -> nothing native (free); normal-mode <C-b> is untouched.
--    * <C-w> insert -> NATIVE "delete word before cursor" (|i_CTRL-W|).  That
--      deletion is now gone; <BS>/<C-h> still delete, and <C-u> still deletes
--      the line.  This is the trade the movement set requires.
--    * <C-j>/<C-k> -> previously vim-textmanip's duplicate/move-line maps in
--      normal and visual mode.  Those were REMOVED from
--      lua/plugins/text-manipulation.lua so the keys are free everywhere; here
--      they only move the CURSOR in insert mode, they never edit text.

--- Move the insert-mode cursor to the start of the previous word.
local function insert_word_back()
  local line = vim.api.nvim_get_current_line()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  -- Step left over any whitespace, then left over the word itself.
  local i = col
  while i > 0 and line:sub(i, i):match("%s") do
    i = i - 1
  end
  while i > 0 and not line:sub(i, i):match("%s") do
    i = i - 1
  end
  vim.api.nvim_win_set_cursor(0, { row, i })
end

--- Move the insert-mode cursor to the start of the next word.
local function insert_word_forward()
  local line = vim.api.nvim_get_current_line()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local col1 = col + 1
  local target
  if line:sub(col1, col1):match("%s") then
    local nxt = line:find("%S", col1)
    target = nxt and (nxt - 1) or col
  else
    local _, run_end = line:find("%S+", col1)
    local nxt = run_end and line:find("%S", run_end + 1)
    target = nxt and (nxt - 1) or col
  end
  -- Insert mode cannot place the cursor past the last character.
  target = math.min(target, math.max(#line - 1, 0))
  vim.api.nvim_win_set_cursor(0, { row, target })
end

--- Move the insert-mode cursor one line up/down, keeping the same column.
---@param delta integer -1 for up, 1 for down
local function insert_line_move(delta)
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local target = row + delta
  local total = vim.api.nvim_buf_line_count(0)
  if target < 1 or target > total then
    return -- already at the first/last line: stay put
  end
  vim.api.nvim_win_set_cursor(0, { target, col })
end

vim.keymap.set("i", "<C-b>", insert_word_back, { desc = "Move word back (insert)" })
vim.keymap.set("i", "<C-w>", insert_word_forward, { desc = "Move word forward (insert)" })
vim.keymap.set("i", "<C-k>", function() insert_line_move(-1) end, { desc = "Move line up (insert)" })
vim.keymap.set("i", "<C-j>", function() insert_line_move(1) end, { desc = "Move line down (insert)" })

-- =============================================================================
--  Terminal-mode mirror of the insert-mode Ctrl navigation
-- =============================================================================
--  The insert-mode binds above move the cursor INSIDE a buffer.  A terminal
--  buffer has no text cursor of nvim's own — the cursor belongs to the shell —
--  so "the same movement" means sending the escape sequence the shell already
--  understands for that action.  Each mapping below issues the canonical
--  readline/zsh sequence for its insert-mode counterpart:
--
--      <C-h> left        ESC [ D      (already bound, see above)
--      <C-l> right       ESC [ C      (already bound, see above)
--      <C-b> word back   ESC b        (Meta-B / "backward-word")
--      <C-w> word fwd    ESC f        (Meta-F / "forward-word")
--      <C-k> line up     ESC [ A      (Up arrow)
--      <C-j> line down   ESC [ B      (Down arrow)
--
--  NOTE: <C-w> and <C-b> are genuinely load-bearing in a shell — <C-w> deletes
--  the previous word and <C-b> moves/cancels depending on the program.  These
--  deliberately REPLACE that behaviour for consistency with insert mode, which
--  is the same trade already made on the buffer side.
local function send_term(seq)
  local chan = vim.bo.channel
  if chan and chan ~= 0 then
    pcall(vim.api.nvim_chan_send, chan, seq)
  end
end

vim.keymap.set("t", "<C-b>", function() send_term("\27b") end, { desc = "Terminal word back" })
vim.keymap.set("t", "<C-w>", function() send_term("\27f") end, { desc = "Terminal word forward" })
vim.keymap.set("t", "<C-k>", function() send_term("\27[A") end, { desc = "Terminal line up" })
vim.keymap.set("t", "<C-j>", function() send_term("\27[B") end, { desc = "Terminal line down" })
