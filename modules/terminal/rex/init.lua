-- Rex configuration, linked to ~/.config/rex/init.lua by modules/terminal/rex.
-- It only loads the rest, from lua/ beside it (linked to ~/.config/rex/lua):
-- keys.lua holds every key binding, and each other file one feature.
-- Apply edits with `rex config reload`; check them with `rex config check`.

-- Rex looks for modules beside this file's path as given (the link in
-- ~/.config/rex, not the file it points to). Lua outside Rex, as in the
-- tests, puts "@" before that path.
local source = debug.getinfo(1, "S").source:gsub("^@", "")
local dir = source:match("^(.*/)") or "./"
package.path = dir .. "lua/?.lua;" .. package.path

-- The actions first, then the keys that name them.
require("navigate")
require("split")
require("close")
require("swap")
require("agents")
require("keys")
