-- =============================================================================
--  neural_bookmarks/suggest.lua — neural bookmark-name suggestions
-- =============================================================================
--  Ranks candidate names by semantic similarity to the code under the cursor,
--  using bookmark_suggest.py (static Model2Vec embeddings, CPU only).
--  See the "Neural Bookmarks" section of the README for the full explanation,
--  the Nix setup, and the tunable parameters.
--
--  CANDIDATES come from two places:
--    1. `candidate_names` here — names you have already used (the prior)
--    2. bookmark_suggest.py  — noun phrases / clauses taken from the line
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
    query_context_words = 3,
    noise_threshold = 0.35,
    max_results = 6,
    max_name_chars = 70,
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
--- Dependencies the scorer needs at runtime.
---
--- Kept in ONE place: it is used both to verify a cached interpreter and to
--- describe what the build must provide.  `spacy`/`en_core_web_sm` are optional
--- in principle (the scorer falls back to clause splitting), but if they are
--- listed here a cached env lacking them is treated as STALE and rebuilt —
--- otherwise a flake change would never be picked up.
local REQUIRED_IMPORTS = { "numpy", "tokenizers", "safetensors", "spacy" }

--- True when INTERPRETER can import everything in REQUIRED_IMPORTS.
--- Cheap (~60ms, one subprocess) and only runs when a cached path is reused,
--- i.e. once per session.
---@param interpreter string
---@return boolean
function M._interpreter_ok(interpreter)
  if not interpreter or vim.fn.executable(interpreter) ~= 1 then
    return false
  end
  local code = "import " .. table.concat(REQUIRED_IMPORTS, ", ")
  local out = vim.fn.system({ interpreter, "-c", code })
  return vim.v.shell_error == 0 and out ~= nil
end

--- Is CACHED still what `nix build` resolves to right now?
---
--- Runs the same build Nix would, WITHOUT building (a satisfied store path
--- makes this a pure evaluation, ~40ms).  If Nix is unavailable we fall back to
--- the slower import check rather than pretending the path is fine.
---@param cached string  full path to bin/python3
---@return boolean
function M._cached_path_is_current(cached)
  local prefix = vim.fn.fnamemodify(cached, ":h:h")
  local repo = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h:h:h")
  if vim.fn.executable("nix") ~= 1 or vim.fn.filereadable(repo .. "/flake.nix") == 0 then
    -- No Nix to ask; the best we can do is import-check.
    return M._interpreter_ok(cached)
  end
  local out = vim.fn.systemlist({
    "nix", "build", "--no-link", "--print-out-paths", repo .. "#bookmarks-python",
  })
  if vim.v.shell_error ~= 0 then
    return M._interpreter_ok(cached)
  end
  for _, line in ipairs(out or {}) do
    if vim.trim(line) == prefix then
      return true
    end
  end
  return false
end

--- Non-blocking variant of `_cached_path_is_current`.  Runs the SAME check
--- (`nix build` must print the cached prefix; on failure, fall back to the
--- import check) but through `vim.system`, so the naming picker never waits on
--- `nix build` while it opens.  Calls `done(boolean)` on the main loop.
---@param cached string  full path to bin/python3
---@param done fun(current: boolean)
function M._cached_path_is_current_async(cached, done)
  local prefix = vim.fn.fnamemodify(cached, ":h:h")
  local repo = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h:h:h")

  local function import_check()
    -- The import check is the only fallback; run it async too.
    if vim.fn.executable(cached) ~= 1 then
      return vim.schedule(function() done(false) end)
    end
    local code = "import " .. table.concat(REQUIRED_IMPORTS, ", ")
    vim.system({ cached, "-c", code }, { text = true }, function(res)
      vim.schedule(function()
        done(res ~= nil and res.code == 0)
      end)
    end)
  end

  if vim.fn.executable("nix") ~= 1 or vim.fn.filereadable(repo .. "/flake.nix") == 0 then
    return import_check()
  end

  vim.system({
    "nix", "build", "--no-link", "--print-out-paths", repo .. "#bookmarks-python",
  }, { text = true }, function(res)
    vim.schedule(function()
      if not res or res.code ~= 0 then
        return import_check()
      end
      for _, line in ipairs(vim.split(res.stdout or "", "\n", { plain = true })) do
        if vim.trim(line) == prefix then
          return done(true)
        end
      end
      done(false)
    end)
  end)
end

-- Resolve the repo root (where flake.nix lives).  Helper shared by the
-- sync and async finders so the flake path is computed in one place.
local function repo_root()
  return vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h:h:h:h")
end

--- Notify the user that neural bookmarks is doing (or about to do) work.
---
--- The whole point of this helper is to explain WHY nvim could otherwise
--- appear to hang: on a fresh machine `nix build` downloads/compiles the
--- python env and can take a long time.  A `vim.notify` up front tells the
--- user exactly what is being installed, and the async finder below runs the
--- build in the background so the UI stays responsive.
---@param title string
---@param msg string
---@param level integer? vim.log.levels.* (default INFO)
function M._notify(title, msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = title })
end

-- The `nix build` command line, so both the sync + async paths and the
-- notification can agree on EXACTLY what is being run/installed.
local function build_cmd_line(repo)
  return { "nix", "build", "--no-link", "--print-out-paths", repo .. "#bookmarks-python" }
end

--- Where the gcroot symlink lives, next to the cache file.
--- This must stay stable: it is the single "root" that tells Nix GC to keep the
--- built python env alive.  Removing this symlink is what allows a future GC
--- to reclaim an old env.
local function gcroot_path()
  return vim.fn.stdpath("cache") .. "/bookmark_python.gcroot"
end

--- Register STORE (a /nix/store path) as an indirect garbage-collector root so
--- `nix-collect-garbage` will NOT delete it.
---
--- The build uses `--no-link`, which creates NO gcroot on its own — so without
--- this step the freshly built python env is immediately garbage-collectable,
--- and the next use would re-run the (multi-minute) build.  `nix-store
--- --add-root` writes a symlink at gcroot_path() and registers it as an
--- indirect root that GC honors regardless of where the file lives.
---
--- Best-effort by design: if `nix-store` is unavailable or already-registered
--- paths conflict, we just skip pinning — the env still WORKS this session, it
--- just may be GC'd later and rebuilt then.
---@param store string a resolved /nix/store path
function M.pin_gcroot(store)
  if not store or vim.fn.executable("nix-store") ~= 1 then
    return false
  end
  local root = gcroot_path()
  pcall(vim.fn.mkdir, vim.fn.stdpath("cache"), "p")
  -- Remove any stale symlink first; --add-root refuses to overwrite an
  -- existing link pointing elsewhere.
  pcall(vim.uv.fs_unlink, root)
  local ok, err = pcall(vim.fn.systemlist, { "nix-store", "--add-root", root, "-r", store })
  if not ok or vim.v.shell_error ~= 0 then
    return false
  end
  return vim.fn.filereadable(root) == 1 or vim.fn.isdirectory(root) == 1
end

--- Resolve the python interpreter WITHOUT blocking the UI.
---
--- Mirrors `find_python` but:
---   * notifies the user BEFORE running `nix build`, saying exactly what is
---     being installed;
---   * runs `nix build` in the BACKGROUND (vim.system callback) so a fresh
---     machine's multi-minute install does not freeze nvim;
---   * notifies again on completion (success path + store name, or failure).
---
--- `callback(path_or_nil)` is invoked exactly once, always on the main thread
--- (vim.schedule), with the resolved python path or nil if unavailable.
---@param callback fun(py: string?)
function M.find_python_async(callback)
  assert(type(callback) == "function", "find_python_async requires a callback")

  -- Fast paths that need no build: cached, explicit config, or a valid cached
  -- file that is still current.  These are synchronous but cheap (<100ms).
  if py_cache ~= nil then
    return callback(py_cache ~= "" and py_cache or nil)
  end

  local cfg = nb_cfg()
  if cfg.python and cfg.python ~= "" and vim.fn.executable(cfg.python) == 1 then
    py_cache = cfg.python
    return callback(py_cache)
  end

  local cache_file = vim.fn.stdpath("cache") .. "/bookmark_python.txt"
  local ok_read, lines = pcall(vim.fn.readfile, cache_file)
  if ok_read and lines and lines[1] then
    local p = vim.trim(lines[1]) .. "/bin/python3"
    if vim.fn.executable(p) == 1 then
      -- Verify the cached path WITHOUT blocking the picker.  The callback runs
      -- once the check finishes; the naming picker is already open meanwhile.
      return M._cached_path_is_current_async(p, function(current)
        if current then
          py_cache = p
          return callback(py_cache)
        end
        -- Stale cache: drop it and build fresh (same as before).
        pcall(vim.fn.delete, cache_file)
        M._build_python_async(callback)
      end)
    end
    -- Cached path missing on disk: fall through to the build path.
    pcall(vim.fn.delete, cache_file)
  end
  M._build_python_async(callback)
end

--- The fresh-build path, factored out so the async cache check can reach it.
function M._build_python_async(callback)

  -- Need a real build.  Resolve repo/flake and the command line first.
  local repo = repo_root()
  local cmd = build_cmd_line(repo)

  -- Notify BEFORE the build so the user knows what is happening and why nvim
  -- might spend time here.  Include the exact command for transparency.
  M._notify(
    "neural bookmarks",
    "Installing the bookmark-name model runtime:\n"
      .. table.concat(cmd, " ")
      .. "\n(runs in the background — you can keep working)",
    vim.log.levels.INFO
  )

  -- Run the build ASYNCHRONOUSLY so it never blocks the UI.  On a fresh
  -- machine this is the multi-minute `nix build` that previously froze nvim.
  vim.system(cmd, { text = true }, function(res)
    vim.schedule(function()
      local store
      if res and res.code == 0 then
        local out = res.stdout or ""
        for line in out:gmatch("[^\n]+") do
          line = vim.trim(line)
          if line:match("^/nix/store/.-python3")
            and vim.fn.executable(line .. "/bin/python3") == 1 then
            store = line
          end
        end
      end

      if store then
        pcall(vim.fn.mkdir, vim.fn.stdpath("cache"), "p")
        pcall(vim.fn.writefile, { store }, cache_file)
        -- Pin the built env as a gcroot so `nix-collect-garbage` keeps it and
        -- we never re-pay the multi-minute build on the next use.
        M.pin_gcroot(store)
        py_cache = store .. "/bin/python3"
        M._notify("neural bookmarks", "Bookmark model runtime installed.", vim.log.levels.INFO)
        return callback(py_cache)
      end

      -- Build failed or produced nothing usable — degrade gracefully (the
      -- caller falls back to the plain text prompt, never an error).
      py_cache = ""
      M._notify(
        "neural bookmarks",
        "Could not install the bookmark model runtime "
          .. "(name suggestions will fall back to plain text).",
        vim.log.levels.WARN
      )
      return callback(nil)
    end)
  end)
end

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
      -- The cached path must still be RIGHT, not merely executable.  The store
      -- is a symlink farm, so adding a dependency to flake.nix yields a
      -- DIFFERENT path while the old one stays valid and runnable — just
      -- missing the new import.  That happened for real when spaCy was added:
      -- the cache still pointed at the pre-spaCy env, `import spacy` failed,
      -- and the suggester silently degraded to clause splitting.
      --
      -- Verification is done by asking NIX what the path should be, which is
      -- both cheaper (~40ms flake evaluation) and stricter than importing:
      -- a hand-edited or copied cache cannot fool it.
      if M._cached_path_is_current(p) then
        py_cache = p
        return py_cache
      end
      -- Stale: drop the file so the build below writes a fresh path.
      pcall(vim.fn.delete, cache_file)
    end
  end

  -- Build once, from THIS repo's own flake.
  --
  -- This file lives at <repo>/lua/config/neural_bookmarks/suggest.lua, so the
  -- repo root is FOUR levels up.  It previously looked two levels further (at
  -- the enclosing NixOS dotfiles repo) — that was wrong: the flake belongs to
  -- the nvim config, which is the path this resolves to now.
  local repo = repo_root()
  if vim.fn.filereadable(repo .. "/flake.nix") == 0 then
    py_cache = ""
    return nil
  end

  -- `.#bookmarks-python` is the DIRECTLY EXECUTABLE python env declared in
  -- flake.nix.  The devShell cannot be used here: mkShell output is a file, not
  -- an environment you can exec.
  --
  -- NOTE: this is a *synchronous/blocking* build (used by rank_names/tests).
  -- The INTERACTIVE picker does NOT use this path — it calls
  -- find_python_async so the build runs in the background and the UI stays
  -- responsive.  We still notify here so the occasional blocking caller does
  -- not silently freeze nvim.
  local cmd = build_cmd_line(repo)
  M._notify(
    "neural bookmarks",
    "Installing the bookmark-name model runtime:\n" .. table.concat(cmd, " "),
    vim.log.levels.INFO
  )
  local out = vim.fn.systemlist(cmd)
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
  -- Pin the built env as a gcroot so GC keeps it (see pin_gcroot).
  M.pin_gcroot(store)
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

  -- 2. NO line-derived phrase here.
  --
  --    The line's candidates (spaCy noun phrases / clause splits) are produced
  --    entirely by bookmark_suggest.py, which is the thing that knows how to
  --    chunk prose.  An earlier version also seeded a "first N words" phrase in
  --    Lua; that was the PREFIX bug in miniature — it could only ever offer the
  --    opening words of the line, and it survived a stale `n_words` config key
  --    after the option was removed.  `candidate_names` is now purely the
  --    historical vocabulary; the line's own chunks arrive with the ranking.
  return out
end

--- Absolute path to the scorer script.
---
--- It is a SIBLING of this module, so one `:h` up from this file is enough.
--- (Deriving it this way rather than counting `:h` steps to the repo root
--- removes a whole class of off-by-one bug — an earlier version counted wrong,
--- resolved to a nonexistent path, and made every suggestion silently nil.)
---@return string
function M._script_path()
  return vim.fn.fnamemodify(
    debug.getinfo(1, "S").source:sub(2), ":h"
  ) .. "/bookmark_suggest.py"
end

--- Build the JSON request body for the scorer.
---
--- Split out from the RPC so the blocking (`rank_names`) and non-blocking
--- (`pick_name`) paths send byte-identical requests.
---@param line string
---@param names string[]
---@return string payload
--- The word under the cursor in LINE (0-based COL), or nil.
---
--- "Under" is deliberately generous: if the cursor sits on whitespace or
--- punctuation, the NEAREST WORD TO THE LEFT wins.  That matches how you place
--- a cursor in practice — you type `w` to hop between words, so you are often
--- one past the word you care about.
---@param line string
---@param col integer 0-based byte column from nvim_win_get_cursor
---@return string?
function M.cursor_word(line, col)
  if not line or line == "" then
    return nil
  end
  col = math.max(0, math.min(col or 0, #line - 1))
  -- Scan left from the cursor for the start of a word.
  local i = col + 1 -- 1-based
  local start = nil
  while i >= 1 do
    local ch = line:sub(i, i)
    if ch:match("[%w_]") then
      start = i
    elseif start then
      break
    end
    i = i - 1
  end
  if not start then
    return nil
  end
  -- Extend right to the end of that word.
  local stop = start
  while stop <= #line and line:sub(stop, stop):match("[%w_]") do
    stop = stop + 1
  end
  return line:sub(start, stop - 1)
end

function M._rank_payload(line, names, opts)
  opts = opts or {}
  local cfg = nb_cfg()
  -- Context: `context_lines` total, split above/below the cursor.
  local ctx_lines = tonumber(cfg.context_lines) or 66
  -- The cursor/buffer are normally read live, but the ASYNC caller pre-captures
  -- them BEFORE the picker opens (the picker becomes window 0, so reading live
  -- here would sample the picker, not the file).  Pass them via opts to keep
  -- the query anchored to the bookmarked line.
  local buf = opts.buf or api.nvim_get_current_buf()
  local row = opts.row or api.nvim_win_get_cursor(0)[1]
  local total = api.nvim_buf_line_count(buf)
  local half = math.floor(ctx_lines / 2)
  local first = math.max(1, row - half)
  local last = math.min(total, row + half)
  local ok, ctx = pcall(api.nvim_buf_get_lines, buf, first - 1, last, false)
  if not ok then
    ctx = {}
  end

  -- Cursor position within the line, and the word sitting there.  The scorer
  -- uses this word (plus `query_context_words` either side) as the QUERY,
  -- instead of the whole line.
  local col = opts.col or api.nvim_win_get_cursor(0)[2]
  local cursor_word = M.cursor_word(line, col)

  return vim.json.encode({
    line = line,
    context = ctx,
    names = names,
    context_lines = ctx_lines,
    max_name_chars = tonumber(cfg.max_name_chars) or 70,
    query_context_words = tonumber(cfg.query_context_words) or 3,
    max_results = tonumber(cfg.max_results) or 6,
    cursor_word = cursor_word,
    col = col,
  })
end

--- Parse the scorer's stdout into a results table.  nil on anything unexpected.
---@param stdout string?
---@return {name:string, score:number}[]?
function M._parse_results(stdout)
  if not stdout or stdout == "" then
    return nil
  end
  local ok, decoded = pcall(vim.json.decode, stdout)
  if not ok or type(decoded) ~= "table" or not decoded.results then
    return nil
  end
  return decoded.results
end

--- Ask the python scorer to rank NAMES against LINE + context.
---
--- BLOCKING.  Kept for tests and for callers that genuinely need the answer
--- inline; the interactive picker uses the non-blocking path in `pick_name`
--- instead, because this costs ~240ms of frozen editor.
---@param line string
---@param names string[]
---@return {name:string, score:number}[]?
function M.rank_names(line, names)
  local cfg = nb_cfg()
  -- `#names == 0` is NOT a reason to bail: the scorer derives the line's own
  -- candidates, so an empty historical vocabulary still yields suggestions.
  if cfg.enabled == false or line == "" then
    return nil
  end

  local py = M.find_python()
  if not py then
    return nil
  end

  local res = vim.system({ py, M._script_path() }, {
    stdin = M._rank_payload(line, names),
    text = true,
    timeout = 15000,
  }):wait()

  if res.code ~= 0 then
    return nil
  end
  return M._parse_results(res.stdout)
end

--- Show the name picker.  Neural suggestions are listed first (above the
--- noise threshold); typing anything filters them and Enter on a non-matching
--- entry uses the typed text verbatim.
---@param default string
---@return string?
function M.pick_name(line, on_choose)
  line = line or ""
  local cfg = nb_cfg()
  local max_results = math.max(1, tonumber(cfg.max_results) or 6)
  local thr = tonumber(cfg.noise_threshold) or 0.35
  local seen = {}
  -- The UNTRUNCATED source line, carried on every item so the preview can show
  -- the real context rather than the shortened name.
  local raw_line = line
  local name_chars = tonumber(cfg.max_name_chars) or 70

  -- Capture the cursor word ONCE, before the Snacks picker opens and takes
  -- focus.  `build` runs again later (after the async ranking) when window 0
  -- is the PICKER, not the file buffer — re-reading `nvim_win_get_cursor(0)`
  -- there would return the picker's cursor and silently produce the WRONG
  -- (or empty) seed, which is exactly the "'easy' disappeared after rebuild"
  -- bug.  Pinning it here makes the seed stable across both build calls.
  --
  -- The same hazard applies to the RANK QUERY (`_rank_payload`), which must
  -- stay anchored to the original buffer/line.  Capture buf+row+col here too,
  -- so the async rank runs against the file even after the picker has focus.
  local cursor_buf = api.nvim_get_current_buf()
  local cursor_row = api.nvim_win_get_cursor(0)[1]
  local cursor_col = api.nvim_win_get_cursor(0)[2]

  local seed = M.cursor_word(line, cursor_col)
  if not seed or seed == "" then
    seed = line:match("^%s*(.-)%s*$")
  end
  if not seed or seed == "" then
    seed = "bookmark" -- truly blank line: neutral, always-nonempty default
  end

  -- Shorten a candidate for DISPLAY only.  `bookmark_suggest.py` already
  -- truncates the ranked names it returns, but the top-up names come straight
  -- from the store and can be arbitrarily long — without this the list mixed
  -- 70-char rows with 125-char ones, and the long ones still hid the score.
  ---@param text string
  ---@return string
  local function shorten(text)
    text = vim.trim(text or "")
    if name_chars > 0 and #text > name_chars then
      -- `vim.fn.strcharpart` counts CHARACTERS, not bytes: these names contain
      -- multi-byte glyphs (™, emoji), and byte-slicing would corrupt them.
      return vim.fn.strcharpart(text, 0, name_chars - 1) .. "…"
    end
    return text
  end

  ---@param ranked {name:string, score:number}[]?
  local function build(ranked)
    local items = {}
    local add = function(text, sim)
      local key = shorten(text)
      if key == "" or seen[key] then
        return
      end
      seen[key] = true
      -- NOTE: the field is `sim`, NOT `score`.  snacks' matcher owns
      -- `item.score` and overwrites it (1000 = DEFAULT_SCORE when the query is
      -- empty), so a cosine value stored there is lost and renders as "1000.00".
      -- `line_text` is what the preview pane renders (see the picker config).
      items[#items + 1] = { text = key, sim = sim or 0, line_text = raw_line }
    end

    -- The WORD UNDER THE CURSOR is ALWAYS the first item, so it is the
    -- initially-selected entry and stays selected across the async ranked
    -- refresh (which re-runs `build` and resets selection to the top).  The
    -- word is captured ONCE up front (see `seed` above) so it is stable even
    -- when `build` is re-invoked after the picker has focus.
    add(seed, 0)

    if ranked then
      for _, r in ipairs(ranked) do
        if #items >= max_results then
          break
        end
        if r.score and r.score >= thr and r.name and r.name ~= "" then
          add(r.name, r.score)
        end
      end
    end

    if #items < max_results then
      for _, bm in ipairs(Store.all()) do
        if #items >= max_results then
          break
        end
        add(bm.name, 0)
      end
    end
    -- NOTE: the raw source line is deliberately NOT offered any more.  It was
    -- an escape hatch ("just use the whole line"), but a 1200-char paragraph
    -- is never a useful name and the picker now accepts typed text, so it was
    -- only ever a bad default.

    -- Sort everything EXCEPT the seed (index 1), which stays pinned at the top
    -- so the cursor word remains the initially-selected item.  Ranked items
    -- (high cosine) sort above historical names (sim 0).
    if #items > 1 then
      local seed_item = table.remove(items, 1)
      table.sort(items, function(a, b)
        if a.sim ~= b.sim then
          return a.sim > b.sim
        end
        return a.text < b.text
      end)
      table.insert(items, 1, seed_item)
    end
    return items
  end

  local items = build(nil)

  local Snacks = require("snacks")
  local picker

  local function finish(value)
    if on_choose then
      on_choose(value)
    end
  end

  -- The picker is fully callback-driven, exactly like config/mru.lua's buffer
  -- picker.  An earlier version wrapped this in `vim.wait(...)` and read
  -- `picker:current()` afterwards; because `pick()` is non-blocking and the
  -- list is emptied by `close()`, that returned nil every time — so the
  -- bookmark was never written even though a name looked selected.
  picker = Snacks.picker.pick({
    title = "neural-bookmark",
    prompt = "%#PickerPrompt# 󰃀 %#PickerPromptStartCap# %#PickerPromptLabel#bookmark_ID%#PickerPromptEndCap#█ : %*",
    -- Custom preview: show the LINE being bookmarked.
    --
    -- Items are plain strings, so snacks' default FILE previewer raises
    -- "Item has no `file`" and wedges the picker.  Rather than disabling the
    -- pane (which is what we did first, and it left you choosing blind), render
    -- the source line ourselves — that is the context you actually need when
    -- deciding what to name the bookmark.
    preview = function(ctx)
      local text = ctx.item and ctx.item.line_text or ""
      ctx.preview:reset()
      ctx.preview:set_title(" bookmarked line ")
      -- Wrap so a 1200-char LaTeX paragraph is readable instead of one long
      -- clipped line.  `wrap` + a real newline-split is enough; snacks renders
      -- the buffer as-is.
      -- The preview pane reports its width including borders; leave a small
      -- margin so a line never wraps on its own.
      --
      -- `ctx.win` is the RAW window handle for the preview buffer (this is what
      -- snacks itself passes to `vim.api.nvim_win_get_width` in its own
      -- previewer), whereas `ctx.preview.win` is a `Snacks.win` *object* whose
      -- real handle lives in `.win` and which has NO `win_get_width` method.
      -- Calling `ctx.preview.win:win_get_width()` raised
      -- "attempt to call method 'win_get_width' (a nil value)".
      --
      -- On the very first `preview` invocation `ctx.win` can still be nil (the
      -- window is created lazily), so fall back to a sane default width there.
      local width = 80
      if ctx.win and vim.api.nvim_win_is_valid(ctx.win) then
        width = vim.api.nvim_win_get_width(ctx.win)
      end
      width = math.max(40, width - 3)

      local wrapped = {}

      --- Push TEXT, hard-splitting it if a single token is wider than the pane.
      --- Every line goes through here, so nothing can bypass the width limit.
      local function push(text)
        while vim.fn.strchars(text) > width do
          local head = vim.fn.strcharpart(text, 0, width)
          if head == "" then
            break
          end
          wrapped[#wrapped + 1] = head
          text = vim.fn.strcharpart(text, vim.fn.strchars(head))
        end
        wrapped[#wrapped + 1] = text
      end

      for _, para in ipairs(vim.split(text, "\n", { plain = true })) do
        if para == "" then
          wrapped[#wrapped + 1] = ""
        else
          local line = ""
          for word in para:gmatch("%S+") do
            if line == "" then
              line = word
            -- `strdisplaywidth`, not `#`/`strchars`: these lines contain
            -- multi-byte glyphs (™) whose byte length exceeds their width.
            -- `strchars`, NOT `strdisplaywidth`: the latter is computed with
            -- the CURRENT window's options ('number', 'list', 'tabstop'), so
            -- measured from inside the picker it returned widths ~6 cells
            -- larger than the text actually occupies, and lines that were 76
            -- cells got counted as 82.  The preview renders plain text with no
            -- tabs, so character count IS the display width here.
            elseif vim.fn.strchars(line) + 1 + vim.fn.strchars(word) <= width then
              line = line .. " " .. word
            else
              push(line)
              line = word
            end
          end
          if line ~= "" then
            push(line)
          end
        end
      end

      ctx.preview:set_lines(wrapped)
    end,
    items = items,
    format = function(item)
      -- Score FIRST.  Appending it after the name pushed it off the right edge
      -- as soon as a name was anywhere near the width of the picker, which is
      -- why it appeared to be missing.
      local sim = string.format("%.2f  ", item.sim or 0)
      return {
        { sim, "SnacksPickerComment" },
        { item.text, "SnacksPickerLabel" },
      }
    end,
    confirm = function(p, item)
      -- Prefer the selected row; fall back to WHATEVER WAS TYPED so an
      -- arbitrary name always works.  Without this fallback, typing a custom
      -- name and pressing Enter discarded it (no row matched -> item == nil ->
      -- no bookmark saved).  Same pattern as snacks' command_history below.
      local value = item and item.text or nil
      if not value or value == "" then
        local ok, f = pcall(function()
          return p.input and p.input.filter and p.input.filter.pattern
        end)
        if ok and f and f ~= "" then
          value = f
        end
      end
      p:close()
      finish(value)
    end,
  })

  -- Rank in the BACKGROUND (~240ms of python), then refresh in place.
  local names = M.candidate_names(line)
  -- Rank even with NO historical names: the line's own noun phrases / clauses
  -- are produced by the scorer, so an empty `names` list is normal on a fresh
  -- install.  Requiring `#names > 0` here meant a first-ever bookmark got an
  -- empty picker.
  local want_rank = cfg.enabled ~= false

  if want_rank then
    -- Resolve python ASYNCHRONOUSLY so a first-run `nix build` (which can take
    -- minutes on a fresh machine) never freezes the picker or the UI.  The
    -- picker is already open above and stays interactive; once the interpreter
    -- is ready (or proven unavailable) we rank and refresh in place.
    M.find_python_async(function(py)
      if not py then
        return
      end
      local payload = M._rank_payload(line, names, {
        buf = cursor_buf,
        row = cursor_row,
        col = cursor_col,
      })
      vim.system({ py, M._script_path() }, {
        stdin = payload,
        text = true,
        timeout = 15000,
      }, function(res)
        vim.schedule(function()
          if not picker or picker.closed or not res or res.code ~= 0 then
            return
          end
          local ranked = M._parse_results(res.stdout)
          if not ranked then
            return
          end
          seen = {}
          pcall(function()
            picker.opts.items = build(ranked)
            picker:refresh()
          end)
        end)
      end)
    end)
  end

  return picker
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
