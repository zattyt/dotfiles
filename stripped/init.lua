-- RHEL / Neovim 0.8 + LuaJIT. Install this file at ~/.config/nvim/init.lua.
-- First start needs Git and GitHub. Set NVIM_STRIPPED_OFFLINE=1 to skip downloads.
-- :WorkHealth reports missing tools. Space p lists actions for the current buffer.
-- Optional: NVIM_COMPILE_COMMANDS_DIR points to the directory containing compile_commands.json.
local api, fn, uv = vim.api, vim.fn, vim.loop
local group = api.nvim_create_augroup('StrippedWorkstation', { clear = true })
local function on(event, action, pattern)
    api.nvim_create_autocmd(event, { group = group, pattern = pattern, callback = action })
end
local function has(bin)
    return fn.executable(bin) == 1
end
local function warn(msg)
    vim.notify(tostring(msg), vim.log.levels.WARN)
end
local function optional(name)
    local ok, m = pcall(require, name)
    if ok then
        return m
    end
end
local function setup(name, opts)
    local m = optional(name)
    if m then
        local ok, err = pcall(m.setup, opts or {})
        if not ok then
            warn(name .. ': ' .. err)
        end
    end
end
local function directory()
    return vim.bo.buftype == '' and fn.expand('%:p:h') ~= '' and fn.expand('%:p:h') or fn.getcwd()
end
local function parent_with(dir, markers)
    while dir and dir ~= '' do
        for _, marker in ipairs(markers) do
            if uv.fs_stat(dir .. '/' .. marker) then
                return dir
            end
        end
        local up = fn.fnamemodify(dir, ':h')
        if up == dir then
            break
        end
        dir = up
    end
end
local function project(dir)
    dir = dir or directory()
    return parent_with(dir, { '.git' })
        or parent_with(
            dir,
            { 'compile_commands.json', 'CMakeLists.txt', 'Makefile', 'pyproject.toml', 'pytest.ini' }
        )
        or parent_with(dir, {
            'build/compile_commands.json',
            'build-debug/compile_commands.json',
            'build-release/compile_commands.json',
            'out/build/compile_commands.json',
        })
        or dir
end
local function map(mode, key, action, description, buf)
    vim.keymap.set(mode, key, action, { silent = true, desc = description, buffer = buf })
end
local actions = {}
local function leader(keys, action, description, available, mode)
    map(mode or 'n', '<leader>' .. keys, action, description)
    actions[#actions + 1] = { keys, description, available }
end
do
    vim.g.mapleader = ' '
    vim.g.maplocalleader = ' '
    vim.g.have_nerd_font = false
    vim.o.number = true
    vim.o.relativenumber = true
    vim.o.mouse = 'a'
    if vim.fn.has('clipboard') == 1 then
        vim.o.clipboard = 'unnamedplus'
    end
    vim.o.breakindent = true
    vim.o.expandtab = true
    vim.o.autoindent = true
    vim.o.shiftwidth = 4
    vim.o.smartindent = true
    vim.o.smarttab = true
    vim.o.softtabstop = 4
    vim.o.tabstop = 4
    vim.o.undofile = true
    vim.o.ignorecase = true
    vim.o.smartcase = true
    vim.o.signcolumn = 'number'
    vim.o.updatetime = 250
    vim.o.timeoutlen = 500
    vim.o.splitright = true
    vim.o.splitbelow = true
    vim.o.list = true
    vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }
    vim.o.inccommand = 'split'
    vim.o.cursorline = true
    vim.o.scrolloff = 10
    vim.o.confirm = true
end

vim.opt.wrap = true
vim.opt.sidescrolloff = 8
vim.opt.colorcolumn = '120'
vim.opt.hidden = true
vim.opt.autoread = true
vim.opt.undolevels = 10000
vim.opt.backup = false
vim.opt.foldlevelstart = 99
vim.opt.foldlevel = 99
vim.opt.laststatus = 3
vim.opt.completeopt = 'menu,menuone,noselect'
vim.opt.pumheight = 12
vim.g.netrw_banner = 0
vim.g.netrw_liststyle = 3
vim.g.netrw_browse_split = 4
vim.g.netrw_altv = 1
vim.g.netrw_winsize = -30
local data = fn.stdpath('data') .. '/stripped'
fn.mkdir(data, 'p', 448)
for _, d in ipairs({ 'undo', 'swap' }) do
    fn.mkdir(data .. '/' .. d, 'p', 448)
end
vim.opt.directory = { data .. '/swap//' }
vim.opt.undodir = { data .. '/undo//' }
-- 1 MiB: lighter visuals. 5 MiB: skip completion, LSP and Treesitter. 20 MiB: plain text.
local function size(buf)
    return vim.b[buf or 0].work_size or 0
end
on('BufReadPre', function(e)
    local n = fn.getfsize(e.file)
    local level = (n < 0 or n >= 20971520) and 3 or n >= 5242880 and 2 or n >= 1048576 and 1 or 0
    vim.b[e.buf].work_size = level
    if level > 0 then
        vim.b[e.buf].indent_blankline_enabled = false
    end
    if level >= 2 then
        vim.bo[e.buf].synmaxcol = 180
    end
end)
on({ 'FileType', 'BufReadPost' }, function(e)
    if size(e.buf) >= 3 then
        vim.schedule(function()
            if api.nvim_buf_is_valid(e.buf) then
                vim.bo[e.buf].syntax = 'OFF'
            end
        end)
    end
end)
on('BufWinEnter', function(e)
    if
        vim.bo[e.buf].buftype ~= ''
        or vim.bo[e.buf].filetype:match('^git')
        or vim.b[e.buf].position_restored
    then
        return
    end
    vim.b[e.buf].position_restored = true
    local pos = api.nvim_buf_get_mark(e.buf, '"')
    if pos[1] > 0 and pos[1] <= api.nvim_buf_line_count(e.buf) and fn.line('.') == 1 then
        api.nvim_win_set_cursor(0, pos)
        vim.cmd('normal! zv')
    end
end)
on('TextYankPost', function()
    vim.highlight.on_yank({ timeout = 150, higroup = 'Visual' })
end)
on({ 'FocusGained', 'TermClose' }, function()
    if fn.getcmdwintype() == '' then
        vim.cmd('silent! checktime')
    end
end)

-- Keep the lock data and downloads separate from any personal profile.
local offline = vim.env.NVIM_STRIPPED_OFFLINE == '1'
local lazydir = data .. '/lazy'
local manager = lazydir .. '/lazy.nvim'
local lazysha = 'bd97f99410c0297f142a22fed82620876ac78a49'
local plugins = {
    { 'EdenEast/nightfox.nvim', commit = '4dacd3f0185a2227bdf3b6c0975a8f0bf87cac9a' },
    { 'nvim-lua/plenary.nvim', commit = '50012918b2fc8357b87cff2a7f7f0446e47da174' },
    { 'nvim-telescope/telescope.nvim', commit = 'd90956833d7c27e73c621a61f20b29fdb7122709' },
    { 'nvim-telescope/telescope-ui-select.nvim', commit = '62ea5e58c7bbe191297b983a9e7e89420f581369' },
    {
        'nvim-telescope/telescope-fzf-native.nvim',
        commit = '8b79ebecc11a0693a60398620a18c13b83eb3153',
        enabled = has('make') and has('cc'),
        build = 'make',
    },
    { 'neovim/nvim-lspconfig', commit = 'e20d77deac40e6e65d036acd60aff474c0f09282' },
    { 'nvim-treesitter/nvim-treesitter', commit = 'c38646edf2bdfac157ca619697ecad9ea87fd469' },
    { 'nvim-treesitter/nvim-treesitter-context', commit = '959265a5d438462dc5d3dde215b915109c3d6fcb' },
    { 'nvim-treesitter/nvim-treesitter-textobjects', commit = '5ebf16f4fe7255550ec924af160b1fc08ba9e681' },
    { 'L3MON4D3/LuaSnip', commit = '500981ff6cefc7343e3959ef0f939bd0bfd49ba9' },
    { 'hrsh7th/nvim-cmp', commit = 'b43bfaf3229d6b39d8baaa567b13c6be0623bf12' },
    { 'hrsh7th/cmp-buffer', commit = 'f83773e2f433a923997c5faad7ea689ec24d1785' },
    { 'hrsh7th/cmp-path', commit = '447c87cdd6e6d6a1d2488b1d43108bfa217f56e1' },
    { 'hrsh7th/cmp-nvim-lsp', commit = '59224771f91b86d1de12570b4070fe4ad7cd1eeb' },
    { 'saadparwaiz1/cmp_luasnip', commit = '21040eeaa2576346157951ee80a3e373dee86a50' },
    { 'nvim-mini/mini.nvim', commit = '296ebbbd3e5ba5e43f5125efe18ad76fe3b632cc' },
    { 'lewis6991/gitsigns.nvim', commit = 'bb808fc7376ed7bac0fbe8f47b83d4bf01738167' },
    { 'folke/which-key.nvim', commit = 'ce741eb559c924d72e3a67d2189ad3771a231414' },
    { 'tpope/vim-fugitive', commit = '96c1009fcf8ce60161cc938d149dd5a66d570756' },
    { 'lukas-reineke/indent-blankline.nvim', commit = '9637670896b68805430e2f72cf5d16be5b97a22a' },
    { 'NMAC427/guess-indent.nvim', commit = 'ba22a3ac41fe8e7f56e4cce15c97ae9f8665278d' },
    { 'folke/todo-comments.nvim', commit = '8febc60a76feefd8203077ef78b6a262ea1a41f9' },
    { 'nvim-neotest/neotest', commit = '10e6763d0794c70917faf45e8d869a1306d5182e' },
    { 'nvim-neotest/neotest-python', commit = '6c06041cfb45f45e276068020baa06c06fe20d5c' },
    { 'alfaix/neotest-gtest', commit = 'fa1f2dbf3b2205e75758ae7e99b081f14e39ccff' },
    { 'HiPhish/nvim-ts-rainbow2', commit = '09214437d00b2e6863f95578d72abe5bca2d0f6b' },
}
if not uv.fs_stat(manager) and not offline and has('git') and jit then
    fn.mkdir(lazydir, 'p', 448)
    local tmp = manager .. '.' .. fn.getpid()
    fn.system({
        'git',
        'clone',
        '--filter=blob:none',
        '--no-checkout',
        'https://github.com/folke/lazy.nvim.git',
        tmp,
    })
    if vim.v.shell_error == 0 then
        fn.system({ 'git', '-C', tmp, 'checkout', '--detach', lazysha })
        if vim.v.shell_error == 0 then
            uv.fs_rename(tmp, manager)
        end
    end
    if uv.fs_stat(tmp) then
        fn.delete(tmp, 'rf')
    end
end
vim.opt.rtp:prepend(manager)
local lazy = optional('lazy')
if lazy and jit then
    local ok, err = pcall(lazy.setup, plugins, {
        root = lazydir,
        lockfile = data .. '/lazy-lock.json',
        local_spec = false,
        defaults = { lazy = false },
        checker = { enabled = false },
        change_detection = { enabled = false },
        rocks = { enabled = false },
        install = { missing = not offline },
        performance = { rtp = { disabled_plugins = {} } },
    })
    if not ok then
        warn(err)
    end
else
    warn('Core editing only. Check LuaJIT, Git and GitHub access, then restart.')
end

vim.o.termguicolors = true
vim.o.guicursor = 'n-v-c:block,i-ci-ve:ver25,r-cr-o:hor20,a:blinkon0'
if optional('nightfox') then
    require('nightfox').setup({
        options = { transparent = false, styles = { comments = 'NONE' } },
    })
    vim.api.nvim_create_autocmd('ColorScheme', {
        pattern = 'carbonfox',
        group = vim.api.nvim_create_augroup('workstation-carbonfox', { clear = true }),
        callback = function()
            local groups = {
                Normal = { bg = '#161616', fg = '#f2f4f8' },
                NormalNC = { bg = '#161616', fg = '#dfe3e8' },
                NormalFloat = { fg = '#f2f4f8', bg = '#1e1e1e' },
                FloatBorder = { fg = '#78a9ff', bg = '#1e1e1e' },
                CursorLine = { bg = '#22262c' },
                CursorLineNr = { fg = '#78a9ff', bold = true },
                Visual = { bg = '#334665' },
                WinSeparator = { fg = '#525252' },
                TabLine = { bg = '#282828', fg = '#b6bcc6' },
                TabLineFill = { bg = '#161616' },
                TabLineSel = { bg = '#78a9ff', fg = '#161616', bold = true },
                TreesitterContext = { bg = '#242830' },
                PmenuSel = { bg = '#334665', fg = '#f2f4f8' },
                TelescopeNormal = { link = 'NormalFloat' },
                TelescopeBorder = { link = 'FloatBorder' },
            }
            for group, style in pairs(groups) do
                vim.api.nvim_set_hl(0, group, style)
            end
        end,
    })
    vim.cmd.colorscheme('carbonfox')
end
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

-- Plain-text Carbonfox status and tab labels, no font dependency.
local function hl(name, fg, bg)
    api.nvim_set_hl(0, name, { fg = fg, bg = bg })
end
hl('ColorColumn', nil, '#282828')
hl('IndentBlanklineChar', '#393939')
hl('IndentBlanklineContextChar', '#78a9ff')
local rainbow = {}
for n, c in ipairs({ '#95acce', '#bf98ca', '#8bbdb6', '#c8ab76', '#b88995' }) do
    rainbow[n] = 'WorkRainbow' .. n
    hl(rainbow[n], c)
end
local labels = {
    n = 'NORMAL',
    i = 'INSERT',
    v = 'VISUAL',
    V = 'VISUAL',
    ['\22'] = 'VISUAL',
    R = 'REPLACE',
    c = 'COMMAND',
    t = 'TERMINAL',
}
for k, c in pairs({
    NORMAL = '#78a9ff',
    INSERT = '#42be65',
    VISUAL = '#be95ff',
    REPLACE = '#ff7eb6',
    COMMAND = '#f1c21b',
    TERMINAL = '#3ddbd9',
}) do
    hl('Work' .. k, '#161616', c)
end
local function escaped(s)
    return (s:gsub('%%', '%%%%'))
end
function _G.WorkStatus()
    local width = vim.o.columns
    local mode = labels[fn.mode():sub(1, 1)] or 'NORMAL'
    local git = vim.b.gitsigns_status_dict or {}
    local left = '%#Work' .. mode .. '# ' .. mode .. ' %* '
    if size() > 0 then
        left = left .. 'LARGE FILE '
    end
    if width >= 100 and git.head then
        left = left .. escaped('git: ' .. git.head .. ' ' .. (vim.b.gitsigns_status or '')) .. ' '
    end
    local right = ''
    if width >= 78 then
        right = (vim.b.work_diagnostics or '')
            .. ' %y '
            .. (vim.bo.expandtab and 'SPC:' or 'TAB:')
            .. vim.bo.shiftwidth
    end
    return left .. (width < 90 and '%t' or '%f') .. '%m%r%=' .. right .. '  %l:%v  %p%% '
end
vim.o.showmode = false
vim.o.statusline = '%!v:lua.WorkStatus()'

-- Core navigation. Leave Ctrl+[ and the original Escape mappings intact.
map('n', '<Esc>', '<cmd>nohlsearch<CR>', 'Clear search')
vim.keymap.set({ 'n', 'i', 'v', 'o' }, '<M-j>', '<Esc>', { remap = true, desc = 'Escape' })
map('c', '<M-j>', '<C-c>', 'Cancel command')
for _, k in ipairs({ '<Esc><Esc>', '<M-Esc>', '<M-j>' }) do
    map('t', k, '<C-\\><C-n>', 'Leave terminal input')
end
for k, v in pairs({ ['<C-d>'] = '<C-d>zz', ['<C-u>'] = '<C-u>zz', n = 'nzzzv', N = 'Nzzzv' }) do
    map('n', k, v, 'Center view')
end
for _, key in ipairs({ 'h', 'j', 'k', 'l' }) do
    map('n', '<C-' .. key .. '>', '<C-w>' .. key, 'Focus split')
    leader('w' .. key, '<C-w>' .. key, 'Focus split ' .. key)
end
for k, v in pairs({
    Left = 'vertical resize -5',
    Right = 'vertical resize +5',
    Up = 'resize +3',
    Down = 'resize -3',
}) do
    map('n', '<C-' .. k .. '>', '<cmd>' .. v .. '<CR>', v)
end
for k, v in pairs({ J = ":m '>+1<CR>gv=gv", K = ":m '<-2<CR>gv=gv", ['<'] = '<gv', ['>'] = '>gv', p = '"_dP' }) do
    map('x', k, v, 'Edit selection')
end
leader('D', '"_d', 'Delete without yanking', nil, { 'n', 'x' })
leader('j', 'mzJ\96z', 'Join lines')
leader(';', ':', 'Command line')
leader('<CR>', 'o<Esc>k', 'Blank line below')
local reg = fn.has('clipboard') == 1 and '+' or '"'
leader('y', '"' .. reg .. 'y', 'Yank', nil, { 'n', 'x' })
for k, cmd in pairs({
    wv = 'vsplit',
    ws = 'split',
    wq = 'close',
    wt = 'tabnew',
    wo = 'only',
    bn = 'bnext',
    bp = 'bprevious',
    bs = 'update',
    bS = 'wall',
    bb = 'buffer #',
    ['w>'] = 'vertical resize +5',
    ['w<'] = 'vertical resize -5',
    ['w+'] = 'resize +3',
    ['w-'] = 'resize -3',
}) do
    leader(k, '<cmd>' .. cmd .. '<CR>', cmd)
end
for _, k in ipairs({ 'H', 'J', 'K', 'L', 'r', 'w', '=' }) do
    leader('w' .. k, '<C-w>' .. k, 'Window ' .. k)
end
leader('wm', function()
    if vim.t.restore then
        vim.cmd(vim.t.restore)
        vim.t.restore = nil
    else
        vim.t.restore = fn.winrestcmd()
        vim.cmd('wincmd _')
        vim.cmd('wincmd |')
    end
end, 'Maximize or restore')
leader('bl', function()
    if
        not vim.bo.modified
        or fn.confirm('Discard changes and reload from disk?', '&Reload\n&Cancel', 2) == 1
    then
        vim.cmd('edit!')
    end
end, 'Reload file from disk')
leader('bd', function()
    if vim.bo.modified then
        return warn('Save with Space b s before closing')
    end
    local remover = optional('mini.bufremove')
    if remover then
        remover.delete(0, false)
    else
        vim.cmd('bdelete')
    end
end, 'Close buffer')
leader('bo', function()
    local cur = api.nvim_get_current_buf()
    for _, b in ipairs(api.nvim_list_bufs()) do
        if b ~= cur and vim.bo[b].buflisted and not vim.bo[b].modified and vim.bo[b].buftype == '' then
            pcall(api.nvim_buf_delete, b, {})
        end
    end
end, 'Close other unchanged buffers')
leader('bY', function()
    local text = table.concat(api.nvim_buf_get_lines(0, 0, -1, false), '\n')
        .. (vim.bo.endofline and '\n' or '')
    fn.setreg(reg, text, 'v')
end, 'Yank entire buffer')
leader('bP', function()
    local text = fn.getreg(reg)
    if
        text == ''
        or not vim.bo.modifiable
        or fn.confirm('Replace the entire buffer from the paste register?', '&Replace\n&Cancel', 2) ~= 1
    then
        return
    end
    local lines = vim.split(text, '\n', { plain = true })
    local eol = lines[#lines] == ''
    if eol then
        table.remove(lines)
    end
    api.nvim_buf_set_lines(0, 0, -1, false, lines)
    vim.bo.endofline = eol
end, 'Replace buffer with confirmation')
leader('bR', function()
    local old = fn.expand('%:p')
    if vim.bo.modified or fn.filereadable(old) == 0 then
        return warn('Save this file first')
    end
    local new = fn.input('Rename to: ', old, 'file')
    if new == '' or new == old then
        return
    end
    new = fn.fnamemodify(new, ':p')
    if uv.fs_lstat(new) or fn.bufexists(new) == 1 then
        return warn('Destination exists')
    end
    if fn.confirm('Rename file to ' .. new .. '?', '&Rename\n&Cancel', 2) ~= 1 then
        return
    end
    local ok, err = uv.fs_rename(old, new)
    if not ok then
        return warn(err)
    end
    if not pcall(api.nvim_buf_set_name, 0, new) then
        uv.fs_rename(new, old)
        warn('Rename failed')
    end
end, 'Rename file')
local function explore()
    vim.cmd('Lexplore')
end
leader('e', explore, 'Toggle netrw')
leader('be', explore, 'Explore files')
leader('E', function()
    vim.cmd('Lexplore ' .. fn.fnameescape(directory()))
end, 'Explore current directory')
on('FileType', function(e)
    vim.wo.number = false
    vim.wo.relativenumber = false
    map('n', 'q', '<cmd>close<CR>', 'Close explorer', e.buf)
end, 'netrw')

-- A hidden terminal keeps its job. Reopening it never starts a second shell.
local last
local function terminal(style, buf)
    local cwd = project()
    if style == 'float' then
        local w, h =
            math.max(1, math.floor(vim.o.columns * 0.84)), math.max(1, math.floor(vim.o.lines * 0.72))
        api.nvim_open_win(buf or api.nvim_create_buf(false, true), true, {
            relative = 'editor',
            width = w,
            height = h,
            row = math.floor((vim.o.lines - h) / 2) - 1,
            col = math.floor((vim.o.columns - w) / 2),
            border = 'rounded',
            style = 'minimal',
        })
    else
        vim.cmd(style == 'vertical' and 'botright vsplit' or 'botright 14split')
        if buf then
            api.nvim_win_set_buf(0, buf)
        else
            vim.cmd('enew')
        end
    end
    local b = api.nvim_get_current_buf()
    if not buf then
        local id = fn.termopen({ '/bin/bash', '-i' }, { cwd = cwd })
        if id <= 0 then
            return warn('Bash could not start')
        end
        vim.b.work_shell = id
    end
    vim.bo.bufhidden = 'hide'
    vim.wo.number = false
    vim.wo.relativenumber = false
    last = { buf = b, style = style }
    vim.cmd('startinsert')
end
for k, style in pairs({ h = 'horizontal', v = 'vertical', f = 'float' }) do
    local kind = style
    leader('T' .. k, function()
        terminal(kind)
    end, 'Bash · ' .. kind)
end
leader('Tt', function()
    if
        not last
        or not api.nvim_buf_is_valid(last.buf)
        or fn.jobwait({ vim.b[last.buf].work_shell or -1 }, 0)[1] ~= -1
    then
        return terminal('horizontal')
    end
    local win = fn.bufwinid(last.buf)
    if win < 0 then
        terminal(last.style, last.buf)
    elseif fn.winnr('$') == 1 and api.nvim_win_get_config(win).relative == '' then
        vim.cmd('enew')
    else
        api.nvim_win_close(win, false)
    end
end, 'Toggle last Bash terminal')

-- Treesitter 0.8 API. A compiler is optional. :WorkParsers retries installation.
local ts = optional('nvim-treesitter.configs')
local languages = {
    'c',
    'cpp',
    'python',
    'bash',
    'cmake',
    'make',
    'lua',
    'vim',
    'markdown',
    'markdown_inline',
    'json',
    'yaml',
    'toml',
    'javascript',
    'typescript',
    'tsx',
    'html',
    'css',
    'proto',
    'diff',
    'regex',
    'query',
}
local function full(_, b)
    return size(b) > 0
end
local function heavy(_, b)
    return size(b) >= 2
end
if ts then
    local objs = {
        af = '@function.outer',
        ['if'] = '@function.inner',
        ac = '@class.outer',
        ic = '@class.inner',
        aa = '@parameter.outer',
        ia = '@parameter.inner',
        ai = '@conditional.outer',
        ii = '@conditional.inner',
        al = '@loop.outer',
        il = '@loop.inner',
    }
    local function motions(prefix)
        local out = {}
        for k, v in pairs({ f = 'function', C = 'class', a = 'parameter', l = 'loop' }) do
            out[prefix .. k] = '@' .. v .. '.outer'
        end
        return out
    end
    local function install()
        if offline or not has('cc') then
            return warn('Parser installation needs online mode and a C/C++ compiler')
        end
        local missing = {}
        for _, lang in ipairs(languages) do
            if #api.nvim_get_runtime_file('parser/' .. lang .. '.so', false) == 0 then
                table.insert(missing, lang)
            end
        end
        if #missing > 0 then
            vim.cmd('TSInstall ' .. table.concat(missing, ' '))
        end
    end
    api.nvim_create_user_command('WorkParsers', install, {})
    ts.setup({
        ensure_installed = (not offline and has('cc') and has('c++')) and languages or {},
        highlight = { enable = true, disable = heavy },
        indent = {
            enable = true,
            disable = function(lang, b)
                return full(lang, b)
                    or not vim.tbl_contains({ 'lua', 'json', 'javascript', 'typescript' }, lang)
            end,
        },
        incremental_selection = {
            enable = true,
            disable = heavy,
            keymaps = {
                init_selection = '<leader>v',
                node_incremental = '<CR>',
                node_decremental = '<BS>',
                scope_incremental = false,
            },
        },
        rainbow = { enable = true, disable = full, hlgroups = rainbow },
        textobjects = {
            select = { enable = true, disable = heavy, lookahead = true, keymaps = objs },
            move = {
                enable = true,
                disable = heavy,
                set_jumps = true,
                goto_next_start = motions(']'),
                goto_previous_start = motions('['),
                goto_next_end = { [']F'] = '@function.outer' },
                goto_previous_end = { ['[F'] = '@function.outer' },
            },
            swap = {
                enable = true,
                disable = heavy,
                swap_next = { ['<leader>m>'] = '@parameter.inner' },
                swap_previous = { ['<leader>m<'] = '@parameter.inner' },
            },
        },
    })
    on('FileType', function(e)
        if size(e.buf) == 0 and require('nvim-treesitter.parsers').has_parser() then
            vim.wo.foldmethod = 'expr'
            vim.wo.foldexpr = 'nvim_treesitter#foldexpr()'
            vim.wo.foldlevel = 99
        end
    end)
end
local context = optional('treesitter-context')
if context then
    local enabled = true
    local active = true
    local function refresh()
        if vim.bo.buftype ~= '' then
            return
        end
        local want = enabled and size() == 0
        if want ~= active then
            if want then
                context.enable()
            else
                context.disable()
            end
            active = want
        end
    end
    context.setup({ max_lines = 3, min_window_height = 12, multiline_threshold = 3 })
    on('BufEnter', refresh)
    leader('tx', function()
        enabled = not enabled
        refresh()
    end, 'Toggle code context')
end
setup('guess-indent')
setup('mini.comment')
setup('mini.surround')
setup('mini.ai', { n_lines = 300 })
setup('todo-comments', { signs = false })
setup('indent_blankline', {
    char = '│',
    show_current_context = true,
    show_current_context_start = false,
    buftype_exclude = { 'terminal', 'nofile', 'quickfix', 'prompt' },
    filetype_exclude = { 'help', 'netrw', 'TelescopePrompt' },
})
local function toggle_option(k, opt)
    local name = opt
    leader('t' .. k, function()
        vim.wo[name] = not vim.wo[name]
    end, 'Toggle ' .. name)
end
for k, v in pairs({ n = 'number', r = 'relativenumber', s = 'spell', W = 'wrap', l = 'list' }) do
    toggle_option(k, v)
end
leader('tC', function()
    vim.wo.colorcolumn = vim.wo.colorcolumn == '' and '120' or ''
end, 'Toggle column guide')
local function command(key, cmd, desc)
    local exists = function()
        return fn.exists(':' .. cmd:match('^%S+')) == 2
    end
    leader(key, function()
        if exists() then
            vim.cmd(cmd)
        else
            warn('Unavailable: ' .. cmd)
        end
    end, desc, exists)
end

command('ti', 'IndentBlanklineToggle', 'Toggle indent guides')
command('tR', 'TSBufToggle rainbow', 'Toggle rainbow delimiters')
leader('tc', function()
    local hi = optional('mini.hipatterns')
    if hi then
        hi.toggle(0, { highlighters = { hex = hi.gen_highlighter.hex_color() } })
    end
end, 'Toggle hex colors')
leader('tm', function()
    if vim.bo.filetype ~= 'markdown' then
        return warn('Open a Markdown file')
    end
    vim.wo.conceallevel = vim.wo.conceallevel == 0 and 2 or 0
end, 'Toggle Markdown concealment')

-- Telescope and project navigation.
local telescope = optional('telescope')
local builtin = optional('telescope.builtin')
local ignore = {
    '^%.git/',
    '/%.git/',
    '%.o$',
    '%.a$',
    '%.so$',
    '%.so%.',
    '%.pyc$',
    '%.class$',
    '%.swp$',
    '~$',
    '%.obj$',
    '%.dll$',
    '%.exe$',
}
for _, d in ipairs({
    'build',
    'cmake%-build%-[^/]*',
    'CMakeFiles',
    'node_modules',
    'target',
    'out',
    '%.venv',
    '__pycache__',
    '%.cache',
}) do
    table.insert(ignore, '^' .. d .. '/')
    table.insert(ignore, '/' .. d .. '/')
end
if telescope and builtin then
    local a = require('telescope.actions')
    local send = a.smart_send_to_qflist + a.open_qflist
    local preview = require('telescope.previewers').buffer_previewer_maker
    telescope.setup({
        defaults = {
            layout_strategy = 'flex',
            layout_config = {
                width = 0.9,
                height = 0.85,
                prompt_position = 'top',
                flex = { flip_columns = 95, flip_lines = 26 },
                horizontal = { preview_width = 0.52 },
                vertical = { preview_cutoff = 26 },
            },
            sorting_strategy = 'ascending',
            path_display = { 'smart' },
            file_ignore_patterns = ignore,
            prompt_prefix = '> ',
            selection_caret = '> ',
            buffer_previewer_maker = function(path, b, opts)
                local stat = uv.fs_stat(path)
                if stat and stat.size > 1048576 then
                    api.nvim_buf_set_lines(b, 0, -1, false, { 'Large file. Open to view.' })
                    return
                end
                preview(path, b, opts)
            end,
            mappings = {
                i = {
                    ['<C-q>'] = send,
                    ['<M-j>'] = function()
                        vim.cmd('stopinsert')
                    end,
                },
                n = { ['<C-q>'] = send, ['<M-j>'] = a.close },
            },
        },
        pickers = { buffers = { sort_mru = true, previewer = false } },
        extensions = { ['ui-select'] = { require('telescope.themes').get_dropdown() } },
    })
    pcall(telescope.load_extension, 'fzf')
    pcall(telescope.load_extension, 'ui-select')
end
local function pick(method, opts)
    if not builtin or not builtin[method] then
        return warn('Telescope picker unavailable: ' .. method)
    end
    builtin[method](opts or {})
end
local function picker(key, method, opts, desc)
    leader(key, function()
        pick(method, opts and opts() or nil)
    end, desc or method:gsub('_', ' '))
end
local function rootopts()
    return { cwd = project() }
end
local function here()
    return { cwd = directory() }
end
for k, v in pairs({
    sh = 'help_tags',
    sk = 'keymaps',
    ss = 'builtin',
    sd = 'diagnostics',
    sr = 'resume',
    ['s.'] = 'oldfiles',
    sc = 'commands',
    ['<leader>'] = 'buffers',
    ['/'] = 'current_buffer_fuzzy_find',
    rr = 'registers',
}) do
    picker(k, v)
end
picker('sf', 'find_files', rootopts, 'Find project files')
picker('sF', 'find_files', function()
    return { cwd = project(), hidden = true }
end, 'Find including hidden files')
picker('sg', 'live_grep', rootopts, 'Search project text')
picker('sG', 'live_grep', function()
    return {
        cwd = project(),
        file_ignore_patterns = {},
        additional_args = {
            '--hidden',
            '--no-ignore',
            '-g',
            '!.git',
        },
    }
end, 'Search ignored files too')
picker('s/', 'live_grep', function()
    return { grep_open_files = true }
end, 'Search open buffers')
picker('sn', 'find_files', function()
    return { cwd = fn.stdpath('config'), follow = true }
end, 'Find editor configuration')
picker('slf', 'find_files', here, 'Find files here')
picker('slg', 'live_grep', here, 'Search text here')
for _, k in ipairs({ 'sw', 'slw' }) do
    local scope = k == 'sw' and rootopts or here
    leader(k, function()
        pick('grep_string', scope())
    end, 'Search word or selection ' .. k, nil, { 'n', 'x' })
end
local function files(pattern)
    if not has('fd') then
        return warn('Filtered pickers require fd')
    end
    local cmd = { 'fd', '--type', 'f', '--color', 'never', '--ignore-case', '--full-path', pattern }
    pick('find_files', { cwd = project(), find_command = cmd })
end
local filters = {
    H = '\\.(h|hh|hpp|hxx|inl)$',
    C = '\\.(c|cc|cpp|cxx)$',
    T = '(?:^|/)(?:tests?|specs?)/|(?:test|spec)[^/]*$',
    B = 'CMakeLists\\.txt|Makefile|\\.cmake$|\\.mk$',
    P = '\\.proto$',
    D = '\\.(md|rst|txt|adoc)$',
    j = '\\.(json|ya?ml|toml|xml)$',
    y = '\\.py$',
    S = '\\.(sh|bash|zsh)$',
}
local titles = {
    H = 'headers',
    C = 'C/C++ sources',
    T = 'tests',
    B = 'build files',
    P = 'Protobuf',
    D = 'documentation',
    j = 'configuration',
    y = 'Python',
    S = 'shell scripts',
}
for k, pattern in pairs(filters) do
    local regex = pattern
    leader('s' .. k, function()
        files(regex)
    end, 'Find ' .. titles[k])
end
command('st', 'TodoTelescope', 'Search TODO comments')
local function counterpart(how)
    local name = fn.expand('%:t:r')
    local function open(path)
        vim.cmd(how .. ' ' .. fn.fnameescape(path))
    end
    local function fallback()
        local matches = {}
        local headers = vim.tbl_contains({ 'h', 'hpp', 'hh', 'hxx', 'inl' }, fn.expand('%:e'))
        for _, ext in ipairs(headers and { 'cpp', 'cxx', 'cc', 'c' } or { 'hpp', 'h', 'hh', 'hxx', 'inl' }) do
            local path = directory() .. '/' .. name .. '.' .. ext
            if fn.filereadable(path) == 1 then
                return open(path)
            end
        end
        if not has('fd') then
            return warn('Install fd for cross-directory searches')
        end
        for _, p in ipairs(fn.systemlist({ 'fd', '-t', 'f', '-a', '-F', name .. '.', project() })) do
            if
                fn.fnamemodify(p, ':t:r') == name
                and vim.tbl_contains(
                    headers and { 'cpp', 'cxx', 'cc', 'c' } or { 'hpp', 'h', 'hh', 'hxx', 'inl' },
                    fn.fnamemodify(p, ':e')
                )
            then
                table.insert(matches, p)
            end
        end
        if #matches == 1 then
            open(matches[1])
        elseif #matches == 0 then
            warn('No matching counterpart')
        else
            vim.ui.select(matches, { prompt = 'Open counterpart' }, function(p)
                if p then
                    open(p)
                end
            end)
        end
    end
    for _, client in pairs(vim.lsp.buf_get_clients(0)) do
        if client.name == 'clangd' then
            local b = api.nvim_get_current_buf()
            client.request(
                'textDocument/switchSourceHeader',
                vim.lsp.util.make_text_document_params(),
                function(_, uri)
                    if api.nvim_get_current_buf() ~= b then
                        return
                    end
                    if uri and uri ~= '' then
                        open(vim.uri_to_fname(uri))
                    else
                        fallback()
                    end
                end,
                b
            )
            return
        end
    end
    fallback()
end
for k, mode in pairs({ aa = 'edit', av = 'vsplit', as = 'split', ch = 'edit' }) do
    local how = mode
    leader(k, function()
        counterpart(how)
    end, 'C++ counterpart · ' .. how)
end
leader('at', function()
    pick('find_files', { cwd = project(), default_text = fn.expand('%:t:r'):gsub('[Tt]est$', '') .. ' test' })
end, 'Find corresponding test')

-- Four persistent quick slots per project. Store paths as data, never as code.
local function marks()
    local path = data .. '/' .. fn.sha256(project()) .. '.json'
    local ok, t = pcall(function()
        return fn.json_decode(fn.readfile(path)[1])
    end)
    return (ok and type(t) == 'table') and t or {}, path
end
leader('am', function()
    local m, file = marks()
    local p = fn.expand('%:p')
    if vim.bo.buftype ~= '' or p == '' then
        return
    end
    local i = fn.index(m, p)
    if i >= 0 then
        table.remove(m, i + 1)
        print('Removed bookmark')
    else
        table.insert(m, p)
        print('Bookmark ' .. #m)
    end
    fn.writefile({ fn.json_encode(m) }, file)
end, 'Toggle file bookmark')
leader('al', function()
    local m = marks()
    if #m == 0 then
        return warn('No project bookmarks. Use Space a m')
    end
    vim.ui.select(m, { prompt = 'Project bookmarks' }, function(p)
        if p then
            vim.cmd('edit ' .. fn.fnameescape(p))
        end
    end)
end, 'Browse project bookmarks')
for i = 1, 4 do
    local slot = i
    leader(tostring(i), function()
        local p = marks()[slot]
        if p and fn.filereadable(p) == 1 then
            vim.cmd('edit ' .. fn.fnameescape(p))
        else
            warn('No readable bookmark in slot ' .. slot)
        end
    end, 'Bookmark ' .. i)
end
if optional('luasnip') then
    do
        local ls = require('luasnip')
        local s, i = ls.snippet, ls.insert_node
        local fmt = require('luasnip.extras.fmt').fmt
        local rep = require('luasnip.extras').rep
        ls.add_snippets('cpp', {
            s('inc', fmt('#include {}', { i(1, '<vector>') })),
            s(
                'class',
                fmt(
                    [[
class {} {{
public:
    {}() = default;
    {}
}};]],
                    { i(1, 'Example'), rep(1), i(0) }
                )
            ),
            s('struct', fmt('struct {} {{\n    {}\n}};', { i(1, 'Record'), i(0) })),
            s('ns', fmt('namespace {} {{\n{}\n}} // namespace {}', { i(1, 'example'), i(0), rep(1) })),
            s(
                'forr',
                fmt(
                    'for ({} {} : {}) {{\n    {}\n}}',
                    { i(1, 'const auto&'), i(2, 'item'), i(3, 'items'), i(0) }
                )
            ),
            s('lambda', fmt('[{}]({}) {{\n    {}\n}}', { i(1), i(2), i(0) })),
            s('tmpl', fmt('template <typename {}>\n{}', { i(1, 'T'), i(0) })),
            s('test', fmt('TEST({}, {}) {{\n    {}\n}}', { i(1, 'Suite'), i(2, 'Behavior'), i(0) })),
            s('testf', fmt('TEST_F({}, {}) {{\n    {}\n}}', { i(1, 'Fixture'), i(2, 'Behavior'), i(0) })),
            s(
                'guard',
                fmt(
                    [[
#ifndef {}
#define {}

{}

#endif // {}]],
                    { i(1, 'EXAMPLE_HPP'), rep(1), i(0), rep(1) }
                )
            ),
        })
    end
end

-- Completion: Enter stays a newline. Show documentation only on demand.
local cmp, ls = optional('cmp'), optional('luasnip')
if cmp and ls then
    local function jump(direction)
        return cmp.mapping(function(fallback)
            if ls.jumpable(direction) then
                ls.jump(direction)
            else
                fallback()
            end
        end, { 'i', 's' })
    end
    local docwin
    local function close_doc()
        if docwin and api.nvim_win_is_valid(docwin) then
            api.nvim_win_close(docwin, true)
        end
        docwin = nil
    end
    local function scroll(amount)
        return cmp.mapping(function(fallback)
            if not docwin or not api.nvim_win_is_valid(docwin) then
                return fallback()
            end
            api.nvim_win_call(docwin, function()
                vim.cmd('normal! ' .. math.abs(amount) .. string.char(amount > 0 and 5 or 25))
            end)
        end, { 'i' })
    end
    cmp.event:on('menu_closed', close_doc)
    local function complete()
        if docwin and api.nvim_win_is_valid(docwin) then
            return close_doc()
        end
        if not cmp.visible() then
            return cmp.complete()
        end
        local item = cmp.get_selected_entry()
        if not item then
            return cmp.select_next_item({ behavior = cmp.SelectBehavior.Select })
        end
        item:resolve(function()
            vim.schedule(function()
                if cmp.get_selected_entry() ~= item then
                    return
                end
                local doc = item:get_documentation()
                if doc and #doc > 0 then
                    local _, w = vim.lsp.util.open_floating_preview(
                        doc,
                        'markdown',
                        { border = 'rounded', focusable = false, max_height = 12 }
                    )
                    docwin = w
                end
            end)
        end)
    end
    cmp.setup({
        enabled = function()
            return size() < 2
                and vim.bo.buftype == ''
                and fn.reg_recording() == ''
                and fn.reg_executing() == ''
        end,
        preselect = cmp.PreselectMode.None,
        completion = { completeopt = 'menu,menuone,noselect' },
        confirmation = {
            get_commit_characters = function()
                return {}
            end,
        },
        snippet = {
            expand = function(args)
                ls.lsp_expand(args.body)
            end,
        },
        window = { completion = cmp.config.window.bordered(), documentation = false },
        mapping = {
            ['<C-Space>'] = cmp.mapping(complete, { 'i' }),
            ['<C-y>'] = cmp.mapping.confirm({ select = false }),
            ['<C-e>'] = cmp.mapping.abort(),
            ['<C-n>'] = cmp.mapping.select_next_item(),
            ['<C-p>'] = cmp.mapping.select_prev_item(),
            ['<C-k>'] = cmp.mapping(vim.lsp.buf.signature_help, { 'i' }),
            ['<C-d>'] = scroll(4),
            ['<C-u>'] = scroll(-4),
            ['<Tab>'] = jump(1),
            ['<S-Tab>'] = jump(-1),
        },
        sources = {
            { name = 'nvim_lsp', keyword_length = 1 },
            { name = 'luasnip' },
            { name = 'path' },
            {
                name = 'buffer',
                keyword_length = 3,
                option = {
                    get_bufnrs = function()
                        local bs = {}
                        for _, b in ipairs(api.nvim_list_bufs()) do
                            if
                                api.nvim_buf_is_loaded(b)
                                and vim.bo[b].buflisted
                                and vim.bo[b].buftype == ''
                                and size(b) == 0
                            then
                                table.insert(bs, b)
                            end
                        end
                        return bs
                    end,
                },
            },
        },
    })
end

-- LSP and diagnostics. Do not install language servers or run a build.
local diag = vim.diagnostic
local sev = diag.severity
diag.config({
    severity_sort = true,
    update_in_insert = false,
    underline = true,
    signs = true,
    virtual_text = {
        severity = { min = sev.WARN },
        prefix = '|',
        format = function(d)
            return d.message:match('[^\n]+')
        end,
    },
    float = { border = 'rounded', source = 'always' },
})
for k, c in pairs({ Error = '#ee5396', Warn = '#f1c21b', Info = '#78a9ff', Hint = '#3ddbd9' }) do
    hl('Diagnostic' .. k, c)
    fn.sign_define('DiagnosticSign' .. k, { text = k:sub(1, 1), texthl = 'Diagnostic' .. k })
end
on('DiagnosticChanged', function(e)
    vim.b[e.buf].work_diagnostics = ('E:%d W:%d'):format(
        #diag.get(e.buf, { severity = sev.ERROR }),
        #diag.get(e.buf, { severity = sev.WARN })
    )
end)
local function attached()
    return next(vim.lsp.buf_get_clients(0)) ~= nil
end
local function database(root)
    local override = vim.env.NVIM_COMPILE_COMMANDS_DIR
    if override and override ~= '' then
        return fn.fnamemodify(override, ':p')
    end
    for _, d in ipairs({ '', '/build', '/build-debug', '/build-release', '/out/build' }) do
        if fn.filereadable(root .. d .. '/compile_commands.json') == 1 then
            return root .. d
        end
    end
end
local function preview()
    local params = vim.lsp.util.make_position_params()
    vim.lsp.buf_request(0, 'textDocument/definition', params, function(_, res)
        if res and (res.uri or res[1]) then
            vim.lsp.util.preview_location(res.uri and res or res[1], { border = 'rounded' })
        end
    end)
end
local function on_attach(client, b)
    local function bind(k, f, d)
        map('n', k, f, d, b)
    end
    local l = vim.lsp.buf
    for k, m in pairs({
        gd = 'definitions',
        grd = 'definitions',
        grr = 'references',
        gri = 'implementations',
        grt = 'type_definitions',
        gO = 'document_symbols',
        gW = 'dynamic_workspace_symbols',
    }) do
        local method = m
        local act = builtin and builtin['lsp_' .. method]
            or l[({
                definitions = 'definition',
                implementations = 'implementation',
                type_definitions = 'type_definition',
                document_symbols = 'document_symbol',
                dynamic_workspace_symbols = 'workspace_symbol',
            })[method] or method]
        if act then
            bind(k, act, method)
        end
    end
    bind('K', l.hover, 'Hover')
    bind('grn', l.rename, 'Rename')
    bind('gD', l.declaration, 'Declaration')
    bind('grD', l.declaration, 'Declaration')
    map({ 'n', 'x' }, 'gra', l.code_action, 'Code actions', b)
    if client.server_capabilities.documentHighlightProvider then
        local a = api.nvim_create_augroup('WorkRefs' .. b, { clear = true })
        api.nvim_create_autocmd(
            { 'CursorHold', 'CursorHoldI' },
            { group = a, buffer = b, callback = l.document_highlight }
        )
        api.nvim_create_autocmd(
            { 'CursorMoved', 'CursorMovedI' },
            { group = a, buffer = b, callback = l.clear_references }
        )
    end
end
local servers = {
    clangd = 'clangd',
    pyright = 'pyright-langserver',
    bashls = 'bash-language-server',
    lua_ls = 'lua-language-server',
    tsserver = 'typescript-language-server',
    cmake = 'cmake-language-server',
    jsonls = 'vscode-json-language-server',
    yamlls = 'yaml-language-server',
    lemminx = 'lemminx',
    marksman = 'marksman',
    html = 'vscode-html-language-server',
    cssls = 'vscode-css-language-server',
    taplo = 'taplo',
    protols = 'protols',
}
local lsp = optional('lspconfig')
if lsp then
    local configs = require('lspconfig.configs')
    if has('protols') then
        configs.protols = {
            default_config = {
                cmd = { 'protols' },
                filetypes = { 'proto' },
                root_dir = function(path)
                    return project(fn.fnamemodify(path, ':h'))
                end,
            },
        }
    end
    local cap = vim.lsp.protocol.make_client_capabilities()
    local source = optional('cmp_nvim_lsp')
    if source then
        cap = vim.tbl_deep_extend('force', cap, source.default_capabilities())
    end
    for name, bin in pairs(servers) do
        if has(bin) then
            local opts = { autostart = false, on_attach = on_attach, capabilities = vim.deepcopy(cap) }
            if name == 'clangd' then
                opts.root_dir = function(path)
                    return project(fn.fnamemodify(path, ':h'))
                end
                opts.on_new_config = function(cfg, root)
                    local dir = database(root)
                    cfg.cmd = {
                        'clangd',
                        '--background-index',
                        '-j=4',
                        '--header-insertion=never',
                        '--completion-style=detailed',
                    }
                    if dir then
                        table.insert(cfg.cmd, '--compile-commands-dir=' .. dir)
                    end
                end
            elseif name == 'lua_ls' then
                opts.settings = { Lua = { diagnostics = { globals = { 'vim' } } } }
            end
            local server = lsp[name]
            server.setup(opts)
            on('FileType', function(e)
                if size(e.buf) < 2 and vim.bo[e.buf].buftype == '' then
                    server.manager.try_add_wrapper(e.buf)
                end
            end, server.document_config.default_config.filetypes)
        end
    end
end
local L = vim.lsp.buf
for key, act in pairs({
    cd = preview,
    cr = L.references,
    ci = L.implementation,
    ct = L.type_definition,
    ck = L.signature_help,
    ca = L.code_action,
    cn = L.rename,
    cI = L.incoming_calls,
    cO = L.outgoing_calls,
}) do
    local label = ({
        cd = 'Preview definition',
        cr = 'References',
        ci = 'Implementations',
        ct = 'Type definition',
        ck = 'Signature help',
        ca = 'Code actions',
        cn = 'Rename symbol',
        cI = 'Incoming calls',
        cO = 'Outgoing calls',
    })[key]
    leader(key, act, label, attached)
end
for k, cmd in pairs({ cs = 'split', cv = 'vsplit' }) do
    local split = cmd
    leader(k, function()
        vim.cmd(split)
        L.definition()
    end, 'Definition in ' .. split, attached)
end
for k, cmd in pairs({ li = 'LspInfo', lr = 'LspRestart', ls = 'LspStart', lx = 'LspStop' }) do
    command(k, cmd, cmd)
end
leader('ll', function()
    vim.cmd('edit ' .. fn.fnameescape(vim.lsp.get_log_path()))
end, 'LSP log')
leader('ld', function()
    print(project())
end, 'Project root')
leader('lc', function()
    print(database(project()) or 'clangd auto discovery')
end, 'Compilation database')
leader('q', function()
    diag.setloclist()
end, 'Window diagnostics')
leader('Q', '<cmd>copen<CR>', 'Project quickfix')
leader('xd', function()
    diag.open_float()
end, 'Diagnostic details')
for k, f in pairs({ xe = { severity = sev.ERROR }, xw = { severity = sev.WARN }, xa = {} }) do
    local filter = f
    leader(k, function()
        diag.setqflist(filter)
    end, 'List ' .. ({ xe = 'errors', xw = 'warnings', xa = 'diagnostics' })[k])
end
leader('xb', function()
    diag.setloclist()
end, 'Buffer diagnostics')
leader('xc', function()
    fn.setqflist({})
end, 'Clear quickfix')
for k, kind in pairs({ xq = 'c', xl = 'l' }) do
    local typ = kind
    leader(k, function()
        local list = typ == 'c' and fn.getqflist({ winid = 0 }) or fn.getloclist(0, { winid = 0 })
        vim.cmd(typ .. (list.winid == 0 and 'open' or 'close'))
    end, 'Toggle ' .. (k == 'xq' and 'quickfix' or 'location list'))
end
for k, nextfn in pairs({ [']'] = diag.goto_next, ['['] = diag.goto_prev }) do
    local go = nextfn
    map('n', k .. 'd', go, 'Diagnostic')
    map('n', k .. 'e', function()
        go({ severity = sev.ERROR })
    end, 'Error')
    map('n', k .. 'q', k == ']' and '<cmd>cnext<CR>' or '<cmd>cprevious<CR>', 'Quickfix entry')
end
leader('td', function()
    vim.b.hide_diag = not vim.b.hide_diag
    if vim.b.hide_diag then
        diag.disable(0)
    else
        diag.enable(0)
    end
end, 'Toggle diagnostics')
-- Manual formatting only. Never run a whole-file filter for a visual range.
leader('f', function()
    local visual = fn.mode():match('[vV]')
    if visual then
        local a, b = fn.line('v'), fn.line('.')
        if a > b then
            a, b = b, a
        end
        vim.cmd('normal! ' .. string.char(27))
        return L.format({ async = true, range = { start = { a, 0 }, ['end'] = { b, #fn.getline(b) } } })
    end
    local ft = vim.bo.filetype
    local cmds = {
        lua = { 'stylua', '-' },
        python = { 'black', '-q', '-' },
        sh = { 'shfmt' },
        javascript = { 'prettier', '--stdin-filepath', fn.expand('%:p') },
        typescript = { 'prettier', '--stdin-filepath', fn.expand('%:p') },
    }
    local cmd = cmds[ft]
    if (ft == 'cpp' or ft == 'c') and not attached() then
        cmd = { 'clang-format', '--assume-filename=' .. fn.expand('%:p') }
    end
    if not cmd or not has(cmd[1]) then
        return L.format({ async = true })
    end
    local result = fn.systemlist(cmd, api.nvim_buf_get_lines(0, 0, -1, false))
    if vim.v.shell_error ~= 0 then
        return warn(table.concat(result, '\n'))
    end
    api.nvim_buf_set_lines(0, 0, -1, false, result)
end, 'Format manually', nil, { 'n', 'x' })

-- Git. Keep pane-local operations in the repository of the current file.
local function in_git()
    return has('git') and parent_with(directory(), { '.git' }) ~= nil
end
local function gitpicker(k, method, label)
    leader('g' .. k, function()
        pick(method, rootopts())
    end, 'Git · ' .. label, in_git)
end
gitpicker('s', 'git_status', 'Status')
gitpicker('b', 'git_branches', 'Branches')
gitpicker('c', 'git_commits', 'Commits')
gitpicker('f', 'git_bcommits', 'File history')
gitpicker('t', 'git_stash', 'Stashes')
for key, cmd in pairs({
    gm = 'Gvdiffsplit!',
    gd = 'Gvdiffsplit',
    gl = 'Git log --oneline --decorate',
    gB = 'Git blame',
    gw = 'Git worktree list',
    gg = 'Git',
}) do
    local action = cmd
    leader(
        key,
        function()
            vim.cmd(action)
        end,
        'Git · ' .. action,
        function()
            return in_git() and fn.exists(':Git') == 2
        end
    )
end
local gs = optional('gitsigns')
if gs then
    setup('gitsigns', {
        signs = {
            add = { text = '+' },
            change = { text = '~' },
            delete = { text = '_' },
            topdelete = { text = '‾' },
            changedelete = { text = '~' },
        },
        max_file_length = 80000,
        on_attach = function(b)
            if size(b) > 0 then
                return false
            end
            for k, act in pairs({ [']c'] = gs.next_hunk, ['[c'] = gs.prev_hunk }) do
                local key, action = k, act
                map('n', key, function()
                    if vim.wo.diff then
                        vim.cmd('normal! ' .. key)
                    else
                        action()
                    end
                end, 'Navigate Git hunks', b)
            end
            map('x', '<leader>hs', function()
                gs.stage_hunk({ fn.line('v'), fn.line('.') })
            end, 'Stage selection', b)
            map('x', '<leader>hr', function()
                gs.reset_hunk({ fn.line('v'), fn.line('.') })
            end, 'Reset selection', b)
            map({ 'o', 'x' }, 'ih', gs.select_hunk, 'Inside hunk', b)
        end,
    })
    for k, name in pairs({
        hs = 'stage_hunk',
        hr = 'reset_hunk',
        hS = 'stage_buffer',
        hR = 'reset_buffer',
        hp = 'preview_hunk',
        hi = 'preview_hunk_inline',
        hd = 'diffthis',
        hq = 'setqflist',
        tb = 'toggle_current_line_blame',
        tw = 'toggle_word_diff',
    }) do
        if gs[name] then
            leader(k, gs[name], 'Git · ' .. name:gsub('_', ' '), in_git)
        end
    end
    leader('hb', function()
        gs.blame_line({ full = true })
    end, 'Git · Blame line', in_git)
    leader('hD', function()
        gs.diffthis('~')
    end, 'Git · Previous commit', in_git)
    leader('hQ', function()
        gs.setqflist('all')
    end, 'Git · All changes', in_git)
end

-- Focused tests only. The work environment owns builds and suite commands.
local nt
-- Neotest uses the existing binary selected in its Google Test adapter.
local function tests()
    if nt then
        return nt
    end
    local plugin = optional('neotest')
    if not plugin then
        return warn('Neotest unavailable')
    end
    local adapters = {}
    local py = optional('neotest-python')
    if py then
        table.insert(
            adapters,
            py({
                runner = 'pytest',
                python = function(root)
                    local python = (root or fn.getcwd()) .. '/.venv/bin/python'
                    return has(python) and python or 'python3'
                end,
            })
        )
    end
    -- The adapter uses the 0.9 name for the same query parser.
    if not vim.treesitter.query.parse then
        vim.treesitter.query.parse = vim.treesitter.parse_query
    end
    -- Older GTest adapters look for these nio functions under util.
    local nio = optional('neotest.async')
    if nio and not nio.util then
        nio.util = { sleep = nio.sleep, scheduler = nio.scheduler }
    end
    local google = optional('neotest-gtest')
    if google then
        table.insert(adapters, google.setup({}))
    end
    if #adapters == 0 then
        return warn('Install the Python or C++ parser first')
    end
    plugin.setup({
        adapters = adapters,
        discovery = { enabled = false },
        status = { signs = false, virtual_text = true },
        output = { open_on_run = false },
        quickfix = { enabled = false },
    })
    nt = plugin
    return nt
end
local function run_test(file)
    if vim.bo.filetype ~= 'cpp' and vim.bo.filetype ~= 'python' then
        return warn('Open a C++ or Python test')
    end
    if
        vim.bo.modified
        and (fn.confirm('Save before testing?', '&Save\n&Cancel', 2) ~= 1 or not pcall(vim.cmd, 'update'))
    then
        return
    end
    local plugin = tests()
    if not plugin then
        return
    end
    if vim.bo.filetype == 'cpp' then
        print('Using an existing Google Test binary. Rebuild externally after edits.')
    end
    plugin.run.run({ file and fn.expand('%:p') or nil, cwd = project() })
end
leader('mn', function()
    run_test(false)
end, 'Test nearest')
leader('ma', function()
    run_test(true)
end, 'Test all in file')
leader('mu', function()
    if tests() then
        nt.summary.toggle()
    end
end, 'Test results tree')
leader('mo', function()
    if tests() then
        nt.output.open({ enter = true })
    end
end, 'Test output')
leader('mX', function()
    if nt then
        nt.run.stop({ interactive = true })
    end
end, 'Stop focused test')
-- Optional shell commands supplied by the user, never read from the repository.
local previous
for k, label in pairs({ mb = 'Build', mr = 'Run', mt = 'Test' }) do
    local var = 'NVIM_WORK_' .. label:upper()
    local function run()
        local cmd = vim.env[var]
        if not cmd or cmd == '' then
            return warn('No command configured in ' .. var)
        end
        local root = project()
        vim.cmd('botright 14new')
        fn.termopen({ '/bin/bash', '-c', cmd }, { cwd = root })
        previous = run
    end
    leader(k, run, label .. ' project', function()
        return (vim.env[var] or '') ~= ''
    end)
end
leader(
    'm.',
    function()
        if previous then
            previous()
        end
    end,
    'Repeat last project action',
    function()
        return previous ~= nil
    end
)
leader(
    'ms',
    function()
        local result = fn.systemlist({ 'shellcheck', '-f', 'gcc', fn.expand('%:p') })
        fn.setqflist({}, ' ', { title = 'ShellCheck', lines = result })
        vim.cmd('cwindow')
    end,
    'Check shell script',
    function()
        return has('shellcheck') and vim.bo.filetype == 'sh'
    end
)
local function file_run(args)
    local lang = vim.bo.filetype
    local exe = ({ python = 'python3', sh = '/bin/bash', lua = 'lua', javascript = 'node' })[lang]
    if not exe or not has(exe) then
        return warn('Use the existing project command for this language')
    end
    if vim.bo.modified then
        return warn('Save changes before running')
    end
    local cmd = fn.shellescape(exe) .. ' ' .. fn.shellescape(fn.expand('%:p'))
    if args then
        cmd = cmd .. ' ' .. fn.input('Bash arguments: ')
    end
    local cwd = project()
    vim.cmd('botright 14new')
    fn.termopen({ '/bin/bash', '-c', cmd }, { cwd = cwd })
end
leader('mf', function()
    file_run(false)
end, 'Run current script')
leader('mF', function()
    file_run(true)
end, 'Run script with arguments')

-- Engineering palette, local documentation and non-mutating health report.
local function health()
    local out = {
        'Workstation health',
        '',
        ('Neovim %s.%s.%s'):format(vim.version().major, vim.version().minor, vim.version().patch),
        'LuaJIT: ' .. (jit and jit.version or 'missing'),
        'Clipboard: ' .. (reg == '+' and 'system' or 'internal'),
        'Nerd Fonts: off',
        'Project: ' .. project(),
        'Compile commands: ' .. (database(project()) or 'auto discovery'),
        'Buffer size tier: ' .. size(),
        '',
        'Attached language servers',
    }
    local clients = vim.lsp.buf_get_clients(0)
    if not next(clients) then
        table.insert(out, '  None')
    end
    for _, c in pairs(clients) do
        table.insert(out, '  ' .. c.name)
    end
    table.insert(out, '')
    table.insert(out, 'Executables')
    local bins = {
        'git',
        'rg',
        'fd',
        'cc',
        'c++',
        'make',
        'shellcheck',
        'clang-format',
        'black',
        'shfmt',
        'stylua',
        'prettier',
        'pytest',
    }
    for _, bin in pairs(servers) do
        table.insert(bins, bin)
    end
    table.sort(bins)
    for _, bin in ipairs(bins) do
        table.insert(out, ('  %-24s %s'):format(bin, has(bin) and 'available' or 'missing'))
    end
    table.insert(out, '')
    table.insert(out, 'Plugins on disk')
    for _, spec in ipairs(plugins) do
        local name = spec[1]:match('[^/]+$')
        table.insert(
            out,
            '  ' .. name .. ': ' .. (uv.fs_stat(lazydir .. '/' .. name) and 'installed' or 'missing')
        )
    end
    table.insert(out, '')
    table.insert(out, 'Parsers')
    for _, lang in ipairs(languages) do
        table.insert(
            out,
            '  '
                .. lang
                .. ': '
                .. (
                    #api.nvim_get_runtime_file('parser/' .. lang .. '.so', false) > 0 and 'installed'
                    or 'missing'
                )
        )
    end
    vim.cmd('botright new')
    vim.bo.buftype = 'nofile'
    vim.bo.bufhidden = 'wipe'
    vim.bo.swapfile = false
    vim.bo.buflisted = false
    api.nvim_buf_set_lines(0, 0, -1, false, out)
    vim.bo.modifiable = false
    map('n', 'q', '<cmd>close<CR>', 'Close health report', 0)
end
api.nvim_create_user_command('WorkHealth', health, {})
leader('lh', health, 'Workstation health')
leader(
    'dd',
    function()
        vim.cmd('Man ' .. fn.fnameescape(fn.expand('<cword>')))
    end,
    'Local man page for symbol',
    function()
        return has('man')
    end
)
leader('ds', function()
    pick('help_tags')
end, 'Search Neovim help')
-- Leave mappings usable even when their action is hidden in the current picker.
local function relevant(key)
    local ft = vim.bo.filetype
    if key == 'mn' or key == 'ma' then
        return (ft == 'python' or ft == 'cpp') and size() < 2
    end
    if key == 'aa' or key == 'av' or key == 'as' or key == 'ch' or key == 'at' then
        return ft == 'cpp' or ft == 'c'
    end
    if key == 'tm' then
        return ft == 'markdown'
    end
    if key == 'wm' then
        return fn.winnr('$') > 1
    end
    if key == 'mf' or key == 'mF' then
        return ft == 'python' or ft == 'sh' or ft == 'lua' or ft == 'javascript'
    end
    if key == 'mo' or key == 'mX' then
        return nt ~= nil
    end
    return true
end
local function palette()
    local items = {}
    local function add(label, action)
        table.insert(items, { label = label, run = action })
    end
    for _, item in ipairs(actions) do
        local key, description, available = unpack(item)
        if relevant(key) and (not available or available()) then
            local label = key == '<leader>' and 'Space'
                or key == '<CR>' and 'Enter'
                or key:gsub('.', '%0 '):gsub(' $', '')
            local lhs = ' ' .. key:gsub('<leader>', ' '):gsub('<CR>', '\r')
            local m = fn.maparg(lhs, 'n', false, true)
            if m.lhs then
                add(description .. '    Space ' .. label, m.callback or function()
                    api.nvim_feedkeys(api.nvim_replace_termcodes(m.rhs, true, false, true), 'n', false)
                end)
            end
        end
    end
    if attached() then
        add('Go to definition    gd', L.definition)
        add('Document symbols    gO', L.document_symbol)
        add('Workspace symbols    gW', function()
            L.workspace_symbol(fn.input('Symbol: '))
        end)
    end
    if has('tldr') then
        add('Local docs · Tealdeer', function()
            local name = fn.input('Command: ')
            if name ~= '' then
                vim.cmd('botright new')
                fn.termopen({ 'tldr', name })
            end
        end)
    end
    add('Neovim · edit init.lua', function()
        vim.cmd('edit ' .. fn.fnameescape(vim.env.MYVIMRC or fn.stdpath('config') .. '/init.lua'))
    end)
    vim.ui.select(items, {
        prompt = 'Engineering · ' .. fn.fnamemodify(project(), ':t'),
        format_item = function(i)
            return i.label
        end,
    }, function(i)
        if i then
            vim.schedule(i.run)
        end
    end)
end
map('n', '<leader>p', palette, 'Engineering palette')
local wk = optional('which-key')
if wk then
    wk.setup({
        icons = { breadcrumb = '>', separator = '-', group = '+' },
        window = { border = 'rounded' },
        plugins = { presets = { operators = false } },
    })
    local names = {
        a = 'Alternate files and bookmarks',
        b = 'Buffers',
        c = 'Code',
        d = 'Documentation',
        g = 'Git',
        h = 'Git hunks',
        l = 'LSP',
        m = 'Tasks and tests',
        r = 'Registers',
        s = 'Search',
        t = 'Toggles',
        T = 'Terminal',
        w = 'Windows',
        x = 'Diagnostics',
    }
    local groups = {}
    for k, name in pairs(names) do
        groups[k] = { name = name }
    end
    wk.register(groups, { prefix = '<leader>' })
end
