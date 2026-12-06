-- Inside Rex, let <C-h/j/k/l> leave Neovim at a split edge, as
-- vim-tmux-navigator does inside tmux. Rex hands these keys to nvim
-- (modules/terminal/rex/init.lua), so nvim moves between its own splits and
-- asks Rex to move focus when no split lies that way. Inside tmux (also when
-- tmux runs in a Rex tab) vim-tmux-navigator's own mappings stay in charge.
if vim.env.TMUX or not vim.env.REX_BLOCK or vim.fn.executable("rex") == 0 then
  return
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", function()
    local before = vim.api.nvim_get_current_win()
    vim.cmd("wincmd " .. key)
    if vim.api.nvim_get_current_win() == before then
      -- --wrap matches tmux's select-pane, which wraps at the edge.
      vim.system({ "rex", "focus", direction, "--wrap" })
    end
  end, { silent = true, desc = "Go to the split or Rex pane " .. direction })
end
