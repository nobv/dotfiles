-- Closing a pane after asking, like tmux's
-- `confirm-before -p "kill-pane #P? (y/n)" kill-pane`. The question shows in
-- the command palette with No first, so Enter alone keeps the pane, as in
-- tmux: type y and Enter to close it. Escape cancels. The pane closes at
-- once, without Rex's undo, as kill-pane does. Focus then returns to the pane
-- used before, as in tmux.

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
    local answer = rex.ui.pick({ title = "Close this pane?", items = { "No", "Yes" } })
    if answer == "Yes" then
      local ok, err = rex.call("block.close", { session_id = ctx.session_id, block_id = block_id })
      if not ok then
        error(err)
      end
    end
  end,
})
