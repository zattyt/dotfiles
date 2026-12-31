
-- ============================================================
-- SECTION 1: OPTIONS
-- Core Neovim settings, leaders, options
-- ============================================================
do
  -- Enable faster startup by caching compiled Lua modules
  vim.loader.enable()

  -- Set <space> as the leader key
  -- See `:help mapleader`
  --  NOTE: Must happen before plugins are loaded (otherwise wrong leader will be used)
  vim.g.mapleader = ' '
  vim.g.maplocalleader = ' '

  -- Set to true if you have a Nerd Font installed and selected in the terminal
  vim.g.have_nerd_font = true

  -- [[ Setting options ]]
  --  See `:help vim.o`
  -- NOTE: You can change these options as you wish!
  --  For more options, you can see `:help option-list`

  -- Show the current line number and relative numbers on surrounding lines
  vim.o.number = true
  vim.o.relativenumber = true

  -- Enable mouse mode, can be useful for resizing splits for example!
  vim.o.mouse = 'a'

  -- Don't show the mode, since it's already in the status line
  vim.o.showmode = false

  -- Sync clipboard between OS and Neovim.
  --  Schedule the setting after `UiEnter` because it can increase startup-time.
  --  Remove this option if you want your OS clipboard to remain independent.
  --  See `:help 'clipboard'`
  vim.schedule(function() vim.o.clipboard = 'unnamedplus' end)

  -- Enable break indent
  vim.o.breakindent = true

  -- Use four-space indentation by default
  vim.o.expandtab = true
  vim.o.autoindent = true
  vim.o.shiftwidth = 4
  vim.o.smartindent = true
  vim.o.smarttab = true
  vim.o.softtabstop = 4
  vim.o.tabstop = 4

  -- Enable undo/redo changes even after closing and reopening a file
  vim.o.undofile = true

  -- Case-insensitive searching UNLESS \C or one or more capital letters in the search term
  vim.o.ignorecase = true
  vim.o.smartcase = true

  -- Share the line-number gutter with Git and diagnostic signs.
  vim.o.signcolumn = 'number'

  -- Decrease update time
  vim.o.updatetime = 250

  -- Decrease mapped sequence wait time
  vim.o.timeoutlen = 500

  -- Configure how new splits should be opened
  vim.o.splitright = true
  vim.o.splitbelow = true

  -- Sets how neovim will display certain whitespace characters in the editor.
  --  See `:help 'list'`
  --  and `:help 'listchars'`
  --
  --  Notice listchars is set using `vim.opt` instead of `vim.o`.
  --  It is very similar to `vim.o` but offers an interface for conveniently interacting with tables.
  --   See `:help lua-options`
  --   and `:help lua-guide-options`
  vim.o.list = true
  vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }

  -- Preview substitutions live, as you type!
  vim.o.inccommand = 'split'

  -- Show which line your cursor is on
  vim.o.cursorline = true

  -- Minimal number of screen lines to keep above and below the cursor.
  vim.o.scrolloff = 10

  -- if performing an operation that would fail due to unsaved changes in the buffer (like `:q`),
  -- instead raise a dialog asking if you wish to save the current file(s)
  -- See `:help 'confirm'`
  vim.o.confirm = true
end

-- ============================================================
-- SECTION 2: KEYMAPS & AUTOCMDS
-- basic keymaps, basic autocmds
-- ============================================================
do
  -- [[ Basic Keymaps ]]
  --  See `:help vim.keymap.set()`

  -- Clear highlights on search when pressing <Esc> in normal mode
  --  See `:help hlsearch`
  vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')

  -- Diagnostic Config & Keymaps
  --  See `:help vim.diagnostic.Opts`
  vim.diagnostic.config {
    update_in_insert = false,
    severity_sort = true,
    float = { border = 'rounded', source = 'if_many' },
    underline = { severity = { min = vim.diagnostic.severity.WARN } },

    -- Can switch between these as you prefer
    virtual_text = { current_line = true, spacing = 2 },
    virtual_lines = false, -- Text shows up underneath the line, with virtual lines

    -- Auto open the float, so you can easily read the errors when jumping with `[d` and `]d`
    jump = {
      on_jump = function(_, bufnr)
        vim.diagnostic.open_float {
          bufnr = bufnr,
          scope = 'cursor',
          focus = false,
        }
      end,
    },
  }

  vim.keymap.set('n', '<leader>q', vim.diagnostic.setloclist, { desc = 'Window diagnostics (location list)' })
  vim.keymap.set('n', '<leader>Q', '<cmd>copen<CR>', { desc = 'Project quickfix list' })

  -- Exit terminal mode in the builtin terminal with a shortcut that is a bit easier
  -- for people to discover. Otherwise, you normally need to press <C-\><C-n>, which
  -- is not what someone will guess without a bit more experience.
  --
  -- NOTE: This won't work in all terminal emulators/tmux/etc. Try your own mapping
  -- or just use <C-\><C-n> to exit terminal mode
  vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

  -- Terminals can encode two rapid Escape presses as Alt+Escape.
  vim.keymap.set('t', '<M-Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

  -- Alt+J mirrors Escape, including local mappings such as picker shortcuts.
  vim.keymap.set({ 'n', 'i', 'v', 'o' }, '<M-j>', '<Esc>', { remap = true, desc = 'Escape' })
  -- A mapped Escape can submit the command line. Cancel it explicitly.
  vim.keymap.set('c', '<M-j>', '<C-c>', { desc = 'Cancel command line' })
  vim.keymap.set('t', '<M-j>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

  -- TIP: Disable arrow keys in normal mode
  -- vim.keymap.set('n', '<left>', '<cmd>echo "Use h to move!!"<CR>')
  -- vim.keymap.set('n', '<right>', '<cmd>echo "Use l to move!!"<CR>')
  -- vim.keymap.set('n', '<up>', '<cmd>echo "Use k to move!!"<CR>')
  -- vim.keymap.set('n', '<down>', '<cmd>echo "Use j to move!!"<CR>')

  -- Keybinds to make split navigation easier.
  --  Use CTRL+<hjkl> to switch between windows
  --
  --  See `:help wincmd` for a list of all window commands
  vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
  vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
  vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
  vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })

  -- NOTE: Some terminals have colliding keymaps or are not able to send distinct keycodes
  -- vim.keymap.set("n", "<C-S-h>", "<C-w>H", { desc = "Move window to the left" })
  -- vim.keymap.set("n", "<C-S-l>", "<C-w>L", { desc = "Move window to the right" })
  -- vim.keymap.set("n", "<C-S-j>", "<C-w>J", { desc = "Move window to the lower" })
  -- vim.keymap.set("n", "<C-S-k>", "<C-w>K", { desc = "Move window to the upper" })

  -- [[ Basic Autocommands ]]
  --  See `:help lua-guide-autocommands`

  -- Highlight when yanking (copying) text
  --  Try it with `yap` in normal mode
  --  See `:help vim.hl.on_yank()`
  vim.api.nvim_create_autocmd('TextYankPost', {
    desc = 'Highlight when yanking (copying) text',
    group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
    callback = function() vim.hl.on_yank() end,
  })
end

-- ============================================================
-- SECTION 3: PLUGIN MANAGER INTRO
-- vim.pack intro, build hooks
-- ============================================================
do
  -- [[ Intro to `vim.pack` ]]
  -- `vim.pack` is a new plugin manager built into Neovim,
  --  which provides a Lua interface for installing and managing plugins.
  --
  --  See `:help vim.pack`, `:help vim.pack-examples` or the
  --  excellent blog post from the creator of vim.pack and mini.nvim:
  --  https://echasnovski.com/blog/2026-03-13-a-guide-to-vim-pack
  --
  --  To inspect plugin state and pending updates, run
  --    :lua vim.pack.update(nil, { offline = true })
  --
  --  To update plugins, run
  --    :lua vim.pack.update()
  --
  --
  --  Throughout the rest of the config there will be examples
  --  of how to install and configure plugins using `vim.pack`.
  --
  --  In this section we set up some autocommands to run build
  --  steps for certain plugins after they are installed or updated.

  local function run_build(name, cmd, cwd)
    local result = vim.system(cmd, { cwd = cwd }):wait()
    if result.code ~= 0 then
      local stderr = result.stderr or ''
      local stdout = result.stdout or ''
      local output = stderr ~= '' and stderr or stdout
      if output == '' then output = 'No output from build command.' end
      vim.notify(('Build failed for %s:\n%s'):format(name, output), vim.log.levels.ERROR)
    end
  end

  -- This autocommand runs after a plugin is installed or updated and
  --  runs the appropriate build command for that plugin if necessary.
  --
  -- See `:help vim.pack-events`
  vim.api.nvim_create_autocmd('PackChanged', {
    callback = function(ev)
      local name = ev.data.spec.name
      local kind = ev.data.kind
      if kind ~= 'install' and kind ~= 'update' then return end

      if name == 'telescope-fzf-native.nvim' and vim.fn.executable 'make' == 1 then
        run_build(name, { 'make' }, ev.data.path)
        return
      end

      if name == 'LuaSnip' then
        if vim.fn.has 'win32' ~= 1 and vim.fn.executable 'make' == 1 then run_build(name, { 'make', 'install_jsregexp' }, ev.data.path) end
        return
      end

      if name == 'nvim-treesitter' then
        if not ev.data.active then vim.cmd.packadd 'nvim-treesitter' end
        vim.cmd 'TSUpdate'
        return
      end
    end,
  })
end

--- Because most plugins are hosted on GitHub, you can use the helper
--- function to have less repetition in the following sections.
---@param repo string
---@return string
local function gh(repo) return 'https://github.com/' .. repo end

-- ============================================================
-- SECTION 4: UI / CORE UX PLUGINS
-- guess-indent, gitsigns, which-key, colorscheme, todo-comments, mini modules
-- ============================================================
do
  -- [[ Installing and Configuring Plugins ]]
  --
  -- To install a plugin simply call `vim.pack.add` with its git url.
  -- This will download the default branch of the plugin, which will usually be `main` or `master`
  -- You can also have more advanced specs, which we will talk about later.
  --
  -- For most plugins its not enough to install them, you also need to call their `.setup()` to start them.
  --
  -- For example, lets say we want to install `guess-indent.nvim` - a plugin for
  -- automatically detecting and setting the indentation.
  --
  -- We first install it from https://github.com/NMAC427/guess-indent.nvim
  -- and then call its `setup()` function to start it with default settings.
  vim.pack.add { gh 'NMAC427/guess-indent.nvim' }
  require('guess-indent').setup {}

  -- Here is a more advanced configuration example that passes options to `gitsigns.nvim`
  --
  -- See `:help gitsigns` to understand what each configuration key does.
  -- Adds git related signs to the gutter, as well as utilities for managing changes
  vim.pack.add { gh 'lewis6991/gitsigns.nvim' }
  local gitsigns = require 'gitsigns'
  gitsigns.setup {
    signs = {
      add = { text = '+' }, ---@diagnostic disable-line: missing-fields
      change = { text = '~' }, ---@diagnostic disable-line: missing-fields
      delete = { text = '_' }, ---@diagnostic disable-line: missing-fields
      topdelete = { text = '‾' }, ---@diagnostic disable-line: missing-fields
      changedelete = { text = '~' }, ---@diagnostic disable-line: missing-fields
    },
    -- gitsigns.nvim's recommended keymaps:
    on_attach = function(bufnr)
      -- Navigation
      vim.keymap.set('n', ']c', function()
        if vim.wo.diff then
          vim.cmd.normal { ']c', bang = true }
        else
          gitsigns.nav_hunk 'next'
        end
      end, { desc = 'Jump to next git [c]hange', buf = bufnr })

      vim.keymap.set('n', '[c', function()
        if vim.wo.diff then
          vim.cmd.normal { '[c', bang = true }
        else
          gitsigns.nav_hunk 'prev'
        end
      end, { desc = 'Jump to previous git [c]hange', buf = bufnr })

      -- Visual mode actions
      vim.keymap.set('v', '<leader>hs', function() gitsigns.stage_hunk { vim.fn.line '.', vim.fn.line 'v' } end, { desc = 'git [s]tage hunk', buf = bufnr })
      vim.keymap.set('v', '<leader>hr', function() gitsigns.reset_hunk { vim.fn.line '.', vim.fn.line 'v' } end, { desc = 'git [r]eset hunk', buf = bufnr })
      -- Normal mode actions
      vim.keymap.set('n', '<leader>hs', gitsigns.stage_hunk, { desc = 'git [s]tage hunk', buf = bufnr })
      vim.keymap.set('n', '<leader>hr', gitsigns.reset_hunk, { desc = 'git [r]eset hunk', buf = bufnr })
      vim.keymap.set('n', '<leader>hS', gitsigns.stage_buffer, { desc = 'git [S]tage buffer', buf = bufnr })
      vim.keymap.set('n', '<leader>hR', gitsigns.reset_buffer, { desc = 'git [R]eset buffer', buf = bufnr })
      vim.keymap.set('n', '<leader>hp', gitsigns.preview_hunk, { desc = 'git [p]review hunk', buf = bufnr })
      vim.keymap.set('n', '<leader>hi', gitsigns.preview_hunk_inline, { desc = 'git preview hunk [i]nline', buf = bufnr })
      vim.keymap.set('n', '<leader>hb', function() gitsigns.blame_line { full = true } end, { desc = 'git [b]lame line', buf = bufnr })
      vim.keymap.set('n', '<leader>hd', gitsigns.diffthis, { desc = 'git [d]iff against index', buf = bufnr })
      vim.keymap.set('n', '<leader>hD', function() gitsigns.diffthis '~' end, { desc = 'git [D]iff against last commit', buf = bufnr })
      vim.keymap.set('n', '<leader>hQ', function() gitsigns.setqflist 'all' end, { desc = 'git hunk [Q]uickfix list (all files in repo)', buf = bufnr })
      vim.keymap.set('n', '<leader>hq', gitsigns.setqflist, { desc = 'git hunk [q]uickfix list (all changes in this file)', buf = bufnr })
      -- Toggles
      vim.keymap.set('n', '<leader>tb', gitsigns.toggle_current_line_blame, { desc = '[T]oggle git show [b]lame line', buf = bufnr })
      vim.keymap.set('n', '<leader>tw', gitsigns.toggle_word_diff, { desc = '[T]oggle git intra-line [w]ord diff', buf = bufnr })
      -- Text object
      vim.keymap.set({ 'o', 'x' }, 'ih', gitsigns.select_hunk, { desc = 'text object [i]nside [h]unk', buf = bufnr })
    end,
  }

  -- Useful plugin to show you pending keybinds.
  vim.pack.add { gh 'folke/which-key.nvim' }
  require('which-key').setup {
    -- Delay between pressing a key and opening which-key (milliseconds)
    delay = 0,
    icons = { mappings = vim.g.have_nerd_font },
    -- Document existing key chains
    spec = {
      { '<leader>s', group = '[S]earch', mode = { 'n', 'v' } },
      { '<leader>t', group = '[T]oggle' },
      { '<leader>h', group = 'Git [H]unk', mode = { 'n', 'v' } }, -- Enable gitsigns recommended keymaps first
      { 'gr', group = 'LSP Actions', mode = { 'n' } },
    },
  }

  -- Carbonfox by default. Use :colorscheme for a temporary switch.
  vim.pack.add {
    gh 'EdenEast/nightfox.nvim', gh 'folke/tokyonight.nvim',
    gh 'rebelot/kanagawa.nvim', gh 'Shatur/neovim-ayu',
  }
  vim.o.termguicolors = true
  vim.o.winborder = 'rounded'
  vim.o.guicursor = 'n-v-c:block,i-ci-ve:ver25,r-cr-o:hor20,a:blinkon0'
  require('nightfox').setup {
    options = { transparent = true, styles = { comments = 'NONE' } },
  }
  vim.api.nvim_create_autocmd('ColorScheme', {
    pattern = 'carbonfox',
    group = vim.api.nvim_create_augroup('workstation-carbonfox', { clear = true }),
    callback = function()
      local groups = {
        Normal = { fg = '#f2f4f8' }, NormalNC = { fg = '#dfe3e8' },
        NormalFloat = { fg = '#f2f4f8', bg = '#1e1e1e' },
        FloatBorder = { fg = '#78a9ff', bg = '#1e1e1e' },
        CursorLine = { bg = '#22262c' }, CursorLineNr = { fg = '#78a9ff', bold = true },
        Visual = { bg = '#334665' }, WinSeparator = { fg = '#525252' },
        TabLine = { bg = '#282828', fg = '#b6bcc6' }, TabLineFill = { bg = '#161616' },
        TabLineSel = { bg = '#78a9ff', fg = '#161616', bold = true },
        TreesitterContext = { bg = '#242830' }, PmenuSel = { bg = '#334665', fg = '#f2f4f8' },
        TelescopeNormal = { link = 'NormalFloat' }, TelescopeBorder = { link = 'FloatBorder' },
      }
      for group, style in pairs(groups) do vim.api.nvim_set_hl(0, group, style) end
    end,
  })
  vim.cmd.colorscheme 'carbonfox'

  -- Highlight todo, notes, etc in comments
  vim.pack.add { gh 'folke/todo-comments.nvim' }
  require('todo-comments').setup { signs = false }

  -- [[ mini.nvim ]]
  --  A collection of various small independent plugins/modules
  vim.pack.add { gh 'nvim-mini/mini.nvim' }

  -- If a nerd font is available, load the icons module for pretty icons in various plugins.
  if vim.g.have_nerd_font then
    require('mini.icons').setup()
    -- Used for backwards compatibility with plugins that require `nvim-web-devicons` (e.g. telescope.nvim)
    MiniIcons.mock_nvim_web_devicons()
  end

  -- Better Around/Inside textobjects
  --
  -- Examples:
  --  - va)  - [V]isually select [A]round [)]paren
  --  - yiiq - [Y]ank [I]nside [I]+1 [Q]uote
  --  - ci'  - [C]hange [I]nside [']quote
  require('mini.ai').setup {
    -- NOTE: Avoid conflicts with the built-in incremental selection mappings on Neovim>=0.12 (see `:help treesitter-incremental-selection`)
    mappings = {
      around_next = 'aa',
      inside_next = 'ii',
    },
    n_lines = 500,
  }

  -- Add/delete/replace surroundings (brackets, quotes, etc.)
  --
  -- - saiw) - [S]urround [A]dd [I]nner [W]ord [)]Paren
  -- - sd'   - [S]urround [D]elete [']quotes
  -- - sr)'  - [S]urround [R]eplace [)] [']
  require('mini.surround').setup()

  -- Keep one local statusline per split. Drop detail as space gets tight.
  local bar = require 'mini.statusline'
  local function active()
    local mode, color = bar.section_mode { trunc_width = 78 }
    local path = vim.fn.winwidth(0) < 80 and '%t%m%r' or '%f%m%r'
    return bar.combine_groups {
      { hl = color, strings = { mode } },
      { hl = 'MiniStatuslineDevinfo', strings = { bar.section_git { trunc_width = 58 }, bar.section_diff { trunc_width = 95 } } },
      '%<', { hl = 'MiniStatuslineFilename', strings = { path } }, '%=',
      { hl = 'MiniStatuslineDevinfo', strings = { bar.section_diagnostics { trunc_width = 45 } } },
      { hl = color, strings = { '%l:%v' } },
    }
  end
  vim.o.laststatus = 2
  bar.setup { use_icons = true, set_vim_settings = false, content = {
    active = active, inactive = function() return '%#MiniStatuslineInactive# %t%m%r%=%l:%v ' end,
  } }
  vim.o.showtabline = 1
  function _G.WorkstationTabs()
    local tabs = {}
    for i, tab in ipairs(vim.api.nvim_list_tabpages()) do
      local buf = vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_get_win(tab))
      local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ':t')
      local hl = tab == vim.api.nvim_get_current_tabpage() and 'TabLineSel' or 'TabLine'
      local label = name == '' and '[No Name]' or name:gsub('%%', '%%%%')
      tabs[i] = ('%%#%s#%%%dT %d %s%s '):format(hl, i, i, label, vim.bo[buf].modified and ' +' or '')
    end
    return table.concat(tabs) .. '%T%#TabLineFill#%='
  end
  vim.o.tabline = '%!v:lua.WorkstationTabs()'
  vim.keymap.set('n', '<leader>tc', function()
    local hi = require 'mini.hipatterns'
    hi.toggle(0, { highlighters = { hex = hi.gen_highlighter.hex_color() } })
  end, { desc = 'Toggle hex colors in this buffer' })

  -- ... and there is more!
  --  Check out: https://github.com/nvim-mini/mini.nvim
end

-- ============================================================
-- SECTION 5: SEARCH & NAVIGATION
-- Telescope setup, keymaps, LSP picker mappings
-- ============================================================
do
  -- [[ Fuzzy Finder (files, lsp, etc) ]]
  --
  -- Telescope is a fuzzy finder that comes with a lot of different things that
  -- it can fuzzy find! It's more than just a "file finder", it can search
  -- many different aspects of Neovim, your workspace, LSP, and more!
  --
  -- There are lots of other alternative pickers (like snacks.picker, or fzf-lua)
  -- so feel free to experiment and see what you like!
  --
  -- The easiest way to use Telescope, is to start by doing something like:
  --  :Telescope help_tags
  --
  -- After running this command, a window will open up and you're able to
  -- type in the prompt window. You'll see a list of `help_tags` options and
  -- a corresponding preview of the help.
  --
  -- Two important keymaps to use while in Telescope are:
  --  - Insert mode: <c-/>
  --  - Normal mode: ?
  --
  -- This opens a window that shows you all of the keymaps for the current
  -- Telescope picker. This is really useful to discover what Telescope can
  -- do as well as how to actually do it!

  ---@type (string | vim.pack.Spec)[]
  local telescope_plugins = {
    gh 'nvim-lua/plenary.nvim',
    gh 'nvim-telescope/telescope.nvim',
    gh 'nvim-telescope/telescope-ui-select.nvim',
  }
  if vim.fn.executable 'make' == 1 then table.insert(telescope_plugins, gh 'nvim-telescope/telescope-fzf-native.nvim') end

  -- NOTE: You can install multiple plugins at once
  vim.pack.add(telescope_plugins)

  -- See `:help telescope` and `:help telescope.setup()`
  require('telescope').setup {
    defaults = {
      layout_strategy = 'flex',
      layout_config = {
        flex = { flip_columns = 95, flip_lines = 26 },
        horizontal = { preview_width = 0.52 },
        vertical = { preview_cutoff = 26 },
      },
      file_ignore_patterns = { '^%.git/', '/%.git/', '^node_modules/', '/node_modules/', '^build/', '/build/', '^target/', '/target/' },
      mappings = {
        i = { ['<C-q>'] = require('telescope.actions').smart_send_to_qflist + require('telescope.actions').open_qflist },
        n = { ['<C-q>'] = require('telescope.actions').smart_send_to_qflist + require('telescope.actions').open_qflist },
      },
    },
    pickers = { buffers = { sort_mru = true, previewer = false }, find_files = { previewer = true } },
    extensions = {
      ['ui-select'] = { require('telescope.themes').get_dropdown() },
    },
  }

  -- Enable Telescope extensions if they are installed
  pcall(require('telescope').load_extension, 'fzf')
  pcall(require('telescope').load_extension, 'ui-select')

  -- See `:help telescope.builtin`
  local builtin = require 'telescope.builtin'
  vim.keymap.set('n', '<leader>sh', builtin.help_tags, { desc = '[S]earch [H]elp' })
  vim.keymap.set('n', '<leader>sk', builtin.keymaps, { desc = '[S]earch [K]eymaps' })
  vim.keymap.set('n', '<leader>sf', builtin.find_files, { desc = '[S]earch [F]iles' })
  vim.keymap.set('n', '<leader>sF', function()
    builtin.find_files { hidden = true }
  end, { desc = 'Search files including hidden files' })
  vim.keymap.set('n', '<leader>ss', builtin.builtin, { desc = '[S]earch [S]elect Telescope' })
  vim.keymap.set({ 'n', 'v' }, '<leader>sw', builtin.grep_string, { desc = '[S]earch current [W]ord' })
  vim.keymap.set('n', '<leader>sg', builtin.live_grep, { desc = '[S]earch by [G]rep' })
  vim.keymap.set('n', '<leader>sd', builtin.diagnostics, { desc = '[S]earch [D]iagnostics' })
  vim.keymap.set('n', '<leader>sr', builtin.resume, { desc = '[S]earch [R]esume' })
  vim.keymap.set('n', '<leader>s.', builtin.oldfiles, { desc = '[S]earch Recent Files ("." for repeat)' })
  vim.keymap.set('n', '<leader>sc', builtin.commands, { desc = '[S]earch [C]ommands' })
  vim.keymap.set('n', '<leader><leader>', builtin.buffers, { desc = '[ ] Find existing buffers' })

  -- Add Telescope-based LSP pickers when an LSP attaches to a buffer.
  -- If you later switch picker plugins, this is where to update these mappings.
  vim.api.nvim_create_autocmd('LspAttach', {
    group = vim.api.nvim_create_augroup('telescope-lsp-attach', { clear = true }),
    callback = function(event)
      local buf = event.buf

      -- Find references for the word under your cursor.
      vim.keymap.set('n', 'grr', builtin.lsp_references, { buffer = buf, desc = '[G]oto [R]eferences' })

      -- Jump to the implementation of the word under your cursor.
      -- Useful when your language has ways of declaring types without an actual implementation.
      vim.keymap.set('n', 'gri', builtin.lsp_implementations, { buffer = buf, desc = '[G]oto [I]mplementation' })

      -- Jump to the definition of the word under your cursor.
      -- This is where a variable was first declared, or where a function is defined, etc.
      -- To jump back, press <C-t>.
      vim.keymap.set('n', 'grd', builtin.lsp_definitions, { buffer = buf, desc = '[G]oto [D]efinition' })

      -- Fuzzy find all the symbols in your current document.
      -- Symbols are things like variables, functions, types, etc.
      vim.keymap.set('n', 'gO', builtin.lsp_document_symbols, { buffer = buf, desc = 'Open Document Symbols' })

      -- Fuzzy find all the symbols in your current workspace.
      -- Similar to document symbols, except searches over your entire project.
      vim.keymap.set('n', 'gW', builtin.lsp_dynamic_workspace_symbols, { buffer = buf, desc = 'Open Workspace Symbols' })

      -- Jump to the type of the word under your cursor.
      -- Useful when you're not sure what type a variable is and you want to see
      -- the definition of its *type*, not where it was *defined*.
      vim.keymap.set('n', 'grt', builtin.lsp_type_definitions, { buffer = buf, desc = '[G]oto [T]ype Definition' })
    end,
  })

  -- Override default behavior and theme when searching
  vim.keymap.set('n', '<leader>/', function()
    -- You can pass additional configuration to Telescope to change the theme, layout, etc.
    builtin.current_buffer_fuzzy_find(require('telescope.themes').get_dropdown {
      winblend = 10,
      previewer = false,
    })
  end, { desc = '[/] Fuzzily search in current buffer' })

  -- It's also possible to pass additional configuration options.
  --  See `:help telescope.builtin.live_grep()` for information about particular keys
  vim.keymap.set(
    'n',
    '<leader>s/',
    function()
      builtin.live_grep {
        grep_open_files = true,
        prompt_title = 'Live Grep in Open Files',
      }
    end,
    { desc = '[S]earch [/] in Open Files' }
  )

  -- Shortcut for searching your Neovim configuration files
  vim.keymap.set('n', '<leader>sn', function() builtin.find_files { cwd = vim.fn.stdpath 'config', follow = true } end, { desc = '[S]earch [N]eovim files' })
end

-- ============================================================
-- SECTION 6: LSP
-- LSP keymaps, server configuration, Mason tools installations
-- ============================================================
do
  -- [[ LSP Configuration ]]
  -- Brief aside: **What is LSP?**
  --
  -- LSP is an initialism you've probably heard, but might not understand what it is.
  --
  -- LSP stands for Language Server Protocol. It's a protocol that helps editors
  -- and language tooling communicate in a standardized fashion.
  --
  -- In general, you have a "server" which is some tool built to understand a particular
  -- language (such as `gopls`, `lua_ls`, `rust_analyzer`, etc.). These Language Servers
  -- (sometimes called LSP servers, but that's kind of like ATM Machine) are standalone
  -- processes that communicate with some "client" - in this case, Neovim!
  --
  -- LSP provides Neovim with features like:
  --  - Go to definition
  --  - Find references
  --  - Autocompletion
  --  - Symbol Search
  --  - and more!
  --
  -- Thus, Language Servers are external tools that must be installed separately from
  -- Neovim. This is where `mason` and related plugins come into play.
  --
  -- If you're wondering about lsp vs treesitter, you can check out the wonderfully
  -- and elegantly composed help section, `:help lsp-vs-treesitter`

  -- Useful status updates for LSP.
  vim.pack.add { gh 'j-hui/fidget.nvim' }
  require('fidget').setup {}

  --  This function gets run when an LSP attaches to a particular buffer.
  --    That is to say, every time a new file is opened that is associated with
  --    an lsp (for example, opening `main.rs` is associated with `rust_analyzer`) this
  --    function will be executed to configure the current buffer
  vim.api.nvim_create_autocmd('LspAttach', {
    group = vim.api.nvim_create_augroup('kickstart-lsp-attach', { clear = true }),
    callback = function(event)
      -- NOTE: Remember that Lua is a real programming language, and as such it is possible
      -- to define small helper and utility functions so you don't have to repeat yourself.
      --
      -- In this case, we create a function that lets us more easily define mappings specific
      -- for LSP related items. It sets the mode, buffer and description for us each time.
      local map = function(keys, func, desc, mode)
        mode = mode or 'n'
        vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = 'LSP: ' .. desc })
      end

      -- Rename the variable under your cursor.
      --  Most Language Servers support renaming across files, etc.
      map('grn', vim.lsp.buf.rename, '[R]e[n]ame')

      -- Execute a code action, usually your cursor needs to be on top of an error
      -- or a suggestion from your LSP for this to activate.
      map('gra', vim.lsp.buf.code_action, '[G]oto Code [A]ction', { 'n', 'x' })

      -- WARN: This is not Goto Definition, this is Goto Declaration.
      --  For example, in C this would take you to the header.
      map('grD', vim.lsp.buf.declaration, '[G]oto [D]eclaration')

      -- The following two autocommands are used to highlight references of the
      -- word under your cursor when your cursor rests there for a little while.
      --    See `:help CursorHold` for information about when this is executed
      --
      -- When you move your cursor, the highlights will be cleared (the second autocommand).
      local client = vim.lsp.get_client_by_id(event.data.client_id)
      if client and client:supports_method('textDocument/documentHighlight', event.buf) then
        local group = vim.api.nvim_create_augroup('workstation-references', { clear = false })
        vim.api.nvim_clear_autocmds { group = group, buffer = event.buf }
        local function on(events, callback)
          vim.api.nvim_create_autocmd(events, { buffer = event.buf, group = group, callback = callback })
        end
        on({ 'CursorHold', 'CursorHoldI' }, vim.lsp.buf.document_highlight)
        on({ 'CursorMoved', 'CursorMovedI' }, vim.lsp.buf.clear_references)
        on('LspDetach', function(ev)
          for _, other in ipairs(vim.lsp.get_clients { bufnr = ev.buf, method = 'textDocument/documentHighlight' }) do
            if other.id ~= ev.data.client_id then return end
          end
          vim.api.nvim_buf_call(ev.buf, vim.lsp.buf.clear_references)
          vim.api.nvim_clear_autocmds { group = group, buffer = ev.buf }
        end)
      end

      -- The following code creates a keymap to toggle inlay hints in your
      -- code, if the language server you are using supports them
      --
      -- This may be unwanted, since they displace some of your code
      if client and client:supports_method('textDocument/inlayHint', event.buf) then
        map('<leader>th', function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf }, { bufnr = event.buf }) end, '[T]oggle Inlay [H]ints')
      end
    end,
  })

  -- Enable the following language servers
  --  Feel free to add/remove any LSPs that you want here. They will automatically be installed.
  --  See `:help lsp-config` for information about keys and how to configure
  ---@type table<string, vim.lsp.Config>
  vim.filetype.add { pattern = {
    ['.*/templates/.*%.ya?ml'] = function(path)
      if vim.fs.root(path, 'Chart.yaml') then return 'helm' end
    end,
  } }
  local servers = {
     clangd = {},
     gopls = {},
     pyright = {
       before_init = function(_, config)
         local exe = config.root_dir and (config.root_dir .. '/.venv/bin/python')
         if exe and vim.fn.executable(exe) == 1 then
           config.settings = vim.tbl_deep_extend('force', config.settings or {}, { python = { pythonPath = exe } })
         end
       end,
     },
     bashls = { settings = { bashIde = { shellcheckPath = 'shellcheck' } } },
     neocmake = {
       root_markers = { 'CMakePresets.json', 'CMakeLists.txt', '.git' },
       -- Avoid the macOS recursive watcher failure. Normal buffer edits still reach the server.
       capabilities = vim.fn.has('mac') == 1 and {
         workspace = { didChangeWatchedFiles = { dynamicRegistration = false } },
       } or {},
     },
     jsonls = {}, taplo = {}, marksman = {}, protols = {}, sqls = {},
     ts_ls = {}, html = {}, cssls = {}, dockerls = {}, helm_ls = {},
     yamlls = {
       settings = { yaml = {
         schemaStore = { enable = false, url = '' },
         schemas = {
           kubernetes = { '**/k8s/*.yaml', '**/k8s/*.yml', '**/kubernetes/*.yaml', '**/kubernetes/*.yml' },
           ['https://www.schemastore.org/chart.json'] = 'Chart.yaml',
           ['https://www.schemastore.org/github-workflow.json'] = { '**/.github/workflows/*.yml', '**/.github/workflows/*.yaml' },
           ['https://gitlab.com/gitlab-org/gitlab/-/raw/master/app/assets/javascripts/editor/schema/ci.json'] = '.gitlab-ci.yml',
           ['https://raw.githubusercontent.com/compose-spec/compose-spec/main/schema/compose-spec.json'] =
             { 'docker-compose.yaml', 'docker-compose.yml', 'compose.yaml', 'compose.yml' },
         },
       } },
     },
    -- tsc = {},
    --
    -- Some languages (like rust) have entire language plugins that can be useful:
    --    https://github.com/mrcjkb/rustaceanvim
    --
    -- But for many setups, the LSP (`rust_analyzer`) will work just fine
     rust_analyzer = {},



    -- Special Lua Config, as recommended by neovim help docs
    lua_ls = {
      on_init = function(client)
        client.server_capabilities.documentFormattingProvider = false -- Disable formatting (formatting is done by stylua)

        if client.workspace_folders then
          local path = client.workspace_folders[1].name
          if path ~= vim.fn.stdpath 'config' and (vim.uv.fs_stat(path .. '/.luarc.json') or vim.uv.fs_stat(path .. '/.luarc.jsonc')) then return end
        end

        local current_settings = client.config.settings --[[@as lspconfig.settings.lua_ls]]
        client.config.settings.Lua = vim.tbl_deep_extend('force', current_settings.Lua, {
          runtime = {
            version = 'LuaJIT',
            path = { 'lua/?.lua', 'lua/?/init.lua' },
          },
          workspace = {
            checkThirdParty = false,
            -- NOTE: this is a lot slower and will cause issues when working on your own configuration.
            --  See https://github.com/neovim/nvim-lspconfig/issues/3189
            library = vim.api.nvim_get_runtime_file('', true),
          },
        })
      end,
      ---@type lspconfig.settings.lua_ls
      settings = {
        Lua = {
          format = { enable = false }, -- Disable formatting (formatting is done by stylua)
        },
      },
    },
  }

  vim.pack.add {
    gh 'neovim/nvim-lspconfig',
    gh 'mason-org/mason.nvim',
    gh 'mason-org/mason-lspconfig.nvim',
    gh 'WhoIsSethDaniel/mason-tool-installer.nvim',
  }

  -- Automatically install LSPs and related tools to stdpath for Neovim
  require('mason').setup {}

  -- Translates between nvim-lspconfig server names and mason.nvim package names (e.g. lua_ls <-> lua-language-server)
  require('mason-lspconfig').setup {
    automatic_enable = false, -- Change this to true if you want to automatically enable servers that are installed manually (e.g. via :Mason / :MasonInstall)
  }

  -- Ensure the servers and tools above are installed
  --
  -- To check the current status of installed tools and/or manually install
  -- other tools, you can run
  --    :Mason
  --
  -- You can press `g?` for help in this menu.
  local ensure_installed = vim.tbl_keys(servers or {})
  table.insert(ensure_installed, 'stylua') -- formatter, not a language server

  require('mason-tool-installer').setup { ensure_installed = ensure_installed }

  for name, server in pairs(servers) do
    vim.lsp.config(name, server)
    vim.lsp.enable(name)
  end
end

-- ============================================================
-- SECTION 7: FORMATTING
-- conform.nvim setup and keymap
-- ============================================================
do
  -- [[ Formatting ]]
  vim.pack.add { gh 'stevearc/conform.nvim' }
  require('conform').setup {
    notify_on_error = true,
    notify_no_formatters = true,
    default_format_opts = { lsp_format = 'fallback' },
    formatters_by_ft = { lua = { 'stylua' } },
  }

  vim.keymap.set({ 'n', 'v' }, '<leader>f', function() require('conform').format { async = true } end, { desc = '[F]ormat buffer' })
end

-- ============================================================
-- SECTION 8: AUTOCOMPLETE & SNIPPETS
-- blink.cmp and luasnip setup
-- ============================================================
do
  -- [[ Snippet Engine ]]

  -- NOTE: You can also specify plugin using a version range for its git tag.
  --  See `:help vim.version.range()` for more info
  vim.pack.add { { src = gh 'L3MON4D3/LuaSnip', version = vim.version.range '2.*' } }
  require('luasnip').setup {}

  -- `friendly-snippets` contains a variety of premade snippets.
  --    See the README about individual language/framework/plugin snippets:
  --    https://github.com/rafamadriz/friendly-snippets
  --
  -- vim.pack.add { gh 'rafamadriz/friendly-snippets' }
  -- require('luasnip.loaders.from_vscode').lazy_load()

  -- [[ Autocomplete Engine ]]
  vim.pack.add { { src = gh 'saghen/blink.cmp', version = vim.version.range '1.*' } }
  require('blink.cmp').setup {
    keymap = {
      -- 'default' (recommended) for mappings similar to built-in completions
      --   <c-y> to accept ([y]es) the completion.
      --    This will auto-import if your LSP supports it.
      --    This will expand snippets if the LSP sent a snippet.
      -- 'super-tab' for tab to accept
      -- 'enter' for enter to accept
      -- 'none' for no mappings
      --
      -- For an understanding of why the 'default' preset is recommended,
      -- you will need to read `:help ins-completion`
      --
      -- No, but seriously. Please read `:help ins-completion`, it is really good!
      --
      -- All presets have the following mappings:
      -- <tab>/<s-tab>: move to right/left of your snippet expansion
      -- <c-space>: Open menu or open docs if already open
      -- <c-n>/<c-p> or <up>/<down>: Select next/previous item
      -- <c-e>: Hide menu
      -- <c-k>: Toggle signature help
      --
      -- See `:help blink-cmp-config-keymap` for defining your own keymap
      preset = 'default',

      -- For more advanced Luasnip keymaps (e.g. selecting choice nodes, expansion) see:
      --    https://github.com/L3MON4D3/LuaSnip?tab=readme-ov-file#keymaps
    },

    appearance = {
      -- 'mono' (default) for 'Nerd Font Mono' or 'normal' for 'Nerd Font'
      -- Adjusts spacing to ensure icons are aligned
      nerd_font_variant = 'mono',
    },

    completion = {
      -- By default, you may press `<c-space>` to show the documentation.
      -- Optionally, set `auto_show = true` to show the documentation after a delay.
      menu = { border = 'rounded' },
      documentation = { auto_show = false, window = { border = 'rounded' } },
    },

    sources = {
      default = { 'lsp', 'path', 'snippets' },
    },

    snippets = { preset = 'luasnip' },

    -- Blink.cmp includes an optional, recommended rust fuzzy matcher,
    -- which automatically downloads a prebuilt binary when enabled.
    --
    -- By default, we use the Lua implementation instead, but you may enable
    -- the rust implementation via `'prefer_rust_with_warning'`
    --
    -- See `:help blink-cmp-config-fuzzy` for more information
    fuzzy = { implementation = 'lua' },

    -- Shows a signature help window while you type arguments for a function
    signature = { enabled = true, window = { border = 'rounded' } },
  }
end

-- ============================================================
-- SECTION 9: TREESITTER
-- Parser installation, syntax highlighting, folds, indentation
-- ============================================================
do
  -- [[ Configure Treesitter ]]
  --  Used to highlight, edit, and navigate code
  --
  --  See `:help nvim-treesitter-intro`

  -- NOTE: You can also specify a branch or a specific commit
  vim.pack.add { { src = gh 'nvim-treesitter/nvim-treesitter', version = 'main' } }
  vim.pack.add { gh 'nvim-treesitter/nvim-treesitter-context' }
  local context = require 'treesitter-context'
  context.setup { max_lines = 2, multiline_threshold = 2, min_window_height = 12 }
  vim.keymap.set('n', '<leader>tx', context.toggle, { desc = 'Toggle code context' })

  -- Ensure basic parsers are installed
  local parsers = { 'bash', 'c', 'cpp', 'python', 'diff', 'html', 'lua', 'luadoc', 'markdown', 'markdown_inline', 'query', 'vim', 'vimdoc' }
  local ts = require 'nvim-treesitter'
  local installed = {}
  for _, lang in ipairs(ts.get_installed 'parsers') do installed[lang] = true end
  local missing = vim.tbl_filter(function(lang) return not installed[lang] end, parsers)
  if #missing > 0 then ts.install(missing) end

  ---@param buf integer
  ---@param language string
  local function treesitter_try_attach(buf, language)
    -- Check if the buffer is valid (might not be after install completes)
    if not vim.api.nvim_buf_is_valid(buf) then return end

    -- Check if a parser exists and load it
    if not vim.treesitter.language.add(language) then return end

    -- Enable syntax highlighting and other treesitter features
    vim.treesitter.start(buf, language)

    -- Enable treesitter based folds
    -- For more info on folds see `:help folds`
    -- vim.wo.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
    -- vim.wo.foldmethod = 'expr'

    -- Check if treesitter indentation is available for this language, and if so enable it
    -- in case there is no indent query, the indentexpr will fallback to the vim's built in one
    local has_indent_query = vim.treesitter.query.get(language, 'indents') ~= nil

    -- Enable treesitter based indentation
    if has_indent_query then vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()" end
  end

  local available_parsers
  vim.api.nvim_create_autocmd('FileType', {
    callback = function(args)
      local buf, filetype = args.buf, args.match

      local language = vim.treesitter.language.get_lang(filetype)
      if not language then return end

      if installed[language] or vim.treesitter.language.add(language) then
        installed[language] = true
        treesitter_try_attach(buf, language)
        return
      end
      available_parsers = available_parsers or ts.get_available()
      if vim.tbl_contains(available_parsers, language) then
        ts.install(language):await(function()
          if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == filetype then
            treesitter_try_attach(buf, language)
          end
        end)
      end
    end,
  })
end

-- SECTION 10: Optional personal AI. Disabled, with no automatic installation.
-- require('integrations.ai99')
-- ============================================================
-- SECTION 11: PERSONAL KEYMAPS (Kickstart + selected Spacemacs ideas)
-- Existing Kickstart mappings above are intentionally preserved.
-- Project builds and tests use Overseer.
-- ============================================================
do
  local builtin = require 'telescope.builtin'
  local map = function(keys, action, desc)
    vim.keymap.set('n', '<leader>' .. keys, action, { desc = desc, silent = true })
  end

  -- Help which-key describe the new mnemonic menus.
  -- Note that <leader>f (Format), <leader>h (Git hunks),
  -- <leader>s (Search), <leader>t (Toggles) and <leader>q
  -- (Diagnostics) retain their original Kickstart meanings.
  require('which-key').add {
    { '<leader>b', group = '[B]uffers' },
    { '<leader>g', group = '[G]it' },
    { '<leader>w', group = '[W]indows' },
    { '<leader>r', group = '[R]egisters' },
    { '<leader>m', group = 'Language [M]ode and tasks' },
  }

  -- Your old Vim cursor-centering mappings. Keep the visible match on screen
  -- and unfold search matches, exactly as in your previous .vimrc.
  vim.keymap.set('n', '<C-d>', '<C-d>zz', { desc = 'Half-page down and center' })
  vim.keymap.set('n', '<C-u>', '<C-u>zz', { desc = 'Half-page up and center' })
  vim.keymap.set('n', 'n', 'nzzzv', { desc = 'Next search result and center' })
  vim.keymap.set('n', 'N', 'Nzzzv', { desc = 'Previous search result and center' })

  -- Match the netrw display and file-opening settings from your old .vimrc.
  vim.g.netrw_banner = 0
  vim.g.netrw_liststyle = 3
  vim.g.netrw_browse_split = 4
  vim.g.netrw_altv = 1

  -- Built-in netrw is a separately loaded legacy plugin in recent Neovim.
  -- :packadd netrw uses the plugin bundled with Neovim; no download required.
  local function toggle_explorer()
    local ok, err = pcall(function()
      vim.cmd.packadd 'netrw'
      vim.cmd 'Lexplore'
    end)
    if not ok then vim.notify('Could not open netrw: ' .. tostring(err), vim.log.levels.ERROR) end
  end
  map('e', toggle_explorer, 'Toggle netrw explorer (old Vim shortcut)')

  -- Buffers (b): use Kickstart's original <leader><leader> to pick buffers.
  map('bd', function()
    if vim.bo.modified then
      vim.notify('Save with Space b s before closing this buffer.', vim.log.levels.WARN)
      return
    end
    require('mini.bufremove').delete(0, false)
  end, 'Delete buffer and keep splits')
  map('bn', '<cmd>bnext<CR>', '[N]ext buffer')
  map('bp', '<cmd>bprevious<CR>', '[P]revious buffer')
  map('bs', '<cmd>update<CR>', '[S]ave changed buffer')
  map('be', toggle_explorer, '[E]xplore files with netrw')

  -- Rename the actual file on disk, not just the buffer's display name.
  -- Refuse to overwrite an existing path or rename an unsaved buffer.
  local function rename_current_file()
    local buf = vim.api.nvim_get_current_buf()
    local original = vim.api.nvim_buf_get_name(buf)
    if original == '' or not vim.uv.fs_stat(original) then
      vim.notify('Save this buffer to a file before renaming it.', vim.log.levels.WARN)
      return
    end
    if vim.bo[buf].modified then
      vim.notify('Save your changes before renaming the file (SPC b s).', vim.log.levels.WARN)
      return
    end
    vim.ui.input({ prompt = 'Rename file to (full path): ', default = original }, function(input)
      if not input or input == '' then return end
      if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_buf_get_name(buf) ~= original
          or vim.bo[buf].modified or vim.bo[buf].buftype ~= '' then
        return vim.notify('Buffer changed. Retry the rename.', vim.log.levels.WARN)
      end
      if input:sub(1, 2) == '~/' then input = vim.env.HOME .. input:sub(2) end
      local new_path = vim.fn.fnamemodify(input, ':p')
      if new_path == original then return end
      if vim.uv.fs_lstat(new_path) or vim.fn.bufexists(new_path) == 1 then
        return vim.notify('Destination already exists: ' .. new_path, vim.log.levels.ERROR)
      end
      local stat = vim.uv.fs_lstat(original)
      if not stat or stat.type ~= 'file' or vim.fn.isdirectory(vim.fs.dirname(new_path)) ~= 1 then
        return vim.notify('Choose a regular file and an existing directory.', vim.log.levels.ERROR)
      end
      local moved, reason = vim.uv.fs_rename(original, new_path)
      if not moved then return vim.notify(reason, vim.log.levels.ERROR) end
      local ok, err = pcall(vim.api.nvim_buf_set_name, buf, new_path)
      if not ok then
        local restored = not vim.uv.fs_lstat(original) and vim.uv.fs_rename(new_path, original)
        local location = restored and original or new_path
        return vim.notify(('Rename failed (%s). File remains at %s'):format(err, location), vim.log.levels.ERROR)
      end
      vim.notify('Renamed to: ' .. new_path)
    end)
  end
  map('bR', rename_current_file, '[R]ename current file on disk')

  local function clipboard_buffer_text()
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    return table.concat(lines, '\n') .. (vim.bo.endofline and '\n' or '')
  end

  map('bY', function()
    vim.fn.setreg('+', clipboard_buffer_text(), 'v')
    vim.notify('Copied entire buffer to system clipboard.')
  end, '[Y]ank entire buffer to clipboard')

  -- Destructive operation: require confirmation; the change is undoable.
  map('bP', function()
    if not vim.bo.modifiable then
      vim.notify('This buffer is not modifiable.', vim.log.levels.WARN)
      return
    end
    local content = vim.fn.getreg '+'
    if content == '' then
      vim.notify('System clipboard is empty.', vim.log.levels.WARN)
      return
    end
    if vim.fn.confirm('Replace entire buffer with system clipboard?', '&Replace\n&Cancel', 2) ~= 1 then return end
    local ends_in_newline = content:sub(-1) == '\n'
    local lines = vim.split(content, '\n', { plain = true })
    if ends_in_newline then table.remove(lines) end
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.bo.endofline = ends_in_newline
  end, 'Replace buffer with clipboard (confirm)')

  -- Git (g): these use Telescope, which Kickstart already includes.
  -- Git hunk mappings remain under <leader>h, unchanged.
  map('gs', builtin.git_status, 'Git [S]tatus')
  map('gb', builtin.git_branches, 'Git [B]ranches')
  map('gc', builtin.git_commits, 'Git [C]ommits')

  -- Windows (w): supplement the existing Ctrl-h/j/k/l navigation.
  map('wh', '<C-w>h', 'Focus left window')
  map('wj', '<C-w>j', 'Focus lower window')
  map('wk', '<C-w>k', 'Focus upper window')
  map('wl', '<C-w>l', 'Focus right window')
  map('wv', '<cmd>vsplit<CR>', 'Split [V]ertically')
  map('ws', '<cmd>split<CR>', '[S]plit horizontally')
  map('wq', '<cmd>close<CR>', '[Q]uit/close current window')
  map('wt', '<cmd>tabnew<CR>', 'New [T]ab')
  map('ww', '<C-w>w', 'Cycle [W]indows')
  map('w=', '<C-w>=', 'Equalize window sizes')

  -- Maximize the current window, then restore the prior split sizes.
  -- State is kept per tab; if the window count changes, use equal sizes
  -- instead of trying to restore an obsolete layout.
  local function toggle_maximize()
    local layout = vim.fn.winlayout()
    local prior = vim.t.workstation_zoom
    if prior then
      vim.t.workstation_zoom = nil
      if vim.deep_equal(layout, prior.layout) and pcall(vim.cmd, prior.restore) then return end
      vim.cmd 'wincmd ='
      return
    end
    if layout[1] == 'leaf' then return end
    vim.t.workstation_zoom = { layout = layout, restore = vim.fn.winrestcmd() }
    vim.cmd 'wincmd _'
    vim.cmd 'wincmd |'
  end
  map('wm', toggle_maximize, 'Toggle [M]aximize/restore window')

  -- Registers (r): Telescope shows register contents before pasting.
  map('rr', builtin.registers, 'Browse [R]egisters')

  -- Project commands live in local Neovim state, never in a checked-out config.
  vim.pack.add { gh 'stevearc/overseer.nvim' }
  local overseer = require 'overseer'
  overseer.setup {}
  local fn, api = vim.fn, vim.api
  local function warn(msg) vim.notify(msg, vim.log.levels.WARN) end
  local function exists(file) return fn.filereadable(file) == 1 end
  local function directory()
    local file = api.nvim_buf_get_name(0)
    return vim.bo.buftype == '' and file ~= '' and vim.fs.dirname(file) or fn.getcwd()
  end
  local function project()
    local dir = directory()
    return vim.fs.root(dir, { 'Makefile', 'makefile', 'GNUmakefile', 'CMakeLists.txt',
      'pyproject.toml', 'uv.toml', 'uv.lock', 'pytest.ini', 'go.mod', 'Cargo.toml', '.git' }) or dir
  end
  local function suggestion(root, action)
    local function has(path) return exists(root .. '/' .. path) end
    local choices = {}
    if has('CMakeLists.txt') then
      local build = 'cmake --build build'
      if not has('build/CMakeCache.txt') then build = 'cmake -S . -B build && ' .. build end
      choices.b = build
      choices.t = build .. ' && ctest --test-dir build --output-on-failure --no-tests=error'
      if action == 'r' and has('build/CMakeCache.txt') then
        local bins = {}
        for name, kind in vim.fs.dir(root .. '/build') do
          if kind == 'file' and fn.executable(root .. '/build/' .. name) == 1 then
            table.insert(bins, name)
          end
        end
        if #bins == 1 then choices.r = build .. ' && ' .. fn.shellescape('./build/' .. bins[1]) end
      end
    elseif has('GNUmakefile') or has('makefile') or has('Makefile') then
      local file = has('GNUmakefile') and 'GNUmakefile' or has('makefile') and 'makefile' or 'Makefile'
      choices.b = 'make'
      for _, line in ipairs(fn.readfile(root .. '/' .. file, '', 3000)) do
        if line:match('^run%s*:') then choices.r = 'make && make run' end
        if line:match('^test%s*:') then choices.t = 'make test' end
      end
    elseif has('pyproject.toml') or has('uv.lock') or has('pytest.ini') then
      local uv = has('uv.lock') or has('uv.toml')
      local python = uv and 'uv run python' or (has('.venv/bin/python') and './.venv/bin/python' or 'python3')
      if uv then choices.b = 'uv build' end
      choices.t = python .. ' -m pytest'
      if has('main.py') then choices.r = python .. ' main.py' end
    elseif has('go.mod') then
      choices = { b = 'go build ./...', t = 'go test ./...', r = 'go run .' }
    elseif has('Cargo.toml') then
      choices = { b = 'cargo build', t = 'cargo test', r = 'cargo run' }
    end
    return choices[action] or ''
  end

  local active, last = {}, {}
  local function stop(root)
    local job = active[root]
    if job then job.stop() else warn('No active task here') end
  end
  local function background(root, label, command)
    local task = overseer.new_task {
      name = vim.fs.basename(root) .. ' · ' .. label, cwd = root, cmd = command,
      components = { 'on_exit_set_status', 'on_complete_notify' },
    }
    local job = { stop = function() task:stop() end }
    active[root] = job
    task:subscribe('on_complete', function(t, status)
      if active[root] == job then active[root] = nil end
      if status ~= 'FAILURE' then return end
      local buf = t:get_bufnr()
      if not buf or not api.nvim_buf_is_valid(buf) then return end
      local items = {}
      for _, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
        local file, row, col, msg = line:match('^%s*(.-):(%d+):(%d+):%s*(.+)')
        if not file then file, row, msg = line:match('^%s*(.-):(%d+):%s*(.+)') end
        if file then
          local path = file:sub(1, 1) == '/' and file or root .. '/' .. file
          if exists(path) then
            table.insert(items, { filename = path, lnum = tonumber(row), col = tonumber(col) or 1, text = msg })
          end
        end
      end
      if #items > 0 then
        fn.setqflist({}, ' ', { title = t.name, items = items })
        vim.cmd 'botright 7copen'
        vim.cmd 'wincmd p'
      else
        warn('Task failed. Space m l opens the output list.')
      end
    end)
    if not task:start() then active[root] = nil; warn('Task could not start') end
  end

  local function interactive(root, cwd, args, cleanup)
    local win = vim.t.engineering_output
    if win and api.nvim_win_is_valid(win) and vim.b[api.nvim_win_get_buf(win)].engineering_done then
      api.nvim_set_current_win(win)
      vim.cmd 'enew'
    else
      vim.cmd 'botright 12new'
      vim.t.engineering_output = api.nvim_get_current_win()
    end
    local buf, id = api.nvim_get_current_buf(), nil
    local job = { stop = function() fn.jobstop(id) end }
    active[root] = job
    vim.bo.bufhidden = 'wipe'
    vim.b.engineering_root = root
    local function done(_, code)
      if cleanup then fn.delete(cleanup) end
      if active[root] == job then active[root] = nil end
      if api.nvim_buf_is_valid(buf) then
        vim.b[buf].engineering_done = true
        vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = buf, desc = 'Close finished run' })
      end
      if code ~= 0 then warn('Run exited with status ' .. code) end
    end
    id = fn.jobstart(args, { term = true, cwd = cwd, on_exit = vim.schedule_wrap(done) })
    if id <= 0 then done(nil, id); return end
    vim.cmd 'startinsert'
  end
  local function ready(root)
    if active[root] then warn('Task already running here. Stop it with Space m x.'); return false end
    if vim.bo.modified and vim.bo.buftype == '' then
      if fn.confirm('Save this buffer before running?', '&Save\n&Cancel', 2) ~= 1 then return false end
      if not pcall(vim.cmd.update) or vim.bo.modified then warn('Could not save buffer'); return false end
    end
    return true
  end
  local labels = { b = 'Build', r = 'Run', t = 'Test' }
  local function project_action(action, edit)
    local root = project()
    local dir = fn.stdpath('state') .. '/project-commands/' .. fn.sha256(root)
    local path = dir .. '/' .. action
    local saved = exists(path) and fn.readfile(path)[1] or nil
    local function launch(command)
      if not command or vim.trim(command) == '' or not ready(root) then return end
      if command ~= saved then
        fn.mkdir(dir, 'p', 448)
        if fn.writefile({ command }, path) ~= 0 then return warn('Could not save command') end
      end
      last[root] = action
      if action == 'r' then
        interactive(root, root, { vim.o.shell, '-c', command })
      else
        background(root, labels[action], command)
      end
    end
    if saved and not edit then return launch(saved) end
    vim.ui.input({ prompt = labels[action] .. ' (' .. fn.fnamemodify(root, ':~') .. '): ',
      default = saved or suggestion(root, action) }, launch)
  end
  local function single(with_args)
    local file, ft, root = api.nvim_buf_get_name(0), vim.bo.filetype, project()
    if file == '' or vim.bo.buftype ~= '' then return warn('Open a named file first') end
    if not ready(root) or not exists(file) then return end
    local cwd = vim.fs.dirname(file)
    local shell = api.nvim_buf_get_lines(0, 0, 1, false)[1] or ''
    local runners = { python = 'python3', bash = 'bash', zsh = 'zsh', fish = 'fish', lua = 'lua' }
    runners.sh = shell:match('^#!.*%f[%w]sh%f[%W]') and 'sh' or 'bash'
    local function launch(args)
      if not args or active[root] then return end
      local argv, tmp
      if ft == 'cpp' or ft == 'c' then
        tmp = fn.tempname()
        -- Positional parameters keep source paths and arguments out of the shell program.
        local script = [[
          compiler=$1 standard=$2 source_file=$3 binary=$4
          shift 4
          "$compiler" "$standard" "$source_file" -o "$binary" && exec "$binary" "$@"
        ]]
        argv = { '/bin/sh', '-c', script, 'compile', ft == 'cpp' and 'c++' or 'cc',
          ft == 'cpp' and '-std=c++23' or '-std=c17', file, tmp }
      elseif ft == 'go' then argv = { 'go', 'run', file }
      elseif runners[ft] then argv = { runners[ft], file }
      else
        return vim.ui.input({ prompt = 'Interpreter for this file: ' }, function(exe)
          if exe and fn.executable(exe) == 1 then
            interactive(root, cwd, vim.list_extend({ exe, file }, args))
          end
        end)
      end
      interactive(root, cwd, vim.list_extend(argv, args), tmp)
    end
    if not with_args then return launch({}) end
    vim.ui.input({ prompt = 'Arguments (shell quoting): ' }, function(text)
      if not text then return end
      local p = vim.system({ 'python3', '-c', 'import json,shlex,sys;print(json.dumps(shlex.split(sys.argv[1])))', text }):wait()
      if p.code ~= 0 then return warn('Invalid quoting in arguments') end
      launch(vim.json.decode(p.stdout))
    end)
  end
  for key, label in pairs(labels) do
    map('m' .. key, function() project_action(key, false) end, label .. ' project')
    map('m' .. key:upper(), function() project_action(key, true) end, 'Edit and run ' .. label:lower())
  end
  map('ms', function()
    local file, root = api.nvim_buf_get_name(0), project()
    if not vim.tbl_contains({ 'sh', 'bash', 'zsh' }, vim.bo.filetype) or file == '' then
      return warn('Open a shell script first')
    end
    if not ready(root) or not exists(file) then return end
    local quoted = fn.shellescape(file)
    local zsh = vim.bo.filetype == 'zsh'
    local interpreter = zsh and 'zsh' or (fn.getline(1):match('^#!.*%f[%w]sh%f[%W]') and 'sh' or 'bash')
    local check = interpreter .. ' -n ' .. quoted
    if not zsh then check = check .. ' && shellcheck -f gcc ' .. quoted end
    background(root, 'Shell check', check)
  end, 'Check shell script without running')
  map('mf', function() single(false) end, 'Run current file')
  map('mF', function() single(true) end, 'Run file with arguments')
  map('m.', function()
    local action = last[project()]
    if action then project_action(action, false) else warn('No previous project action here') end
  end, 'Repeat project action')
  map('ml', function() vim.cmd 'OverseerToggle' end, 'List background tasks')
  map('tr', function() vim.wo.relativenumber = not vim.wo.relativenumber end, 'Toggle relative numbers')
  local text_options = vim.diagnostic.config().virtual_text
  map('td', function()
    vim.diagnostic.config { virtual_text = not vim.diagnostic.config().virtual_text and text_options or false }
  end, 'Toggle inline diagnostics')

  vim.pack.add { gh 'MeanderingProgrammer/render-markdown.nvim' }
  local markdown = require 'render-markdown'
  markdown.setup { enabled = false, sign = { enabled = false } }
  map('tm', function()
    if vim.bo.filetype ~= 'markdown' then return warn('Open a Markdown file first') end
    markdown.buf_toggle()
  end, 'Toggle Markdown rendering here')
  map('mx', function() stop(vim.b.engineering_root or project()) end, 'Stop active task here')

end

-- SECTION 12: Engineering palette, documentation and Git
do
  local api, fn = vim.api, vim.fn
  local builtin = require 'telescope.builtin'
  local function warn(message) vim.notify(message, vim.log.levels.WARN) end
  local function directory()
    local file = api.nvim_buf_get_name(0)
    if vim.bo.buftype == '' and file ~= '' then return vim.fs.dirname(file) end
    return fn.getcwd()
  end
  local function git(cwd, ...)
    local p = vim.system({ 'git', '-C', cwd, ... }):wait(1200)
    if p.code == 0 then return p.stdout end
  end
  local function root()
    local name = git(directory(), 'rev-parse', '--show-toplevel')
    return name and name:gsub('\n$', '') or nil
  end

  -- A visual selection is read directly, without overwriting a register.
  local function subject()
    local mode = fn.mode()
    if mode == 'v' or mode == 'V' or mode == '\22' then
      local text = fn.getregion(fn.getpos('v'), fn.getpos('.'), {
        type = mode, exclusive = vim.o.selection == 'exclusive',
      })
      vim.cmd.normal { args = { string.char(27) }, bang = true }
      return fn.strcharpart(vim.trim((table.concat(text, ' '):gsub('%s+', ' '))), 0, 256)
    end
    local line, col = api.nvim_get_current_line(), fn.col('.')
    local left = line:sub(1, col - 1):match('[%w_:.]+$') or ''
    local right = line:sub(col):match('^[%w_:.]+') or ''
    return ((left .. right):gsub('^[.:]+', ''):gsub('[.:]+$', ''))
  end
  local scopes = { c = 'c', python = 'python', sh = 'bash', bash = 'bash',
    lua = 'lua', go = 'go', rust = 'rust', javascript = 'js', typescript = 'typescript',
    css = 'css', html = 'html', cmake = 'cmake' }
  local sources = {
    DevDocs = 'https://devdocs.io/#q=',
    ['DevDocs C++'] = 'https://devdocs.io/cpp/#q=',
    Google = 'https://www.google.com/search?q=',
    ['Stack Overflow'] = 'https://stackoverflow.com/search?q=',
  }
  -- Prefer the container for bare names. Angle brackets request the header.
  local containers = {
    array = true, deque = true, forward_list = true, list = true, map = true,
    queue = true, set = true, stack = true, unordered_map = true, unordered_set = true, vector = true,
  }
  local function web(source, query)
    -- Always review text before sending it to the default browser.
    vim.ui.input({ prompt = source .. ' search: ', default = query }, function(value)
      if not value or vim.trim(value) == '' then return end
      value = vim.trim(value)
      local prefix = sources[source]
      if source == 'DevDocs' or source == 'DevDocs C++' then
        local token, rest = value:match('^(%S+)%s+(.+)$')
        if token and (token:lower() == 'cpp' or token:lower() == 'c++') then
          prefix, value = sources['DevDocs C++'], rest
        end
        if prefix == sources['DevDocs C++'] then
          local header = value:match('^<([%w_]+)>$')
          if header and containers[header] then
            prefix, value = 'https://devdocs.io/cpp/header/', header
          elseif containers[value] then
            value = 'std::' .. value
          end
        end
      end
      local encoded = value:gsub('[^%w._~-]', function(c) return ('%%%02X'):format(c:byte()) end)
      local _, err = vim.ui.open(prefix .. encoded)
      if err then warn(tostring(err)) end
    end)
  end
  local function lookup()
    -- The global 'cpp' search shortcut selects the GCC preprocessor manual.
    if vim.bo.filetype == 'cpp' then return web('DevDocs C++', subject()) end
    local scope = scopes[vim.bo.filetype]
    web('DevDocs', (scope and scope .. ' ' or '') .. subject())
  end
  local function notes(grep)
    local vault = vim.env.OBSIDIAN_VAULT or (vim.env.HOME .. '/local/Vault')
    if fn.isdirectory(vault) ~= 1 then return warn('Set OBSIDIAN_VAULT to your notes directory.') end
    if grep then
      builtin.live_grep { cwd = vault, prompt_title = 'Search Markdown notes', glob_pattern = '*.md' }
    else
      builtin.find_files { cwd = vault, prompt_title = 'Obsidian notes',
        find_command = { 'rg', '--files', '--glob', '*.md' } }
    end
  end
  local function local_docs(kind)
    vim.ui.input({ prompt = kind .. ' topic: ', default = subject() }, function(value)
      if not value or vim.trim(value) == '' then return end
      value = vim.trim(value)
      if kind == 'Tealdeer' then
        if fn.executable('tldr') == 0 then return warn('Install Tealdeer for tldr pages.') end
        local args = { 'tldr', '--no-auto-update', '--raw', '--' }
        vim.list_extend(args, vim.split(value, '%s+'))
        local p = vim.system(args, { text = true }):wait(2000)
        if p.code ~= 0 then return warn('No local page. Try tldr --update in your shell.') end
        local buf = api.nvim_create_buf(false, true)
        api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(p.stdout, '\n'))
        vim.cmd 'botright split'
        api.nvim_win_set_buf(0, buf)
        vim.bo[buf].bufhidden, vim.bo[buf].modifiable, vim.bo[buf].filetype = 'wipe', false, 'markdown'
        vim.keymap.set('n', 'q', '<cmd>close<CR>', { buffer = buf, desc = 'Close manual' })
      else
        local ok, err = pcall(api.nvim_cmd, { cmd = kind, args = { value }, magic = { bar = false, file = false } }, {})
        if not ok then warn(tostring(err)) end
      end
    end)
  end

  vim.pack.add { gh 'esmuellert/codediff.nvim' }
  require('codediff').setup {
    explorer = { auto_refresh = false }, -- R refreshes the explorer without an extra watcher.
    diff = { conflict_ours_position = 'right', conflict_result_position = 'bottom', conflict_result_height = 38 },
    keymaps = {
      view = { toggle_explorer = false, focus_explorer = false, toggle_stage = false },
      conflict = {
        accept_incoming = '<leader>ct', accept_current = '<leader>co', accept_both = '<leader>cb',
        next_conflict = ']x', prev_conflict = '[x',
        accept_all_incoming = false, accept_all_current = false, accept_all_both = false, discard_all = false,
      },
    },
  }
  local function merge()
    local top = root()
    if not top then return warn('Open a file in a Git worktree first.') end
    local function conflicts()
      local raw = git(top, 'diff', '--name-only', '--diff-filter=U', '-z')
      if not raw then return {} end
      return vim.split(raw, '\0', { plain = true, trimempty = true })
    end
    local files = conflicts()
    if #files == 0 then return warn('No unresolved Git conflicts in this worktree.') end
    local function open(name)
      if not name then return end
      local file = vim.fs.joinpath(top, name)
      local buf = fn.bufnr(file)
      if buf >= 0 and vim.bo[buf].modified then return warn('Save or review the modified buffer first.') end
      if not vim.tbl_contains(conflicts(), name) then return warn('Conflict list changed. Reopen the picker.') end
      local entries = git(top, '--literal-pathspecs', 'ls-files', '-u', '-z', '--', name) or ''
      if not (entries:find(' 2\t', 1, true) and entries:find(' 3\t', 1, true)) or fn.filereadable(file) ~= 1 then
        return warn('This conflict is missing one side. Review it with git status.')
      end
      -- Pass a literal filename, including spaces, without parsing an Ex command.
      require('codediff.commands').vscode_merge({ fargs = { file } }, { exit_on_close = false })
    end
    if #files == 1 then return open(files[1]) end
    vim.ui.select(files, { prompt = 'Resolve conflict' }, open)
  end
  require('which-key').add { { '<leader>d', group = 'Documentation' } }
  vim.keymap.set({ 'n', 'x' }, '<leader>dd', lookup, { desc = 'DevDocs for symbol or selection' })
  vim.keymap.set('n', '<leader>ds', function() web('DevDocs', '') end, { desc = 'DevDocs search (cpp or c++ for C++)' })
  vim.keymap.set('n', '<leader>dn', function() notes(false) end, { desc = 'Find Obsidian notes' })
  vim.keymap.set('n', '<leader>dg', function() notes(true) end, { desc = 'Search note text' })
  vim.keymap.set('n', '<leader>gm', merge, { desc = 'Resolve Git conflicts in CodeDiff' })

  local function terminal(args, cwd, close_on_success)
    vim.cmd 'botright new'
    local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    local function finish()
      if api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
        api.nvim_win_close(win, true)
      end
    end
    vim.bo[buf].bufhidden = 'wipe'
    local id = fn.jobstart(args, { term = true, cwd = cwd, on_exit = vim.schedule_wrap(function(_, code)
      if not api.nvim_buf_is_valid(buf) then return end
      if code == 0 and close_on_success then return finish() end
      vim.keymap.set('n', 'q', finish, { buffer = buf, desc = 'Close output' })
    end) })
    if id <= 0 then finish(); return warn('Could not start ' .. args[1]) end
    vim.cmd.startinsert()
  end

  local function palette()
    local items = {}
    local function add(label, action, shortcut)
      table.insert(items, { label = label .. (shortcut and '    ' .. shortcut or ''), run = action })
    end
    -- Reuse the existing mappings, including buffer-local Gitsigns actions.
    local function mapped(label, key)
      local map = fn.maparg(' ' .. key, 'n', false, true)
      if not map.lhs then return end
      local run = map.callback or function()
        api.nvim_feedkeys(api.nvim_replace_termcodes(map.rhs, true, false, true), 'n', false)
      end
      add(label, run, 'Space ' .. key:gsub('.', '%0 '):gsub(' $', ''))
    end
    mapped('Find files', 'sf')
    mapped('Search project text', 'sg')
    mapped('Search current buffer', '/')
    mapped('DevDocs for symbol', 'dd')
    mapped('DevDocs fresh search', 'ds')
    mapped('Obsidian · find notes', 'dn')
    mapped('Obsidian · grep notes', 'dg')
    for _,kind in ipairs({ 'Tealdeer', 'Man', 'help' }) do
      add('Local docs · ' .. kind, function() local_docs(kind) end)
    end
    for _,name in ipairs({ 'Google', 'Stack Overflow' }) do
      add('Search · ' .. name, function() web(name, subject()) end)
    end
    mapped('Build project', 'mb')
    mapped('Run project', 'mr')
    mapped('Test project suite', 'mt')
    mapped('Test nearest', 'mn')
    mapped('Test all in current file', 'ma')
    mapped('Test results tree', 'mu')
    mapped('Test output', 'mo')
    mapped('Stop focused test', 'mX')
    mapped('Edit build command', 'mB')
    mapped('Edit run command', 'mR')
    mapped('Edit test command', 'mT')
    mapped('Run current file', 'mf')
    mapped('Run file with arguments', 'mF')
    mapped('Repeat last project action', 'm.')
    mapped('List background tasks', 'ml')
    mapped('Stop active task', 'mx')
    mapped('Check shell script', 'ms')
    mapped('Format manually', 'f')
    mapped('Window diagnostics', 'q')
    mapped('Project quickfix', 'Q')
    mapped('Toggle code context', 'tx')
    mapped('Toggle inline diagnostics', 'td')
    mapped('Toggle relative numbers', 'tr')
    mapped('Toggle Markdown rendering', 'tm')
    mapped('Toggle hex colors', 'tc')
    mapped('Toggle inlay hints', 'th')
    mapped('Maximize or restore', 'wm')
    mapped('File explorer', 'e')
    if fn.executable('yazi') == 1 then
      add('Yazi · browse here', function() terminal({ 'yazi' }, directory(), true) end)
    end
    local top = root()
    if top then
      mapped('Git · merge conflicts', 'gm')
      mapped('Git · status', 'gs')
      mapped('Git · branches', 'gb')
      mapped('Git · commits', 'gc')
      mapped('Git · preview hunk', 'hp')
      mapped('Git · blame line', 'hb')
      if fn.executable('lazygit') == 1 then
        add('Git · Lazygit', function() terminal({ 'lazygit' }, top, true) end)
      end
      if fn.executable('difft') == 1 then
        add('Git · Difftastic working tree', function()
          terminal({ 'git', '--no-pager', '-c', 'diff.external=difft', 'diff' }, top, false)
        end, 'git dft')
        add('Git · Difftastic staged', function()
          terminal({ 'git', '--no-pager', '-c', 'diff.external=difft', 'diff', '--cached' }, top, false)
        end, 'git dft --cached')
      end
      add('Git · review changes in CodeDiff', function() vim.cmd 'CodeDiff' end)
    end
    add('Neovim · edit init.lua', function() vim.cmd.edit(fn.fnameescape(vim.env.MYVIMRC)) end)
    local title = top and vim.fs.basename(top) or vim.fs.basename(fn.getcwd())
    vim.ui.select(items, { prompt = 'Engineering · ' .. title, format_item = function(item) return item.label end },
      function(item) if item then vim.schedule(function() item.run() end) end end)
  end
  vim.keymap.set('n', '<leader>p', palette, { desc = 'Engineering command palette' })
end

-- SECTION 13: Focused tests. Full project suites stay with Overseer (Space m t).
do
  vim.pack.add {
    gh 'nvim-neotest/nvim-nio', gh 'nvim-neotest/neotest',
    gh 'nvim-neotest/neotest-python', gh 'alfaix/neotest-gtest',
  }
  local fn = vim.fn
  local function python(root)
    if vim.uv.fs_stat(root .. '/uv.lock') or vim.uv.fs_stat(root .. '/uv.toml') then
      return { 'uv', 'run', '--project', root, 'python' }
    end
    local local_python = root .. '/.venv/bin/python'
    return vim.uv.fs_stat(local_python) and local_python or 'python3'
  end
  local function google()
    local fallback = require('neotest.lib').files.match_root_pattern('CMakeLists.txt', '.git')
    local function cmake_root(path)
      local dir = path
      while dir and dir ~= '' do
        if vim.uv.fs_stat(dir .. '/build/CMakeCache.txt') then return dir end
        local parent = vim.fs.dirname(dir)
        if dir == parent or vim.uv.fs_stat(dir .. '/.git') then break end
        dir = parent
      end
      return fallback(path)
    end
    local adapter = require('neotest-gtest').setup {
      root = cmake_root,
    }
    local build_spec, results = adapter.build_spec, adapter.results
    local nio = require 'nio'
    local function process(argv)
      local future = nio.control.future()
      vim.system(argv, { text = true }, function(p) vim.schedule(function() future.set(p) end) end)
      return future.wait()
    end
    -- A blocked build must replace any old green result and never invoke the binary.
    local function blocked(message)
      return { command = { 'sh', '-c', 'printf "%s\\n" "$1"; exit 1', 'build', message:sub(-6000) },
        context = { build_error = true } }
    end
    adapter.results = function(spec, result, tree)
      if not (spec.context and spec.context.build_error) then return results(spec, result, tree) end
      local failed = {}
      for _, node in tree:iter_nodes() do
        failed[node:data().id] = { status = 'failed', output = result.output, short = 'Build or discovery failed' }
      end
      return failed
    end
    adapter.build_spec = function(args)
      local tree = args.tree
      local registry_root = tree:root():data().path
      local root = cmake_root(vim.fs.dirname(tree:data().path)) or registry_root
      if tree:data().type == 'dir' then return nil end
      local build = root .. '/build'
      if not vim.uv.fs_stat(build .. '/CMakeCache.txt') then
        return blocked('Configure the CMake project first with Space m b. Expected ' .. build)
      end
      local built = process { 'cmake', '--build', build }
      if built.code ~= 0 then return blocked(built.stdout .. built.stderr) end
      local listing = process { 'ctest', '--test-dir', build, '--show-only=json-v1' }
      local ok, data = pcall(vim.json.decode, listing.stdout)
      if listing.code ~= 0 or not ok or not data.tests then return blocked('CTest discovery failed: ' .. listing.stderr) end
      -- Match the selected source declarations against gtest_discover_tests output.
      local names, matches = {}, {}
      for _, node in tree:iter_nodes() do
        local pos = node:data()
        if pos.type == 'test' then
          local suite, name = pos.id:match('::([^:]+)::([^:]+)')
          if suite then names[suite .. '.' .. name] = true end
        end
      end
      for _, test in ipairs(data.tests) do
        local cmd = test.command or {}
        for _, arg in ipairs(cmd) do
          local filter = arg:match('^%-%-gtest_filter=(.*)$')
          if filter then
            local base = filter:gsub('^[^/]+/([^./]+%.)', '%1'):gsub('/%d+%.', '.'):gsub('/[^/]+$', '')
            if names[filter] or names[base] then
              matches[cmd[1]] = matches[cmd[1]] or {}
              matches[cmd[1]][names[filter] and filter or base] = true
            end
          end
        end
      end
      local bins = vim.tbl_keys(matches)
      if #bins ~= 1 or vim.tbl_isempty(names) or not vim.uv.fs_stat(bins[1]) then
        return blocked('Expected one matching GoogleTest executable. Check gtest_discover_tests and Space m t.')
      end
      for name in pairs(names) do
        if not matches[bins[1]][name] then return blocked('CTest did not discover ' .. name) end
      end
      local registry = require('neotest-gtest.executables.global_registry'):for_dir(registry_root)
      local file = tree:data().path
      if registry:configured_executable_for(file) ~= bins[1] then registry:update_executable(file, bins[1]) end
      local specs = build_spec(args)
      for _, spec in ipairs(specs or {}) do spec.cwd = root end
      return specs
    end
    return adapter
  end

  local nt
  local function tests()
    if nt then return nt end
    local plugin = require 'neotest'
    local adapters = { require('neotest-python') { runner = 'pytest', python = python }, google() }
    -- On initial discovery Neotest otherwise scans the launch directory, even $HOME.
    for _, adapter in ipairs(adapters) do
      local root = adapter.root
      adapter.root = function(path)
        if path == vim.uv.cwd() then
          local file = require('nio').fn.expand('%:p')
          if adapter.is_test_file(file) then
            local dir = vim.fs.dirname(file)
            return root(dir) or dir
          end
        end
        return root(path)
      end
    end
    plugin.setup {
      adapters = adapters,
      discovery = { filter_dir = function(name)
        return not vim.tbl_contains({ 'build', '.venv', 'venv', '.git', 'node_modules', '__pycache__' }, name)
      end },
      status = { signs = false, virtual_text = true },
      output = { open_on_run = false },
      quickfix = { enabled = false }, -- Keep the suite and compiler quickfix list intact.
    }
    nt = plugin
    return nt
  end
  local function run(file)
    if not vim.tbl_contains({ 'cpp', 'python' }, vim.bo.filetype) or vim.bo.buftype ~= '' then
      return vim.notify('Open a Python or C++ test file first.', vim.log.levels.WARN)
    end
    if vim.bo.modified then
      if fn.confirm('Save this test before running?', '&Save\n&Cancel', 2) ~= 1 then return end
      if not pcall(vim.cmd.update) or vim.bo.modified then return end
    end
    local path = vim.api.nvim_buf_get_name(0)
    local root = vim.fs.root(path, { 'pyproject.toml', 'CMakeLists.txt', 'pytest.ini', '.git' })
    local opts = { file and path or nil }
    if vim.bo.filetype == 'python' then opts.cwd = root or vim.fs.dirname(path) end
    tests().run.run(opts)
  end
  local function map(key, desc, action)
    vim.keymap.set('n', '<leader>m' .. key, action, { desc = desc, silent = true })
  end
  map('n', 'Test nearest', function() run(false) end)
  map('a', 'Test all in file', function() run(true) end)
  map('u', 'Toggle test summary', function() tests().summary.toggle() end)
  map('o', 'Show test output', function() tests().output.open { enter = true, short = vim.bo.filetype == 'python' } end)
  map('X', 'Stop focused test', function() tests().run.stop { interactive = true } end)
end

-- The line beneath this is called `modeline`. See `:help modeline`
-- vim: ts=2 sts=2 sw=2 et
