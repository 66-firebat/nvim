-- =============================================================================
--  test_verify.lua — the ok / moved / changed / missing decision matrix
-- =============================================================================
--  This is the highest-value test: verification decides whether a bookmark is
--  trustworthy, and getting it wrong is silent (a stale bookmark looks fine).
--
--  Each case writes a file, bookmarks a line, then MUTATES the file on disk
--  (with the buffer closed) and asserts the resulting status.
-- =============================================================================

local H = dofile(vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/harness.lua")

H.sandbox()
local B = require("config.neural_bookmarks")
B.setup()

local Verify = require("config.neural_bookmarks.verify")

--- Bookmark the middle line of BEFORE, close the buffer, rewrite the file with
--- AFTER, and return the resulting verification status.
local function case_status(before, after)
  local path = H.writefile(before)
  vim.cmd("edit " .. vim.fn.fnameescape(path))
  local mid = math.floor(#before / 2) + 1
  vim.api.nvim_win_set_cursor(0, { mid, 0 })
  B.add("t")

  -- Close the buffer so verification reads from disk, not a live buffer.
  vim.cmd("enew")
  pcall(vim.cmd, "bwipeout! " .. vim.fn.bufnr(path))

  if after then
    vim.fn.writefile(after, path)
  end
  B.invalidate_status()

  local record
  for _, r in ipairs(B.all()) do
    if r.path == vim.uv.fs_realpath(path) or r.path == path then
      record = r
    end
  end
  if not record then
    return "NO_RECORD"
  end
  local status = Verify.verify(record.path, record.lnum, record.line, record.ctx, record.anchor)
  -- Clear the store so the next case starts clean.
  for _, r in ipairs(B.all()) do
    B.delete_record(r.path, r.name)
  end
  return status
end

local OK = Verify.STATUS_OK
local MOVED = Verify.STATUS_MOVED
local CHANGED = Verify.STATUS_CHANGED
local MISSING = Verify.STATUS_MISSING

-- ── untouched ───────────────────────────────────────────────────────────────
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "a", "TARGET LINE", "c" }), OK, "identical file")
H.eq(case_status({ "  TARGET LINE" }, { "TARGET LINE" }), OK, "reindented only")
H.eq(case_status({ "a  b   c" }, { "a b c" }), OK, "whitespace only")

-- ── edited in place -> changed ──────────────────────────────────────────────
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "a", "TARGET LANE", "c" }), CHANGED, "small edit")
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "a", "TARGET LINE plus extra", "c" }), CHANGED, "appended")
H.eq(case_status({ "a", "TARGET LINE with more", "c" }, { "a", "TARGET LINE with", "c" }), CHANGED, "truncated")
H.eq(case_status({ "local x = foo(bar)" }, { "local x = foo(baz)" }), CHANGED, "real code edit")
H.eq(case_status({ "For a scalar linear update the fixed point solves" },
  { "For a scalar linear update the fixed point is found" }), CHANGED, "prose reworded")

-- ── shifted -> moved ────────────────────────────────────────────────────────
H.eq(case_status({ "a", "b", "TARGET LINE", "c" }, { "TARGET LINE", "c" }), MOVED, "2 lines above deleted")
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "a", "c", "TARGET LINE" }), MOVED, "line moved down")

-- ── gone -> missing ─────────────────────────────────────────────────────────
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "a", "c" }), MISSING, "line deleted")
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "a", "xyzzy qwerty nothing", "c" }), MISSING, "replaced unrelated")
H.eq(case_status({ "a", "TARGET LINE", "c" }, { "" }), MISSING, "file emptied")
H.eq(case_status({ "alpha beta gamma delta" }, { "one two three four five six" }), MISSING, "whole file rewritten")

H.report()
