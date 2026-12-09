-- =============================================================================
--  harness.lua — tiny assertion helpers shared by the test files
-- =============================================================================
--  Not a test itself (the runner only picks up test_*.lua).  Provides:
--    eq(got, want, label)      value equality
--    ok(cond, label)           truthiness
--    near(got, want, eps, lbl) float comparison
--    sandbox()                 isolated stdpath for data/cache writes
--    report()                  print a summary and exit(1) on any failure
-- =============================================================================

local H = {}

local failures = {}
local checks = 0

function H.eq(got, want, label)
  checks = checks + 1
  if got ~= want then
    failures[#failures + 1] = string.format(
      "%s: got %s, want %s", label, vim.inspect(got), vim.inspect(want))
  end
end

function H.ok(cond, label)
  checks = checks + 1
  if not cond then
    failures[#failures + 1] = label .. ": expected truthy"
  end
end

function H.near(got, want, eps, label)
  checks = checks + 1
  if math.abs(got - want) > (eps or 0.01) then
    failures[#failures + 1] = string.format(
      "%s: got %.4f, want %.4f (+-%s)", label, got, want, eps or 0.01)
  end
end

--- Redirect stdpath("data"/"cache") into a throwaway dir so tests never touch
--- the real bookmark store.  Returns the temp dir.
---@return string
function H.sandbox()
  local tmp = vim.fn.tempname()
  vim.fn.mkdir(tmp .. "/data", "p")
  vim.fn.mkdir(tmp .. "/cache", "p")
  local orig = vim.fn.stdpath
  vim.fn.stdpath = function(what)
    if what == "data" then
      return tmp .. "/data"
    elseif what == "cache" then
      return tmp .. "/cache"
    end
    return orig(what)
  end
  -- Force the store to re-read from the sandbox path.
  package.loaded["config.neural_bookmarks.store"] = nil
  package.loaded["config.neural_bookmarks"] = nil
  return tmp
end

--- Write LINES to a temp file and return its path.
function H.writefile(lines)
  local path = vim.fn.tempname() .. ".txt"
  vim.fn.writefile(lines, path)
  return path
end

function H.report()
  if #failures == 0 then
    print(string.format("  %d checks passed", checks))
    return
  end
  for _, f in ipairs(failures) do
    print("  FAIL " .. f)
  end
  error(string.format("%d/%d checks failed", #failures, checks))
end

return H
