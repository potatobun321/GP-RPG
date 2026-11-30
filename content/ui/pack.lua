-- content/ui/pack.lua
-- Standard PNG UI & Icon Asset Pack manifest.
return {
    id = "default_ui",
    texturePath = "content/assets/ui/ui_pack.png",
    elements = {
        panel_dark  = { x = 0,  y = 0, w = 24, h = 24, nineSlice = { 6, 6, 6, 6 } },
        panel_light = { x = 24, y = 0, w = 24, h = 24, nineSlice = { 6, 6, 6, 6 } },
        btn_normal  = { x = 48, y = 0, w = 24, h = 24, nineSlice = { 5, 5, 5, 5 } },
        btn_hover   = { x = 72, y = 0, w = 24, h = 24, nineSlice = { 5, 5, 5, 5 } },
        btn_pressed = { x = 96, y = 0, w = 24, h = 24, nineSlice = { 5, 5, 5, 5 } },
        bar_frame   = { x = 0,  y = 24, w = 24, h = 16, nineSlice = { 4, 4, 4, 4 } },

        icon_play   = { x = 0,   y = 40, w = 16, h = 16 },
        icon_pause  = { x = 16,  y = 40, w = 16, h = 16 },
        icon_stop   = { x = 32,  y = 40, w = 16, h = 16 },
        icon_cam    = { x = 48,  y = 40, w = 16, h = 16 },
        icon_save   = { x = 64,  y = 40, w = 16, h = 16 },
        icon_plus   = { x = 80,  y = 40, w = 16, h = 16 },
        icon_trash  = { x = 96,  y = 40, w = 16, h = 16 },
        icon_step   = { x = 112, y = 40, w = 16, h = 16 },
    }
}
