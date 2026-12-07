-- Splitting a pane like tmux's `split-window -c "#{pane_current_path}"`: the
-- new pane starts in the current pane's directory and takes focus. Evening
-- out the panes afterwards, and again when one closes (tmux-split-even and
-- the after-kill-pane hook in modules/terminal/tmux), is left to Rex's own
-- Settings > Interface > Splits & Focus > Autobalance splits, which is on by
-- default.

local navigate = require("navigate")
local terminal = require("terminal")

rex.action({
  name = "split_pane_here",
  title = "Split Pane in This Directory",
  description = "Split the pane, starting the new one in the current pane's directory.",
  -- horizontal: side by side (tmux split-window -h); vertical: one above the other.
  args = { direction = "string", block_id = "string?" },
  run = function(ctx, args)
    local anchor = args.block_id or ctx.block_id
    if not anchor then
      return
    end
    local block = { flavor = terminal.ID .. ".shell" }
    local cwd = terminal.cwd(anchor)
    if cwd then
      block.options = { cwd = cwd }
    end
    local r, err = rex.session.new_split({
      anchor_id = anchor,
      direction = args.direction,
      side = "after",
      layout = { block = block },
      focus = true,
    })
    if not r then
      error(err)
    end
    -- The new pane counts as used last, as in tmux, for ctrl+h/j/k/l.
    local new = r.block_ids and r.block_ids[1]
    if new then
      navigate.touch(new)
    end
    return new
  end,
})
