-- tools/neofetch/init.lua
-- Customizable neofetch Easter egg for the ~ developer console.

local Neofetch = {}

local function countMapTiles(world)
    local placed, subs = 0, 0
    if not world or not world.layers then return placed, subs end
    for l = 1, #world.layers do
        for _, row in pairs(world.layers[l]) do
            for _, cell in pairs(row) do
                if cell.typeId then placed = placed + 1 end
                if cell.subTiles then
                    for _, subRow in pairs(cell.subTiles) do
                        for _ in pairs(subRow) do
                            subs = subs + 1
                        end
                    end
                end
            end
        end
    end
    return placed, subs
end

local function gatherStats(game)
    local Context      = require('engine.core.context')
    local Factory      = require('engine.core.factory')
    local Registry     = require('engine.ecs.registry')
    local PluginLoader = require('engine.core.plugin_loader')
    local Theme        = require('engine.core.theme')

    local tileDefs = 0
    for _ in pairs(Factory.tiles or {}) do tileDefs = tileDefs + 1 end

    local placedTiles, placedSubTiles = countMapTiles(game and game.world)

    local entities, npcs = 0, 0
    local playerId = game and game.playerId
    for id, comps in pairs(Registry.entities or {}) do
        entities = entities + 1
        if id ~= playerId and comps.Flags and (comps.Flags.is_interactable or comps.ActiveComposite) then
            npcs = npcs + 1
        end
    end

    local enabledPlugins = {}
    for _, id in ipairs(PluginLoader.order or {}) do
        if PluginLoader.enabled[id] then
            table.insert(enabledPlugins, id)
        end
    end

    local loveVer = "Lua " .. (_VERSION or "5.1")
    if love and love.getVersion then
        local maj, min, rev = love.getVersion()
        loveVer = string.format("LOVE %d.%d.%d", maj or 0, min or 0, rev or 0)
    end

    local sw, sh = 0, 0
    if love and love.graphics and love.graphics.getDimensions then
        sw, sh = love.graphics.getDimensions()
    end

    local fps = (love and love.timer and love.timer.getFPS) and love.timer.getFPS() or 0
    local world = game and game.world
    local mapName = (game and game.currentMapName) or "none"
    local mapInfo = world
        and string.format("%s (%dx%d @ %dpx, %d layers)", mapName, world.width or 0, world.height or 0, world.tileSize or 32, #world.layers)
        or mapName

    return {
        packName       = Context.pack and Context.pack.name or "GP-RPG",
        loveVersion    = loveVer,
        resolution     = string.format("%dx%d", sw, sh),
        mapInfo        = mapInfo,
        tileDefs       = tileDefs,
        placedTiles    = placedTiles,
        placedSubTiles = placedSubTiles,
        entities       = entities,
        npcs           = npcs,
        plugins        = (#enabledPlugins > 0) and table.concat(enabledPlugins, ", ") or "none",
        theme          = Theme.current or "default",
        fps            = fps,
    }
end

function Neofetch.buildLines(game, customConfig)
    local cfg = customConfig or require('tools.neofetch.config')
    local stats = gatherStats(game)
    local logo = cfg.logo or {}
    local fields = cfg.fields or {}

    local logoW = 0
    for _, line in ipairs(logo) do
        if #line > logoW then logoW = #line end
    end

    local right = { cfg.title or "gp-rpg@love2d", string.rep("-", #(cfg.title or "gp-rpg@love2d")) }
    for _, f in ipairs(fields) do
        local ok, val = pcall(f.value, stats)
        table.insert(right, string.format("%s: %s", f.label, ok and tostring(val) or "err"))
    end

    local totalRows = math.max(#logo, #right)
    local out = {}
    for i = 1, totalRows do
        local leftStr  = logo[i] or ""
        local padded   = leftStr .. string.rep(" ", logoW - #leftStr + 3)
        local rightStr = right[i] or ""
        table.insert(out, {
            text  = padded .. rightStr,
            color = (i <= 2 and cfg.logoColor) or cfg.valueColor or { 0.9, 0.9, 0.9 },
        })
    end
    return out
end

function Neofetch.run(Console, game)
    local lines = Neofetch.buildLines(game)
    for _, entry in ipairs(lines) do
        Console.log(entry.text, entry.color)
    end
end

return Neofetch
