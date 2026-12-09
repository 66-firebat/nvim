-- =============================================================================
--  test_suggest.lua — candidate generation and graceful degradation
-- =============================================================================
--  The neural layer must NEVER break bookmarking.  These tests pin the two
--  properties that matter:
--    1. candidates are built from existing names + the line's first n_words
--    2. every failure path returns nil (so the caller falls back to a prompt)
--  They deliberately do NOT require python — the ML side is optional.
-- =============================================================================

local H = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/harness.lua")

H.sandbox()
local B = require("config.neural_bookmarks")
B.setup()

local Suggest = require("config.neural_bookmarks.suggest")

-- ── candidate generation ────────────────────────────────────────────────────
vim.g.neural_bookmarks = vim.tbl_extend("force", vim.g.neural_bookmarks or {}, {
  enabled = true,
  n_words = 4,
})

local cands = Suggest.candidate_names("alpha beta gamma delta epsilon zeta")
H.ok(#cands >= 1, "at least one candidate")

-- The line-derived phrase must respect n_words.
local found_phrase = false
for _, c in ipairs(cands) do
  if c == "alpha beta gamma delta" then
    found_phrase = true
  end
end
H.ok(found_phrase, "phrase uses exactly n_words words")

-- No 5-word variant should exist.
for _, c in ipairs(cands) do
  H.ok(c ~= "alpha beta gamma delta epsilon", "phrase does not exceed n_words")
end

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
H.eq(Suggest.rank_names("x", {}), nil, "no candidates returns nil")

-- ── degradation: a broken script path -> nil, never an error ───────────────
-- The interpreter resolution deliberately falls back to `nix build` when the
-- cached store path is unusable, so it cannot be forced to fail here without
-- stubbing Nix.  What we CAN prove deterministically is the other half of the
-- contract: when the scorer produces nothing usable, rank_names returns nil
-- rather than raising.  An empty candidate list is the cheapest such case and
-- never touches python.
H.eq(Suggest.rank_names("line", {}), nil, "empty candidates -> nil, no error")

-- ── contract: rank_names never raises, whatever happens ────────────────────
-- This is the property the caller actually relies on (mutate.add falls back to
-- a text prompt on nil).  Run it against whatever interpreter resolution does
-- in this environment and assert only that it does not blow up.
local ok_call, call_res = pcall(Suggest.rank_names, "some code line", { "a name" })
H.ok(ok_call, "rank_names never raises")
H.ok(call_res == nil or type(call_res) == "table", "rank_names returns nil or a table")

H.report()
