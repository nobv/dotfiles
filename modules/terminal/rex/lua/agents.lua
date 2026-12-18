-- The project's agents as floating panes in its tab (README.md says why). The
-- palette lists the panes agents run in by name, in the project's directory
-- and its worktrees: picking one shows it, and typing a new name starts an
-- agent under it, in a worktree of its own. Worktrees nobody works in follow by
-- branch, to start one there.

local navigate = require("navigate")
local terminal = require("terminal")

-- Where a new floating pane opens: the size and place Rex's Float Pane gives a
-- pane on the right half of the tab, measured in Rex 1.0. Float Pane itself
-- can't be used from here. rex.client.queue runs it on the pane the key was
-- pressed in, docking that one if it floats, and rex.client.perform, which can
-- name a pane, isn't available to a config's actions in Rex 1.0.1.
local BOUNDS = { 0.5, 0.2, 0.5, 0.6 }

-- A pane that would cover another exactly opens this much further left and
-- down instead, so that the other shows and ctrl+h/j/k/l can tell them apart.
local STEP = { -0.04, 0.05 }
local STEPS = 4

-- The repository's worktrees as { path, branch }, the main one first.
local function worktrees(cwd)
  local r, err = rex.exec({ "git", "worktree", "list", "--porcelain" }, { cwd = cwd, timeout = 10 })
  if not r then
    error(err, 0)
  elseif not r.ok then
    error(r.stderr, 0)
  end
  local trees = {}
  for entry in (r.stdout .. "\n"):gmatch("(.-)\n\n") do
    local path = entry:match("^worktree ([^\n]+)")
    -- A prunable one has lost its directory.
    if path and not entry:find("\nprunable") then
      trees[#trees + 1] = { path = path, branch = entry:match("\nbranch refs/heads/([^\n]+)") or "detached" }
    end
  end
  return trees
end

-- Whether a directory is still there. A program stays in the directory it was
-- started in when that is removed, and the system goes on giving its path.
local function exists(dir)
  local f = io.open(dir)
  if f then
    f:close()
  end
  return f ~= nil
end

-- The worktree a directory is in. The longest path wins, as one worktree can
-- lie inside another's directory.
local function tree_of(trees, cwd)
  local best
  for _, tree in ipairs(trees) do
    if cwd == tree.path or cwd:sub(1, #tree.path + 1) == tree.path .. "/" then
      if not best or #tree.path > #best.path then
        best = tree
      end
    end
  end
  return best
end

-- The pane's name as its header shows it: the label given with Rename Pane,
-- else the program's title, which for Claude Code is the session's name. nil
-- before the program has set one.
local function name_of(block)
  if block.label and block.label ~= "" and block.label ~= "shell" then
    return block.label
  end
  local r = rex.block.call(terminal.ID, "title", { block_id = block.block_id })
  return r and r.title ~= "" and r.title or nil
end

-- What the agent in a pane says it is doing (working, done, ...); nil when none
-- runs there.
local function state_of(block_id)
  local r = rex.block.call(terminal.ID, "program_status", { block_id = block_id })
  local record = r and r.records and r.records[1]
  return record and record.state
end

local function session_view()
  local view, err = rex.session.view({})
  if not view then
    error(err, 0)
  end
  return view
end

-- Calls f(window, layer, block) for every terminal pane.
local function each_pane(view, f)
  for _, window in ipairs(view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.creator_name == terminal.ID then
          f(window, layer, block)
        end
      end
    end
  end
end

-- The tab a pane is in.
local function window_of(view, block_id)
  local found
  each_pane(view, function(window, _, block)
    if block.block_id == block_id then
      found = window
    end
  end)
  return found
end

-- The worktrees of the project a pane in cwd, in the tab window, belongs to.
-- Git can't run in a directory that has been removed, as happens to an agent
-- that removes the worktree it was started in. The tab's other panes tell the
-- project then, since a tab is one project.
local function project(view, window, cwd)
  if exists(cwd) then
    return worktrees(cwd)
  end
  local trees
  each_pane(view, function(w, _, block)
    if trees or not window or w.window_id ~= window.window_id then
      return
    end
    local dir = terminal.cwd(block.block_id)
    if dir and exists(dir) then
      local ok, found = pcall(worktrees, dir)
      trees = ok and found or nil
    end
  end)
  if not trees then
    error("This pane's directory has been removed, and no other pane of the tab is in a repository: " .. cwd, 0)
  end
  return trees
end

-- Brings a pane to the front, out of its capsule if it is minimized.
local function show(block_id)
  local ok, err = nil, "That pane has closed."
  each_pane(session_view(), function(_, layer, block)
    if block.block_id ~= block_id then
      return
    end
    if layer.kind == "floating" then
      ok, err = rex.session.set_layer_state({ layer_id = layer.layer_id, state = "normal", focus = true })
    else
      ok, err = rex.session.focus_block({ block_id = block_id })
    end
  end)
  if not ok then
    error(err, 0)
  end
  navigate.touch(block_id)
end

-- What a new pane runs, in the main checkout: $1 is the agent's name, $2 the
-- worktree to work in, empty to make one. Quitting the agent leaves a shell.
--
-- direnv picks the account, through CLAUDE_CONFIG_DIR and CODEX_HOME, but only
-- when a prompt is shown, which a command given to the shell never reaches. So
-- it is loaded here, afresh, whatever this pane inherited. A worktree lacks the
-- ignored files of the main checkout, and with them perhaps its account, so the
-- two are compared. Nothing starts in an account that isn't certain.
local START = [=[
name=$1 dir=$2
unset CLAUDE_CONFIG_DIR CODEX_HOME DIRENV_DIR DIRENV_FILE DIRENV_DIFF DIRENV_WATCHES
stop() {
  echo "$1 Claude Code was not started." >&2
  exec /bin/zsh -l
}
load() {
  local env
  env=$(direnv export zsh) && eval "$env" || stop "direnv could not load the environment of $PWD."
  account="${CLAUDE_CONFIG_DIR:-default} ${CODEX_HOME:-default}"
}

load
main=$account
if [ -z "$dir" ]; then
  echo "Making a worktree for: $name"
  # Haiku now and then leaves out the type or answers something else. Work starts
  # all the same, if need be on a branch named after the time.
  for _ in 1 2; do
    branch=$(claude --model haiku --no-session-persistence --setting-sources "" --strict-mcp-config --tools "" \
      -p "Name a git branch for this task as <type>/<short-kebab-case>, in English, type one of feat fix docs refactor chore. Reply with the name only. Task: $name" </dev/null | tail -1)
    [[ $branch =~ '^[a-z0-9]+(-[a-z0-9]+)*$' ]] && branch=chore/$branch
    [[ $branch =~ '^(feat|fix|docs|refactor|chore)/[a-z0-9]+(-[a-z0-9]+)*$' ]] && break
    branch=chore/work-$(date +%m%d-%H%M)
  done
  git fetch --quiet origin
  wanted=$branch n=2
  while git show-ref --quiet "refs/heads/$branch" "refs/remotes/origin/$branch"; do
    branch=$wanted-$n n=$((n + 1))
  done
  dir=$(workmux add "$branch" --headless --json | jq -r .worktree_path)
  [ -d "$dir" ] || stop "workmux could not make a worktree for $branch."
fi
cd "$dir"
load
[ "$account" = "$main" ] || stop "Accounts differ: $main in the main checkout, $account here."
claude --name="$name"
exec /bin/zsh -l
]=]

-- Starts Claude Code as name in a floating pane over the tab of block_id, in the
-- worktree path, or in a new one when that is nil. main is the repository's main
-- checkout.
local function start(block_id, main, name, path)
  local window = window_of(session_view(), block_id)
  if not window then
    error("The pane this started from has closed.", 0)
  end

  local function taken(x, y)
    for _, layer in ipairs(window.layers or {}) do
      local b = layer.kind == "floating" and layer.bounds
      if b and math.abs(b[1] - x) < 0.01 and math.abs(b[2] - y) < 0.01 then
        return true
      end
    end
  end
  local x, y = BOUNDS[1], BOUNDS[2]
  for _ = 1, STEPS do
    if not taken(x, y) then
      break
    end
    x, y = x + STEP[1], y + STEP[2]
  end

  local r, err = rex.session.new_layer({
    window_id = window.window_id,
    bounds = { x, y, BOUNDS[3], BOUNDS[4] },
    layout = {
      block = {
        flavor = terminal.ID .. ".shell",
        options = {
          cwd = main,
          shell = "none",
          command = { "/bin/zsh", "-lic", START, "/bin/zsh", name, path or "" },
        },
      },
    },
    focus = true,
  })
  if not r then
    error(err, 0)
  end
  navigate.touch(r.block_ids[1])
  return r.block_ids[1]
end

rex.action({
  name = "open_agent",
  title = "Open Agent in Floating Pane",
  description = "Show one of the project's agents, or type a name to start another.",
  args = { block_id = "string?" },
  run = function(ctx, args)
    local here = args.block_id or ctx.block_id
    local cwd = here and terminal.cwd(here)
    if not cwd then
      error("This pane's directory can't be read.", 0)
    end

    local view = session_view()
    local tab = window_of(view, here)
    local trees = project(view, tab, cwd)
    -- Where workmux keeps the project's worktrees.
    local beside = trees[1].path .. "__worktrees/"
    local items, elsewhere, busy, current = {}, {}, {}, nil
    -- Whether an agent's directory has been removed. Which worktree it works in
    -- since can't be told, so none is sure to be free.
    local lost = false
    each_pane(view, function(window, _, block)
      local state = state_of(block.block_id)
      local dir = state and terminal.cwd(block.block_id)
      local tree = dir and tree_of(trees, dir)
      local removed = dir
        and not tree
        and (tab and window.window_id == tab.window_id or dir:sub(1, #beside) == beside)
        and not exists(dir)
      if tree or removed then
        if tree then
          busy[tree.path] = true
        else
          lost = true
        end
        local item = {
          id = block.block_id,
          title = name_of(block) or tree and tree.branch or "Agent",
          subtitle = tree and tree.branch or "⚠ its directory was removed; may work in any worktree",
          icon = "terminal",
          detail = state,
        }
        if block.block_id == here then
          current = item
        else
          -- Rex gives a tab's panes from back to front, and using a floating
          -- one brings it to the front.
          table.insert(window.window_id == view.active_window_id and items or elsewhere, 1, item)
        end
      end
    end)
    -- The floating pane used last comes first and this one after the others, so
    -- Enter alone goes back and forth between two.
    for _, item in ipairs(elsewhere) do
      items[#items + 1] = item
    end
    items[#items + 1] = current
    local idle = {}
    for i, tree in ipairs(trees) do
      if i > 1 and not busy[tree.path] then
        idle[tree.path] = tree
        items[#items + 1] = { id = tree.path, title = tree.branch, icon = "branch", detail = lost and "agent?" or "no agent" }
      end
    end

    local answer, why, detail = rex.ui.pick({
      title = "Agent",
      placeholder = "Pick a pane, or type a name for new work",
      confirm = "Start agent",
      items = items,
      allow_other = true,
    })
    if not answer then
      if why == "cancelled" or why == "timeout" then
        return
      end
      error(detail or why, 0)
    end

    -- As the palette closes, the app puts focus back where it was. Let that
    -- pass, or it takes focus from the pane shown here. rex.sleep doesn't
    -- exist in a config.
    rex.exec({ "/bin/sleep", "0.3" })

    if type(answer) == "table" then
      local name = answer.text:match("^%s*(.-)%s*$")
      if name ~= "" then
        return start(here, trees[1].path, name)
      end
    elseif idle[answer] then
      return start(here, trees[1].path, idle[answer].branch, answer)
    else
      show(answer)
      return answer
    end
  end,
})
