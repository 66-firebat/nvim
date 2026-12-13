-- Julia LSP via JETLS.
--
-- This replaces the previous lua/config/lsp/julials.lua, which started the
-- server with the legacy `vim.lsp.start()` API and a hardcoded
-- /home/wytchblade/.julia/bin/jetls binary path that did not exist on this
-- machine.  It is now a regular native config resolved against $PATH, so
-- `:JuliaToggle` in options.lua can start/stop it through Client:stop() and
-- vim.lsp.enable().
--
-- `jetls` must be on $PATH (e.g. via ~/.juliaup/bin).  If you use the classic
-- LanguageServer.jl instead, swap `cmd` for the julia -e invocation.
return {
  cmd = { "jetls", "--threads=auto", "--" },
  filetypes = { "julia" },
  root_markers = { "Project.toml", "Manifest.toml", ".git" },
  settings = {
    -- Add JET.jl specific settings here if needed.
  },
}
