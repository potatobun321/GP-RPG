-- Aether Circuitry Tileset (16x16) - Original cyan/gold arcane-tech circuitry
return {
    id = "circuit",
    texturePath = "content/assets/circuit/circuit.png",
    tileW = 16,
    tileH = 16,
    tiles = {
        ac_switch      = { col = 1, row = 1, name = "Rune Switch (Off)",     flags = { solid = false, circuit = "switch" } },
        ac_switch_on   = { col = 2, row = 1, name = "Rune Switch (On)",      flags = { solid = false, circuit = "switch", acActive = true } },
        ac_pad         = { col = 1, row = 2, name = "Pressure Pad (Off)",    flags = { solid = false, circuit = "pad" } },
        ac_pad_on      = { col = 2, row = 2, name = "Pressure Pad (On)",     flags = { solid = false, circuit = "pad", acActive = true } },
        ac_inverter    = { col = 1, row = 3, name = "Phase Crystal (Off)",   flags = { solid = false, circuit = "inverter" } },
        ac_inverter_on = { col = 2, row = 3, name = "Phase Crystal (On)",    flags = { solid = false, circuit = "inverter", acActive = true } },
        ac_relay       = { col = 1, row = 4, name = "Signal Relay (Off)",    flags = { solid = false, circuit = "relay" } },
        ac_relay_on    = { col = 2, row = 4, name = "Signal Relay (On)",     flags = { solid = false, circuit = "relay", acActive = true } },
        ac_beacon      = { col = 1, row = 5, name = "Arcane Beacon (Off)",   flags = { solid = true,  height = 16, circuit = "beacon" } },
        ac_beacon_on   = { col = 2, row = 5, name = "Arcane Beacon (On)",    flags = { solid = true,  height = 16, circuit = "beacon", acActive = true } },
        ac_barrier     = { col = 1, row = 6, name = "Energy Barrier (Shut)", flags = { solid = true,  height = 64, circuit = "barrier" } },
        ac_barrier_on  = { col = 2, row = 6, name = "Energy Barrier (Open)", flags = { solid = false, circuit = "barrier", acActive = true } },
        ac_conduit     = { col = 1, row = 7, name = "Runewire (Off)",        flags = { solid = false, circuit = "conduit" } },
        ac_conduit_on  = { col = 2, row = 7, name = "Runewire (On)",         flags = { solid = false, circuit = "conduit", acActive = true } },
    }
}
