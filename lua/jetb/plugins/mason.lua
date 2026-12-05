---@type table<string, true>
local INSTALL_MODES = { auto = true, always = true, never = true }

---@alias jetb.lsp.mason.InstallMode
---| "auto"   # install from mason only if the server is not found on the system
---| "always" # install from mason regardless of the system
---| "never"  # never install from mason

---@class jetb.lsp.mason.Meta
---@field mason_install? jetb.lsp.mason.InstallMode

---@type jetb.lsp.mason.Meta
local DEFAULTS = { mason_install = "always" }

--- Server name (nvim-lspconfig) -> mason package, taken from mason-lspconfig mappings.
--- Empty if the mason registry has not been downloaded yet.
---@return table<string, string>
local function get_mason_map()
  local ok, map = pcall(function()
    return require("mason-lspconfig.mappings").get_mason_map().lspconfig_to_package
  end)
  return ok and map or {}
end

--- Call `callback` as soon as the mappings are available.
--- Mappings are built from the mason registry, which does not exist on the very
--- first launch. In that case the registry is refreshed first, and `callback` runs later.
---@param callback fun(mason_map: table<string, string>)
local function run_with_mason_map(callback)
  local mason_map = get_mason_map()
  if next(mason_map) then
    return callback(mason_map)
  end

  require("mason-registry").refresh(function()
    vim.schedule(function()
      callback(get_mason_map())
    end)
  end)
end

--- Whether the mason package is already installed.
---@param pkg string Mason package name.
---@return boolean
local function is_in_mason(pkg)
  local ok, result = pcall(function()
    return require("mason-registry").is_installed(pkg)
  end)
  return ok and result or false
end

--- Decide whether the server must be managed (installed) by mason.
---  - no mason package (not in mappings) or `never` -> false
---  - `always` -> true
---  - `auto`   -> true if already installed in mason or missing on the system
---@param name string Resolved server name.
---@param pkg? string Mason package from `mason_map()`; nil if not in mappings.
---@param meta? table
---@return boolean
local function should_install(name, pkg, meta)
  meta = vim.tbl_extend("force", DEFAULTS, meta or {})

  local mode = meta.mason_install
  if not INSTALL_MODES[mode] then
    vim.notify(
      ('lsp: %s: unknown install mode %s, falling back to "auto"'):format(name, tostring(mode)),
      vim.log.levels.WARN
    )
    mode = "auto"
  end

  if not pkg or mode == "never" then
    return false
  end
  if mode == "always" then
    return true
  end
  return is_in_mason(pkg) or not vim.fn.executable(pkg) == 1
end

return {
  {
    "mason-org/mason.nvim",
    build = ":MasonUpdate",
    cmd = "Mason",
    keys = {
      { "<leader>cm", "<cmd>Mason<cr>", desc = "Mason" },
    },
    opts_extend = { "ensure_installed" },
    opts = {
      ui = {
        icons = {
          package_installed = "✓",
          package_pending = "➜",
          package_uninstalled = "✗",
        },
      },
      ensure_installed = {},
    },
  },

  {
    "mason-org/mason-lspconfig.nvim",
    dependencies = { "mason-org/mason.nvim" },
    lazy = true,
    ---@diagnostic disable-next-line: unused-local
    config = function(_, opts)
      require("jetb.lsp").register {
        name = "mason",

        --- Mason-managed servers are installed via `ensure_installed` and enabled by
        --- mason-lspconfig `automatic_enable` (only those with `enable ~= false`).
        --- Everything else is passed back to core.
        handle = function(servers, done)
          run_with_mason_map(function(mason_map)
            ---@type string[], string[]
            local ensure_installed, mason_enable = {}, {}
            ---@type table<string, jetb.lsp.Config>
            local rest = {}

            for name, cfg in pairs(servers) do
              if should_install(name, mason_map[name], cfg.meta) then
                ensure_installed[#ensure_installed + 1] = name
                if cfg.enable ~= false then
                  mason_enable[#mason_enable + 1] = name
                end
              else
                rest[name] = cfg
              end
            end

            require("mason-lspconfig").setup {
              ensure_installed = ensure_installed,
              -- Only mason-managed servers with `enable ~= false`; `false` disables the feature
              automatic_enable = #mason_enable > 0 and mason_enable or false
            }

            done(rest)
          end)
        end,
      }
    end,
  },

  -- Load mason-lspconfig (and thereby register the provider) before nvim-lspconfig's
  -- config runs. lazy merges `dependencies` with the spec in plugins/lsp.lua.
  { "neovim/nvim-lspconfig", dependencies = { "mason-org/mason-lspconfig.nvim" } },
}
