-- Julia LSP via LanguageServer.jl.
--
-- History: this was originally a legacy vim.lsp.start() autocmd with a
-- hardcoded /home/wytchblade/.julia/bin/jetls path that did not exist on this
-- machine.  jetls itself is NOT packaged in nixpkgs, so we use the classic
-- LanguageServer.jl instead, which is installed with:
--
--     julia --project=@nvim-lspconfig -e 'using Pkg; Pkg.add("LanguageServer")'
--
-- (julia-bin is provided by modules/packages.nix; JULIA_DEPOT_PATH defaults to
-- ~/.julia, which is where that project environment lives.)
return {
  cmd = {
    "julia",
    "--project=@nvim-lspconfig",
    "--startup-file=no",
    "--history-file=no",
    "-e",
    [[
      using LanguageServer, Pkg, SymbolServer;
      depot_path = get(ENV, "JULIA_DEPOT_PATH", "");
      project_path = Base.current_project(pwd());
      server = LanguageServer.LanguageServerInstance(stdin, stdout, project_path, depot_path);
      server.runlinter = true;
      run(server);
    ]],
  },
  filetypes = { "julia" },
  root_markers = { "Project.toml", "Manifest.toml", ".git" },
  settings = {
    julia = {
      lint = { missingrefs = true, call = true, iter = true, lazy = true },
      format = { indent = 2 },
    },
  },
}
