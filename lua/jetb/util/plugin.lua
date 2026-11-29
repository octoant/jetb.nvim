--- Adapter for the plugin manager.
--- The only module that knows lazy.nvim internals (`lazy.core.*`); the rest of the
--- distro asks this module instead of reaching into lazy directly. It is named after
--- its responsibility (plugin), not the tool (lazy), so replacing the manager later
--- means changing a single file.
local M = {}

--- Get the lazy.nvim plugin object from the final spec.
--- Must not be called while spec files are still being evaluated (the spec is not
--- built yet); call it from `opts`, `config`, `init` or key handlers instead.
---@param name string Plugin name as used by lazy, e.g. "nvim-treesitter"
---@return LazyPlugin? plugin `nil` if the plugin is not in the final spec
function M.get(name)
  return require("lazy.core.config").spec.plugins[name]
end

--- Check whether a plugin is part of the final spec.
--- Plugins disabled via `enabled = false` or `cond` are not part of it.
---@param name string Plugin name as used by lazy
---@return boolean
function M.has(name)
  return M.get(name) ~= nil
end

--- Get the final `opts` of a plugin, merged from all of its specs exactly the way
--- lazy.nvim itself merges them (tables are merged, `opts = function` are applied).
---@param name string Plugin name as used by lazy
---@return table opts Empty table if the plugin is not in the final spec
function M.opts(name)
  local plugin = M.get(name)
  if plugin then
    return require("lazy.core.plugin").values(plugin, "opts", false)
  end
  return {}
end

return M
