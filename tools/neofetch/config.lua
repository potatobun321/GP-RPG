-- tools/neofetch/config.lua
-- Customize the ASCII logo, colors, and stats shown by the `neofetch` console command.

return {
    title      = "gp-rpg@love2d",
    logoColor  = { 0.35, 0.85, 1.0 },
    labelColor = { 0.45, 0.95, 0.65 },
    valueColor = { 0.92, 0.92, 0.95 },

    logo = {
        "   ______ ____        ____  ____  ______ ",
        "  / ____// __ \\      / __ \\/ __ \\/ ____/ ",
        " / / __ / /_/ /_____/ /_/ / /_/ / / __   ",
        "/ /_/ // ____/_____/ _, _/ ____/ /_/ /   ",
        "\\____//_/         /_/ |_/_/    \\____/    ",
        "                                         ",
        "   [ table-driven love2d game engine ]   ",
    },

    -- Add, remove, or reorder rows freely. Each value(ctx) receives live engine stats.
    fields = {
        { label = "Engine",   value = function(ctx) return (ctx.packName or "GP-RPG") .. " (v6.5)" end },
        { label = "Runtime",  value = function(ctx) return ctx.loveVersion end },
        { label = "Window",   value = function(ctx) return ctx.resolution end },
        { label = "Map",      value = function(ctx) return ctx.mapInfo end },
        { label = "Tiles",    value = function(ctx) return string.format("%d defs | %d placed (%d sub)", ctx.tileDefs, ctx.placedTiles, ctx.placedSubTiles) end },
        { label = "Entities", value = function(ctx) return string.format("%d active (%d NPCs)", ctx.entities, ctx.npcs) end },
        { label = "Plugins",  value = function(ctx) return ctx.plugins end },
        { label = "Theme",    value = function(ctx) return ctx.theme end },
        { label = "FPS",      value = function(ctx) return tostring(ctx.fps) end },
    },
}
