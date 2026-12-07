-- Rex's terminal block, which navigate.lua and split.lua both ask about.

local M = {}

M.ID = "com.superlogical.terminal"

-- What runs in a terminal pane: foreground { name, argv0, cwd, ... } and
-- child { pid }.
function M.process(block_id)
  return rex.block.call(M.ID, "process", { block_id = block_id })
end

return M
