-- Sprout Lands Animated Water (16x16, 4 frames) - Art by Cup Nooble
return {
    id = "sprout_water",
    texturePath = "content/assets/sprout_lands/Water.png",
    tileW = 16,
    tileH = 16,
    tiles = {
        sl_water = {
            col = 1, row = 1,
            name = "Sprout Water",
            flags = { solid = false, speedMod = 0.55, footstepSound = "splash" },
            animation = {
                frameW = 16, frameH = 16,
                left = 0, top = 0, border = 0,
                frames = "1-4",
                duration = 0.25,
                phase = "sync",
                mode = "loop",
            },
        },
    }
}
