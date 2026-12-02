return {
  {
    "neovim/nvim-lspconfig",
    event = { "BufReadPre", "BufNewFile" },

    ---@type jetb.lsp.Opts
    opts = {
      servers = {
        ["*"] = {},
      },
    },
    config = function(_, opts)
      require("jetb.lsp").setup(opts)
    end,
  },
}
