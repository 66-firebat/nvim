return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false,
  build = ":TSUpdate",
  config = function()
    require("nvim-treesitter").setup()

    -- NOTE: treesitter is started for EVERY filetype by the catch-all
    -- FileType autocmd in lua/config/autocmds.lua (vim.treesitter.start).
    -- Do NOT reintroduce a per-language `languages = { ... }` list here: it
    -- would be a no-op superset of that autocmd and would silently mislead
    -- anyone trying to add/remove a language by editing it.
    --
    -- If you want to opt in per language instead, remove the autocmd in
    -- autocmds.lua and add the explicit `pattern = filetypes` list here.
    --
    -- Find available parsers with:
    --   := require("nvim-treesitter").get_available()
    --
    -- Installed outside the plugin (NVIM v0.12 uses data/site):
    --   ~/.local/share/nvim/site/parser/
    --   bash c(with nvim) cpp? html javascript latex lua(with nvim) markdown
    --   markdown_inline nix python sql typst vim vimdoc yaml
  end,
}
