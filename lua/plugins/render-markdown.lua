-- Markdown in-buffer rendering.
--
-- render-markdown.nvim draws headings, bullets, tables, callouts, checkboxes
-- and code-block icons directly in the buffer (pure Lua, no browser). It is
-- filetype-agnostic — it renders `markdown` injected into any buffer.
--
-- INTERACTION WITH THE EXISTING IMAGE/MATH STACK — read before editing:
--   * snacks.nvim  -> renders LaTeX math as images (floating hover)
--   * image.nvim   -> renders inline images in markdown buffers
--   * txm.nvim     -> virtual-text math renderer
-- render-markdown only touches the *text* surface (conceal/extmarks), so it
-- coexists. Its own `latex` component is DISABLED on purpose: converting LaTeX
-- to unicode would duplicate what snacks/image.nvim already draw, and it needs
-- pylatexenc + the latex treesitter parser on top.
--
-- conceallevel: options.lua sets it to 0 so ``` fences stay visible. This
-- plugin manages conceal per-window itself, so leave the global as-is.
--
-- Only options verified against the upstream README/wiki are used here; the
-- plugin has many more (paragraph, indent, win_options, completions, ...).
return {
  "MeanderingProgrammer/render-markdown.nvim",
  ft = { "markdown", "markdown.mdx", "rmd", "quarto", "vimwiki" },
  dependencies = {
    "nvim-treesitter/nvim-treesitter",
    "nvim-tree/nvim-web-devicons", -- mini.icons is also installed; either works
  },
  opts = {
    -- Marks on the cursor row disappear so editing stays readable.
    anti_conceal = {
      enabled = true,
    },
    heading = {
      enabled = true,
      -- No gutter signs: statuscolumn is custom in this config.
      sign = false,
      icons = { "󰲡 ", "󰲣 ", "󰲥 ", "󰲧 ", "󰲩 ", "󰲫 " },
      position = "overlay",
    },
    code = {
      enabled = true,
      sign = false,
      -- Language label above the block (icon + name rendered by the plugin).
      language = true,
      language_icon = true,
    },
    bullet = {
      enabled = true,
      icons = { "●", "○", "◆", "◇" },
    },
    checkbox = {
      enabled = true,
    },
    quote = {
      enabled = true,
    },
    dash = {
      enabled = true,
      icon = "─",
    },
    table = {
      enabled = true,
    },
    -- DISABLED: snacks.nvim + image.nvim already render math; see header note.
    latex = {
      enabled = false,
    },
  },
  keys = {
    { "<leader>mr", "<cmd>RenderMarkdown toggle<cr>", ft = "markdown", desc = "Toggle Markdown Render" },
    { "<leader>mp", "<cmd>RenderMarkdown preview<cr>", ft = "markdown", desc = "Markdown Side Preview" },
    { "<leader>me", "<cmd>RenderMarkdown enable<cr>", ft = "markdown", desc = "Enable Markdown Render" },
    { "<leader>md", "<cmd>RenderMarkdown disable<cr>", ft = "markdown", desc = "Disable Markdown Render" },
  },
}
