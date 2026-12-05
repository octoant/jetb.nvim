local validator = require("jetb.internal.validator")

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
---@param servers table<string, jetb.lsp.Config>
function M.enable(servers)
  ---@type string[]
  local names = {}

  for name, cfg in pairs(servers) do
    if cfg.enable ~= false then
      names[#names + 1] = name
    end
  end

  if #names > 0 then
    vim.lsp.enable(names)
  end
end

--- Pass servers through the middleware chain, then enable what is left.
--- A failing middleware must not leave servers disabled: on error everything it
--- received is passed on to the next step.
---@param i integer Index of the middleware to run.
---@param servers table<string, jetb.lsp.Config>
local function run(i, servers)
  local middleware = middlewares[i]
  if not middleware then
    return M.enable(servers)
  end

  local called = false
  local function done(rest)
    if called then return end
    called = true
    run(i + 1, rest)
  end

  local ok, err = pcall(middleware.handle, servers, done)
  if not ok then
    vim.notify(("lsp: middleware %s failed: %s"):format(middleware.name, tostring(err)))
    done(servers)
  end
end

--- Resolve per-server LSP configurations by merging global (`"*"`) defaults
--- into each server entry.
---@param servers table<string, jetb.lsp.Config>
---@return table<string, jetb.lsp.Config>
local function resolve(servers)
  local global = servers["*"] or {}
  local resolved = {}
  for name, cfg in pairs(servers) do
    if name ~= "*" then
      resolved[name] = vim.tbl_deep_extend("force", global, cfg)
    end
  end
  return resolved
end

--- Configure servers, and run the middleware chain.
---@param opts? jetb.lsp.Opts
function M.setup(opts)
  opts = validator.assert(validator.object({
    servers = validator.map(
      validator.string(),
      validator.union(
        validator.boolean():transform(function(value) return { enable = value } end),
        validator.object({
          enable = validator.boolean():default(true),
          meta   = validator.table():optional()
        }, { unknown = "keep" })
      )
    ):default({})
  }, { unknown = "keep" }), opts or {}, "opts")

  local servers = resolve(opts.servers)
  for name, cfg in pairs(servers) do
    vim.lsp.config(name, cfg)
  end

  run(1, servers)
end

return M
