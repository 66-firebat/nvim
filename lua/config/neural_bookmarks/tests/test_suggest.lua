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
vim.g.neural_bookmarks.enabled = false
H.eq(Suggest.rank_names("x", { "a" }), nil, "disabled returns nil")
vim.g.neural_bookmarks.enabled = true

-- ── degradation: no python -> nil, no error ────────────────────────────────
vim.g.neural_bookmarks.python = "/nonexistent/python3"
-- Clear the cached interpreter so find_python re-resolves.
Suggest._reset_python_cache()
local ok, res = pcall(Suggest.rank_names, "some line", { "a name" })
H.ok(ok, "rank_names does not raise without python")
H.eq(res, nil, "rank_names returns nil without python")

-- ── degradation: empty input -> nil ────────────────────────────────────────
H.eq(Suggest.rank_names("x", {}), nil, "no candidates returns nil")

H.report()
