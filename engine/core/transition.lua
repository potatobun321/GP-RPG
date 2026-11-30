-- core/transition.lua
local Factory = require('engine.core.factory')
local Console = require('engine.core.console')
local Context = require('engine.core.context')

local Transition = {}

-- excludeX, excludeY: when searching the same map, skip the origin tile so we
-- don't teleport a player back to the exact tile they stepped on.
function Transition.findReturnTile(targetMap, currentMap, targetLinkId, excludeX, excludeY)
    local sameMap = (targetMap == currentMap)

    if sameMap then
        local world = _G.game and _G.game.world
        local layers = world and world.layers or (world and world.grid and { world.grid })
        if layers then
            local defaults = Factory.getTile("scene").flags or {}
            for l = 1, math.min(3, #layers) do
                local grid = layers[l]
                if grid then
                    for gy, row in pairs(grid) do
                        for gx, tdata in pairs(row) do
                            if tdata.typeId == "scene" then
                                if not (excludeX and excludeY and gx == excludeX and gy == excludeY) then
                                    local finalLinkId = (tdata.flags and tdata.flags.linkId) or defaults.linkId
                                    if finalLinkId == targetLinkId then
                                        return gx, gy
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
        return nil, nil
    end

    -- If different map, load from disk
    local Assets = require('engine.core.assets')
    local mapData = Assets.getMapData(targetMap)
    
    if not mapData or not mapData.tiles then return nil, nil end

    for k, v in pairs(mapData.tiles) do
        local t_id, t_flags, t_x, t_y, t_len, t_layer

        if type(k) == "number" then
            if type(v) == "table" then
                t_id    = v.id
                t_flags = v.flags
                t_x, t_y = v.x, v.y
                t_len   = v.len or 1
                t_layer = v.layer or 1
            end
        else
            if type(v) == "table" then
                t_id    = v.id
                t_flags = v.flags
                t_layer = v.layer or 1
            else
                t_id = v
                t_layer = 1
            end
            local sx, sy = k:match("([^,]+),([^,]+)")
            t_x, t_y = tonumber(sx), tonumber(sy)
            t_len = 1
        end

        if t_id == "scene" and (t_layer or 1) <= 3 then
            local defaults    = Factory.getTile("scene").flags or {}
            local finalLinkId = (t_flags and t_flags.linkId) or defaults.linkId
            if finalLinkId == targetLinkId then
                -- Support RLE: Return the center of the link tile run if it's multiple tiles wide
                return t_x + math.floor((t_len - 1) / 2), t_y
            end
        end
    end

    return nil, nil
end

-- gx, gy: the tile grid-position the player is currently standing on.
-- Required so same-map links know which tile to EXCLUDE from the search.
function Transition.execute(tileData, gx, gy)
    if not _G.Event or Context.transitioning then return end

    local targetMap  = tileData.flags.targetMap
    local currentMap = _G.game and _G.game.currentMapName or "map1"
    local linkId     = tileData.flags.linkId or "A"

    if not targetMap then
        Console.log("Link Tile has no targetMap set!", {1, 0.4, 0.4})
        return
    end

    local rx, ry = Transition.findReturnTile(targetMap, currentMap, linkId, gx, gy)

    if rx and ry then
        Context.transitioning = true
        _G.Event.fire("change_map", targetMap, rx, ry)
    else
        Context.transitioning = false
        Console.log(
            "Link '" .. linkId .. "' not found in '" .. targetMap .. "' " ..
            "(check both tiles have matching Link IDs)",
            {1, 0.2, 0.2})
    end
end

return Transition
