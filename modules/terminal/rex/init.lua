-- Rex configuration, linked to ~/.config/rex/init.lua by modules/terminal/rex.
-- Apply edits with `rex config reload`; check them with `rex config check`.

local TERMINAL = "com.superlogical.terminal"
local EPSILON = 1e-6

------------------------------------------------------------------------
-- Layout helpers
------------------------------------------------------------------------
-- A layout node is either { rect, block_id } or { rect, split = { direction,
-- ratio, before, after } }. A rect is { x, y, width, height } in fractions
-- of the window, for tiled and floating layers alike.

local function blocks_in(node, out)
  out = out or {}
  if node.block_id then
    out[#out + 1] = node
  elseif node.split then
    blocks_in(node.split.before, out)
    blocks_in(node.split.after, out)
  end
  return out
end

-- The window and layer holding a block.
local function locate(view, block_id)
  for _, window in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == block_id then
          return window, layer
        end
      end
    end
  end
end

local function rect_of(layer, block_id)
  for _, node in ipairs(blocks_in(layer.layout or {})) do
    if node.block_id == block_id then
      return node.rect
    end
  end
end

local function process_of(block_id)
  return rex.block.call(TERMINAL, "process", { block_id = block_id })
end

------------------------------------------------------------------------
-- Moving focus
------------------------------------------------------------------------
-- In the tiled layout this is Rex's own directional focus, wrapping at the
-- edge as tmux's select-pane does. Rex's directional focus never enters a
-- floating pane, and leaves one only for a pane lying wholly on that side
-- (wrapping from a float jumps the wrong way), so from a float the nearest
-- tiled pane in that direction is picked here instead.

local AXES = {
  left = { axis = 1, sign = -1 },
  right = { axis = 1, sign = 1 },
  up = { axis = 2, sign = -1 },
  down = { axis = 2, sign = 1 },
}

-- The tiled pane to go to from a float's pane: the nearest one whose centre
-- lies in the direction, preferring panes level with it; when there is none,
-- the pane under it.
local function tiled_target(window, from, direction)
  local tiled
  for _, layer in ipairs(window.layers or {}) do
    if layer.kind == "tiled" then
      tiled = layer
    end
  end
  if not tiled then
    return nil
  end
  local a = AXES[direction].axis
  local p = 3 - a
  local sign = AXES[direction].sign
  local function centre(r, i)
    return r[i] + r[i + 2] / 2
  end
  local function overlap(r, s, i)
    return math.min(r[i] + r[i + 2], s[i] + s[i + 2]) - math.max(r[i], s[i])
  end

  local best, best_key
  for _, node in ipairs(blocks_in(tiled.layout or {})) do
    local r = node.rect
    local ahead = (centre(r, a) - centre(from, a)) * sign
    if ahead > EPSILON then
      -- Gap between the facing edges; 0 when they overlap.
      local near = sign > 0 and r[a] or r[a] + r[a + 2]
      local edge = sign > 0 and from[a] + from[a + 2] or from[a]
      local key = {
        overlap(r, from, p) > EPSILON and 0 or 1,
        math.max(0, (near - edge) * sign),
        ahead,
      }
      local better = not best_key
      for i = 1, #key do
        if better or key[i] ~= best_key[i] then
          better = better or key[i] < best_key[i]
          break
        end
      end
      if better then
        best, best_key = node.block_id, key
      end
    end
  end
  if best then
    return best
  end

  local under, most = nil, 0
  for _, node in ipairs(blocks_in(tiled.layout or {})) do
    local area = math.max(0, overlap(node.rect, from, 1)) * math.max(0, overlap(node.rect, from, 2))
    if area > most then
      under, most = node.block_id, area
    end
  end
  return under
end

local function move_focus(block_id, direction)
  if not AXES[direction] then
    return
  end
  local view = rex.session.view({})
  local window, layer = locate(view, block_id)
  if not (layer and layer.kind == "floating") then
    rex.session.focus_direction({ direction = direction, wrap = true })
    return
  end
  -- Another pane of the float, or a tiled pane wholly on that side.
  rex.session.focus_direction({ direction = direction, wrap = false })
  local now = locate(rex.session.view({}), block_id)
  if now and now.focused_block_id ~= block_id then
    return
  end
  local from = rect_of(layer, block_id)
  local target = from and tiled_target(window, from, direction)
  if target then
    rex.session.focus_block({ block_id = target })
  end
end

-- For nvim at the edge of its splits: `rex do navigate_pane direction=left`.
rex.action({
  name = "navigate_pane",
  title = "Navigate Pane",
  description = "Move focus to the pane in a direction, leaving a floating pane for the tiled layout.",
  args = { direction = "string", block_id = "string?" },
  run = function(ctx, args)
    move_focus(args.block_id or ctx.block_id, args.direction)
  end,
})

------------------------------------------------------------------------
-- ctrl+h/j/k/l: move between panes, like vim-tmux-navigator in tmux
------------------------------------------------------------------------
-- The key goes to the program instead when it navigates by itself:
-- nvim/vim/view/fzf (their own splits and lists; nvim leaves at a split edge
-- through navigate_pane, see
-- modules/editors/neovim/after/plugin/rex-navigator.lua), or tmux (a desk
-- attached inside a Rex tab, whose own bindings take over). This holds in a
-- floating pane too.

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
  local info = process_of(block_id)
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

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
  rex.bind("ctrl+" .. key, function(ctx)
    local block_id = ctx.block_id
    if not block_id or foreground_navigates_itself(block_id) then
      return false
    end
    move_focus(block_id, direction)
    return true
  end)
end

------------------------------------------------------------------------
-- ctrl+a: the tmux prefix
------------------------------------------------------------------------
-- ctrl+a now starts a key sequence, so press it twice to send one to the
-- program (tmux's send-prefix), e.g. for the shell's beginning-of-line or
-- the prefix of a tmux attached inside a Rex tab.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

------------------------------------------------------------------------
-- ctrl+a | and ctrl+a -: split like tmux
------------------------------------------------------------------------
-- The new pane starts in the current pane's directory and takes focus, as
-- tmux's `split-window -c "#{pane_current_path}"` does. Then, like
-- tmux-split-even in modules/terminal/tmux, its siblings are evened out when
-- there are 3 or more. Rex nests splits two at a time, so the siblings are
-- the run of same-direction splits around the new pane, each subtree hanging
-- off that run counting as one. Rex can't run Lua when a pane closes, so
-- unlike tmux the remaining siblings are not evened out then.

-- Siblings below a node: a split in the same direction is part of the run.
local function siblings(node, direction)
  if node.split and node.split.direction == direction then
    return siblings(node.split.before, direction) + siblings(node.split.after, direction)
  end
  return 1
end

local function first_block(node)
  while node.split do
    node = node.split.before
  end
  return node.block_id
end

-- Give every sibling of the run under node an equal share.
local function even_run(node, direction)
  if not (node.split and node.split.direction == direction) then
    return
  end
  local before, after = node.split.before, node.split.after
  local n = siblings(before, direction)
  -- Any block on each side names the split between them.
  rex.session.resize_pane({
    before_block_id = first_block(before),
    after_block_id = first_block(after),
    direction = direction,
    ratio = n / (n + siblings(after, direction)),
  })
  even_run(before, direction)
  even_run(after, direction)
end

-- The splits from node down to block_id's parent.
local function path_to(node, block_id, path)
  if node.block_id then
    return node.block_id == block_id
  end
  if not node.split then
    return false
  end
  path[#path + 1] = node
  if path_to(node.split.before, block_id, path) or path_to(node.split.after, block_id, path) then
    return true
  end
  path[#path] = nil
  return false
end

local function even_siblings(block_id, direction)
  local _, layer = locate(rex.session.view({}), block_id)
  local path = {}
  if not (layer and path_to(layer.layout or {}, block_id, path)) then
    return
  end
  local top = #path
  if top == 0 or path[top].split.direction ~= direction then
    return
  end
  while top > 1 and path[top - 1].split.direction == direction do
    top = top - 1
  end
  if siblings(path[top], direction) >= 3 then
    even_run(path[top], direction)
  end
end

rex.action({
  name = "split_pane_even",
  title = "Split Pane Like tmux",
  description = "Split in the current directory, then even out the new pane's siblings.",
  -- horizontal: side by side (tmux split-window -h); vertical: one above the other.
  args = { direction = "string", block_id = "string?" },
  run = function(ctx, args)
    local anchor = args.block_id or ctx.block_id
    if not anchor then
      return
    end
    local block = { flavor = TERMINAL .. ".shell" }
    local info = process_of(anchor)
    local cwd = info and info.foreground and info.foreground.cwd
    if cwd and cwd ~= "" then
      block.options = { cwd = cwd }
    end
    local r = rex.session.new_split({
      anchor_id = anchor,
      direction = args.direction,
      side = "after",
      layout = { block = block },
      focus = true,
    })
    local new = r and r.block_ids and r.block_ids[1]
    if new then
      even_siblings(new, args.direction)
    end
    return new
  end,
})

rex.bind("ctrl+a>shift+\\", "split_pane_even", { direction = "horizontal" })
rex.bind("ctrl+a>-", "split_pane_even", { direction = "vertical" })
