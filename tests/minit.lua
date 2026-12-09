#!/usr/bin/env -S nvim -l

-- Run from the repo root: `make test` or `nvim -l spec/minit.lua --minitest [files]`.
vim.env.LAZY_STDPATH = ".tests"
load(vim.fn.system("curl -s https://raw.githubusercontent.com/folke/lazy.nvim/main/bootstrap.lua"))()

-- Setup lazy.nvim
require("lazy.minit").setup({})
