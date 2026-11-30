-- content/plugins/circuit.lua
-- Fixed-rate (10 Hz) double-buffered Aether Circuitry simulation supporting both full tiles and 16x16 subTiles.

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
    ac_switch      = "switch",
    ac_switch_on   = "switch",
    ac_pad         = "pad",
    ac_pad_on      = "pad",
    ac_inverter    = "inverter",
    ac_inverter_on = "inverter",
    ac_relay       = "relay",
    ac_relay_on    = "relay",
    ac_beacon      = "beacon",
    ac_beacon_on   = "beacon",
    ac_barrier     = "barrier",
    ac_barrier_on  = "barrier",
    ac_conduit     = "conduit",
    ac_conduit_on  = "conduit",
}

local state = {
    accum     = 0,
    prevPower = {}, -- [ugy][ugx] = 0..15 (unified sub-cell coordinates)
    nextPower = {},
    switchOn  = {}, -- [ugy][ugx] = true/false
    nodes     = {},
}

local function getGrid(grid, ugx, ugy)
    local row = grid[ugy]
    return row and row[ugx] or 0
end

local function setGrid(grid, ugx, ugy, val)
    local row = grid[ugy]
    if not row then
        row = {}
        grid[ugy] = row
    end
    row[ugx] = val
end

local function maxPerimeterPower(grid, ugx, ugy, span)
    local best = 0
    for i = 0, span - 1 do
        local pTop = getGrid(grid, ugx + i, ugy - 1)
        if pTop > best then best = pTop end
        local pBot = getGrid(grid, ugx + i, ugy + span)
        if pBot > best then best = pBot end
        local pLeft = getGrid(grid, ugx - 1, ugy + i)
        if pLeft > best then best = pLeft end
        local pRight = getGrid(grid, ugx + span, ugy + i)
        if pRight > best then best = pRight end
    end
    return best
end

local function scanCircuitNodes(world)
    local nodes = {}
    if not world or not world.layers then return nodes end
    local ts = world.tileSize or 32
    local subSize = world.subTileSize or 16
    local subDiv = world.subDiv or math.max(1, math.floor(ts / subSize))

    for l = 1, #world.layers do
        local grid = world.layers[l]
        if grid then
            for gy, row in pairs(grid) do
                for gx, cell in pairs(row) do
                    if cell then
                        local fullKind = cell.typeId and TILE_KIND[cell.typeId]
                        if fullKind then
                            table.insert(nodes, {
                                gx       = gx,
                                gy       = gy,
                                ugx      = gx * subDiv,
                                ugy      = gy * subDiv,
                                span     = subDiv,
                                px       = gx * ts,
                                py       = gy * ts,
                                drawSize = ts,
                                layer    = l,
                                kind     = fullKind,
                                typeId   = cell.typeId,
                                isSub    = false,
                            })
                        end
                        if cell.subTiles then
                            for sy, subRow in pairs(cell.subTiles) do
                                for sx, sub in pairs(subRow) do
                                    local subKind = sub and sub.typeId and TILE_KIND[sub.typeId]
                                    if subKind then
                                        table.insert(nodes, {
                                            gx       = gx,
                                            gy       = gy,
                                            sx       = sx,
                                            sy       = sy,
                                            ugx      = gx * subDiv + sx,
                                            ugy      = gy * subDiv + sy,
                                            span     = 1,
                                            px       = gx * ts + sx * subSize,
                                            py       = gy * ts + sy * subSize,
                                            drawSize = subSize,
                                            layer    = l,
                                            kind     = subKind,
                                            typeId   = sub.typeId,
                                            isSub    = true,
                                        })
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return nodes, subDiv, subSize
end

local function collectPadOccupancy(world, subDiv, subSize)
    local occupied = {}
    local entities = Registry.queryCached("Transform", { "Transform" })
    for _, id in ipairs(entities) do
        local tr = Registry.get(id, "Transform")
        if tr then
            local ugx = math.floor((tr.x + (tr.w or 0) * 0.5) / subSize)
            local ugy = math.floor((tr.y + (tr.h or 0) * 0.5) / subSize)
            occupied[ugy] = occupied[ugy] or {}
            occupied[ugy][ugx] = true
        end
    end
    return occupied
end

local function isPadOccupied(occupied, ugx, ugy, span)
    for dy = 0, span - 1 do
        local row = occupied[ugy + dy]
        if row then
            for dx = 0, span - 1 do
                if row[ugx + dx] then return true end
            end
        end
    end
    return false
end

local function stepSimulation(world)
    local nodes, subDiv, subSize = scanCircuitNodes(world)
    state.nodes = nodes
    if #nodes == 0 then
        state.prevPower = {}
        state.nextPower = {}
        return
    end

    local occupied = collectPadOccupancy(world, subDiv, subSize)
    local prev = state.prevPower
    local next = {}

    -- Pass 1: compute nextPower from prevPower in unified sub-cell space
    for _, n in ipairs(nodes) do
        local ugx, ugy, span, kind = n.ugx, n.ugy, n.span, n.kind
        local p = 0

        if kind == "switch" then
            local isOn = state.switchOn[ugy] and state.switchOn[ugy][ugx]
            if isOn == nil then
                isOn = (n.typeId == "ac_switch_on")
            end
            p = isOn and MAX_POWER or 0
        elseif kind == "pad" then
            p = isPadOccupied(occupied, ugx, ugy, span) and MAX_POWER or 0
        elseif kind == "inverter" then
            local np = maxPerimeterPower(prev, ugx, ugy, span)
            p = (np == 0) and MAX_POWER or 0
        elseif kind == "relay" then
            local np = maxPerimeterPower(prev, ugx, ugy, span)
            p = (np > 0) and MAX_POWER or 0
        elseif kind == "conduit" then
            local np = maxPerimeterPower(prev, ugx, ugy, span)
            p = math.max(0, np - 1)
        elseif kind == "beacon" or kind == "barrier" then
            local np = maxPerimeterPower(prev, ugx, ugy, span)
            p = (np > 0) and np or 0
        end

        if p > 0 then
            for dy = 0, span - 1 do
                for dx = 0, span - 1 do
                    setGrid(next, ugx + dx, ugy + dy, p)
                end
            end
        end
    end

    -- Pass 2: mechanical output updates (only mutate tilemap when barrier opens/closes)
    for _, n in ipairs(nodes) do
        if n.kind == "barrier" then
            local p = getGrid(next, n.ugx, n.ugy)
            local shouldOpen = p > 0
            local targetId = shouldOpen and "ac_barrier_on" or "ac_barrier"
            if n.typeId ~= targetId then
                if n.isSub and world.setSubTile then
                    world:setSubTile(n.gx, n.gy, n.sx, n.sy, targetId, nil, n.layer)
                else
                    world:setTile(n.gx, n.gy, targetId, nil, n.layer)
                end
                n.typeId = targetId
            end
        end
    end

    state.prevPower = next
    state.nextPower = prev
end

local function updateCircuit(dt, ctx)
    local world = ctx and ctx.world
    if not world then return end

    state.accum = state.accum + math.min(dt, 0.25)
    while state.accum >= TICK_RATE do
        state.accum = state.accum - TICK_RATE
        stepSimulation(world)
    end
end

local function drawCircuit(ctx)
    local world = ctx and ctx.world
    if not world or #state.nodes == 0 then return end

    local powerGrid = state.prevPower

    for _, n in ipairs(state.nodes) do
        local p = getGrid(powerGrid, n.ugx, n.ugy)
        if p > 0 then
            local x, y, sz = n.px, n.py, n.drawSize
            local ratio = p / MAX_POWER
            local s = sz / 16

            if n.kind == "conduit" then
                love.graphics.setColor(0, 0.85, 1, 0.28 + 0.55 * ratio)
                love.graphics.rectangle("fill", x + 6 * s, y + 1 * s, 4 * s, sz - 2 * s)
                love.graphics.rectangle("fill", x + 1 * s, y + 6 * s, sz - 2 * s, 4 * s)
                love.graphics.setColor(0.88, 0.98, 1, 0.55 + 0.45 * ratio)
                love.graphics.rectangle("fill", x + 7 * s, y + 7 * s, 2 * s, 2 * s)
            elseif n.kind == "inverter" then
                love.graphics.setColor(0, 0.85, 1, 0.32)
                love.graphics.circle("fill", x + 8 * s, y + 6 * s, 6 * s)
                love.graphics.setColor(0.88, 0.98, 1, 0.95)
                love.graphics.rectangle("fill", x + 6 * s, y + 4 * s, 4 * s, 4 * s)
            elseif n.kind == "relay" then
                love.graphics.setColor(0, 0.85, 1, 0.75)
                love.graphics.rectangle("fill", x + 3 * s, y + 7 * s, 10 * s, 2 * s)
                love.graphics.setColor(0.88, 0.98, 1, 0.95)
                love.graphics.rectangle("fill", x + 10 * s, y + 6 * s, 2 * s, 4 * s)
            elseif n.kind == "beacon" then
                love.graphics.setColor(1, 0.78, 0.2, 0.25)
                love.graphics.circle("fill", x + 8 * s, y + 8 * s, 12 * s)
                love.graphics.setColor(1, 0.9, 0.4, 0.85)
                love.graphics.rectangle("fill", x + 3 * s, y + 3 * s, 10 * s, 10 * s)
                love.graphics.setColor(1, 0.98, 0.8, 0.95)
                love.graphics.rectangle("fill", x + 6 * s, y + 6 * s, 4 * s, 4 * s)
            elseif n.kind == "pad" then
                love.graphics.setColor(0, 0.85, 1, 0.75)
                love.graphics.rectangle("fill", x + 6 * s, y + 7 * s, 4 * s, 2 * s)
            elseif n.kind == "switch" then
                love.graphics.setColor(0, 0.9, 1, 0.8)
                love.graphics.rectangle("fill", x + 6 * s, y + 7 * s, 4 * s, 4 * s)
            end
        end
    end

    love.graphics.setColor(1, 1, 1, 1)
end

local function drawCircuitDebug(ctx)
    local world = ctx and ctx.world
    if not world or #state.nodes == 0 then return end

    local powerGrid = state.prevPower
    for _, n in ipairs(state.nodes) do
        local p = getGrid(powerGrid, n.ugx, n.ugy)
        if p > 0 then
            love.graphics.setColor(0.4, 0.95, 1, 0.95)
            love.graphics.print(tostring(p), n.px + 2, n.py + 1)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

local function toggleSwitchAt(world, gx, gy, wx, wy)
    if not world or not world.layers then return false end
    local ts = world.tileSize or 32
    local subSize = world.subTileSize or 16
    local subDiv = world.subDiv or math.max(1, math.floor(ts / subSize))

    for l = #world.layers, 1, -1 do
        local cell = world:getTileData(gx, gy, l)
        if cell then
            if cell.subTiles and world.setSubTile then
                if wx and wy then
                    local sx = math.max(0, math.min(subDiv - 1, math.floor((wx - gx * ts) / subSize)))
                    local sy = math.max(0, math.min(subDiv - 1, math.floor((wy - gy * ts) / subSize)))
                    local sub = cell.subTiles[sy] and cell.subTiles[sy][sx]
                    if sub and (sub.typeId == "ac_switch" or sub.typeId == "ac_switch_on") then
                        local nextOn = (sub.typeId == "ac_switch")
                        local ugx, ugy = gx * subDiv + sx, gy * subDiv + sy
                        state.switchOn[ugy] = state.switchOn[ugy] or {}
                        state.switchOn[ugy][ugx] = nextOn
                        world:setSubTile(gx, gy, sx, sy, nextOn and "ac_switch_on" or "ac_switch", nil, l)
                        return true
                    end
                else
                    for sy, subRow in pairs(cell.subTiles) do
                        for sx, sub in pairs(subRow) do
                            if sub and (sub.typeId == "ac_switch" or sub.typeId == "ac_switch_on") then
                                local nextOn = (sub.typeId == "ac_switch")
                                local ugx, ugy = gx * subDiv + sx, gy * subDiv + sy
                                state.switchOn[ugy] = state.switchOn[ugy] or {}
                                state.switchOn[ugy][ugx] = nextOn
                                world:setSubTile(gx, gy, sx, sy, nextOn and "ac_switch_on" or "ac_switch", nil, l)
                                return true
                            end
                        end
                    end
                end
            end
            if cell.typeId == "ac_switch" or cell.typeId == "ac_switch_on" then
                local nextOn = (cell.typeId == "ac_switch")
                local ugx, ugy = gx * subDiv, gy * subDiv
                state.switchOn[ugy] = state.switchOn[ugy] or {}
                state.switchOn[ugy][ugx] = nextOn
                world:setTile(gx, gy, nextOn and "ac_switch_on" or "ac_switch", nil, l)
                return true
            end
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

    local ts = world.tileSize or 32
    local cx = tr.x + tr.w * 0.5
    local cy = tr.y + tr.h * 0.5
    local gx = math.floor(cx / ts)
    local gy = math.floor(cy / ts)

    if toggleSwitchAt(world, gx + fOff[1], gy + fOff[2], cx + fOff[1] * ts, cy + fOff[2] * ts) then
        return true
    end
    if toggleSwitchAt(world, gx, gy, cx, cy) then
        return true
    end
    return false
end

local function onMousepressed(x, y, button, ctx)
    if button ~= 1 or not ctx or not ctx.game or not ctx.world then return false end
    local Camera = require('engine.core.camera')
    local wx, wy = Camera:screenToWorld(x, y)
    local ts = ctx.world.tileSize or 32
    local gx = math.floor(wx / ts)
    local gy = math.floor(wy / ts)

    local playerId = ctx.game.playerId
    local tr = playerId and Registry.get(playerId, "Transform")
    if tr then
        local px = tr.x + tr.w * 0.5
        local py = tr.y + tr.h * 0.5
        if math.abs(wx - px) <= ts * 2 and math.abs(wy - py) <= ts * 2 then
            return toggleSwitchAt(ctx.world, gx, gy, wx, wy)
        end
    end
    return false
end

return {
    id               = "circuit",
    name             = "Aether Circuitry",
    description      = "10 Hz double-buffered arcane circuitry supporting full tiles and 16x16 subTiles.",
    enabledByDefault = true,

    systems = {
        { phase = "update",      priority = 40, fn = updateCircuit },
        { phase = "draw",        priority = 50, fn = drawCircuit },
        { phase = "debug_world", priority = 50, fn = drawCircuitDebug },
    },

    onKeypressed   = onKeypressed,
    onMousepressed = onMousepressed,

    onMapChange = function()
        state.accum = 0
        state.prevPower = {}
        state.nextPower = {}
        state.switchOn = {}
        state.nodes = {}
    end,

    _state          = state,
    _stepSimulation = stepSimulation,
    _toggleSwitchAt = toggleSwitchAt,
}
