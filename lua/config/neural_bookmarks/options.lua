-- =============================================================================
--  neural_bookmarks/options.lua — settings for the neural bookmark feature
-- =============================================================================
--  SOURCED EXPLICITLY from lua/config/options.lua:
--
--      require("config.neural_bookmarks.options")
--
--  Keeping the settings here (rather than inline in config/options.lua) means
--  the whole neural-bookmark feature — code, options and tests — lives in one
--  directory, and you can read everything it can be tuned by in one file.
--
--  These values are pushed to `vim.g.neural_bookmarks`, which is what the Lua
--  modules read at runtime (see neural_bookmarks/suggest.lua `nb_cfg()`).
-- =============================================================================

local M = {}

--- Defaults.  Also duplicated (as a fallback) inside suggest.lua so the module
--- still behaves sensibly if this file is never sourced.
---@type table
M.defaults = {
  -- Master switch.  false = plain text prompt, no Python involved at all.
  enabled = true,

  -- Lines of buffer context (split above/below the cursor) fed to the model
  -- alongside the cursor line.
  --
  -- WHY 66: a single line is often too little signal ("}" or "return"), while
  -- a screenful of surrounding code carries the actual intent.  In testing,
  -- adding context moved a correct guess from noise to 0.645.  The cursor line
  -- is double-weighted in the query, so more context cannot drown it out.
  context_lines = 66,

  -- How many words either side of the CURSOR WORD form the search query.
  --
  -- WHY 3: the query used to be the whole line, which for a 160-word paragraph
  -- dilutes the signal across every topic it mentions — everything scored
  -- mediocre and the ranking was meaningless.  The query is now the word under
  -- your cursor plus this many words either side, which is how a person
  -- actually decides a name: put the cursor on "dashboard" and name that.
  --
  --   0  -> the cursor word alone (precise, but short words get ambiguous)
  --   3  -> word + 3 either side (default; enough context to disambiguate)
  --  -1  -> ignore the cursor, use the whole line (old behaviour)
  query_context_words = 3,

  -- Minimum cosine score for a suggestion to be shown.
  --
  -- WHY 0.35: measured clusters are 0.50-0.75 for genuinely related names and
  -- 0.04-0.20 for unrelated ones.  0.35 sits in the empty gap between them.
  noise_threshold = 0.35,

  -- How many suggestions the name picker shows.
  --
  -- WHY 6: enough to cover the plausible namings for a line without turning
  -- the picker into a wall of low-confidence noise.  Suggestions are sorted by
  -- score and already filtered by `noise_threshold`, so this is an upper bound
  -- — a line with nothing relevant may show fewer (it always shows at least
  -- the raw line, so the picker is never empty).
  max_results = 6,

  -- Longest suggestion, in characters (applied in bookmark_suggest.py).
  --
  -- WHY 70: a candidate built from a long paragraph can run to hundreds of
  -- characters, which is unreadable in a picker row and actively hides the
  -- difference between similar names — two names sharing a 100-char prefix look
  -- identical once the row is clipped by the window width.  Truncation happens
  -- in the scorer with an ellipsis (…) so what you see is what gets stored.
  -- Set 0 for no limit.
  max_name_chars = 70,

  -- Pre-built Python environment.  Empty = auto-detect (see README "Neural
  -- Bookmarks"): a cached store path, else `nix build` once.
  python = "",
}

--- Apply the settings to `vim.g.neural_bookmarks`.
---@param overrides? table  merged over M.defaults
---@return table
function M.apply(overrides)
  local cfg = vim.tbl_deep_extend("force", M.defaults, overrides or {})
  vim.g.neural_bookmarks = cfg
  return cfg
end

-- Apply the defaults on require (config/options.lua calls this).
M.apply()

return M
