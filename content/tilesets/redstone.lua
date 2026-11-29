-- Redstone Logic Tileset (16x16) - Generated via Piskel MCP
return {
    id = "redstone",
    texturePath = "content/assets/redstone/redstone.png",
    tileW = 16,
    tileH = 16,
    tiles = {
        rs_lever       = { col = 1, row = 1, name = "RS Lever (Off)",       flags = { solid = false, redstone = "lever" } },
        rs_lever_on    = { col = 2, row = 1, name = "RS Lever (On)",        flags = { solid = false, redstone = "lever", rsActive = true } },
        rs_plate       = { col = 1, row = 2, name = "RS Plate (Off)",       flags = { solid = false, redstone = "plate" } },
        rs_plate_on    = { col = 2, row = 2, name = "RS Plate (On)",        flags = { solid = false, redstone = "plate", rsActive = true } },
        rs_torch       = { col = 1, row = 3, name = "RS Torch (Off)",       flags = { solid = false, redstone = "torch" } },
        rs_torch_on    = { col = 2, row = 3, name = "RS Torch (On)",        flags = { solid = false, redstone = "torch", rsActive = true } },
        rs_repeater    = { col = 1, row = 4, name = "RS Repeater (Off)",    flags = { solid = false, redstone = "repeater" } },
        rs_repeater_on = { col = 2, row = 4, name = "RS Repeater (On)",     flags = { solid = false, redstone = "repeater", rsActive = true } },
        rs_lamp        = { col = 1, row = 5, name = "RS Lamp (Off)",        flags = { solid = true,  redstone = "lamp" } },
        rs_lamp_on     = { col = 2, row = 5, name = "RS Lamp (On)",         flags = { solid = true,  redstone = "lamp", rsActive = true } },
        rs_gate        = { col = 1, row = 6, name = "RS Gate (Closed)",     flags = { solid = true,  redstone = "gate" } },
        rs_gate_on     = { col = 2, row = 6, name = "RS Gate (Open)",       flags = { solid = false, redstone = "gate", rsActive = true } },
        rs_wire        = { col = 1, row = 7, name = "RS Wire (Off)",        flags = { solid = false, redstone = "wire" } },
        rs_wire_on     = { col = 2, row = 7, name = "RS Wire (On)",         flags = { solid = false, redstone = "wire", rsActive = true } },
    }
}
