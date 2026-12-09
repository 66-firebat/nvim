return {
  {
    "t9md/vim-textmanip",
    config = function()
      -- Helper function for mapping
      local function map(mode, lhs, rhs)
        vim.keymap.set(mode, lhs, rhs, { silent = true })
      end

      -- 1. Visual mode mappings (Moving selected text)
      -- NOTE: <C-j>/<C-k> are deliberately NOT mapped here any more — they are
      -- reserved for insert-mode line movement (see lua/config/keymaps.lua).
      -- Textmanip's own move/duplicate actions remain available via its <Plug>
      -- mappings if you ever want to bind them elsewhere.
      map("x", "<C-h>", "<Plug>(textmanip-move-left)")
      map("x", "<C-l>", "<Plug>(textmanip-move-right)")

      -- 2. Toggle Mapping (Duplicate text while moving)
      -- Pressing <Space> while in Visual mode toggles "duplicate" mode
      map("x", "<Space>", "<Plug>(textmanip-toggle-mode)")

      -- 3. Normal mode duplicate mappings: REMOVED for <C-j>/<C-k> (see above).
    end,
  },
}
