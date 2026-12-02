local M = {}

---@type jetb.lsp.Middleware[]
local middlewares = {}

--- Register a middleware. Must be called before `setup()`.
--- Middlewares run in registration order; each one receives what the previous one left.
---@param middleware jetb.lsp.Middleware
function M.register(middleware)
  middlewares[#middlewares + 1] = middleware
end

--- Enable the given (resolved) servers via `vim.lsp.enable()`.
--- Servers with `enable = false` are skipped.
---@param servers jetb.lsp.Config[]
function M.enable(servers)
  ---@type string[]
  local names = {}

  for _, server in ipairs(servers) do
    if server.enable then
      names[#names + 1] = server.name
    end
  end

  if #names > 0 then
    vim.lsp.enable(names)
  end
end

--- Configure servers, and run the middleware chain.
---@param opts? jetb.lsp.Opts
function M.setup(opts)
  local servers = opts and opts.servers or {}


  for name, cfg in pairs(servers) do
    vim.lsp.config(name, cfg)
    if name ~= "*" then
      vim.lsp.enable(name)
    end
  end
end

return M
