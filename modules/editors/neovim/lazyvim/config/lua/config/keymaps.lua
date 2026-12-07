-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- Seamless <C-h/j/k/l> between Neovim splits and tmux panes, through
-- vim-tmux-navigator's commands (plugins/tmux-navigator.lua); outside tmux
-- they move between splits only. Set here, after LazyVim's own <C-h/j/k/l>,
-- so these win.
for key, direction in pairs({ h = "Left", j = "Down", k = "Up", l = "Right" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", "<cmd>TmuxNavigate" .. direction .. "<cr>", {
    silent = true,
    desc = "Go to the split or tmux pane " .. direction:lower(),
  })
end

-- Inside Rex (outside tmux), hand the split edge to Rex instead, with the
-- file the plain nvim config loads from after/plugin. The path is found
-- through this config's link into the repo.
local rex_nav = vim.fn.resolve(vim.fn.stdpath("config")) .. "/../../after/plugin/rex-navigator.lua"
if (vim.uv or vim.loop).fs_stat(rex_nav) then
  dofile(rex_nav)
elseif (vim.env.REX_BLOCK or "") ~= "" then
  vim.notify("Rex pane navigation is off: " .. rex_nav .. " not found", vim.log.levels.WARN)
end
