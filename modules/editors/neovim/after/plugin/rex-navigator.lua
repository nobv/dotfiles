-- Inside Rex, let <C-h/j/k/l> leave Neovim at a split edge, as
-- vim-tmux-navigator does inside tmux. Rex hands these keys to nvim
-- (modules/terminal/rex/init.lua), so nvim moves between its own splits and
-- asks Rex to move focus when no split lies that way, through the same
-- navigate_pane action that ctrl+h/j/k/l use (so it wraps at the edge and
-- leaves a floating pane the same way). Inside tmux (also when tmux runs in
-- a Rex tab) vim-tmux-navigator's own mappings stay in charge.
if vim.env.TMUX or not vim.env.REX_BLOCK or vim.fn.executable("rex") == 0 then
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
