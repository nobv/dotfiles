-- Moving focus between panes the way tmux's select-pane does, and so
-- vim-tmux-navigator. keys.lua binds ctrl+h/j/k/l to M.key; nvim at the edge
-- of its splits calls the navigate_pane action
-- (modules/editors/neovim/after/plugin/rex-navigator.lua).

local terminal = require("terminal")

local M = {}

local EPSILON = 1e-6

------------------------------------------------------------------------
-- Layout helpers
------------------------------------------------------------------------
-- A layout node is either { rect, block_id } or { rect, split = { direction,
-- ratio, before, after } }. A rect is { x, y, width, height } in fractions
-- of the window, for tiled and floating layers alike. Zoom leaves the rects
-- as they are.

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

local function overlap(r, s, i)
  return math.min(r[i] + r[i + 2], s[i] + s[i + 2]) - math.max(r[i], s[i])
end

-- Whether key a sorts before key b, treating values within EPSILON as equal.
local function before(a, b)
  if not b then
    return true
  end
  for i = 1, #a do
    if math.abs(a[i] - b[i]) > EPSILON then
      return a[i] < b[i]
    end
  end
  return false
end

-- The pane step places after block_id (before it when negative) among those
-- in its layer, in layout order and wrapping around; nil when it is alone.
function M.neighbour(view, block_id, step)
  local _, layer = locate(view, block_id)
  if not layer then
    return nil
  end
  local nodes = blocks_in(layer.layout or {})
  for i, node in ipairs(nodes) do
    if node.block_id == block_id then
      local other = nodes[(i - 1 + step) % #nodes + 1].block_id
      if other ~= block_id then
        return other
      end
    end
  end
end

------------------------------------------------------------------------
-- Where to go
------------------------------------------------------------------------
-- Rex's own directional focus differs from tmux: it wraps sideways when
-- nothing lies that way (ctrl+k in a single row goes to another pane), and it
-- counts floating panes. So the target is worked out here from the layout,
-- following tmux 3.8:
--   * From a tiled pane tiled panes come first. Focus goes to the nearest pane
--     on that side whose span overlaps this one across the move. With none it
--     wraps to the far side, and when that finds only this pane it stays put.
--   * When several panes qualify, the one used most recently wins, as in
--     tmux, so ctrl+h then ctrl+l comes back to the same pane. Rex can't
--     tell a config when focus moves, so "used" here means moved to or from
--     with these keys, or made by ctrl+a | or -; a click doesn't count.
--     Among panes never used, the first in layout order wins, as tmux takes
--     the first in its pane list.
--   * tmux doesn't move into or out of a floating pane. Here the work is in
--     them (README.md), so both ways go. Seen from the centre of this pane, the
--     centre of the next has to lie more that way than to either side. From a
--     floating pane focus goes to another pane of the float that way, else to
--     the nearest float, else to the nearest tiled pane, else it stays put.
--     From a tiled pane with no tiled one that way it goes to the nearest
--     float, else to one centred right over it, and only then wraps. Minimized
--     floats don't count.

local AXES = {
  left = { axis = 1, sign = -1 },
  right = { axis = 1, sign = 1 },
  up = { axis = 2, sign = -1 },
  down = { axis = 2, sign = 1 },
}

-- When focus last left or reached each pane through here, for tmux's
-- most-recent rule. It starts empty on every config load.
local used, clock = {}, 0
function M.touch(block_id)
  clock = clock + 1
  used[block_id] = clock
end
local touch = M.touch

-- The pane among nodes nearest to `from` in direction, on that side and
-- overlapping it across the move; nil when there is none.
local function nearest(nodes, from, direction, recent)
  local a, sign = AXES[direction].axis, AXES[direction].sign
  local p = 3 - a
  local edge = sign > 0 and from[a] + from[a + 2] or from[a]
  local best, best_key
  for i, node in ipairs(nodes) do
    local r = node.rect
    local near = sign > 0 and r[a] or r[a] + r[a + 2]
    local gap = (near - edge) * sign
    if gap > -EPSILON and overlap(r, from, p) > EPSILON then
      local key = { gap, -(recent[node.block_id] or 0), i }
      if before(key, best_key) then
        best, best_key = node.block_id, key
      end
    end
  end
  return best
end

-- How far r's centre lies from that of `from`: along the direction, then to the
-- side of it.
local function offset(r, from, direction)
  local a, sign = AXES[direction].axis, AXES[direction].sign
  local function between(i)
    return r[i] + r[i + 2] / 2 - from[i] - from[i + 2] / 2
  end
  return between(a) * sign, math.abs(between(3 - a))
end

-- Between layers panes overlap, so edges don't tell which way one lies, and
-- `nearest` doesn't serve: this goes by the centres. Being off to the side
-- counts double, so that in two rows of floats focus keeps to its row.
local function ahead(nodes, from, direction)
  local best, least
  for _, node in ipairs(nodes) do
    local along, aside = offset(node.rect, from, direction)
    if along > EPSILON and along > aside - EPSILON then
      local distance = along + 2 * aside
      if not best or distance < least - EPSILON then
        best, least = node.block_id, distance
      end
    end
  end
  return best
end

-- The front pane among nodes, given from back to front, that is centred on
-- `from` and so lies in no direction from it: a float as it opens, over the
-- right half of a split tab.
local function centred(nodes, from)
  for i = #nodes, 1, -1 do
    local along, aside = offset(nodes[i].rect, from, "right")
    if math.abs(along) < 0.02 and aside < 0.02 then
      return nodes[i].block_id
    end
  end
end

-- The pane to focus when moving from block_id in direction, or nil to stay.
-- Pure: it reads only view and recent (block_id -> when last used), so tests
-- can call it with a made-up layout.
function M.target(view, block_id, direction, recent)
  recent = recent or used
  if not AXES[direction] then
    return nil
  end
  local window, layer = locate(view, block_id)
  local from = layer and rect_of(layer, block_id)
  if not from then
    return nil
  end
  local nodes = blocks_in(layer.layout or {})
  local to = nearest(nodes, from, direction, recent)

  -- The tiled panes, and the floats showing apart from this one, from back to
  -- front.
  local tiled, floats = {}, {}
  for _, other in ipairs(window.layers or {}) do
    if other.kind == "tiled" then
      blocks_in(other.layout or {}, tiled)
    elseif other ~= layer and other.state ~= "minimized" then
      blocks_in(other.layout or {}, floats)
    end
  end

  to = to or ahead(floats, from, direction)
  if layer.kind == "floating" then
    to = to or ahead(tiled, from, direction)
  else
    to = to or centred(floats, from)
  end
  if not to and layer.kind ~= "floating" then
    -- Wrap: look from just beyond the opposite edge of the window.
    local a, sign = AXES[direction].axis, AXES[direction].sign
    local far = { from[1], from[2], from[3], from[4] }
    far[a] = sign > 0 and 0 or 1
    far[a + 2] = 0
    to = nearest(nodes, far, direction, recent)
  end
  if to == block_id then
    return nil
  end
  return to
end

-- Move focus from block_id, as select-pane -t <block_id> does. Moving focus
-- ends a zoom, as in tmux. Returns the pane focused, nil when there is
-- nowhere to go, or nil and Rex's error.
local function move_focus(view, block_id, direction)
  local to = M.target(view, block_id, direction)
  if not to then
    return nil
  end
  -- A float comes to the front with focus, or it could stay hidden.
  local _, layer = locate(view, to)
  local ok, err
  if layer.kind == "floating" then
    ok, err = rex.session.set_layer_state({ layer_id = layer.layer_id, state = "normal", focus = true })
  end
  if not err then
    ok, err = rex.session.focus_block({ block_id = to })
  end
  if not ok then
    return nil, err
  end
  touch(block_id)
  touch(to)
  return to
end

-- nvim takes some 40 ms to hand a key over, so when ctrl+l is pressed twice
-- quickly in nvim both keys can reach it before focus moves, and it asks
-- twice from its own pane. The last move it asked for is kept so that the
-- second request goes on from where the first left focus, as two presses do
-- in tmux. Only within a second, so that an old request is not taken for a
-- second press.
local asked

-- For nvim at the edge of its splits: `rex do navigate_pane direction=left
-- block_id=$REX_BLOCK`. It moves from that pane, as vim-tmux-navigator's
-- select-pane -t $TMUX_PANE does, even if focus has moved on since (by the
-- mouse, say), except to finish a quick second press as above.
rex.action({
  name = "navigate_pane",
  title = "Navigate Pane",
  description = "Move focus to the pane in a direction, as tmux's select-pane does.",
  args = { direction = "string", block_id = "string?" },
  run = function(ctx, args)
    local block_id = args.block_id or ctx.block_id
    local view, err = rex.session.view({})
    if not view then
      error(err)
    end
    local window = locate(view, block_id)
    if not window then
      error("no such pane: " .. tostring(block_id))
    end
    local from = block_id
    if asked and asked.from == block_id and asked.to == window.focused_block_id and os.time() - asked.at <= 1 then
      from = asked.to
    end
    local to
    to, err = move_focus(view, from, args.direction)
    if err then
      error(err)
    end
    if to then
      asked = { from = block_id, to = to, at = os.time() }
    end
  end,
})

------------------------------------------------------------------------
-- Programs that navigate by themselves
------------------------------------------------------------------------
-- ctrl+h/j/k/l go to the program instead when it navigates by itself:
-- nvim/vim/view/fzf (their own splits and lists; nvim leaves at a split edge
-- through navigate_pane), or tmux or herdr (a multiplexer running inside a
-- Rex tab, whose own bindings take over). This holds in a floating pane too.

-- The names the tmux binding matches:
-- (\S+/)?g?\.?(view|l?n?vim?x?|fzf)(diff)?(-wrapped)?
local function navigates_itself(command)
  local name = (command:match("([^/]+)$") or command):lower()
  if name == "tmux" or name == "herdr" then
    return true
  end
  name = name:gsub("%-wrapped$", ""):gsub("diff$", ""):gsub("^g?%.?", "")
  return name == "view" or name == "fzf" or name:match("^l?n?vim?x?$") ~= nil
end

local function foreground_navigates_itself(block_id)
  local info = terminal.process(block_id)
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

-- The function to bind to a key for a direction: it leaves the key to the
-- program when that navigates by itself (returning false passes it on), and
-- otherwise moves focus. With nowhere to go it still takes the key, as tmux
-- does, so ctrl+j never reaches the shell as a newline.
function M.key(direction)
  return function(ctx)
    local block_id = ctx.block_id
    if not block_id or foreground_navigates_itself(block_id) then
      return false
    end
    -- A failed Rex call leaves focus where it is; the key is still taken.
    local view = rex.session.view({})
    if view then
      move_focus(view, block_id, direction)
    end
    return true
  end
end

return M
