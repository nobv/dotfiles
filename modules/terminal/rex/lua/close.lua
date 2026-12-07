-- Closing a pane after asking, like tmux's
-- `confirm-before -p "kill-pane #P? (y/n)" kill-pane`. The question shows in
-- the command palette: type y or n to narrow it, then Enter. Escape cancels.
-- Focus then returns to the pane used before, as in tmux.

rex.action({
  name = "close_pane_confirm",
  title = "Close Pane After Confirming",
  description = "Ask, then close the pane, like tmux's confirm-before kill-pane.",
  args = { block_id = "string?" },
  run = function(ctx, args)
    local block_id = args.block_id or ctx.block_id
    if not block_id then
      return
    end
    local answer = rex.ui.pick({ title = "Close this pane?", items = { "Yes", "No" } })
    if answer == "Yes" then
      rex.call("block.close", { session_id = ctx.session_id, block_id = block_id, undoable = true })
    end
  end,
})
