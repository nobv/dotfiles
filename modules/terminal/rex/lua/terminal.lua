-- Rex's terminal block, which navigate.lua and split.lua both ask about.

local M = {}

M.ID = "com.superlogical.terminal"

-- What runs in a terminal pane: foreground { name, argv0, cwd, ... },
-- child { pid } and ancestors (the foreground's parents, nearest first).
function M.process(block_id)
  return rex.block.call(M.ID, "process", { block_id = block_id })
end

-- The pane's current directory, as tmux's #{pane_current_path}: the
-- foreground program's. Where tmux then gives nothing, because that can't
-- be read, this falls back to the nearest parent whose directory can, most
-- often the shell. With neither (a pipeline whose first command has exited)
-- it is unknown, and the new pane starts in Rex's default, the home
-- directory, where tmux uses the session's start directory.
function M.cwd(block_id)
  local info = M.process(block_id)
  if not info then
    return nil
  end
  local fg = info.foreground
  if fg and fg.cwd and fg.cwd ~= "" then
    return fg.cwd
  end
  for _, parent in ipairs(info.ancestors or {}) do
    if parent.cwd and parent.cwd ~= "" then
      return parent.cwd
    end
  end
  return nil
end

return M
