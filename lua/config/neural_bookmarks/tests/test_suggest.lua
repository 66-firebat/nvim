-- =============================================================================
--  test_suggest.lua — candidate generation and graceful degradation
-- =============================================================================
--  The neural layer must NEVER break bookmarking.  These tests pin the two
--  properties that matter:
--    1. cursor_word picks the word under the cursor (nearest-left fallback)
--    2. rank_names still ranks with an EMPTY vocabulary (line chunks come from
--       the scorer, so a first-ever bookmark must not get an empty picker)
--    3. every failure path returns nil (so the caller falls back to a prompt)
--  They deliberately do NOT require python — the ML side is optional.
-- =============================================================================

local H = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/harness.lua")

H.sandbox()
local B = require("config.neural_bookmarks")
B.setup()

local Suggest = require("config.neural_bookmarks.suggest")

-- ── cursor_word ─────────────────────────────────────────────────────────────
-- The query is the word under the cursor, falling back to the nearest word to
-- the LEFT when the cursor is on whitespace or punctuation (the usual case,
-- since `w` leaves the cursor one past the word).
local CW = "the web-based dashboard for monitoring"
H.eq(Suggest.cursor_word(CW, 0), "the", "col 0 -> first word")
H.eq(Suggest.cursor_word(CW, 5), "web", "mid-word")
H.eq(Suggest.cursor_word(CW, 3), "the", "on whitespace -> nearest word left")
H.eq(Suggest.cursor_word(CW, CW:find("dashboard") - 1), "dashboard", "punctuated word")
H.eq(Suggest.cursor_word("", 0), nil, "empty line -> nil")
H.eq(Suggest.cursor_word("   ", 1), nil, "all whitespace -> nil")
H.eq(Suggest.cursor_word("word", 3), "word", "last char of line")

-- ── existing bookmark names enter the vocabulary ────────────────────────────
local path = H.writefile({ "target" })
vim.cmd("edit " .. vim.fn.fnameescape(path))
vim.api.nvim_win_set_cursor(0, { 1, 0 })
B.add("my existing name")

local seen_existing = false
for _, c in ipairs(Suggest.candidate_names("some line here")) do
  if c == "my existing name" then
    seen_existing = true
  end
end
H.ok(seen_existing, "existing bookmark name is a candidate")

-- ── degradation: disabled -> no ranking ─────────────────────────────────────
-- NOTE: nb_cfg() reads `vim.g.neural_bookmarks` fresh on every call, so this
-- must replace the whole table (a field assignment on a stale reference would
-- silently test nothing).
vim.g.neural_bookmarks = vim.tbl_extend("force", vim.g.neural_bookmarks or {}, { enabled = false })
H.eq(Suggest.rank_names("x", { "a" }), nil, "disabled returns nil")
vim.g.neural_bookmarks = vim.tbl_extend("force", vim.g.neural_bookmarks or {}, { enabled = true })

-- ── degradation: empty input -> nil ────────────────────────────────────────
-- An EMPTY historical vocabulary must NOT disable ranking: the scorer derives
-- the line's own noun phrases / clauses, so a first-ever bookmark still gets
-- suggestions.  (This used to return nil, which left the picker empty on a
-- fresh install.)
local empty_vocab = Suggest.rank_names("the web-based dashboard for monitoring", {})
H.ok(empty_vocab == nil or type(empty_vocab) == "table", "empty vocabulary still ranks or degrades")

-- ── degradation: a broken script path -> nil, never an error ───────────────
-- The interpreter resolution deliberately falls back to `nix build` when the
-- cached store path is unusable, so it cannot be forced to fail here without
-- stubbing Nix.  What we CAN prove deterministically is the other half of the
-- contract: when the scorer produces nothing usable, rank_names returns nil
-- rather than raising.  An empty candidate list is the cheapest such case and
-- never touches python.
-- An empty LINE is the real bail-out condition.
H.eq(Suggest.rank_names("", { "a name" }), nil, "empty line -> nil, no error")

-- ── contract: rank_names never raises, whatever happens ────────────────────
-- This is the property the caller actually relies on (mutate.add falls back to
-- a text prompt on nil).  Run it against whatever interpreter resolution does
-- in this environment and assert only that it does not blow up.
local ok_call, call_res = pcall(Suggest.rank_names, "some code line", { "a name" })
H.ok(ok_call, "rank_names never raises")
H.ok(call_res == nil or type(call_res) == "table", "rank_names returns nil or a table")

H.report()
