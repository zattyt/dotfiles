-- Personal machines only. No automatic requests, completion or key bindings.
vim.pack.add { { src = 'https://github.com/ThePrimeagen/99', version = 'c17422457027c913c76c75a921fca1e623d2678e' } }
local agent = require '99'
agent.setup { provider = agent.Providers.OpenCodeProvider }
vim.api.nvim_create_user_command('AI99Visual', function(opts)
  if opts.range ~= 2 or opts.line1 ~= vim.fn.line("'<") or opts.line2 ~= vim.fn.line("'>") then
    return vim.notify('Select text first, then use :AI99Visual', vim.log.levels.WARN)
  end
  agent.visual()
end, { range = true, desc = 'Send the visual selection to 99' })
vim.api.nvim_create_user_command('AI99Stop', agent.stop_all_requests, {})
