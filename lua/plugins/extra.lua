return {
  -- Autotags
  {
    "windwp/nvim-ts-autotag",
    opts = {},
  },

  -- comments
  {
    "numToStr/Comment.nvim",
    opts = {},
    lazy = false,
  },
  -- useful when there are embedded languages in certain types of files (e.g. Vue or React)
  { "joosepalviste/nvim-ts-context-commentstring", lazy = true },

  -- Neovim plugin to improve the default vim.ui interfaces
  {
    "stevearc/dressing.nvim",
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {},
    config = function()
      require("dressing").setup()
    end,
  },

  -- Neovim notifications and LSP progress messages
  {
    "j-hui/fidget.nvim",
  },

  -- find and replace
  {
    "windwp/nvim-spectre",
    enabled = true,
    event = "BufRead",
    keys = {
      {
        "<leader>Rr",
        function()
          require("spectre").open()
        end,
        desc = "Replace",
      },
      {
        "<leader>Rw",
        function()
          require("spectre").open_visual({ select_word = true })
        end,
        desc = "Replace Word",
      },
      {
        "<leader>Rf",
        function()
          require("spectre").open_file_search()
        end,
        desc = "Replace Buffer",
      },
    },
  },

  -- Heuristically set buffer options
  {
    "tpope/vim-sleuth",
  },

  {
    {
      "folke/lazydev.nvim",
      ft = "lua", -- only load on lua files
      opts = {
        library = {
          -- See the configuration section for more details
          -- Load luvit types when the `vim.uv` word is found
          { path = "${3rd}/luv/library", words = { "vim%.uv" } },
        },
      },
    },
    -- {
    --   "saghen/blink.cmp",
    --   opts = {
    --     sources = {
    --       -- add lazydev to your completion providers
    --       default = { "lazydev", "lsp", "path", "snippets", "buffer" },
    --       providers = {
    --         lazydev = {
    --           name = "LazyDev",
    --           module = "lazydev.integrations.blink",
    --           -- make lazydev completions top priority (see `:h blink.cmp`)
    --           score_offset = 100,
    --         },
    --       },
    --     },
    --   },
    -- }
  },

  -- editor config support
  {
    "editorconfig/editorconfig-vim",
  },

  {
    "folke/flash.nvim",
    event = "VeryLazy",
    ---@type Flash.Config
    opts = {
      highlight = {
        -- Dim ALL non-matching text while flash is active.  The colour it uses
        -- is the `FlashBackdrop` highlight group (set in `config` below:
        -- fg=#d3d3d3, bg=#2b2b2b).  Matches/current/labels are painted on top
        -- with higher extmark priority, so they keep their own colours.
        backdrop = true,
      },
      -- Do NOT write to Neovim's native jumplist from flash.  C-o/C-i drive the
      -- custom GLOBAL ring (config/jumplist.lua) which is our single source of
      -- truth; flash doing `normal! m'` would feed an orphaned second ring.
      jump = { jumplist = false },
      modes = {
        -- `/` search: enable the backdrop (flash defaults it OFF for search).
        search = { enabled = true, highlight = { backdrop = true } },
        char = {
          enabled = false, -- enable Flash for f/F/t/T
          jump_labels = true, -- show labels on matches
          -- Operator-pending flash (df/yf/cf): dim too.
          highlight = { backdrop = true },
        },
        -- Not bound here (S is commented out) but keep it consistent.
        treesitter = { highlight = { backdrop = true } },
      },
    },
    config = function(_, opts)
      require("flash").setup(opts)
      vim.api.nvim_set_hl(0, "FlashLabel",    { fg = "#1bfd9c", bg = "#2b2b2b" })
      vim.api.nvim_set_hl(0, "FlashMatch",    { fg = "#ff4400", bg = "#2b2b2b" })
      vim.api.nvim_set_hl(0, "FlashCurrent",  { fg = "#ff4400", bg = "#2b2b2b" })
      -- The "everything that is NOT current or matched" text while flash is
      -- active.  Change this group's fg/bg to restyle the dimmed buffer text.
      vim.api.nvim_set_hl(0, "FlashBackdrop", { fg = "#4a4a4a", bg = "#2b2b2b" })
    end,
    -- stylua: ignore
    keys = {
      { "/",     mode = { "n", "x", "o" },"/",              desc = "Flash" },
      -- { "S",     mode = { "n", "x", "o" }, function() require("flash").treesitter() end,        desc = "Flash Treesitter" },
      { "r",     mode = "o",               function() require("flash").remote() end,            desc = "Remote Flash" },
      { "R",     mode = { "o", "x" },      function() require("flash").treesitter_search() end, desc = "Treesitter Search" },
      -- { "<M-s>", mode = { "n" },           function() require("flash").jump() end,            desc = "Flash Jump" },
    },
  },



  -- {
  --   "utilyre/barbecue.nvim",
  --   name = "barbecue",
  --   version = "*",
  --   dependencies = {
  --     "SmiteshP/nvim-navic",
  --     "nvim-tree/nvim-web-devicons", -- optional dependency
  --   },
  --   opts = {
  --     -- configurations go here
  --   },
  --   config = function()
  --     require("barbecue").setup({
  --       create_autocmd = false, -- prevent barbecue from updating itself automatically
  --     })
  --
  --     vim.api.nvim_create_autocmd({
  --       "WinScrolled", -- or WinResized on NVIM-v0.9 and higher
  --       "BufWinEnter",
  --       "CursorHold",
  --       "InsertLeave",
  --
  --       -- include this if you have set `show_modified` to `true`
  --       -- "BufModifiedSet",
  --     }, {
  --       group = vim.api.nvim_create_augroup("barbecue.updater", {}),
  --       callback = function()
  --         require("barbecue.ui").update()
  --       end,
  --     })
  --   end,
  -- },
  -- persist sessions
  {
    "folke/persistence.nvim",
    event = "BufReadPre", -- this will only start session saving when an actual file was opened
    opts = {},
  },

  {
    "echasnovski/mini.nvim",
    config = function()
      -- Better Around/Inside textobjects
      --
      -- Examples:
      --  - va)  - [V]isually select [A]round [)]paren
      --  - yinq - [Y]ank [I]nside [N]ext [']quote
      --  - ci'  - [C]hange [I]nside [']quote
      require("mini.ai").setup({ n_lines = 500 })

      -- Surround (brackets, quotes, etc.) — VISUAL MODE ONLY, prefixed by `s`.
      -- Bare `s` in NORMAL mode remains search-buffer-lines (keymaps.lua).
      --
      -- Visual-mode sequences (after selecting text):
      --   s a X   -> [A]dd surrounding X around the selection   (e.g. `s a b` -> (…) )
      --   s d X   -> [D]elete surrounding X around the selection (e.g. `s d b`)
      --   s r X Y -> [R]eplace surrounding X to Y around selection (e.g. `s r b $`)
      require("mini.surround").setup({
        mappings = {
          add = "",
          delete = "",
          find = "",
          find_left = "",
          highlight = "",
          replace = "",
          suffix_last = "",
          suffix_next = "",
        },
      })

      -- Visual-mode `s` sequences: `s a X` add, `s d X` delete, `s r X Y` replace.
      --
      -- NOTE: `s` is a real prefix mapping (not empty). The `sa`/`sd`/`sr` maps
      -- are given `nowait` so the `d` key doesn't fall through to the native
      -- visual-mode delete operator while the prefix is being resolved.
      --
      -- Delete/replace are chosen relative to the FIRST selection mark, so we
      -- must restore it before asking mini.surround to find the enclosing pair.
      -- The cleanest way: reselect the original range and let mini.surround's
      -- Visual-aware `add` pick up its marks, but for delete/replace we simply
      -- restore the `<` mark and jump back so `cover` finds the right pair.
      vim.keymap.set("x", "sa", [[:<C-u>lua MiniSurround.add("visual")<CR>]],
        { silent = true, nowait = true, desc = "Add surrounding (visual)" })

      vim.keymap.set("x", "sd", function()
        -- Restore cursor to the start of the selection (the `<` mark) so
        -- `MiniSurround.delete()` finds the pair enclosing that point.
        local start = vim.fn.getpos("'<")
        vim.cmd("normal! \27") -- leave visual mode (without moving anything)
        vim.api.nvim_win_set_cursor(0, { start[2], math.max(start[3] - 1, 0) })
        MiniSurround.delete()
      end, { nowait = true, desc = "Delete surrounding (visual)" })

      vim.keymap.set("x", "sr", function()
        local start = vim.fn.getpos("'<")
        vim.cmd("normal! \27")
        vim.api.nvim_win_set_cursor(0, { start[2], math.max(start[3] - 1, 0) })
        MiniSurround.replace()
      end, { nowait = true, desc = "Replace surrounding (visual)" })

      require("mini.pairs").setup()

      -- local statusline = require("mini.statusline")
      -- statusline.setup({
      --   use_icons = vim.g.have_nerd_font,
      -- })
      -- ---@diagnostic disable-next-line: duplicate-set-field
      -- statusline.section_location = function()
      --   return "%2l:%-2v"
      -- end
    end,
  },

  {
    "echasnovski/mini.icons",
    enabled = true,
    opts = {},
    lazy = true,
  },

  {
    "fladson/vim-kitty",
    "MunifTanjim/nui.nvim",
  },
  -- {
  --   "nvchad/showkeys",
  --   cmd = "ShowkeysToggle",
  --   opts = {
  --     timeout = 66,
  --     maxkeys = 6,
  --     -- bottom-left, bottom-right, bottom-center, top-left, top-right, top-center
  --     position = "bottom-right",
  --   },
  --   keys = {
  --     {
  --       "<leader>ut",
  --       function()
  --         vim.cmd("ShowkeysToggle")
  --       end,
  --       desc = "Show key presses",
  --     },
  --   },
  -- },
}
