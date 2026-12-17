local function get_file_size()
  -- 1. Get the full path of the current buffer.
  local file_path = vim.fn.expand('%:p')

  -- 2. Use vim.fn.getfsize() to get the file size.
  --    This function returns the size formatted (e.g., "2.5K", "10M", "1024B").
  --    It returns '-1' for non-existent files or special buffers.
  local size = vim.fn.getfsize(file_path)

  -- Optional: Handle special buffers like [No Name] or directories
  if size == '-1' then
    return '0B'
  end

  return size .. 'B'
end

-- A Lua function to fetch the number of buffers currently open in the nvim instance.
local function get_buffer_count()
  local buffers = #vim.fn.getbufinfo({ buflisted = 1 })

  local emoji_map = {
    [1] = "󰲠", [2] = "󰲢", [3] = "󰲤",
    [4] = "󰲦", [5] = "󰲨", [6] = "󰲪",
    [7] = "󰲬", [8] = "󰲮", [9] = "󰲰"
  }

  local display

  if buffers > 0 and buffers < 10 then
    display = emoji_map[buffers]
  elseif buffers >= 10 then
    display = "󰲲 " -- Icon for "10+"
  else
    display = " " -- Icon for 0 or error
  end

  return display
end

local function get_process_tree_rss(parent_pid)
  local total_rss_pages = 0
  local children = {}

  -- 1. Get RSS of the current PID
  local statm = io.open("/proc/" .. parent_pid .. "/statm", "r")
  if statm then
    local content = statm:read("*all")
    statm:close()
    local rss = content:match("%d+%s+(%d+)")
    total_rss_pages = total_rss_pages + (tonumber(rss) or 0)
  end

  -- 2. Find all children of this PID
  -- NixOS/Linux stores children in /proc/[pid]/task/[pid]/children
  local child_file = io.open("/proc/" .. parent_pid .. "/task/" .. parent_pid .. "/children", "r")
  if child_file then
    local content = child_file:read("*all")
    child_file:close()
    for child_pid in content:gmatch("%d+") do
      table.insert(children, tonumber(child_pid))
    end
  end

  -- 3. Recursively add children's memory
  for _, child_pid in ipairs(children) do
    total_rss_pages = total_rss_pages + get_process_tree_rss(child_pid)
  end

  return total_rss_pages
end

function Get_buffer_stats()
  if vim.bo.buftype ~= "terminal" then return get_file_size() end

  local root_pid = vim.b.terminal_job_pid
  if not root_pid then return "No PID" end

  local total_pages = get_process_tree_rss(root_pid)
  local total_mb = (total_pages * 4096) / 1024 / 1024

  return string.format("󰓾 %-5d:%.1f MB", root_pid, total_mb)
end

local function get_nvim_stats()
    local pid = vim.fn.getpid()

    -- Optimized: Use Neovim's internal libuv binding instead of 'ps'
    -- resident_set_memory returns bytes
    local rss_bytes = vim.loop.resident_set_memory()
    local rss_mb = rss_bytes / 1024 / 1024

    -- Include buffer count from the dedicated function
    local buf_stats = Get_buffer_stats()

    return string.format(" %5d:%.1fMB %s %s", pid, rss_mb, "", buf_stats)
end


-- A Lua function to fetch the current Git branch name of the repository
-- containing the current buffer's file.
local function get_git_branch()
  -- The command to get the current branch name, abbreviated.
  -- This command is run by git in the directory of the current file.
  local git_command = 'git rev-parse --abbrev-ref HEAD'
  local branch_hash_function = 'git rev-parse --short HEAD'

  -- Use vim.fn.system() to execute the command.
  -- This returns the command output, including a trailing newline.
  local branch_name = vim.fn.system(git_command)
  local branch_hash = vim.fn.system(branch_hash_function)

  -- The output from vim.fn.system() includes a trailing newline,
  -- so we use string.gsub to trim leading/trailing whitespace.
  branch_name = branch_name:gsub('^%s*(.-)%s*$', '%1')
  branch_hash = branch_hash:gsub('^%s*(.-)%s*$', '%1')

  -- Check if the command failed or if the output is empty (e.g., not a git repo)
  if branch_name == '' or branch_name:find('fatal:') then
    -- Return a recognizable default string for non-git files
    return '∅'
  end

  -- Prefix the branch name with a recognizable icon/symbol
  return branch_name .. ' : ' .. branch_hash
end

-- Scrollbar-thumb icon: the 8-band Nerd Font slice glyph for the cursor's
-- vertical position in the buffer (config/neural_bookmarks/neural_interface.lua `M.slice_icon`).
-- Replaces the filetype icon that used to sit here; the filetype icon now
-- lives in the tabline, between each tab's index and its filename.
local function scrollbar_thumb()
  local ok, SC = pcall(require, "config.neural_bookmarks.neural_interface")
  if not ok or not SC or not SC.slice_icon then
    return ""
  end
  local icon = SC.slice_icon()
  return icon or ""
end

-- --- EXAMPLE USAGE ---
-- If you were using this in a lualine configuration, you would pass
-- the function itself (not its result) to the sections table:

-- sections = {
--   lualine_a = { 'mode' },
--   lualine_b = { get_git_branch } -- Here is where we use the function
-- }

-- For demonstration, let's print the result:
-- print(string.format("Current Branch: %s", get_git_branch()))

return {
    'nvim-lualine/lualine.nvim',
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    config = function()
      local mode = {
        'mode',
        fmt = function(str)
          return ' ' .. str
          -- return ' ' .. str:sub(1, 1) -- displays only the first character of the mode
        end,
      }

      local filename = {
        'filename',
        file_status = true, -- displays file status (readonly status, modified status)
        path = 0, -- 0 = just filename, 1 = relative path, 2 = absolute path
      }

      local hide_in_width = function()
        return vim.fn.winwidth(0) > 100
      end

      local diagnostics = {
        'diagnostics',
        sources = { 'nvim_diagnostic' },
        sections = { 'error', 'warn' },
        symbols = { error = ' ', warn = ' ', info = ' ', hint = ' ' },
        colored = false, -- Disable colored output
        update_in_insert = false,
        always_visible = false,
        cond = hide_in_width,
      }

      local diff = {
        'diff',
        colored = true,
        symbols = { added = ' ', modified = ' ', removed = ' ' }, -- changes diff symbols
        cond = hide_in_width,
      }

      -- Search count ([4/15]) with its own accent colours.  It lives in
      -- lualine_c, whose section default is a dim brown (#903f16); giving the
      -- component explicit colours highlights it without recolouring `diff`,
      -- which shares the same section.
      local searchcount = {
        'searchcount',
        color = { fg = '#ff4400', bg = '#2b2b2b', gui = 'bold' },
      }

      -- Line:col followed by the U+E0BB glyph (󰄰-style thin separator) as the
      -- divider before the git branch, e.g. `909:89  main : 7e7b208`.
      -- Also drop lualine's built-in width padding (stock `location` formats as
      -- `%3d:%-2d`, which injected stray spaces around the numbers).  Right
      -- padding is 0 so the glyph is followed by exactly one space (the next
      -- component's left padding) rather than a double gap.
      local location = {
        'location',
        padding = { left = 1, right = 0 },
        fmt = function()
          -- `\238\130\187` is the UTF-8 encoding of U+E0BB ().
          return string.format('%d:%d \238\130\187', vim.fn.line('.'), vim.fn.charcol('.'))
        end,
      }

      local my_custom_theme = {
        normal = {
          a = { fg = '#ff4400', bg = '#2b2b2b', gui = 'bold' },
          b = { fg = '#2b2b2b', bg = '#ff4400', gui = 'bold' },
          c = { fg = '#903f16', bg = '#2b2b2b' },
          z = { fg = '#2b2b2b', bg = '#ff4400', gui = 'bold' },
        },
        -- insert / visual / replace use the SAME colours as `normal` below, so
        -- the statusline does not recolour when you change mode.  (The cursor
        -- itself already indicates the mode via config/cursor.lua.)
        insert = {
          a = { fg = '#ff4400', bg = '#2b2b2b', gui = 'bold' },
          b = { fg = '#2b2b2b', bg = '#ff4400', gui = 'bold' },
          c = { fg = '#903f16', bg = '#2b2b2b' },
        },
        visual = {
          a = { fg = '#ff4400', bg = '#2b2b2b', gui = 'bold' },
          b = { fg = '#2b2b2b', bg = '#ff4400', gui = 'bold' },
          c = { fg = '#903f16', bg = '#2b2b2b' },
        },
      -- matches `normal` as well (see the note above).
      replace = {
        a = { fg = '#ff4400', bg = '#2b2b2b', gui = 'bold' },
        b = { fg = '#2b2b2b', bg = '#ff4400', gui = 'bold' },
        c = { fg = '#903f16', bg = '#2b2b2b' },
      },
      inactive = {
        a = { fg = '#ff4400', bg = '#903f16', gui = 'bold' },
        b = { fg = '#903f16', bg = '#2b2b2b' },
        c = { fg = '#903f16', bg = '#2b2b2b' },
        z = { fg = '#903f16', bg = '#2b2b2b', gui = 'bold' },
      },
    }

    -- =====================================================================
    --  Segment-B caps (glyphs placed at the START and END of segment B).
    --  Tweak their fg / bg colors here.
    -- =====================================================================
    local cap_colors = {
      -- Glyph at the START of segment B (A -> B transition).
      start = { fg = '#2b2b2b', bg = '#ff4400' },
      -- Glyph at the END of segment B (B -> C transition).
      end_  = { fg = '#ff4400', bg = '#2b2b2b' },
    }

    -- The cap glyphs (󱗴).  Change these if you want a different arrow shape.
    local cap_glyph_start = ''
    local cap_glyph_end = ''

    local start_cap = {
      function()
        return cap_glyph_start
      end,
      color = cap_colors.start,
      padding = { left = 0, right = 0 },
    }
    local end_cap = {
      function()
        return cap_glyph_end
      end,
      color = cap_colors.end_,
      padding = { left = 0, right = 0 },
    }

    require('lualine').setup {
      options = {
        icons_enabled = false,
        theme = my_custom_theme, -- Set theme based on environment variable
        -- Some useful glyphs:
        -- https://www.nerdfonts.com/cheat-sheet
        --        
        section_separators = { left = '', right = '' },
        component_separators = { left = '', right = '' },
        -- disabled_filetypes = { 'alpha', 'neo-tree', 'explorer'},
        always_divide_middle = true,
      },
      -- lualine renders into the statusline (bottom).  There is no per-window
      -- winbar / grouped tab bar any more (config/tabs.lua was removed).
      --
      -- Segment-B caps: explicit glyph components placed at the START and END
      -- of segment B.  Their colors are defined in `cap_colors` above (tweak
      -- there).  `start_cap` / `end_cap` are the components used below.
      sections = {
        lualine_a = {scrollbar_thumb},
        lualine_b = {start_cap, location, get_git_branch, diagnostics, end_cap},
        lualine_c = {searchcount, diff},
        lualine_x = {function() return require("screenkey").get_keys() end },
        lualine_y = {},
        lualine_z = {},
      },
      inactive_sections = {
        lualine_a = {},
        lualine_b = {},
        lualine_c = { { 'filename', path = 1 } },
        lualine_x = { { 'location', padding = 0 } },
        lualine_y = {},
        lualine_z = {},
      },
      extensions = { 'oil' },
    }
  end,
}
