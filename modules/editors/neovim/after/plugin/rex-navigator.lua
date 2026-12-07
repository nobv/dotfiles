-- Inside Rex, let <C-h/j/k/l> leave Neovim at a split edge, as
-- vim-tmux-navigator does inside tmux. Rex hands these keys to nvim
-- (modules/terminal/rex/lua/navigate.lua), so nvim moves between its own
-- splits and asks Rex to move focus when no split lies that way, through the
-- navigate_pane action. Like vim-tmux-navigator's `select-pane -t $TMUX_PANE`,
-- it moves from this pane even if focus has moved on since, and follows
-- tmux's select-pane as Rex's own ctrl+h/j/k/l do. Inside tmux or herdr their
-- own navigation stays in charge.
--
-- The LazyVim config (lvim) loads this same file from its keymaps.lua, after
-- vim-herdr-navigation's mappings, which hand the edge only to herdr or tmux.
local function set(name)
  local value = vim.env[name]
  return value ~= nil and value ~= ""
end
if set("TMUX") or set("HERDR_PANE_ID") or not set("REX_BLOCK") then
  return
end

-- Rex puts its own CLI's directory in REX_BIN_DIR; PATH is the fallback.
local rex = set("REX_BIN_DIR") and vim.env.REX_BIN_DIR .. "/rex" or ""
if vim.fn.executable(rex) == 0 then
  rex = "rex"
end
if vim.fn.executable(rex) == 0 then
  vim.notify("Rex pane navigation is off: no rex command found", vim.log.levels.WARN)
  return
end

local function fail(message)
  vim.schedule(function()
    vim.notify("Rex pane navigation: " .. message, vim.log.levels.WARN)
  end)
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", function()
    local before = vim.api.nvim_get_current_win()
    vim.cmd("wincmd " .. key)
    if vim.api.nvim_get_current_win() ~= before then
      return
    end
    local ok, err = pcall(
      vim.system,
      { rex, "do", "navigate_pane", "direction=" .. direction, "block_id=" .. vim.env.REX_BLOCK },
      { text = true },
      function(r)
        if r.code ~= 0 or r.signal ~= 0 then
          local why = r.signal ~= 0 and ("rex was stopped by signal " .. r.signal) or ("rex exited with " .. r.code)
          fail(vim.trim((r.stderr or "") ~= "" and r.stderr or why))
        end
      end
    )
    if not ok then
      fail(tostring(err))
    end
  end, { silent = true, desc = "Go to the split or Rex pane " .. direction })
end
