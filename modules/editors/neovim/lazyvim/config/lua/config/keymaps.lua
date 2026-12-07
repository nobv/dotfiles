-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Seamless <C-h/j/k/l> between Neovim splits and herdr panes
-- (vim-herdr-navigation); falls back to tmux / plain wincmd outside herdr.
local herdr_nav = vim.fn.stdpath("data") .. "/lazy/vim-herdr-navigation/editor/nvim.lua"
if (vim.uv or vim.loop).fs_stat(herdr_nav) then
  dofile(herdr_nav)
end

-- Inside Rex (outside tmux and herdr), hand the split edge to Rex instead,
-- with the file the plain nvim config loads from after/plugin. The path is
-- found through this config's link into the repo.
local rex_nav = vim.fn.resolve(vim.fn.stdpath("config")) .. "/../../after/plugin/rex-navigator.lua"
if (vim.uv or vim.loop).fs_stat(rex_nav) then
  dofile(rex_nav)
elseif (vim.env.REX_BLOCK or "") ~= "" then
  vim.notify("Rex pane navigation is off: " .. rex_nav .. " not found", vim.log.levels.WARN)
end
