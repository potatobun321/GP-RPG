-- Sprout Lands Hills / Cliffs Tileset (16x16) - Art by Cup Nooble
return {
    id = "sprout_hills",
    texturePath = "content/assets/sprout_lands/Hills.png",
    tileW = 16,
    tileH = 16,
    tiles = {
        sl_hill_tl    = { col = 1, row = 1, name = "Hill TL",      flags = { solid = true, height = 64 } },
        sl_hill_t     = { col = 2, row = 1, name = "Hill T",       flags = { solid = true, height = 64 } },
        sl_hill_tr    = { col = 3, row = 1, name = "Hill TR",      flags = { solid = true, height = 64 } },
        sl_hill_l     = { col = 1, row = 2, name = "Hill L",       flags = { solid = true, height = 64 } },
        sl_hill_top   = { col = 2, row = 2, name = "Hill Top",     flags = { solid = true, z = 16 } },
        sl_hill_r     = { col = 3, row = 2, name = "Hill R",       flags = { solid = true, height = 64 } },
        sl_hill_bl    = { col = 1, row = 3, name = "Hill Cliff L", flags = { solid = true, height = 64 } },
        sl_hill_b     = { col = 2, row = 3, name = "Hill Cliff",   flags = { solid = true, height = 64 } },
        sl_hill_br    = { col = 3, row = 3, name = "Hill Cliff R", flags = { solid = true, height = 64 } },
        sl_hill_stair = { col = 10, row = 6, name = "Hill Stairs", flags = { solid = false } },
    }
}
