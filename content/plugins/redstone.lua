-- content/plugins/redstone.lua
-- Fixed-rate (10 Hz) double-buffered redstone logic simulation & world-space glow overlays.

local Registry = require('engine.ecs.registry')
local Input    = require('engine.core.input')

local TICK_RATE = 0.1 -- 10 Hz
local MAX_POWER = 15

local DIRS = {
    {  0, -1 },
    {  0,  1 },
    { -1,  0 },
    {  1,  0 },
}

local FACING_OFFSET = {
    down  = {  0,  1 },
    up    = {  0, -1 },
    left  = { -1,  0 },
    right = {  1,  0 },
}

local TILE_KIND = {
    rs_lever       = "lever",
    rs_lever_on    = "lever",
    rs_plate       = "plate",
    rs_plate_on    = "plate",
    rs_torch       = "torch",
    rs_torch_on    = "torch",
    rs_repeater    = "repeater",
    rs_repeater_on = "repeater",
    rs_lamp        = "lamp",
    rs_lamp_on     = "lamp",
    rs_gate        = "gate",
    rs_gate_on     = "gate",
    rs_wire        = "wire",
    rs_wire_on     = "wire",
}

local state = {
    accum     = 0,
    prevPower = {}, -- [gy][gx] = 0..15
    nextPower = {}, -- [gy][gx] = 0..15
    leverOn   = {}, -- [gy][gx] = true/false (override if toggled)
    nodes     = {}, -- list of { gx, gy, layer, kind, typeId }
}

local function getGrid(grid, gx, gy)
    local row = grid[gy]
    return row and row[gx] or 0
end

local function setGrid(grid, gx, gy, val)
    local row = grid[gy]
    if not row then
        row = {}
        grid[gy] = row
    end
    row[gx] = val
end

local function maxNeighborPower(grid, gx, gy)
    local best = 0
    for _, d in ipairs(DIRS) do
        local p = getGrid(grid, gx + d[1], gy + d[2])
        if p > best then best = p end
    end
    return best
end

local function scanRedstoneNodes(world)
    local nodes = {}
    if not world or not world.layers then return nodes end
    for l = 1, #world.layers do
        local grid = world.layers[l]
        if grid then
            for gy, row in pairs(grid) do
                for gx, cell in pairs(row) do
                    local kind = cell and cell.typeId and TILE_KIND[cell.typeId]
                    if kind then
                        table.insert(nodes, {
                            gx     = gx,
                            gy     = gy,
                            layer  = l,
                            kind   = kind,
                            typeId = cell.typeId,
                        })
                    end
                end
            end
        end
    end
    return nodes
end

local function collectPlateOccupancy(world)
    local occupied = {}
    local ts = world.tileSize or 16
    local entities = Registry.queryCached("Transform", { "Transform" })
    for _, id in ipairs(entities) do
        local tr = Registry.get(id, "Transform")
        if tr then
            local gx = math.floor((tr.x + (tr.w or 0) * 0.5) / ts)
            local gy = math.floor((tr.y + (tr.h or 0) * 0.5) / ts)
            occupied[gy] = occupied[gy] or {}
            occupied[gy][gx] = true
        end
    end
    return occupied
end

local function stepSimulation(world)
    local nodes = scanRedstoneNodes(world)
    state.nodes = nodes
    if #nodes == 0 then
        state.prevPower = {}
        state.nextPower = {}
        return
    end

    local occupied = collectPlateOccupancy(world)
    local prev = state.prevPower
    local next = {}

    -- Pass 1: compute nextPower from prevPower
    for _, n in ipairs(nodes) do
        local gx, gy, kind = n.gx, n.gy, n.kind
        local p = 0

        if kind == "lever" then
            local isOn = state.leverOn[gy] and state.leverOn[gy][gx]
            if isOn == nil then
                isOn = (n.typeId == "rs_lever_on")
            end
            p = isOn and MAX_POWER or 0
        elseif kind == "plate" then
            local pressed = occupied[gy] and occupied[gy][gx]
            p = pressed and MAX_POWER or 0
        elseif kind == "torch" then
            -- Inverter: emits 15 when all cardinal neighbors had 0 power
            local np = maxNeighborPower(prev, gx, gy)
            p = (np == 0) and MAX_POWER or 0
        elseif kind == "repeater" then
            local np = maxNeighborPower(prev, gx, gy)
            p = (np > 0) and MAX_POWER or 0
        elseif kind == "wire" then
            local np = maxNeighborPower(prev, gx, gy)
            p = math.max(0, np - 1)
        elseif kind == "lamp" or kind == "gate" then
            local np = maxNeighborPower(prev, gx, gy)
            p = (np > 0) and np or 0
        end

        if p > 0 then
            setGrid(next, gx, gy, p)
        end
    end

    -- Pass 2: mechanical output updates (only call world:setTile when gate state flips)
    for _, n in ipairs(nodes) do
        if n.kind == "gate" then
            local p = getGrid(next, n.gx, n.gy)
            local shouldOpen = p > 0
            if shouldOpen and n.typeId ~= "rs_gate_on" then
                world:setTile(n.gx, n.gy, "rs_gate_on", nil, n.layer)
                n.typeId = "rs_gate_on"
            elseif not shouldOpen and n.typeId ~= "rs_gate" then
                world:setTile(n.gx, n.gy, "rs_gate", nil, n.layer)
                n.typeId = "rs_gate"
            end
        end
    end

    state.prevPower = next
    state.nextPower = prev
end

local function updateRedstone(dt, ctx)
    local world = ctx and ctx.world
    if not world then return end

    state.accum = state.accum + math.min(dt, 0.25)
    while state.accum >= TICK_RATE do
        state.accum = state.accum - TICK_RATE
        stepSimulation(world)
    end
end

local function drawRedstone(ctx)
    local world = ctx and ctx.world
    if not world or #state.nodes == 0 then return end

    local ts = world.tileSize or 16
    local powerGrid = state.prevPower

    for _, n in ipairs(state.nodes) do
        local p = getGrid(powerGrid, n.gx, n.gy)
        if p > 0 then
            local x = n.gx * ts
            local y = n.gy * ts
            local ratio = p / MAX_POWER

            if n.kind == "wire" then
                love.graphics.setColor(1, 0.18, 0.18, 0.28 + 0.55 * ratio)
                love.graphics.rectangle("fill", x + 6, y + 2, 4, ts - 4)
                love.graphics.rectangle("fill", x + 2, y + 6, ts - 4, 4)
                love.graphics.setColor(1, 0.85, 0.55, 0.5 + 0.5 * ratio)
                love.graphics.rectangle("fill", x + 7, y + 7, 2, 2)
            elseif n.kind == "torch" then
                love.graphics.setColor(1, 0.35, 0.15, 0.35)
                love.graphics.circle("fill", x + 8, y + 4, 6)
                love.graphics.setColor(1, 0.85, 0.45, 0.95)
                love.graphics.rectangle("fill", x + 6, y + 2, 4, 4)
            elseif n.kind == "repeater" then
                love.graphics.setColor(1, 0.22, 0.22, 0.75)
                love.graphics.rectangle("fill", x + 3, y + 7, 10, 2)
                love.graphics.setColor(1, 0.75, 0.35, 0.95)
                love.graphics.rectangle("fill", x + 4, y + 6, 2, 4)
                love.graphics.rectangle("fill", x + 10, y + 6, 2, 4)
            elseif n.kind == "lamp" then
                love.graphics.setColor(1, 0.82, 0.25, 0.22)
                love.graphics.circle("fill", x + 8, y + 8, 13)
                love.graphics.setColor(1, 0.92, 0.45, 0.85)
                love.graphics.rectangle("fill", x + 3, y + 3, 10, 10)
                love.graphics.setColor(1, 0.98, 0.78, 0.95)
                love.graphics.rectangle("fill", x + 6, y + 6, 4, 4)
            elseif n.kind == "plate" then
                love.graphics.setColor(1, 0.25, 0.2, 0.75)
                love.graphics.rectangle("fill", x + 6, y + 8, 4, 2)
            elseif n.kind == "lever" then
                love.graphics.setColor(1, 0.3, 0.2, 0.75)
                love.graphics.rectangle("fill", x + 11, y + 4, 2, 2)
            end
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

local function toggleLeverAt(world, gx, gy)
    if not world or not world.layers then return false end
    for l = 1, #world.layers do
        local cell = world:getTileData(gx, gy, l)
        if cell and (cell.typeId == "rs_lever" or cell.typeId == "rs_lever_on") then
            local nextOn = (cell.typeId == "rs_lever")
            state.leverOn[gy] = state.leverOn[gy] or {}
            state.leverOn[gy][gx] = nextOn
            world:setTile(gx, gy, nextOn and "rs_lever_on" or "rs_lever", nil, l)
            return true
        end
    end
    return false
end

local function onKeypressed(key, ctx)
    if not Input.matchesKey("interact", key) then return false end
    if not ctx or not ctx.game or not ctx.world then return false end

    local playerId = ctx.game.playerId
    local world    = ctx.world
    local tr       = playerId and Registry.get(playerId, "Transform")
    if not tr then return false end

    local vel    = Registry.get(playerId, "Velocity")
    local facing = (vel and vel.facing) or "down"
    local fOff   = FACING_OFFSET[facing] or FACING_OFFSET.down

    local ts = world.tileSize or 16
    local gx = math.floor((tr.x + tr.w * 0.5) / ts)
    local gy = math.floor((tr.y + tr.h * 0.5) / ts)

    -- Check faced tile first, then standing tile
    if toggleLeverAt(world, gx + fOff[1], gy + fOff[2]) then
        return true
    end
    if toggleLeverAt(world, gx, gy) then
        return true
    end
    return false
end

local function drawRedstoneDebug(ctx)
    local world = ctx and ctx.world
    if not world or #state.nodes == 0 then return end

    local ts = world.tileSize or 16
    local powerGrid = state.prevPower
    for _, n in ipairs(state.nodes) do
        local p = getGrid(powerGrid, n.gx, n.gy)
        if p > 0 then
            love.graphics.setColor(1, 0.9, 0.35, 0.95)
            love.graphics.print(tostring(p), n.gx * ts + 2, n.gy * ts + 1)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return {
    id               = "redstone",
    name             = "Redstone Logic",
    description      = "10 Hz double-buffered redstone power, levers, plates, torches, repeaters, lamps, and gates.",
    enabledByDefault = true,

    systems = {
        { phase = "update",      priority = 40, fn = updateRedstone },
        { phase = "draw",        priority = 50, fn = drawRedstone },
        { phase = "debug_world", priority = 50, fn = drawRedstoneDebug },
    },

    onKeypressed = onKeypressed,

    -- Exposed for testing / inspection
    _state          = state,
    _stepSimulation = stepSimulation,
    _toggleLeverAt  = toggleLeverAt,
}
