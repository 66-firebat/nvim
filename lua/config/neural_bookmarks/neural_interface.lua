-- =============================================================================
--  statuscolumn.lua — static letter-label gutter (port of emacs/statuscolumn.el)
--
--  DESIGN GOAL (per fireshark): labels are STATIC, assigned top-to-bottom in
--  visible order.  Only the cursor moves.  This deliberately abandons vai.nvim's
--  "sweet spot" reordering, which shifts labels around the cursor.
--
--  Label scheme (faithful to Emacs `sc--index-label`):
--      a..z  (26)            -> single letters
--      punctuation           -> . , @ ! # $ % ^ & * ( ) - + = [ ] { } : ; < > ?? / ~
--      overflow              -> multi-char (aa, ab, ...) only after the above
--
--  Elements ported from statuscolumn.el:
--    1. Static jump labels (this file, replaces vai labels)
--    2. Per-line marks (a-zA-Z) shown in the gutter
--    3. Search-instance counter (replaces the line-number slot on cursor line)
--    4. Scrollbar-thumb slice icon (8-band, based on point/line-count)
--    5. Wrap icon on wrapped continuation lines (current vs non-current)
--    6. Bolt icon while a jump is active
--    7. `┣` / `│` current-line bump (already present, re-implemented here)
--
--  Integration: rendered via statuscol.nvim `text` segments.  `keymaps.lua`
--  binds `;` to `SC.jump()` (replacing `vai.jump.start`).
-- =============================================================================

local M = {}

-- Highlight groups we rely on (defined in highlight_groups/highlights.lua or
-- here to be safe).  Colors match the firebat theme (#ff4400 accent).
local function ensure_highlights()
  local defs = {
    -- current-line label: orange accent
    StatusColumnCurrent = { fg = "#ff4400", bg = "#2b2b2b" },
    -- non-current labels: muted grey
    StatusColumnLabel = { fg = "#8c8c8c", bg = "#2b2b2b" },
    -- the `▏` separator (non-current lines)
    StatusColumnBorder = { fg = "#ff4400", bg = "none" },
    StatusColumnBorderBump = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    -- search-instance counter
    StatusColumnSearch = { fg = "#2b2b2b", bg = "#ff4400", bold = true },
    -- leading space before the search glyph (Emacs sc-search-lead-space):
    -- matches the gutter background so it is invisible, NOT an orange block.
    StatusColumnSearchLead = { fg = "#2b2b2b", bg = "#2b2b2b" },
    -- inverted powerline caps (fg/bg swapped from the groups they sit beside),
    -- used ONLY for the two cap glyphs in the search line.
    StatusColumnSearchCap = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    StatusColumnCap = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    -- the thumb-scroll slice icon during search (inverted vs StatusColumnCap).
    StatusColumnSlice = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    -- mark chars
    StatusColumnMark = { fg = "#ff4400", bg = "#2b2b2b", bold = true },
    -- solid block appended after a mark (subtle dark, matches gutter bg)
    StatusColumnMarkBlock = { fg = "#2b2b2b", bg = "#2b2b2b" },
    -- gitsign symbol (orange fg, invisible bg) — distinct from the █ block
    StatusColumnGitsign = { fg = "#ff4400", bg = "none" },
    -- wrap icon / bolt
    StatusColumnWrap = { fg = "#ff4400", bg = "#2b2b2b" },
  }
  for name, opts in pairs(defs) do
    vim.api.nvim_set_hl(0, name, opts)
  end
end

-- =============================================================================
--  Label alphabet (faithful to Emacs sc--index-label)
-- =============================================================================

-- Punctuation labels used after a-z (Emacs sc--punct-labels).
local punct = {
  ".", ",", "@", "!", "#", "$", "%", "^", "&", "*",
  "(", ")", "-", "+", "=", "[", "]", "{", "}", ":",
  ";", "<", ">", "?", "/", "~",
}

--- Map a lowercase letter a-z to its SQUARED Nerd Font icon
--- (MDI alpha-X-box, U+F0B08 stride 1).  Non-letters are returned unchanged.
local function encircle(ch)
  local b = ch:byte()
  if b and b >= 97 and b <= 122 then
    return vim.fn.nr2char(0xF0B08 + (b - 97))
  end
  return ch
end

--- Convert a raw (padded) jump label into its DISPLAY form, squaring any
--- lowercase letters but leaving spaces/punctuation/multi-char padding intact.
function M.display_label(raw)
  return (raw:gsub("[a-z]", encircle))
end

--- Return the single-char label for a 0-based index N, mirroring
--- Emacs `sc--index-label`: 0->a, 25->z, 26->".", 27->",", ...
--- After a-z and punctuation are exhausted, fall back to multi-char (aa, ab, …).
--- These are the RAW labels used for jump matching; the DISPLAY glyph is
--- produced separately by `encircle` at render time.
local function index_label(n)
  if n < 26 then
    return string.char(97 + n)
  end
  local pidx = n - 26
  if pidx < #punct then
    return punct[pidx + 1]
  end
  -- Overflow: two-char labels.
  local remaining = pidx - #punct
  local a = math.floor(remaining / 26)
  local b = remaining % 26
  return string.char(97 + a) .. string.char(97 + b)
end

--- Convert a visible (top-to-bottom) 0-based index into a label, left-padded
--- to a fixed width so all labels occupy the same number of cells.
--- Uses DISPLAY width (encircled glyphs are multi-byte but 1 cell each).
local function padded_label(idx, width)
  local l = index_label(idx)
  local dw = vim.fn.strdisplaywidth(l)
  if dw < width then
    return l .. string.rep(" ", width - dw)
  end
  return l
end

-- =============================================================================
--  State
-- =============================================================================

-- `M.jump_active` is true while a `;` jump is in progress (bolt icon).
M.jump_active = false

-- `M.search_active` mirrors Emacs `sc--search-active`: true while a search
-- highlight is active, cleared by `:nohlsearch` (Emacs `evil-ex-nohighlight`).
M.search_active = false

-- =============================================================================
--  Visible-range + label mapping (STATIC top-to-bottom)
-- =============================================================================

--- Build the static label map: { [lnum] = "<label>", ... } for the current
--- window.  Labels are assigned by ABSOLUTE offset from the first visible line
--- (label = index of `lnum - first`), so they are PERMANENT per line and never
--- shift when the cursor moves.  The cursor line gets a label too, but it is
--- simply not displayed (the current-line branch handles it separately).
--- Emacs: `sc--make-pairs` over visible BOLs in order (no cursor skip).
function M.build_label_map()
  local win = vim.api.nvim_get_current_win()
  local first = vim.fn.line("w0", win) or 1
  local last = vim.fn.line("w$", win) or first

  local map = {}
  for lnum = first, last do
    map[lnum] = padded_label(lnum - first, 2)
  end
  return map
end

--- Return the static label a line has in top-to-bottom order (absolute offset
--- from the first visible line).  Same as the entry in `build_label_map`.
function M.label_for(lnum)
  local first = vim.fn.line("w0", 0) or 1
  return padded_label(lnum - first, 2)
end

-- =============================================================================
--  Marks (Emacs sc--build-mark-map)
-- =============================================================================

--- Return a map { [lnum] = "<markchar>" } for marks a-zA-Z on their lines.
---
--- Live marks are the SINGLE SOURCE OF TRUTH: the map is rebuilt from
--- `getpos()` every render, so `:delmarks` clears the gutter immediately (no
--- stale glyphs, no autocmd needed).
---
--- Recency is a TIEBREAKER only, never an override.  When several marks land on
--- the same line (e.g. local `a` and global `A`), the most RECENTLY SET one wins
--- — including a local mark overwriting a global one.  Recency comes from
--- `M._recent` (see `M.set_mark`); entries for marks that no longer exist are
--- ignored, so the cache can never resurrect a deleted mark.
function M.build_mark_map()
  local map = {}
  local cur_buf = vim.api.nvim_get_current_buf()

  -- Collect ALL live candidates per line: { [lnum] = { "a", "A" } }.
  local candidates = {}
  local function put(ch)
    local pos = vim.fn.getpos("'" .. ch)
    local lnum = pos and pos[2] or 0
    local mark_buf = pos and pos[1] or 0
    -- Cross-buffer guard: global marks carry their own bufnr, so only include
    -- the mark if it belongs to the current buffer (local marks have bufnr 0).
    if lnum and lnum > 0 and (mark_buf == 0 or mark_buf == cur_buf) then
      local list = candidates[lnum]
      if not list then
        list = {}
        candidates[lnum] = list
      end
      list[#list + 1] = ch
    end
  end

  -- Local a..z then global A..Z.
  for c = 97, 122 do put(string.char(c)) end
  for c = 65, 90 do put(string.char(c)) end

  -- Resolve collisions: most recently set mark wins; when both are untracked
  -- (e.g. restored from shada) the later local, then global, is deterministic.
  -- `_recent` is only consulted for marks that SURVIVED the live scan above,
  -- so a name listed here but deleted by `:delmarks` is simply never a
  -- candidate and can never bring back a dead glyph.
  for lnum, list in pairs(candidates) do
    local best, best_seq = nil, -1
    for _, ch in ipairs(list) do
      local seq = (M._recent and M._recent[ch]) or -1
      -- `>=` lets the last examined candidate (uppercase) win ties, which
      -- preserves the long-standing a..z-then-A..Z precedence.
      if seq >= best_seq then
        best, best_seq = ch, seq
      end
    end
    map[lnum] = best or list[1]
  end

  return map
end

-- Recency record: { [markchar] = monotonically increasing sequence number }.
-- Deliberately maps a mark NAME to a time, not a name to a line: if the mark
-- moves or is deleted, the entry simply stops being a candidate and is ignored.
M._recent = {}
M._recent_seq = 0

--- Mark a mark-name as the most recently set one.  Called by `M.set_mark` and
--- exposed so external mark-setting code can keep recency accurate.
function M.touch_mark(ch)
  M._recent_seq = M._recent_seq + 1
  M._recent[ch] = M._recent_seq
end

--- Set a mark, deleting any existing mark with the same name FIRST so there is
--- never a stale/duplicate mark.  Records recency so a fresh local mark wins
--- over an older global mark on the same line.
function M.set_mark()
  local ch = vim.fn.nr2char(vim.fn.getchar())
  if ch == "\27" or ch == "" then
    return
  end
  -- Delete any existing mark with this name (global + local shada entries).
  pcall(vim.cmd, "delmarks " .. ch)
  -- Set the fresh mark at the cursor.
  vim.cmd("normal! m" .. ch)
  -- Record recency so this mark wins over any other mark sharing its line
  -- (notably: a local mark overwriting a global one).
  M.touch_mark(ch)
  -- Defer the redraw to AFTER the keymap callback fully completes; a redraw
  -- inside a getchar()-consuming mapping may not flush immediately.
  vim.schedule(function()
    vim.cmd("redraw!")
  end)
end

-- =============================================================================
--  Search-instance counter (Emacs sc--search-instance-str)
-- =============================================================================

--- Shared search state: reads the `/` register (single source of truth, kept
--- in lockstep by `M.flash_jump_f` in general_functions.lua and by native
--- `/ * # g* g#`).  Returns the current-match ordinal (1-based), or nil.
---
--- The search counter is only shown while a search is "active"; running
--- `:nohlsearch` (Emacs `evil-ex-nohighlight`) clears `M.search_active` and
--- hides the counter without clearing the `/` register (so `n` still works).
function M.search_instance()
  -- Derive "active" directly from v:hlsearch (1 = highlights showing, 0 after
  -- :nohlsearch).  This is the single source of truth, so the counter only
  -- appears while highlights are active.
  if vim.v.hlsearch ~= 1 then
    return nil
  end
  local pattern = vim.fn.getreg("/")
  if pattern == nil or pattern == "" then
    return nil
  end

  local cur = vim.fn.line(".")
  local count = 0
  local found = nil
  local bufnr = vim.api.nvim_get_current_buf()
  local line_count = vim.api.nvim_buf_line_count(bufnr)

  -- Re-match from the top of the buffer (mirrors Emacs sc--search-instance-str,
  -- which walks point-min -> each match and counts up to the current one).
  for lnum = 1, line_count do
    -- Use :h search() semantics (wraps; here we scan linearly to count).
    -- `vim.fn.search` moves the cursor, so we use a non-mutating match via
    -- `vim.fn.matchstr`/`searchpos` on a per-line basis.  To keep it simple and
    -- non-mutating we call `searchpos` with 'n' flag (do not move).
    local line = vim.api.nvim_buf_get_lines(bufnr, lnum - 1, lnum, false)[1] or ""
    -- VerySmall regex via vim's own matching:
    local match_start = vim.fn.match(line, pattern)
    if match_start >= 0 then
      count = count + 1
      if lnum == cur then
        found = count
        break
      end
    end
  end

  if not found then
    return nil
  end

  -- Always a fixed 3-char string, so the search layout width never changes.
  -- Rightmost slot is "+" when >99 matches, otherwise the number is
  -- left-justified within a 3-char field (trailing spaces) — Emacs
  -- sc--search-instance-str pads AFTER the number, not before.
  local s = found > 99 and "99+" or tostring(found)
  return (s .. "   "):sub(1, 3)
end

-- =============================================================================
--  Scrollbar-thumb slice icon (Emacs sc--slice-icon)
-- =============================================================================

-- 8-band Nerd Font scrollbar-thumb glyphs, mirroring Emacs sc--slice-icon's
-- 9-state mapping (0..8).  Codepoints are in the Nerd Font private use area.
local slice_icons = {
  [0] = "󰄰", -- 󰄰 (top)
  [1] = "󰪞", -- 󰪞
  [2] = "󰪟", -- 󰪟
  [3] = "󰪠", -- 󰪠
  [4] = "󰪡", -- 󰪡
  [5] = "󰪢", -- 󰪢
  [6] = "󰪣", -- 󰪣
  [7] = "󰪤", -- 󰪤
  [8] = "󰪥", -- 󰪥 (bottom)
}

--- Return the slice icon for the current cursor position within the buffer
--- (0..1 progress -> 8 bands), mirroring Emacs `sc--slice-icon`.
function M.slice_icon()
  local line_count = vim.api.nvim_buf_line_count(0)
  local cur = vim.fn.line(".")
  local total = math.max(1, line_count - 1)
  local pct = (cur - 1) / total
  local band = math.floor(pct * 8)
  if band < 0 then band = 0 end
  if band > 8 then band = 8 end
  return slice_icons[band]
end

--- Return whether any flash.nvim state is currently active (visible).
--- flash.nvim does not expose a public "active" flag or event, but every live
--- jump keeps its State in `flash.state._states` with `visible == true` while
--- labels are pending.  This is a render-time read so it self-corrects on every
--- redraw and covers ALL flash modes (jump/char/treesitter/remote/...).
function M.flash_active()
  local ok, st = pcall(require, "flash.state")
  if not ok or not st or not st._states then
    return false
  end
  for state in pairs(st._states) do
    if state.visible then
      return true
    end
  end
  return false
end

--- Return the single-letter indicator for the current Vim mode as a SQUARED
--- Nerd Font (MDI alpha-X-box) glyph.
--- n=normal, i=insert, v=visual, o=operator-pending, c=command, t=terminal, etc.
--- While flash.nvim is active this is replaced by the search glyph (cf.
--- `M.flash_active` in `gutter_segment`).
function M.mode_letter()
  local mode = vim.fn.mode() -- e.g. "n", "i", "v", "V", "\22", "o", "c", "t", "R", "s"
  -- Map each mode to its alpha-X-box glyph (U+F0B08 is alpha-a-box, +1 per letter).
  local function box(ch)
    return vim.fn.nr2char(0xF0B08 + (ch:byte() - 97))
  end
  local map = {
    n = box("n"),
    i = box("i"),
    v = box("v"),
    V = box("v"),
    ["\22"] = box("v"), -- visual-block
    o = box("o"),
    c = box("c"),
    t = box("t"),
    R = box("r"),
    r = box("r"),
    s = box("s"),
    S = box("s"),
    ["\19"] = box("s"), -- select-block
  }
  return map[mode] or mode
end

--- Map a mark character (a-z / A-Z) to its SQUARED Nerd Font (MDI alpha) icon.
--- Lowercase `a` -> alpha-a-box (U+F0B08, stride 1), uppercase `A` ->
--- alpha-a-box-outline (U+F0BEB, stride 3).
--- Material Design Icons alpha-X-box / alpha-X-box-outline.
function M.mark_icon(ch)
  local b = ch:byte()
  if b >= 97 and b <= 122 then -- a-z
    return vim.fn.nr2char(0xF0B08 + (b - 97))
  elseif b >= 65 and b <= 90 then -- A-Z
    return vim.fn.nr2char(0xF0BEB + (b - 65) * 3)
  end
  return ch
end

--- Return the gitsigns sign character for a line (1-based), or nil if the line
--- has no git-change sign.  Uses gitsigns' OWN statuscolumn function, which
--- reads the live sign state dynamically (so it always shows the correct,
--- up-to-date symbol).
function M.gitsign_for(lnum)
  local ok, gs = pcall(require, "gitsigns")
  if not ok or not gs or not gs.statuscolumn then
    return nil
  end
  local ok2, str = pcall(gs.statuscolumn, 0, lnum)
  if not ok2 or not str or str == "" then
    return nil
  end
  -- Strip highlight markers (%#...#) and reset (%*) to leave the raw sign
  -- symbol(s) + padding.
  local sym = str:gsub("%%#.-#", ""):gsub("%%%*", "")
  -- Trim ALL surrounding whitespace so the sign is a single bare glyph that
  -- occupies the same 1-cell width as the █ placeholder (prevents line shift).
  sym = vim.trim(sym)
  if sym == "" then
    return nil
  end
  return sym
end

-- =============================================================================
--  statuscol segment functions
-- =============================================================================

--- Render the FULL gutter string for a line, reproducing emacs/statuscolumn.el's
--- `line-prefix` layout exactly.  Per line the prefix is one 8-cell string:
---
---   current line (normal):  SP SP MARK SP ICON SP ┣ SP           (mark BEFORE icon)
---   current line (search):  SP        MARK   SEARCH(3) ┣ SP      (mark at pos 3)
---   non-current line:       SP SP MARK SP LABEL      │ SP       (mark BEFORE label)
---
--- MARK is always at cell 3 (left of both the label and the icon), which is
--- why a marked line shows its mark glyph to the LEFT of the jump label.
--- The scrollbar/bolt icon appears ONLY on the current line, two cells left of
--- the `┣` bump (i.e. after MARK + one space).
function M.gutter_segment(args)
  ensure_highlights()
  local lnum = args.lnum
  local cursor = vim.fn.line(".")
  local mark = M.build_mark_map()[lnum]
  local markstr = mark and M.mark_icon(mark) or " "

  -- Bookmark glyph (config/neural_bookmarks), port of `bookmarks-line-glyph`.
  -- Replaces the `│` separator on a bookmarked line so the icon occupies the
  -- same cell the separator would, keeping the cell grid stable.
  local bm_glyph, bm_hl = require("config.neural_bookmarks").line_glyph(lnum)
  local sep_glyph = bm_glyph or mark and M.mark_icon(mark) or "│"
  local sep_hl = bm_hl and ("%#" .. bm_hl .. "#")
    or (mark and "%#StatusColumnMark#" or nil)

  -- The gitsign (or █ placeholder) is rendered at the 2ND CELL of every state.
  local gs = M.gitsign_for(lnum)
  local gitsign = gs
    and ("%#StatusColumnGitsign#" .. gs)
    or "%#StatusColumnMarkBlock#█"

  -- Wrapped continuation lines: [space][gitsign][3 spaces][├ or │].
  --
  -- Only the CURRENT line's continuations get the `├` bump, so the branch
  -- visually belongs to the cursor line.  Continuations of any OTHER line draw
  -- the plain `│` spine instead, so the gutter reads as one continuous rule
  -- rather than a stack of tree branches.
  if args.virtnum and args.virtnum ~= 0 then
    local glyph = lnum == cursor and "├" or "│"
    return "%#StatusColumnBorderBump# " .. gitsign .. "%#StatusColumnBorderBump#   " .. glyph
  end

  if lnum == cursor then
    -- Current line (search-active and normal are IDENTICAL):
    --   [space][gitsign][space][mode letter][space][├]
    --
    -- The final cell is a BORDER BUMP (`├`) rather than the plain `│` rule,
    -- so the current line visibly branches off the gutter's vertical spine —
    -- the same glyph the wrapped-continuation lines above use.
    --
    -- A mark or bookmark still WINS that cell (it is more specific information
    -- than "you are here"); only the unmarked case falls back to `├`.
    local sep = sep_glyph
    local sephl = sep_hl
    if not sep_hl then
      sep = "├"
      sephl = "%#StatusColumnBorderBump#"
    end
    -- While flash is pending, swap the mode letter for the search glyph.
    local icon = M.flash_active() and "󰩉" or M.mode_letter()
    return "%#StatusColumnSearchLead# " .. gitsign
      .. "%#StatusColumnSearchLead# "
      .. "%#StatusColumnSlice#" .. icon
      .. "%#StatusColumnCap# "
      .. sephl .. sep
  end

  -- Non-current line: [space][gitsign][space][label][│/mark]
  local labels = M.build_label_map()
  local label = labels[lnum] or "  "
  local sep = sep_glyph
  local sephl = sep_hl or "%#StatusColumnBorder#"
  return "%#StatusColumnLabel# " .. gitsign
    .. "%#StatusColumnLabel# "
    .. "%#StatusColumnLabel#" .. M.display_label(label)
    .. sephl .. sep .. " "
end


-- =============================================================================
--  Jump (replaces vai.jump.start)
-- =============================================================================

-- Helper: compare a single-byte character to an integer codepoint
-- (vim.fn.getcharstr returns a string, possibly multi-byte).
local function byte_equals(s, code)
  return #s == 1 and s:byte() == code
end

--- Single-char jump: read keys until a unique label matches, then move the
--- cursor.  Labels are STATIC so the map stays fixed during input.
--- Emacs: `sc-avy-goto-line`.
function M.jump()
  ensure_highlights()
  local labels = M.build_label_map()
  if vim.tbl_isempty(labels) then
    vim.notify("statuscolumn: no lines to jump to", vim.log.levels.WARN)
    return
  end

  -- Record current position to the jumplist (so C-o returns here).
  -- (No `normal! m'`: the native jumplist is orphaned; the custom ring is the
  -- single source of truth.)
  local ok, jump = pcall(require, "config.jumplist")
  if ok and jump and jump.push then jump.push() end

  -- Invert: label -> lnum.
  local by_label = {}
  for lnum, label in pairs(labels) do
    label = vim.trim(label)
    by_label[label] = lnum
  end

  M.jump_active = true
  vim.cmd("redraw")

  local input = ""
  while true do
    local ok, ch = pcall(vim.fn.getcharstr)
    if not ok or ch == "\27" or ch == "\x1b" or byte_equals(ch, 3) then -- ESC / Ctrl-C
      M.jump_active = false
      vim.cmd("redraw")
      return
    end
    if ch == "" then
      break
    end
    input = input .. ch

    -- Find all labels starting with `input`.
    local matches = {}
    for label, lnum in pairs(by_label) do
      if label:sub(1, #input) == input then
        table.insert(matches, { label = label, lnum = lnum })
      end
    end

    if #matches == 0 then
      M.jump_active = false
      vim.cmd("redraw")
      vim.notify('statuscolumn: no label "' .. input .. '"', vim.log.levels.WARN)
      return
    end

    if #matches == 1 then
      local target = matches[1].lnum
      M.jump_active = false
      vim.cmd("redraw")
      local mode = vim.fn.mode(true)
      vim.api.nvim_win_set_cursor(0, { target, 0 })
      if mode:match("[vVoO]") then
        vim.cmd("normal! ^")
      end
      -- Record the destination line we arrived at.
      if ok and jump and jump.arrive then
        jump.arrive()
      end
      return
    end

    -- Still ambiguous: keep waiting for the next char (preview handled by
    -- redraw; Emacs simply narrows candidates).
    vim.cmd("redraw")
  end

  M.jump_active = false
  vim.cmd("redraw")
end

-- =============================================================================
--  Search-active tracking (Emacs sc--search-activate / sc--search-deactivate)
-- =============================================================================

--- Wire autocmds that toggle `M.search_active` on/off, mirroring Emacs's
--- advice on evil-ex-search / evil-search / evil-ex-nohighlight.
---
--- Rather than override any of your search keymaps (which would break the
--- `nzz`/`Nzz`/`*zzv` bindings), we derive "active" from `vim.v.hlsearch`:
--- nvim sets `v:hlsearch` to 1 while search highlights are showing and drops
--- it to 0 after `:nohlsearch` (until the next search reactivates it).  This is
--- the faithful analogue of Emacs's `:noh` (`evil-ex-nohighlight`).
function M.setup_search_hooks()
  -- `M.search_active` is refreshed lazily inside M.search_instance(); this
  -- hook only forces a redraw so the gutter updates the moment the user runs
  -- `:nohlsearch` (or a new search).
  local group = vim.api.nvim_create_augroup("StatusColumnSearch", { clear = true })
  vim.api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    callback = function()
      vim.schedule(function()
        -- Re-evaluate active state and repaint the status column.
        M.search_active = (vim.v.hlsearch == 1)
        vim.cmd("redrawstatus")
      end)
    end,
  })
end

--  Setup: wire into statuscol.nvim
-- =============================================================================

--- Configure the statuscolumn (called from the statuscol plugin's config).
--- Replaces the old vai-based labels with M's static labels + new elements.
--- We set the statuscolumn DIRECTLY (no statuscol.nvim caching layer) so the
--- mark/label/gitsign updates render immediately on every redraw.
function M.setup(opts)
  opts = opts or {}

  ensure_highlights()
  M.setup_search_hooks()

  -- Direct statuscolumn expression: re-evaluates on every redraw with NO
  -- statuscol.nvim tick-gated cache, so marks/labels/gitsigns update at once.
  vim.o.statuscolumn = [[%{%v:lua.require('config.neural_bookmarks.neural_interface').render()%}]]
end

--- Entry point for the statuscolumn %{...} expression.  Builds the args table
--- from `v:lnum`/`v:virtnum` and renders the full gutter for the current line.
function M.render()
  local args = {
    lnum = vim.v.lnum,
    virtnum = vim.v.virtnum or 0,
    relnum = vim.v.relnum,
  }
  return M.gutter_segment(args)
end

--- Diagnostic: print the current mark state for the cursor line (run
--- `:lua require('config.neural_bookmarks.neural_interface').debug_marks()` to see which mark
--- would be shown and why).
function M.debug_marks()
  local line = vim.fn.line(".")
  local map = M.build_mark_map()
  print(string.format(
    "line %d: mark=%q, recent_seq=%s, cur_buf=%s",
    line, tostring(map[line]),
    tostring(M._recent[map[line] or ""]),
    tostring(vim.api.nvim_get_current_buf())))
end

return M
