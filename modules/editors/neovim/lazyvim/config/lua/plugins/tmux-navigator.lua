-- Neovim side of christoomey/vim-tmux-navigator: provides the :TmuxNavigate*
-- commands that config/keymaps.lua maps <C-h/j/k/l> to. Its own mappings are
-- disabled so that keymaps.lua sets them after LazyVim's defaults, and the
-- Rex handoff (after/plugin/rex-navigator.lua) can replace them inside Rex.
return {
  {
    "christoomey/vim-tmux-navigator",
    cmd = {
      "TmuxNavigateLeft",
      "TmuxNavigateDown",
      "TmuxNavigateUp",
      "TmuxNavigateRight",
      "TmuxNavigatePrevious",
    },
    init = function()
      vim.g.tmux_navigator_no_mappings = 1
    end,
  },
}
