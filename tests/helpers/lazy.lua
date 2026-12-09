--- Helpers for specs that talk to lazy.nvim internals (`lazy.core.*`).
--- Nothing is installed or loaded: only lazy's config is initialized so that
--- `lazy.core.plugin` can build a spec from plain tables.
local M = {}

--- Initialize lazy's config once per process.
---@return table Config `lazy.core.config`
function M.setup()
  local config = require("lazy.core.config")
  if config.me == nil then
    config.setup({
      spec = {},
      performance = { rtp = { reset = false } },
      install = { missing = false },
      checker = { enabled = false },
      change_detection = { enabled = false },
    })
  end
  return config
end

--- Build a lazy.nvim spec (merged plugins) from a list of plugin specs.
--- `import` is not supported: pass the tables themselves.
---@param specs table
---@return LazySpecLoader spec Object with `plugins` and `notifs`
function M.spec(specs)
  M.setup()
  return require("lazy.core.plugin").Spec.new(specs)
end

--- Make `specs` the *final* spec of lazy.nvim, i.e. what `jetb.util.plugin`
--- queries. Returns a function that restores the previous one.
---@param specs table
---@return fun() restore
function M.use(specs)
  local config   = M.setup()
  local previous = config.spec
  config.spec = M.spec(specs)
  return function()
    config.spec = previous
  end
end

return M
