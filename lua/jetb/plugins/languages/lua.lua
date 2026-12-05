return {
  {
    "neovim/nvim-lspconfig",

    ---@type jetb.lsp.Opts
    opts = {
      servers = {
        lua_ls = {
          ---@type lspconfig.settings.lua_ls
          settings = {
            Lua = {
              runtime = { version = "LuaJIT" },
              workspace = {
                checkThirdParty = false,
              },
              completion = { callSnippet = "Replace" },
              signatureHelp = { enable = true },
              codeLens = { enable = true },
              hint = {
                enable = true,
                paramName = "All",
                paramType = true,
                setType = true,
                semicolon = "Disable",
                arrayIndex = "Auto",
              },
            },
          },
        },
      },
    },
  },

  {
    "folke/lazydev.nvim",
    ft = "lua",
    cmd = "LazyDev",
    opts = {
      library = {
        { path = "${3rd}/luv/library", words = { "vim%.uv" } },
        { path = "snacks.nvim",        words = { "Snacks" } },
        { path = "nvim-lspconfig",     words = { "lspconfig.settings" } },
      },
    },
  },
}
