-- Rex configuration, linked to ~/.config/rex/init.lua by modules/terminal/rex.
-- Apply edits with `rex config reload`; check them with `rex config check`.

local TERMINAL = "com.superlogical.terminal"

------------------------------------------------------------------------
-- ctrl+h/j/k/l: move between panes, like vim-tmux-navigator in tmux
------------------------------------------------------------------------
-- The key goes to the program instead of moving focus when:
--   * the program navigates by itself: nvim/vim/view/fzf (their own splits
--     and lists; nvim leaves at a split edge through `rex focus`, see
--     modules/editors/neovim/after/plugin/rex-navigator.lua), or tmux (a desk
--     still attached inside a Rex tab, whose own bindings take over);
--   * the pane floats. Rex's directional focus never enters a floating pane
--     and leaves one in unexpected directions, so a float keeps the key, the
--     way a tmux popup does.
-- Otherwise focus moves, wrapping at the edge as tmux's select-pane does.

-- The names the tmux binding matches:
-- (\S+/)?g?\.?(view|l?n?vim?x?|fzf)(diff)?(-wrapped)?
local function navigates_itself(command)
  local name = (command:match("([^/]+)$") or command):lower()
  if name == "tmux" then
    return true
  end
  name = name:gsub("%-wrapped$", ""):gsub("diff$", ""):gsub("^g?%.?", "")
  return name == "view" or name == "fzf" or name:match("^l?n?vim?x?$") ~= nil
end

local function foreground_navigates_itself(block_id)
  local info = rex.block.call(TERMINAL, "process", { block_id = block_id })
  if not info then
    return false
  end
  local fg = info.foreground
  if fg and (navigates_itself(fg.name or "") or navigates_itself(fg.argv0 or "")) then
    return true
  end
  -- Rex reports the foreground group's leader: the shell while a zsh widget
  -- runs fzf, and nothing once the first command of `git log | fzf` exits.
  -- So ask ps about every live process on the terminal, as tmux does.
  local child = info.child and info.child.pid
  if not child then
    return false
  end
  local r = rex.exec({
    "/bin/sh",
    "-c",
    '/bin/ps -o state= -o comm= -t "$(/bin/ps -o tty= -p "$1")"',
    "sh",
    tostring(child),
  }, { timeout = 2 })
  if not (r and r.ok) then
    return false
  end
  for line in r.stdout:gmatch("[^\n]+") do
    local state, command = line:match("^%s*(%S+)%s+(.-)%s*$")
    -- T stopped, X dead, Z zombie: a suspended nvim does not count.
    if state and not state:find("^[TXZ]") and navigates_itself(command) then
      return true
    end
  end
  return false
end

local function is_floating(block_id)
  local view = rex.session.view({})
  for _, window in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == block_id then
          return layer.kind == "floating"
        end
      end
    end
  end
  return false
end

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+" .. key, function(ctx)
    local block_id = ctx.block_id
    if not block_id or is_floating(block_id) or foreground_navigates_itself(block_id) then
      return false
    end
    rex.session.focus_direction({ direction = direction, wrap = true })
    return true
  end)
end
