-- content/tiles/flagTable.lua
-- The master template for tile flags. All tiles inherit these properties automatically.
-- Only declare a flag in a specific tile if it differs from these defaults.

return {
    solid = false,         -- Blocks movement
    z = 0,                 -- Elevation level (entities pass elevated tiles when entity.z >= tile.z)
    speedMod = 1.0,        -- Multiplier for walking speed
    healthAffect = 0,      -- HP change per second
    interactable = false,  -- Can the player interact with this?
    interactMessage = false, -- Message displayed on interaction
    footstepSound = false,   -- SFX id in content/audio/sfx/ played while walking
    destructible = false   -- Can this tile be destroyed?
}
