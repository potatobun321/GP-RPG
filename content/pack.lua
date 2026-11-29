-- content/pack.lua
-- Boot manifest: declares which preset, plugins, starting map, and initial mode to load.

return {
    name     = "GP-RPG",
    preset   = "CoreRPG_MVP",
    plugins  = nil, -- nil = auto-load all plugins in content/plugins/
    startMap = "map1",
    enter    = nil, -- optional plugin id to enter immediately on boot (e.g. "tetris", "sidescroller")
}
