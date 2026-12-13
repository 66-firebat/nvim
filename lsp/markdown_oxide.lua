-- Markdown PKM language server (backlinks, wikilinks, heading rename).
--
-- Provides Obsidian-style features over any folder of markdown notes:
--   * completions for [[wikilinks]] and standard markdown file links
--   * find references / backlinks  (gri, grr)
--   * heading & note rename that updates every reference
--   * "create note from unresolved link" code action
--
-- Binary comes from modules/packages.nix in nixos-dotfiles (pkgs.markdown-oxide).
-- Alternative if you ever want a lighter option: artempyanykh/marksman
-- (simpler, but no true backlinks).
return {
  cmd = { "markdown-oxide" },
  filetypes = { "markdown" },
  root_markers = { ".obsidian", ".git", "README.md" },
  -- Slightly larger than typical: notes vaults can be big.
  init_options = {
    -- Empty table = keep server defaults; documented here so overrides are
    -- easy to find (see markdown-oxide's `:h` / repo docs for the schema).
  },
}
