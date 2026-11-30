-- Sprout Lands Fences Tileset (16x16) - Art by Cup Nooble
return {
    id = "sprout_fences",
    texturePath = "content/assets/sprout_lands/Fences.png",
    tileW = 16,
    tileH = 16,
    tiles = {
        sl_fence_post = { col = 1, row = 4, name = "Fence Post", flags = { solid = true, height = 16 } },
        sl_fence_vt   = { col = 1, row = 1, name = "Fence V Top", flags = { solid = true, height = 16 } },
        sl_fence_vm   = { col = 1, row = 2, name = "Fence V Mid", flags = { solid = true, height = 16 } },
        sl_fence_vb   = { col = 1, row = 3, name = "Fence V Bot", flags = { solid = true, height = 16 } },
        sl_fence_hl   = { col = 2, row = 4, name = "Fence H Left", flags = { solid = true, height = 16 } },
        sl_fence_hm   = { col = 3, row = 4, name = "Fence H Mid",  flags = { solid = true, height = 16 } },
        sl_fence_hr   = { col = 4, row = 4, name = "Fence H Right", flags = { solid = true, height = 16 } },
        sl_fence_tl   = { col = 2, row = 1, name = "Fence Corner TL", flags = { solid = true, height = 16 } },
        sl_fence_tr   = { col = 4, row = 1, name = "Fence Corner TR", flags = { solid = true, height = 16 } },
        sl_fence_bl   = { col = 2, row = 3, name = "Fence Corner BL", flags = { solid = true, height = 16 } },
        sl_fence_br   = { col = 4, row = 3, name = "Fence Corner BR", flags = { solid = true, height = 16 } },
    }
}
