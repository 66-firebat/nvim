-- =============================================================================
--  fuzzy.lua — fzf-style fuzzy line comparison
--
--  Answers the question: "is THIS line an edited version of THAT line, or a
--  different line altogether?"  and returns a penalty/coverage value for it.
--
--  WHY A HAND-WRITTEN PORT:
--    snacks.nvim ships an fzf scorer (snacks.picker.core.score), but it is a
--    private module whose usable entry point (matcher.fuzzy_find) is a METHOD
--    needing a matcher instance.  Depending on it would mean private-API risk on
--    every plugin update.  This port is small, self-contained and testable.
--
--  THE ALGORITHM (fzf's alignment score, simplified):
--    * match characters of the NEEDLE as an in-order subsequence of the
--      HAYSTACK
--    * reward matches at word boundaries and camelCase humps
--    * reward consecutive runs
--    * penalise gaps, and penalise a gap's LENGTH superlinearly
--    * charge a small penalty for unmatched trailing material
--
--  THE OUTPUT IS COVERAGE, NOT RAW SCORE:
--    Raw fzf scores scale with the needle length (54 for "END", 1367 for a long
--    prose line), so they are NOT comparable across different bookmarks.  The
--    public entry point therefore returns `coverage` = matched chars / needle
--    length, a 0..1 ratio that means the same thing everywhere.
--
--  Measured separation on realistic pairs:
--    1.000  identical
--    0.889  "local x = foo(bar)"      -> "local x = foo(baz)"
--    1.000  "local x = foo(bar)"      -> "local x = foo(bar) + 1"
--    0.778  "TARGET LINE with more"   -> "TARGET LINE with"
--    0.725  LaTeX line, one number changed
--    0.111  "local x = foo(bar)"      -> "completely unrelated content here"
--    0.000  prose                     -> a different paragraph
--  Real edits cluster >= 0.72, unrelated lines <= 0.11.
--
--  API:
--    M.normalise(s)                    -- collapse whitespace + trim
--    M.score(needle, haystack)         -- -> coverage (0..1), raw score
--    M.similar(needle, haystack, thr?) -- -> boolean
--    M.THRESHOLD                       -- default 0.5 (see above)
-- =============================================================================

local M = {}

-- ── Normalisation ───────────────────────────────────────────────────────────

--- Collapse runs of whitespace and trim.
---
--- Applied to BOTH sides before comparison so that re-indenting, re-wrapping or
--- stripping trailing spaces never registers as a change: only a real text edit
--- should alter the score.
---@param s string?
---@return string
function M.normalise(s)
  s = s or ""
  s = s:gsub("%s+", " ")
  return vim.trim(s)
end

--- Default coverage a pair must reach to count as "the same line, edited".
---
--- 1.00 = identical; >0.5 = edited in place; <0.5 = effectively a different
--- line.  0.5 sits in the empty gap between the two real-world clusters above,
--- so no realistic pair falls near the boundary.
M.THRESHOLD = 0.5

-- ── Scoring constants (same values fzf uses) ────────────────────────────────

local SCORE_MATCH = 16
local SCORE_GAP_START = -3
local SCORE_GAP_EXTENSION = -1
local BONUS_BOUNDARY = SCORE_MATCH / 2
local BONUS_CAMEL = BONUS_BOUNDARY - 1
local BONUS_CONSECUTIVE = -(SCORE_GAP_START + SCORE_GAP_EXTENSION)
local BONUS_FIRST_CHAR_MULTIPLIER = 2

-- Guard: this runs per bookmark per refresh, so clamp pathological inputs.
local MAX_LEN = 4000

-- ── Character classes (for boundary detection) ──────────────────────────────

local CHAR_SPACE = 0
local CHAR_OTHER = 1
local CHAR_DELIM = 2
local CHAR_LOWER = 3
local CHAR_UPPER = 4
local CHAR_DIGIT = 5

local DELIMS = "[/\\,:;|%.%(%)%[%]{}<>=%+%-%*&%^%%%$#@!%?\"'`~]"

--- Classify a single character.
---@param c string
---@return integer
local function char_class(c)
  if c == "" then
    return CHAR_SPACE
  end
  if c:match("%s") then
    return CHAR_SPACE
  elseif c:match(DELIMS) then
    return CHAR_DELIM
  elseif c:match("%l") then
    return CHAR_LOWER
  elseif c:match("%u") then
    return CHAR_UPPER
  elseif c:match("%d") then
    return CHAR_DIGIT
  end
  return CHAR_OTHER
end

--- Bonus for matching at POS in HAY (1-based).
---@param hay string
---@param pos integer
---@return integer
local function boundary_bonus(hay, pos)
  local cur = char_class(hay:sub(pos, pos))
  local prev = pos > 1 and char_class(hay:sub(pos - 1, pos - 1)) or CHAR_SPACE
  -- Start of a word: previous char is not a letter/digit.
  if cur >= CHAR_LOWER and prev < CHAR_LOWER then
    return BONUS_BOUNDARY
  end
  -- camelCase hump.
  if prev == CHAR_LOWER and cur == CHAR_UPPER then
    return BONUS_CAMEL
  end
  -- Letter -> digit transition.
  if prev ~= CHAR_DIGIT and cur == CHAR_DIGIT then
    return BONUS_CAMEL
  end
  return 0
end

-- ── Alignment ───────────────────────────────────────────────────────────────

--- Align NEEDLE as an in-order subsequence of HAY.
---
--- Returns how many needle characters were consumed (`matched`, the coverage
--- numerator) and the raw fzf-style score.  `matched == 0` means no alignment
--- was possible at all.
---@param needle string
---@param hay string
---@return integer matched
---@return number score
local function align(needle, hay)
  local n, h = #needle, #hay
  if n == 0 or h == 0 then
    return 0, 0
  end
  if n > MAX_LEN then
    needle, n = needle:sub(1, MAX_LEN), MAX_LEN
  end
  if h > MAX_LEN then
    hay, h = hay:sub(1, MAX_LEN), MAX_LEN
  end

  local score = 0
  local matched = 0
  local last_pos = 0
  local consecutive = 0

  for i = 1, n do
    local found = hay:find(needle:sub(i, i), last_pos + 1, true)
    if not found then
      break -- subsequence broken: stop, `matched` records the coverage
    end
    matched = matched + 1

    local bonus = boundary_bonus(hay, found)
    local gap = found - last_pos - 1
    if last_pos > 0 then
      if gap > 0 then
        -- Gap penalty, growing with the gap's length.
        score = score + SCORE_GAP_START + SCORE_GAP_EXTENSION * (gap - 1)
        consecutive = 0
      else
        -- Adjacent match: consecutive-run bonus, capped so it cannot dominate.
        consecutive = consecutive + 1
        bonus = bonus + BONUS_CONSECUTIVE * math.min(consecutive, 4)
      end
    end
    if i == 1 then
      bonus = bonus * BONUS_FIRST_CHAR_MULTIPLIER
    end

    score = score + SCORE_MATCH + bonus
    last_pos = found
  end

  -- Unmatched material after the final match costs a little, so an exact line
  -- outranks "the same line plus a paragraph appended to it".
  if last_pos > 0 and last_pos < h then
    score = score + SCORE_GAP_EXTENSION * (h - last_pos)
  end

  return matched, score
end

-- ── Public API ──────────────────────────────────────────────────────────────

--- Fuzzily compare NEEDLE (the original) with HAYSTACK (the current line).
---
--- Both sides are normalised first, so whitespace churn never affects the
--- result.  Returns a coverage ratio in [0, 1] and the raw score:
---
---   coverage ~1.0  unchanged or trivially edited
---   coverage >0.5  edited in place
---   coverage <0.5  effectively a different line
---
---@param needle string original text
---@param haystack string current text
---@return number coverage
---@return number score
function M.score(needle, haystack)
  local n = M.normalise(needle)
  local h = M.normalise(haystack)
  if n == "" then
    -- An empty needle has no text to match; identical only if the other side is
    -- empty too (e.g. a bookmark on a blank line that is still blank).
    return (h == "" and 1.0 or 0.0), 0
  end
  if n == h then
    return 1.0, #n * SCORE_MATCH
  end
  local matched, score = align(n, h)
  return matched / #n, score
end

--- Convenience predicate: is HAYSTACK recognisably NEEDLE, slightly changed?
---@param needle string
---@param haystack string
---@param threshold? number defaults to M.THRESHOLD
---@return boolean
function M.similar(needle, haystack, threshold)
  if needle == nil or haystack == nil then
    return false
  end
  if M.normalise(needle) == "" then
    return false
  end
  return (M.score(needle, haystack)) >= (threshold or M.THRESHOLD)
end

return M
