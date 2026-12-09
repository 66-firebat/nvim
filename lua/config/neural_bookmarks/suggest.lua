-- =============================================================================
--  neural_bookmarks/suggest.lua — neural bookmark-name suggestions
-- =============================================================================
--  Ranks candidate names by semantic similarity to the code under the cursor,
--  using bookmark_suggest.py (static Model2Vec embeddings, CPU only).
--  See the "Neural Bookmarks" section of the README for the full explanation,
--  the Nix setup, and the tunable parameters.
--
--  CANDIDATES come from two places:
--    1. names you have already used          (the useful prior)
--    2. the first `n_words` words of the line (lets buffer TEXT propose names)
--
--  EVERYTHING IS BEST-EFFORT.  Any failure — no python, no model, timeout, bad
--  JSON — falls back to the plain text prompt.  Bookmarks must never stop
--  working because the ML side is unhappy.
-- =============================================================================

local M = {}

local api = vim.api

local Store = require("config.neural_bookmarks.store")

local function nb_cfg()
  return vim.g.neural_bookmarks or {
    enabled = true,
    context_lines = 66,
    n_words = 66,
    noise_threshold = 0.35,
    python = "",
  }
end

--- Resolved python interpreter for the suggestion script (cached per session).
local py_cache = nil

--- Locate a python3 that can `import numpy, tokenizers, safetensors`.
---
--- ORDER:
---   1. `g:neural_bookmarks.python`  (explicit path in options.lua)
---   2. a previously-built store path recorded at
---      stdpath("cache")/bookmark_python.txt
---   3. `nix build .#devShells.<system>.bookmarks` (slow, ONCE per session —
---      afterwards the path is written to the cache file)
---
--- `nix build` rather than `nix develop`: `mkShell` produces a FILE, not a
--- runnable env, so the shell cannot be exec'd directly.  What we need is the
--- `python3.withPackages` derivation, which IS directly executable.
---@return string? path
function M.find_python()
  if py_cache ~= nil then
    return py_cache ~= "" and py_cache or nil
  end

  local cfg = nb_cfg()
  if cfg.python and cfg.python ~= "" and vim.fn.executable(cfg.python) == 1 then
    py_cache = cfg.python
    return py_cache
  end

  local cache_file = vim.fn.stdpath("cache") .. "/bookmark_python.txt"
  local ok_read, lines = pcall(vim.fn.readfile, cache_file)
  if ok_read and lines and lines[1] then
    local p = vim.trim(lines[1]) .. "/bin/python3"
    if vim.fn.executable(p) == 1 then
      py_cache = p
      return py_cache
    end
  end

  -- Build once, from THIS repo's own flake.
  --
  -- This file lives at <repo>/lua/config/neural_bookmarks/suggest.lua, so the
  -- repo root is FOUR levels up.  It previously looked two levels further (at
  -- the enclosing NixOS dotfiles repo) — that was wrong: the flake belongs to
  -- the nvim config, which is the path this resolves to now.
  local here = debug.getinfo(1, "S").source:sub(2)
  local repo = vim.fn.fnamemodify(here, ":h:h:h:h") -- <repo>
  if vim.fn.filereadable(repo .. "/flake.nix") == 0 then
    py_cache = ""
    return nil
  end

  -- `.#bookmarks-python` is the DIRECTLY EXECUTABLE python env declared in
  -- flake.nix.  The devShell cannot be used here: mkShell output is a file, not
  -- an environment you can exec.
  local out = vim.fn.systemlist({
    "nix", "build", "--no-link", "--print-out-paths", repo .. "#bookmarks-python",
  })
  if vim.v.shell_error ~= 0 or not out or not out[1] then
    py_cache = ""
    return nil
  end

  -- Pick the store path out of stdout EXPLICITLY.
  --
  -- `nix build` writes progress chatter to stdout too — observed in practice:
  --   "waiting for another Nix process to finish fetching input 'git+file://…'"
  -- A naive `out[#out]` happens to work when the path is printed last, but
  -- silently returns nonsense if Nix ever emits anything afterwards, or if a
  -- multi-output derivation prints several paths.
  --
  -- So scan BOTTOM-UP for the first line that is actually a store path AND
  -- contains a usable bin/python3.  Bottom-up because the real output is
  -- printed after any chatter.
  local store
  for i = #out, 1, -1 do
    local line = vim.trim(out[i] or "")
    if line:match("^/nix/store/.-python3") then
      if vim.fn.executable(line .. "/bin/python3") == 1 then
        store = line
        break
      end
    end
  end

  if not store then
    -- Built successfully but nothing usable came back: treat as unavailable
    -- rather than caching a bad path forever.
    py_cache = ""
    return nil
  end

  pcall(vim.fn.mkdir, vim.fn.stdpath("cache"), "p")
  pcall(vim.fn.writefile, { store }, cache_file)
  py_cache = store .. "/bin/python3"
  return py_cache
end

--- Collect candidate names for the cursor line.
---@return string[]
function M.candidate_names(line)
  local cfg = nb_cfg()
  local seen, out = {}, {}

  -- 1. existing bookmark names (the useful prior: "name it like I name things")
  for _, bm in ipairs(Store.all()) do
    if bm.name and bm.name ~= "" and not seen[bm.name] then
      seen[bm.name] = true
      out[#out + 1] = bm.name
    end
  end

  -- 2. a name-shaped phrase from the LINE itself.  (The script also derives
  --    this from `n_words`, but seeding it here keeps the picker populated
  --    even when the model is unavailable.)
  local n = tonumber(cfg.n_words) or 66
  local words = {}
  for w in line:gmatch("%S+") do
    words[#words + 1] = w
    if #words >= n then
      break
    end
  end
  if #words > 0 then
    local phrase = table.concat(words, " ")
    if not seen[phrase] then
      seen[phrase] = true
      out[#out + 1] = phrase
    end
  end

  return out
end

--- Ask the python scorer to rank NAMES against LINE + context.
--- Returns nil on any failure so the caller can fall back.
---@param line string
---@param names string[]
---@return {name:string, score:number}[]?
function M.rank_names(line, names)
  local cfg = nb_cfg()
  if cfg.enabled == false then
    return nil
  end
  if #names == 0 then
    return nil
  end

  local py = M.find_python()
  if not py then
    return nil
  end

  -- Context: `context_lines` total, split above/below the cursor.
  local ctx_lines = tonumber(cfg.context_lines) or 66
  local buf = api.nvim_get_current_buf()
  local row = api.nvim_win_get_cursor(0)[1]
  local total = api.nvim_buf_line_count(buf)
  local half = math.floor(ctx_lines / 2)
  local first = math.max(1, row - half)
  local last = math.min(total, row + half)
  local ok, ctx = pcall(api.nvim_buf_get_lines, buf, first - 1, last, false)
  if not ok then
    ctx = {}
  end

  local payload = vim.json.encode({
    line = line,
    context = ctx,
    names = names,
    context_lines = ctx_lines,
    n_words = tonumber(cfg.n_words) or 66,
  })

  -- The scorer lives in the SAME DIRECTORY as this module, so the path is just
  -- one level up from this file.  (Deriving it this way rather than counting
  -- `:h` steps to the repo root removes a whole class of off-by-one bug — an
  -- earlier version counted wrong and silently resolved to a nonexistent path,
  -- making every suggestion quietly return nil.)
  local script = vim.fn.fnamemodify(
    debug.getinfo(1, "S").source:sub(2), ":h"
  ) .. "/bookmark_suggest.py"

  local res = vim.system({ py, script }, {
    stdin = payload,
    text = true,
    timeout = 15000,
  }):wait()

  if res.code ~= 0 or not res.stdout or res.stdout == "" then
    return nil
  end
  local okj, decoded = pcall(vim.json.decode, res.stdout)
  if not okj or type(decoded) ~= "table" or not decoded.results then
    return nil
  end
  return decoded.results
end

--- Show the name picker.  Neural suggestions are listed first (above the
--- noise threshold); typing anything filters them and Enter on a non-matching
--- entry uses the typed text verbatim.
---@param default string
---@return string?
function M.pick_name(default)
  local line = default or ""
  local names = M.candidate_names(line)
  local ranked = M.rank_names(line, names)

  local items = {}
  local seen = {}
  if ranked then
    local thr = tonumber(nb_cfg().noise_threshold) or 0.35
    for _, r in ipairs(ranked) do
      if r.score and r.score >= thr and r.name and not seen[r.name] then
        seen[r.name] = true
        items[#items + 1] = { text = r.name, score = r.score }
      end
    end
  end
  -- Always offer the raw line as a last resort.
  if line ~= "" and not seen[line] then
    items[#items + 1] = { text = line, score = 0 }
  end
  if #items == 0 then
    return M.prompt(default)
  end

  local Snacks = require("snacks")
  local choice
  local done = false
  Snacks.picker.pick({
    title = "Bookmark name",
    items = items,
    format = function(item)
      local score = item.score and item.score > 0
        and string.format(" %.2f", item.score) or ""
      return {
        { item.text, "SnacksPickerLabel" },
        { score, "SnacksPickerComment" },
      }
    end,
    confirm = function(p, item)
      choice = item and item.text or nil
      done = true
      p:close()
    end,
  })
  -- The picker is async; wait for the user.  Ctrl-C / Esc leaves `choice` nil,
  -- which the caller treats as "cancel".
  vim.wait(60000, function()
    return done
  end, 50)

  if choice == nil or choice == "" then
    return nil
  end
  return choice
end

--- Add a bookmark at the cursor line under NAME.

--- Plain text fallback prompt (used when the picker/model is unavailable).
---@param default string
---@return string?
function M.prompt(default)
  return vim.fn.input({
    prompt = "Bookmark name: ",
    default = default or "",
  })
end

--- Drop the cached interpreter path so `M.find_python()` re-resolves it.
--- Used by tests, and after editing `neural_bookmarks.python`.
function M._reset_python_cache()
  py_cache = nil
end

return M
