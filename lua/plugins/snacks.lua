-- File-local flag: is the snacks image math HOVER enabled?  Mirrors
-- vim.g.snacks_math_hover but kept as a Lua upvalue so the per-cursor-move hot
-- path never does a vim.g (VimL) round-trip.  Toggled via the <leader>t
-- feature picker (config/toggles.lua)
local math_hover_on = true

-- True if BUF is a document whose filetype has a treesitter `images.scm` (the
-- same set snacks.image's FileType handler attaches to: latex, markdown, typst,
-- html, ...).  Used to re-attach ONLY math buffers when the toggle turns on.
local function is_math_buffer(buf)
  if not (vim.api.nvim_buf_is_valid(buf) and vim.api.nvim_buf_is_loaded(buf)) then
    return false
  end
  local ok_lang, lang = pcall(vim.treesitter.language.get_lang, vim.bo[buf].filetype)
  if not ok_lang or not lang then
    return false
  end
  local ok_langs, langs = pcall(function()
    return Snacks.image.langs()
  end)
  if not ok_langs or not langs then
    return false
  end
  return vim.tbl_contains(langs, lang)
end

-- Every snacks picker/explorer source gets a one-line search bar prompt:
-- " 󰠠  <source>  " (icon + picker name, then the typed text).  Existing
-- per-source entries in `sources` are kept; missing ones get the generic prompt.
local PICKER_SOURCES = {
  "autocmds", "bookmarks", "buffers", "explorer", "cliphist", "colorschemes",
  "command_history", "commands", "diagnostics", "diagnostics_buffer",
  "files", "gh_issue", "gh_pr", "gh_diff", "gh_reactions", "gh_labels",
  "gh_actions", "git_branches", "git_files", "git_grep", "git_log",
  "git_log_file", "git_log_line", "git_stash", "git_status", "git_diff",
  "grep", "grep_buffers", "grep_word", "help", "highlights", "icons",
  "jumps", "keymaps", "lazy", "lines", "loclist", "lsp_config",
  "lsp_declarations", "lsp_definitions", "lsp_implementations",
  "lsp_incoming_calls", "lsp_outgoing_calls", "lsp_references",
  "lsp_symbols", "lsp_type_definitions", "man", "marks", "notifications",
  "pickers", "picker_actions", "picker_format", "picker_layouts",
  "picker_preview", "projects", "qflist", "recent", "registers", "resume",
  "scratch", "search_history", "select", "smart", "spelling", "tags",
  "treesitter", "undo", "zoxide",
}

-- One search-bar prompt for EVERY snacks picker/explorer, built from the
-- command_history reference format:
--   icon, start cap, bold label, end cap, block, space.
-- Change the look here only; all pickers, the explorer and the default use it.
local function picker_prompt(label)
  return "%#PickerPrompt# 󰣕 %#PickerPromptStartCap# %#PickerPromptLabel#" .. label .. "%#PickerPromptEndCap#█ : %*"
end

local function with_prompts(sources)
  for _, name in ipairs(PICKER_SOURCES) do
    sources[name] = sources[name] or {}
    if sources[name].prompt == nil then
      sources[name].prompt = picker_prompt(name)
    end
  end
  return sources
end

return {
  "folke/snacks.nvim",
  priority = 1000,
  lazy = false,
  ---@type snacks.Config
  opts = {
    bigfile = {
      enabled = true,
      -- Keep the custom statuscolumn.lua gutter active on big files:
      -- the stock setup clears `statuscolumn`, which wipes out our labels.
      setup = function(ctx)
        if vim.fn.exists(":NoMatchParen") ~= 0 then
          vim.cmd([[NoMatchParen]])
        end
        Snacks.util.wo(0, { foldmethod = "manual", conceallevel = 0 })
        vim.b.completion = false
        vim.b.minianimate_disable = true
        vim.b.minihipatterns_disable = true
        vim.schedule(function()
          if vim.api.nvim_buf_is_valid(ctx.buf) then
            vim.bo[ctx.buf].syntax = ctx.ft
          end
        end)
      end,
    },
    dashboard = { enabled = false },
    explorer = { enabled = true },
    indent = { enabled = false },
    input = { enabled = true },
    -- Default Snacks.toggle glyphs (shown by which-key if a toggle is ever
    -- mapped; the <leader>t picker uses its own circle icons instead):
    -- ON =  (U+F192), OFF =  (U+F1DB), both colored #1bfd9c via the `glow`
    -- name -> WhichKeyIconGlow highlight group (config/highlight_groups/
    -- highlights.lua).  which-key icon `color` is a NAME (it builds
    -- `WhichKeyIcon<Name>`), not a hex value.
    toggle = {
      icon = {
        enabled = vim.fn.nr2char(0xF192) .. " ",
        disabled = vim.fn.nr2char(0xF1DB) .. " ",
      },
      color = {
        enabled = "glow",
        disabled = "glow",
      },
    },
    notifier = {
      enabled = true,
      timeout = 3000,
    },
    image = {
      enabled = true,
      -- Render LaTeX math as images (pdflatex + ImageMagick).  FLOATING mode:
      -- the rendered math opens in a floating window (on hover/cursor) instead
      -- of inline placeholders, so nothing overlaps/collides with the text.
      doc = {
        enabled = true,
        inline = false,
        float = true,
        max_width = 80,
        max_height = 40,
      },
      math = {
        enabled = true,
        latex = {
          font_size = "Large",
          packages = { "amsmath", "amssymb", "amsfonts", "amscd", "mathtools", "braket" },
        },
      },
      -- Higher resolution: the math image is a PDF (pdflatex output), and the
      -- magick PDF->PNG step uses `convert.magick.pdf` (default density 192).
      -- Raise it for a sharper image.  (NOTE: `convert.magick.math` is NOT used
      -- for math — dispatch falls through to `pdf` because the temp PNG name
      -- has no "math" token.)
      convert = {
        magick = {
          pdf = { "-density", 384, "{src}[{page}]", "-background", "white", "-alpha", "remove", "-trim" },
        },
      },
    },
    -- (the style override `styles.snacks_image` lives in the shared `styles`
    -- table further down, next to `styles.notification` — Lua would otherwise
    -- let a duplicate `styles` key silently replace this one.)
    picker = {
      -- Use plain Neovim diff syntax highlighting instead of snacks' "fancy"
      -- diff (which draws the ┌───┐ border boxes around hunks).  `syntax` shows
      -- just the diff content with built-in +/- highlighting, no decoration.
      previewers = {
        diff = {
          style = "syntax",
        },
      },
      layout = {
        -- Stacked 50% picker at the bottom of the screen: list, preview, then the
        -- search bar at the bottom. Content flows top to bottom.
        reverse = false,
        preview = true,
        layout = {
          backdrop = false,
          -- Bottom half, extended to the last editor row so it covers the
          -- statusline (lualine). relative = editor, computed row/height.
          relative = "editor",
          width = 0,
          -- Full editor height, starting at the very top row (0) and running
          -- through the LAST row (lines - 1), so it covers lualine's statusline
          -- the way 8b4eb56 intended instead of leaving a bare row beneath the
          -- search bar.
          --
          -- NOTE: this used to start at row 1 ("row 0 is the tabline") to keep
          -- the config/tabs.lua winbar visible.  That winbar is GONE, so row 0
          -- is free; starting at row 1 pushed the picker one row down and
          -- clipped the top row of the preview (the top child).
          --
          -- row=0 + height=lines fills rows 0..lines-1 exactly.  Keeping the old
          -- height (lines - 1) with row=0 would stop one row short, exposing a
          -- stray row under the search bar.
          height = function()
            return vim.o.lines
          end,
          row = 0,
          col = 0,
          border = "none",
          box = "horizontal",
          { win = "preview", width = 0.5, border = { "", "", "", "╎", "", "", "", "" } },
          {
            box = "vertical",
              {
                win = "list",
                -- Keep the list's top border: the rule between the preview and the
                -- list stays.  The line above the SEARCH BAR is the `input`
                -- window's top border, which is removed below.
                border = { "", "-", "", "", "", "", "", "" },
                wo = {
                  number = false,
                  signcolumn = "no",
                  statuscolumn = "%!v:lua.require('config.neural_bookmarks.neural_interface').render()",
                },
              },
              -- NO top border: this is the dashed rule directly ABOVE THE SEARCH
              -- BAR.  Border arrays are 8 chars clockwise from top-left, so index
              -- 2 is the TOP edge: { "", "-", "", ... }.  Every other side was
              -- already "", so the input window is now fully borderless.
              { win = "input", height = 1, border = { "", "", "", "", "", "", "", "" } },
          },
        },
      },
      prompt = picker_prompt("search"),
      enabled = true,
      sources = with_prompts({
        -- Explorer-specific overrides (win over the global picker layout below).
        explorer = {
          -- One-line prompt: icon + picker label, then the typed search text.
          prompt = picker_prompt("explorer"),
          -- Same 50/50 side-by-side picker as the global layout.
          layout = {
            reverse = false,
            preview = true,
            layout = {
              backdrop = false,
              relative = "editor",
              width = 0,
              height = function()
                return vim.o.lines
              end,
              row = 0,
              col = 0,
              border = "none",
              box = "horizontal",
              { win = "preview", width = 0.5, border = { "", "", "", "╎", "", "", "", "" } },
              {
                box = "vertical",
                  {
                    win = "list",
                    -- Keep the list's top border (see the global layout above).
                    border = { "", "-", "", "", "", "", "", "" },
                    wo = {
                      number = false,
                      signcolumn = "no",
                      statuscolumn = "%!v:lua.require('config.neural_bookmarks.neural_interface').render()",
                    },
                  },
                  -- NO top border (matches the global layout): removes the rule
                  -- directly above the search bar.
                  { win = "input", height = 1, border = { "", "", "", "", "", "", "", "" } },
              },
            },
          },
          -- Git info per entry.  Snacks gets this from `git status --porcelain`
          -- (the same data gitsigns uses): a status icon is drawn right-aligned
          -- per file, aggregated onto closed directories, and the filename is
          -- tinted by status so it's clearly visible.
          git_status = true,
          git_status_open = true,
          git_untracked = true,
          formatters = { file = { git_status_hl = true } },
          -- Close the explorer when a file is opened (directories still toggle in place).
          jump = { close = true },
        },
        files = { hidden = false },
        -- Persistent named bookmarks (config/neural_bookmarks).  The finder lives
        -- in that module so the store and its picker stay together.
        bookmarks = {
          finder = function(opts, ctx)
            return require("config.neural_bookmarks").finder(opts, ctx)
          end,
          -- Two-column rows: saved name on the LEFT, file (+line) pinned to the
          -- RIGHT so the two line up regardless of length.  See M.format in
          -- lua/config/neural_bookmarks.
          format = function(item, picker)
            return require("config.neural_bookmarks").format(item, picker)
          end,
        },
        command_history = {
          confirm = function(picker, item)
            -- Prefer the selected item; fall back to whatever the user typed
            -- so a brand-new command (with no history match) still runs.
            local cmd = item and (item.cmd or item.text) or picker.input.filter.pattern
            picker:close()
            if cmd and cmd ~= "" then
              vim.fn.histadd("cmd", cmd)
              vim.cmd(cmd)
            end
          end,
        },
        -- The built-in `lines` source uses the ivy preset (bottom-anchored, its
        -- own layout).  Clear that preset and use the same 50/50 side-by-side picker as
        -- the rest, so `s` matches the other pickers.
        lines = {
          layout = {
            preset = false,
            reverse = false,
            preview = true,
            layout = {
              backdrop = false,
              relative = "editor",
              width = 0,
              height = function()
                return vim.o.lines
              end,
              row = 0,
              col = 0,
              border = "none",
              box = "horizontal",
              { win = "preview", width = 0.5, border = { "", "", "", "╎", "", "", "", "" } },
              {
                box = "vertical",
                  {
                    win = "list",
                    -- Keep the list's top border (see the global layout above).
                    border = { "", "-", "", "", "", "", "", "" },
                    wo = {
                      number = false,
                      signcolumn = "no",
                      statuscolumn = "%!v:lua.require('config.neural_bookmarks.neural_interface').render()",
                    },
                  },
                  -- NO top border (matches the global + explorer layouts): removes
                  -- the rule directly above the search bar.
                  { win = "input", height = 1, border = { "", "", "", "", "", "", "", "" } },
              },
            },
          },
        },
        git_log = {
          -- Custom preview: show a compact `git diff --stat`-style summary
          -- instead of the full patch (which is too tall/wide for the small
          -- preview window and gets clipped).  Output:
          --     <hash> <subject>
          --     <file> | <N> ++--
          --     ...
          --     N files changed, X insertions(+), Y deletions(-)
          preview = function(ctx)
            local commit = ctx.item and ctx.item.commit
            if not commit then
              return
            end
            local cmd = { "git", "--no-pager", "show", "--stat", "--oneline", commit }
            return Snacks.picker.preview.cmd(cmd, ctx, { ft = "git" })
          end,
          confirm = function(picker, item)
            picker:close()
            local hash = item and item.commit
            if not hash then
              return
            end
            vim.schedule(function()
              vim.cmd("Gtabedit " .. hash)
            end)
          end,
        },
        git_status = {
          -- Enter opens a vertical fugitive vimdiff, choosing the right two
          -- versions based on the porcelain XY status code.
          confirm = function(picker, item)
            local file = item and (item.rename or item.file)
            local status = item and item.status
            local cwd = item and item.cwd
            if not file then
              return
            end
            picker:close()
            vim.schedule(function()
              -- Absolute path so :edit works regardless of getcwd().
              local abs = file
              if cwd and not vim.startswith(file, "/") then
                abs = vim.fn.fnamemodify(cwd, ":p") .. file
              end
              local x = (status:sub(1, 1) or " ")
              local y = (status:sub(2, 2) or " ")
              local staged = x ~= " " and x ~= "?"
              local unstaged = y ~= " " and y ~= "?"
              if unstaged and staged then
                -- Both staged and unstaged: net change since HEAD.
                vim.cmd("edit " .. vim.fn.fnameescape(abs))
                vim.cmd("Gvdiffsplit HEAD:" .. vim.fn.fnameescape(file))
              elseif staged then
                -- Staged only: HEAD vs index (what's staged to commit).
                vim.cmd("edit " .. vim.fn.fnameescape(abs))
                vim.cmd("Gvdiffsplit HEAD:" .. vim.fn.fnameescape(file))
              elseif unstaged then
                -- Unstaged only: index vs work tree.
                vim.cmd("edit " .. vim.fn.fnameescape(abs))
                vim.cmd("Gvdiffsplit")
              else
                -- Untracked (?)/ignored (!): nothing to diff, just edit.
                vim.cmd("edit " .. vim.fn.fnameescape(abs))
              end
            end)
          end,
          win = {
            input = {
              keys = {
                ["<S-CR>"] = { "git_edit_file", mode = { "n", "i" } },
              },
            },
          },
          actions = {
            git_edit_file = function(picker, item)
              local file = item and (item.rename or item.file)
              local cwd = item and item.cwd
              if not file then
                return
              end
              picker:close()
              vim.schedule(function()
                local abs = file
                if cwd and not vim.startswith(file, "/") then
                  abs = vim.fn.fnamemodify(cwd, ":p") .. file
                end
                vim.cmd("edit " .. vim.fn.fnameescape(abs))
              end)
            end,
          },
        },
      }),
    },
    quickfile = { enabled = true },
    scope = { enabled = true },
    scroll = { enabled = true,
      ---@class snacks.scroll.Config
      ---@field animate snacks.animate.Config|{}
      ---@field animate_repeat snacks.animate.Config|{}|{delay:number}
        animate = {
          duration = { step = 100, total = 200 },
          easing = "linear",
        },
        -- faster animation when repeating scroll after delay
        animate_repeat = {
          delay = 100, -- delay in ms before using the repeat animation
          duration = { step = 100, total = 50 },
          easing = "linear",
        },
        -- NOTE: do NOT include terminal buffers here.  snacks.scroll animates
        -- via `:normal!` inside nvim_win_call on a timer; running that in a
        -- terminal-mode buffer throws "Can't re-enter normal mode from
        -- terminal mode".  Terminals are therefore excluded (default filter).
    },
    -- statuscolumn = { enabled = true },
    words = { enabled = true },
    styles = {
      notification = {
        -- wo = { wrap = true } -- Wrap notifications
      },
      -- Anchor the hover float's top-left one cell below AND one cell to the
      -- right of the cursor (`row=1`, `col=1`), so it sits just below-left of
      -- the cursor and follows it as you scrub without covering it.
      snacks_image = {
        relative = "cursor",
        row = 1,
        col = 1,
      },
    },
  },
  -- Patch snacks' hover so the math float never (re)opens in a non-Normal
  -- mode.  snacks' own CursorMoved autocmd re-opens the float while scrubbing,
  -- and its `mode() ~= "n"` guard misses transient normal-state during visual
  -- scrub.  Patched here (eagerly) so it's in place before any buffer attaches.
  config = function(_, opts)
    -- snacks' terminal image-protocol detection queries the terminal and waits
    -- up to 1500ms for the reply, then caches the answer for the life of the
    -- process. When the reply is late it latches "unknown" PERMANENTLY, so
    -- `Snacks.image.terminal.env()` comes back with `name = ""` and no
    -- `placeholders`.
    --
    -- That silently downgrades the math hover to the FALLBACK renderer, which
    -- blits the image once instead of registering a re-placeable placeholder.
    -- The float window still follows the cursor, so the bounding box moves
    -- while the rendered equation stays put.
    --
    -- Ghostty speaks the Kitty graphics protocol, so declare it up front
    -- instead of racing the probe. `terminal.lua` checks a SNACKS_<NAME> env
    -- override before attempting detection, so this short-circuits it.
    vim.env.SNACKS_GHOSTTY = "1"

    require("snacks").setup(opts)

    -- Exposed state variable for the math image HOVER feature.  Default ON.
    -- Kept in sync with the fast file-local `math_hover_on` upvalue.
    if vim.g.snacks_math_hover == nil then
      vim.g.snacks_math_hover = true
    end
    math_hover_on = vim.g.snacks_math_hover

    local ok, doc = pcall(require, "snacks.image.doc")
    if ok and doc and not doc._user_hover_guard then
      doc._user_hover_guard = true

      -- 1) Gate hover() with the cheap Lua-local flag (no vim.g on the hot
      -- path).  This is only a safety net: when disabled we also stop the
      -- per-move autocmd from calling hover() at all (see _attach gate below).
      local orig_hover = doc.hover
      doc.hover = function(...)
        if not math_hover_on then
          return
        end
        if vim.fn.mode(true) ~= "n" then
          if doc.hover_close then
            pcall(doc.hover_close)
          end
          return
        end
        return orig_hover(...)
      end

      -- 2) Gate _attach: when disabled, do NOT register snacks' buffer-local
      -- CursorMoved autocmd, so hover() is never called on cursor moves while
      -- off (this is the actual performance win — no per-move work at all).
      local orig_attach = doc._attach
      doc._attach = function(buf)
        if not math_hover_on then
          return
        end
        return orig_attach(buf)
      end
    end
  end,
  keys = {
    -- `M-x` opens the command-history picker (like Emacs `M-x`).
    -- NOTE: bare `:` is deliberately LEFT ALONE so the native cmdline still
    -- works for :w, :q, ranges, %s///, etc.  The picker is the ADDITION, not a
    -- replacement — previously `:` was captured here, which blocked the real
    -- cmdline entirely.
    {
      "<M-x>",
      function()
        -- Emulates config/neural_bookmarks/suggest.lua's confirm: prefer what
        -- was TYPED in the filter (an explicit command), and only fall back to
        -- the currently-selected history item when the field is empty.
        require("config.snacks_picker_definition").open_source("command_history", {
          title = "command-picker",
          confirm = function(p, item)
            -- Priority 1: the explicit text typed into the picker filter.
            local typed = ""
            pcall(function()
              typed = (p.input and p.input.filter and p.input.filter.pattern) or ""
            end)
            -- Priority 2: the selected history item's command.
            local cmd = (typed ~= "" and typed) or (item and item.cmd) or ""
            p:close()
            if cmd ~= "" then
              -- Execute it directly (unlike snacks' default `cmd` action, which
              -- merely stages it in the cmdline for review).
              vim.schedule(function()
                vim.cmd(cmd)
              end)
            end
          end,
        })
      end,
      mode = { "n", "i", "v", "x", "s", "o", "c", "t" },
      desc = "Command History",
    },
    -- Top Pickers & Explorer
    {
      "<leader><space>",
      function()
        Snacks.picker.smart()
      end,
      desc = "Smart Find Files",
    },
    {
      "<leader>/",
      function()
        Snacks.picker.grep()
      end,
      desc = "Grep",
    },
    {
      "<leader>:",
      function()
        Snacks.picker.command_history()
      end,
      desc = "Command History",
    },
    {
      "<leader>sn",
      function()
        Snacks.picker.notifications()
      end,
      desc = "Search Notifications",
    },
    -- <leader>e (Explorer) MOVED to <M-e> in keymaps.lua, swapped with the oil
    -- toggle that used to live there.  Defined there (not here) so both halves
    -- of the swap sit next to each other and are easy to find.
    -- Buffer picker: now bound to <M-i> in keymaps.lua (so it also works in
    -- terminal mode).  Not defined here to avoid a duplicate mapping.
    {
      "<leader>fc",
      function()
        Snacks.picker.files({ cwd = vim.fn.stdpath("config") })
      end,
      desc = "Find Config File",
    },
    {
      "<leader>ff",
      function()
        Snacks.picker.files()
      end,
      desc = "Find Files",
    },
    {
      "<leader>fg",
      function()
        Snacks.picker.git_files()
      end,
      desc = "Find Git Files",
    },
    {
      "<leader>fp",
      function()
        Snacks.picker.projects()
      end,
      desc = "Projects",
    },
    {
      "<leader>pp",
      function()
        Snacks.picker.projects()
      end,
      desc = "Projects",
    },
    -- <M-r> (Recent) moved to keymaps.lua so it also works in terminal mode.
    -- Grep
    {
      "<leader>sb",
      function()
        Snacks.picker.lines()
      end,
      desc = "Buffer Lines",
    },
    {
      "<C-s>",
      function()
        Snacks.picker.grep_buffers()
      end,
      desc = "Grep Open Buffers",
    },
    {
      "<leader>st",
      function()
        Snacks.picker.grep()
      end,
      desc = "Grep",
    },
    {
      "<leader>sw",
      function()
        Snacks.picker.grep_word()
      end,
      desc = "Visual selection or word",
      mode = { "n", "x" },
    },
    -- search
    {
      '<leader>s"',
      function()
        Snacks.picker.registers()
      end,
      desc = "Registers",
    },
    {
      "<leader>s/",
      function()
        Snacks.picker.search_history()
      end,
      desc = "Search History",
    },
    {
      "<leader>sa",
      function()
        Snacks.picker.autocmds()
      end,
      desc = "Autocmds",
    },
    -- Removed duplicate mapping for <leader>sb (already defined at line 175-180)
    {
      "<leader>sc",
      function()
        Snacks.picker.command_history()
      end,
      desc = "Command History",
    },
    {
      "<leader>sC",
      function()
        Snacks.picker.commands()
      end,
      desc = "Commands",
    },
    {
      "<leader>sd",
      function()
        Snacks.picker.diagnostics()
      end,
      desc = "Diagnostics",
    },
    {
      "<leader>sD",
      function()
        Snacks.picker.diagnostics_buffer()
      end,
      desc = "Buffer Diagnostics",
    },
    {
      "<leader>sh",
      function()
        Snacks.picker.help()
      end,
      desc = "Help Pages",
    },
    {
      "<leader>sH",
      function()
        Snacks.picker.highlights()
      end,
      desc = "Highlights",
    },
    {
      "<leader>si",
      function()
        Snacks.picker.icons()
      end,
      desc = "Icons",
    },
    {
      "<leader>sj",
      function()
        Snacks.picker.jumps()
      end,
      desc = "Jumps",
    },
    {
      "<leader>sk",
      function()
        Snacks.picker.keymaps()
      end,
      desc = "Keymaps",
    },
    {
      "<leader>sl",
      function()
        Snacks.picker.loclist()
      end,
      desc = "Location List",
    },
    {
      "<leader>sm",
      function()
        Snacks.picker.marks()
      end,
      desc = "Marks",
    },
    {
      "<leader>sM",
      function()
        Snacks.picker.man()
      end,
      desc = "Man Pages",
    },
    {
      "<leader>sp",
      function()
        Snacks.picker.lazy()
      end,
      desc = "Search for Plugin Spec",
    },
    {
      "<leader>sq",
      function()
        Snacks.picker.qflist()
      end,
      desc = "Quickfix List",
    },
    {
      "<leader>sR",
      function()
        Snacks.picker.resume()
      end,
      desc = "Resume",
    },
    {
      "<M-u>",
      function()
        require("config.snacks_picker_definition").open_source("undo")
      end,
      desc = "Undo History",
    },
    -- LSP
    {
      "gd",
      function()
        Snacks.picker.lsp_definitions()
      end,
      desc = "Goto Definition",
    },
    {
      "gD",
      function()
        Snacks.picker.lsp_declarations()
      end,
      desc = "Goto Declaration",
    },
    {
      "gr",
      function()
        Snacks.picker.lsp_references()
      end,
      nowait = true,
      desc = "References",
    },
    {
      "gI",
      function()
        Snacks.picker.lsp_implementations()
      end,
      desc = "Goto Implementation",
    },
    {
      "gy",
      function()
        Snacks.picker.lsp_type_definitions()
      end,
      desc = "Goto T[y]pe Definition",
    },
    {
      "<leader>p",
      function()
        Snacks.picker.lsp_symbols()
      end,
      desc = "LSP Symbols",
    },
    {
      "<leader>WS",
      function()
        Snacks.picker.lsp_workspace_symbols()
      end,
      desc = "LSP Workspace Symbols",
    },
    -- Other
    {
      "<leader>Z",
      function()
        Snacks.zen()
      end,
      desc = "Toggle Zen Mode",
    },
    {
      "<leader>z",
      function()
        Snacks.zen.zoom()
      end,
      desc = "Toggle Zoom",
    },
    {
      "<leader>.",
      function()
        Snacks.scratch()
      end,
      desc = "Toggle Scratch Buffer",
    },
    {
      "<leader>S",
      function()
        Snacks.scratch.select()
      end,
      desc = "Select Scratch Buffer",
    },
    {
      "<leader>n",
      function()
        Snacks.notifier.show_history()
      end,
      desc = "Notification History",
    },
    {
      "Q",
      function()
        Snacks.bufdelete()
      end,
      desc = "Delete Buffer",
    },
    {
      "<leader>cR",
      function()
        Snacks.rename.rename_file()
      end,
      desc = "Rename File",
    },
    {
      "<c-/>",
      function()
        Snacks.terminal()
      end,
      desc = "Toggle Terminal",
    },
    {
      "<c-_>",
      function()
        Snacks.terminal()
      end,
      desc = "which_key_ignore",
    },
    {
      "]]",
      function()
        Snacks.words.jump(vim.v.count1)
      end,
      desc = "Next Reference",
      mode = { "n", "t" },
    },
    {
      "[[",
      function()
        Snacks.words.jump(-vim.v.count1)
      end,
      desc = "Prev Reference",
      mode = { "n", "t" },
    },
    {
      "<leader>N",
      desc = "Neovim News",
      function()
        Snacks.win({
          file = vim.api.nvim_get_runtime_file("doc/news.txt", false)[1],
          width = 0.6,
          height = 0.6,
          wo = {
            spell = false,
            wrap = false,
            signcolumn = "yes",
            statuscolumn = " ",
            conceallevel = 3,
          },
        })
      end,
    },
  },
  init = function()
    vim.api.nvim_create_autocmd("User", {
      pattern = "VeryLazy",
      callback = function()
        -- Setup some globals for debugging (lazy-loaded)
        _G.dd = function(...)
          Snacks.debug.inspect(...)
        end
        _G.bt = function()
          Snacks.debug.backtrace()
        end
        vim.print = _G.dd -- Override print to use snacks for `:=` command

        -- Register feature toggles.  There are NO individual keymaps for
        -- these — they are all surfaced through the `<leader>t` picker
        -- (config/toggles.lua), which auto-collects Snacks.toggle.toggles.
        Snacks.toggle.option("spell", { name = "Spelling" })
        Snacks.toggle.option("wrap", { name = "Wrap" })
        Snacks.toggle.option("relativenumber", { name = "Relative Number" })
        Snacks.toggle.diagnostics()
        Snacks.toggle.line_number()
        Snacks.toggle.option(
          "conceallevel",
          { name = "Conceal Level", off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2 }
        )
        Snacks.toggle.treesitter()
        Snacks.toggle.option("background", { off = "light", on = "dark", name = "Dark Background" })
        Snacks.toggle.inlay_hints()
        Snacks.toggle.indent()
        Snacks.toggle.dim()
        -- Screenkey statusline component (previously <leader>ut).
        Snacks.toggle.new({
          id = "screenkey",
          name = "Screenkey",
          get = function()
            return vim.g.screenkey_statusline_component == true
          end,
          set = function(state)
            vim.g.screenkey_statusline_component = state
          end,
        })
        -- Toggle the snacks image math HOVER.  Backed by the Lua upvalue
        -- `math_hover_on` (fast hot path) + vim.g.snacks_math_hover (exposed).
        -- Toggling also attaches/detaches the per-move hover autocmd so that
        -- when OFF, hover() is not called on cursor moves at all.
        Snacks.toggle
        .new({
          id = "math_hover",
          name = "Math Hover",
          get = function()
            return math_hover_on
          end,
          set = function(state)
            math_hover_on = state
            vim.g.snacks_math_hover = state
            local ok, doc = pcall(require, "snacks.image.doc")
            if not ok or not doc then
              return
            end
            if state then
              -- Re-attach ONLY math buffers so their hover autocmd returns.
              for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                if is_math_buffer(buf) then
                  vim.b[buf].snacks_image_attached = nil
                  pcall(doc.attach, buf)
                end
              end
              vim.schedule(function()
                if doc.hover then
                  pcall(doc.hover)
                end
              end)
            else
              -- Close the float and REMOVE the per-move hover autocmds so
              -- hover() stops being called on cursor moves while disabled.
              if doc.hover_close then
                pcall(doc.hover_close)
              end
              for _, buf in ipairs(vim.api.nvim_list_bufs()) do
                if vim.api.nvim_buf_is_valid(buf) then
                  vim.b[buf].snacks_image_attached = nil
                  pcall(vim.api.nvim_clear_autocmds, { group = "snacks.image.doc." .. buf })
                end
              end
            end
          end,
        })
      end,
    })
  end,
}
