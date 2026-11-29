-- Sprout Lands Bridge & Paths (16x16) - Art by Cup Nooble
return {
    id = "sprout_props",
    texturePath = "content/assets/sprout_lands/Wood_Bridge.png",
    tileW = 16,
    tileH = 16,
    tiles = {
        sl_bridge_vt = { col = 1, row = 1, name = "Bridge V Top", flags = { solid = false } },
        sl_bridge_vm = { col = 1, row = 2, name = "Bridge V Mid", flags = { solid = false } },
        sl_bridge_vb = { col = 1, row = 3, name = "Bridge V Bot", flags = { solid = false } },
        sl_bridge_hl = { col = 3, row = 1, name = "Bridge H Left", flags = { solid = false } },
        sl_bridge_hm = { col = 4, row = 1, name = "Bridge H Mid",  flags = { solid = false } },
        sl_bridge_hr = { col = 5, row = 1, name = "Bridge H Right", flags = { solid = false } },
        sl_path_v    = { col = 1, row = 1, name = "Path Planks V", texturePath = "content/assets/sprout_lands/Paths.png" },
        sl_path_h    = { col = 3, row = 4, name = "Path Planks H", texturePath = "content/assets/sprout_lands/Paths.png" },
    }
}
