-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Prevent netrw from ever loading so it can't flash its own buffer before
-- neo-tree hijacks directory args (`nvim .`). Must be set before netrwPlugin.vim
-- is sourced, which this file (loaded pre-lazy.nvim) satisfies.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.g.lazyvim_eslint_auto_format = true
vim.g.lazyvim_prettier_needs_config = false
vim.g.snacks_animate = false
vim.opt.spell = false

vim.lsp.enable("kotlin_lsp")

vim.diagnostic.config({
  float = {
    border = "rounded",
  },
})

vim.filetype.add({
  extension = {
    zsh = "sh",
    sh = "sh",
    zshrc = "sh",
    zprofile = "sh",
  },
  filename = {
    [".zshrc"] = "sh",
    [".zprofile"] = "sh",
  },
})
