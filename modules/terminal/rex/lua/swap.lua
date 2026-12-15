-- Swapping panes like tmux's prefix { and }, `swap-pane -U` and `-D`: the
-- pane changes places with the one before or after it in layout order,
-- wrapping around at either end, and keeps focus. The split sizes stay, so
-- the pane takes the size of the place it moves to. Rex's own pane.move goes
-- by direction and rearranges the splits instead.

local navigate = require("navigate")

local STEPS = { previous = -1, next = 1 }

rex.action({
  name = "swap_pane",
  title = "Swap Pane",
  description = "Swap the pane with the previous or next one, like tmux's swap-pane -U and -D.",
  -- direction: previous or next.
  args = { direction = "string", block_id = "string?" },
  run = function(ctx, args)
    local block_id = args.block_id or ctx.block_id
    local step = STEPS[args.direction]
    if not block_id or not step then
      return
    end
    local view, err = rex.session.view({})
    if not view then
      error(err)
    end
    local other = navigate.neighbour(view, block_id, step)
    if not other then
      return
    end
    -- Swapping ends a zoom, as in tmux; Rex's swap would keep it.
    local ok
    ok, err = rex.session.zoom_block({ block_id = block_id, zoom = false })
    if not ok then
      error(err)
    end
    ok, err = rex.session.swap_blocks({ block_id = block_id, other_block_id = other })
    if not ok then
      error(err)
    end
  end,
})
