-- =============================================================================
--  native-lsp.lua — enable every LSP server config in <repo>/lsp/
--
--  Neovim 0.11+ resolves `vim.lsp.enable('<name>')` by searching
--  <runtimepath>/lsp/<name>.lua.  In this config ~/.config/nvim is a symlink to
--  the repo itself, so the repo's top-level `lsp/` directory IS the source of
--  truth for server configs.
--
--  This module:
--    1. Broadcasts blink.cmp's LSP capabilities to every server via the '*'
--       wildcard, so individual lsp/*.lua files do NOT need their own
--       get_lsp_capabilities() / make_client_capabilities() boilerplate.
--    2. Enables each lsp/*.lua by filename.
--
--  To add a server: drop a new lsp/<name>.lua returning a vim.lsp.Config table.
--  No edits here are required.  Files ending in .bak are ignored.
--
--  NOTE: server *binaries* are NOT installed by this config (no mason, no
--  nvim-lspconfig).  They must be on $PATH — provided by NixOS / home-manager.
-- =============================================================================

local M = {}

--- Enable all LSP servers declared in <config>/lsp/.
--- @return string[] names of the config files enabled, sorted
function M.setup()
  -- (1) One wildcard config covering every server.  `vim.lsp.config('*', ...)`
  --     is merged underneath each individual server's config, so per-server
  --     capabilities still win if one ever sets them explicitly.
  local ok, blink = pcall(require, "blink.cmp")
  if ok then
    vim.lsp.config("*", {
      capabilities = blink.get_lsp_capabilities(),
    })
  end

  -- (2) Enable every server that has a config file in lsp/.
  local dir = vim.fs.joinpath(vim.fn.stdpath("config"), "lsp")
  local enabled = {}

  if vim.fn.isdirectory(dir) == 1 then
    for name, kind in vim.fs.dir(dir) do
      if kind == "file" and name:match("%.lua$") then
        local server = (name:gsub("%.lua$", ""))
        vim.lsp.enable(server)
        enabled[#enabled + 1] = server
      end
    end
  end

  table.sort(enabled)
  M.enabled = enabled
  return enabled
end

--- Names of the servers this module enabled during setup().
M.enabled = {}

-- :NativeLsp — report what was enabled, and what is actually attached now.
-- Useful because there is no nvim-lspconfig, so :LspInfo does not exist.
vim.api.nvim_create_user_command("NativeLsp", function()
  local active = {}
  for _, client in ipairs(vim.lsp.get_clients()) do
    active[#active + 1] = client.name
  end
  table.sort(active)

  local lines = {
    "Native config files enabled (" .. #M.enabled .. "): "
      .. (#M.enabled > 0 and table.concat(M.enabled, ", ") or "(none)"),
    "Active clients (" .. #active .. "): "
      .. (#active > 0 and table.concat(active, ", ") or "(none)"),
  }
  vim.notify(table.concat(lines, "\n"), vim.log.levels.INFO)
end, { desc = "Show native LSP enablement state" })

return M
