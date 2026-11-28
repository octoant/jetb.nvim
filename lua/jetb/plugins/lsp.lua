return {
  {
    "mason-org/mason.nvim",
    build = ":MasonUpdate",
    cmd = "Mason",
    keys = {
      { "<leader>cm", "<cmd>Mason<cr>", desc = "Mason" },
    },
    opts = {
      ui = {
        icons = {
          package_installed = "✓",
          package_pending = "➜",
          package_uninstalled = "✗",
        },
      },
    },
  },

  {
    "neovim/nvim-lspconfig",
    dependencies = {
      "mason-org/mason.nvim",
      "mason-org/mason-lspconfig.nvim",
    },
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      servers = {
        ["*"] = {},
      },
    },
    config = function(_, opts)
      for name, cfg in pairs(opts.servers) do
        vim.lsp.config(name, cfg)
        if name ~= "*" then
          vim.lsp.enable(name)
        end
      end
    end,
  },
}
