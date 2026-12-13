-- Python: basedpyright (type checking + diagnostics).
--
-- This is the sole Python server in this config.  It was previously enabled
-- inline in lua/config/options.lua because it relied on nvim-lspconfig's
-- default config; since this config does not use nvim-lspconfig, the defaults
-- are spelled out here.
--
-- Formatting is NOT handled here — conform.nvim owns that (ruff/black).
return {
  cmd = { "basedpyright-langserver", "--stdio" },
  filetypes = { "python" },
  root_markers = {
    { "pyrightconfig.json", "pyproject.toml" },
    "setup.py",
    "setup.cfg",
    "requirements.txt",
    ".git",
  },
  settings = {
    basedpyright = {
      analysis = {
        -- Keep type checking informative but not overwhelming by default.
        typeCheckingMode = "standard",
        autoSearchPaths = true,
        useLibraryCodeForTypes = true,
      },
    },
  },
}
