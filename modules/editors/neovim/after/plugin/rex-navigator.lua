-- Inside Rex, let <C-h/j/k/l> leave Neovim at a split edge, as
-- vim-tmux-navigator does inside tmux. Rex hands these keys to nvim
-- (modules/terminal/rex/lua/navigate.lua), so nvim moves between its own
-- splits and asks Rex to move focus when no split lies that way, through the
-- navigate_pane action. It moves focus the same way Rex's ctrl+h/j/k/l do
-- (wrapping at the edge and leaving a floating pane). Inside tmux or herdr
-- (also when one runs in a Rex tab) their own navigation stays in charge.
--
-- The LazyVim config (lvim) loads this same file from its keymaps.lua, after
-- vim-herdr-navigation's mappings, which hand the edge only to herdr or tmux.
if vim.env.TMUX or vim.env.HERDR_PANE_ID or not vim.env.REX_BLOCK or vim.fn.executable("rex") == 0 then
  return
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", function()
    local before = vim.api.nvim_get_current_win()
    vim.cmd("wincmd " .. key)
    if vim.api.nvim_get_current_win() == before then
      vim.system({ "rex", "do", "navigate_pane", "direction=" .. direction, "block_id=" .. vim.env.REX_BLOCK })
    end
  end, { silent = true, desc = "Go to the split or Rex pane " .. direction })
end
