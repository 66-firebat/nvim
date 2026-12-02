-- =============================================================================
--  tests/run.lua — headless test runner for the emacsification keybinds
--
--  Usage (from the repo root):
--      nvim --headless -l tests/run.lua
--    or
--      nvim --headless -c 'luafile tests/run.lua' -c 'qa!'
--
--  Loads the REAL config (so keymaps/functions under test are exactly what the
--  user gets), then runs every test file in tests/lua/*_spec.lua.
--
--  Exit code: 0 = all pass, 1 = one or more failures.
-- =============================================================================

-- Resolve the repo root (this file lives in <root>/tests/).
local this = debug.getinfo(1, "S").source:sub(2)
local repo_root = vim.fn.fnamemodify(this, ":h:h")

-- Make the repo and the tests dir requireable.
package.path = table.concat({
  repo_root .. "/lua/?.lua",
  repo_root .. "/lua/?/init.lua",
  repo_root .. "/tests/?.lua",
  package.path,
}, ";")

vim.opt.rtp:prepend(repo_root)

-- NOTE: we deliberately do NOT require the full config here. Pulling in
-- `config.options` loads the colorscheme (needs plugins installed), which would
-- make unit tests depend on the whole plugin set. Each spec `require`s only the
-- modules it exercises (e.g. config.mark_actions), keeping tests hermetic.
-- If a spec genuinely needs keymaps applied, it should require config.keymaps
-- itself.

local H = require("helpers")

-- ---------------------------------------------------------------------------
-- Discover spec files
-- ---------------------------------------------------------------------------
local spec_dir = repo_root .. "/tests/lua"
local specs = vim.fn.glob(spec_dir .. "/*_spec.lua", false, true)
table.sort(specs)

if #specs == 0 then
  io.write("No spec files found in " .. spec_dir .. "\n")
  vim.cmd("cq")
  return
end

-- ---------------------------------------------------------------------------
-- Run
-- ---------------------------------------------------------------------------
local total, passed, failed = 0, 0, 0
local failures = {}

for _, spec_path in ipairs(specs) do
  local suite = dofile(spec_path)
  io.write(("\n== %s ==\n"):format(suite.name or vim.fn.fnamemodify(spec_path, ":t")))
  -- Optional per-suite setup/teardown hooks.
  if type(suite.setup) == "function" then
    pcall(suite.setup)
  end
  for _, case in ipairs(suite.tests or {}) do
    total = total + 1
    local t = H.new_assert(case)
    local ok, err = pcall(case.fn, t)
    if ok then
      passed = passed + 1
      io.write(("  ok   %s\n"):format(case.name))
    else
      failed = failed + 1
      table.insert(failures, { suite = suite.name, case = case.name, err = err })
      io.write(("  FAIL %s\n       %s\n"):format(case.name, tostring(err)))
    end
  end
  if type(suite.teardown) == "function" then
    pcall(suite.teardown)
  end
end

-- ---------------------------------------------------------------------------
-- Report
-- ---------------------------------------------------------------------------
io.write(("\n%d passed, %d failed, %d total\n"):format(passed, failed, total))
if failed > 0 then
  io.write("\nFailures:\n")
  for _, f in ipairs(failures) do
    io.write(("  [%s] %s\n    %s\n"):format(f.suite, f.case, tostring(f.err)))
  end
  vim.cmd("cq") -- non-zero exit
else
  vim.cmd("qa!")
end
