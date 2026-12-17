-- Every key binding, laid out like tmux's (modules/terminal/tmux). What each
-- one runs lives in the file it names.

local navigate = require("navigate")

-- ctrl+h/j/k/l: move between panes without a prefix, like vim-tmux-navigator,
-- following tmux's select-pane (navigate.lua). The key goes to nvim, fzf, tmux
-- or herdr instead when one of them is in front.
for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+" .. key, navigate.key(direction))
end

-- ctrl+a is the prefix, as in tmux. It now starts a key sequence, so press it
-- twice to send one to the program (tmux's send-prefix), e.g. for the shell's
-- beginning-of-line or the prefix of a tmux attached inside a Rex tab.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- ctrl+a ctrl+l: send ctrl+l to the program, since ctrl+l alone moves between
-- panes (vim-tmux-navigator's `bind C-l send-keys C-l`), e.g. to clear the
-- shell.
rex.bind("ctrl+a>ctrl+l", "pane.send_key", { key = "ctrl+l" })

-- ctrl+a h/j/k/l: move between panes like ctrl+h/j/k/l, but never handing
-- the key to the program, as tmux's prefix h/j/k/l. The way out of a pane
-- whose program keeps ctrl+h/j/k/l and never hands the edge back: fzf, a
-- plain vim, `nvim --clean`.
for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+a>" .. key, "navigate_pane", { direction = direction })
end

-- ctrl+a | and ctrl+a -: split side by side, or one above the other
-- (split.lua).
rex.bind("ctrl+a>shift+\\", "split_pane_here", { direction = "horizontal" })
rex.bind("ctrl+a>-", "split_pane_here", { direction = "vertical" })

-- ctrl+{ and ctrl+}: swap the pane with the previous or next one (swap.lua),
-- tmux's prefix { and } without the prefix. Rex takes a key without shift
-- applied, hence shift+[ and shift+].
rex.bind("ctrl+shift+[", "swap_pane", { direction = "previous" })
rex.bind("ctrl+shift+]", "swap_pane", { direction = "next" })

-- ctrl+a x: close the pane after asking (close.lua).
rex.bind("ctrl+a>x", "close_pane_confirm")

-- ctrl+a z: zoom the pane to fill the window, or back (tmux's resize-pane -Z).
-- As in tmux, moving to another pane while zoomed unzooms.
rex.bind("ctrl+a>z", "pane.zoom")

-- ctrl+a w: show one of the project's agents, or start another in a floating
-- pane (agents.lua).
rex.bind("ctrl+a>w", "open_agent")

-- ctrl+a f: minimize every floating pane of the tab, or bring them all back.
-- Rex's own alt+shift+cmd+enter, within reach of the prefix.
rex.bind("ctrl+a>f", "pane.minimize_all_floating")
