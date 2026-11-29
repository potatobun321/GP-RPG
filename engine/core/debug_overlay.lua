-- engine/core/debug_overlay.lua
-- Decoupled visual & interactive dev tool (F3: toggle, Shift+F3: interactive mode).

local Registry     = require('engine.ecs.registry')
local Camera       = require('engine.core.camera')
local PluginLoader = require('engine.core.plugin_loader')

local DebugOverlay = {
    enabled     = false,
    interactive = false,
    layers = {
        grid      = true,
        colliders = true,
        z_axis    = true,
        plugins   = true,
    },
    sim = {
        paused        = false,
        stepRequested = false,
        stepDt        = 0.1, -- 10 Hz step (matches fixed logic ticks)
        timeScale     = 1.0,
    },
    inspected = {
        entityId = nil,
        gx       = nil,
        gy       = nil,
    },
    _buttons = {},
}

local TIME_SCALES = { 0.25, 0.5, 1.0, 2.0 }

function DebugOverlay.toggle()
    DebugOverlay.enabled = not DebugOverlay.enabled
    if not DebugOverlay.enabled then
        DebugOverlay.sim.paused = false
        DebugOverlay.sim.stepRequested = false
    end
    return DebugOverlay.enabled
end

function DebugOverlay.toggleInteractive()
    if not DebugOverlay.enabled then
        DebugOverlay.enabled = true
    end
    DebugOverlay.interactive = not DebugOverlay.interactive
    return DebugOverlay.interactive
end

function DebugOverlay.isLayerEnabled(name)
    return DebugOverlay.enabled and (DebugOverlay.layers[name] == true)
end

function DebugOverlay.filterDt(dt)
    if not DebugOverlay.enabled then return dt end
    if DebugOverlay.sim.paused then
        if DebugOverlay.sim.stepRequested then
            return DebugOverlay.sim.stepDt
        end
        return 0
    end
    return dt * DebugOverlay.sim.timeScale
end

function DebugOverlay.endUpdate()
    DebugOverlay.sim.stepRequested = false
end

function DebugOverlay.nudgePlayerZ(game, delta)
    if not game or not game.playerId then return false end
    local t = Registry.get(game.playerId, "Transform")
    if not t then return false end
    t.z = math.max(0, (t.z or 0) + delta)
    return true
end

function DebugOverlay.resetPlayerZ(game)
    if not game or not game.playerId then return false end
    local t = Registry.get(game.playerId, "Transform")
    if not t then return false end
    t.z = 0
    return true
end

local function cycleTimeScale()
    local cur = DebugOverlay.sim.timeScale
    for i, s in ipairs(TIME_SCALES) do
        if math.abs(s - cur) < 0.01 then
            DebugOverlay.sim.timeScale = TIME_SCALES[(i % #TIME_SCALES) + 1]
            return
        end
    end
    DebugOverlay.sim.timeScale = 1.0
end

local function getEffectiveTileFlags(world, gx, gy, ts)
    if world.getEffectiveTileAtPixel then
        local cx = (gx + 0.5) * ts
        local cy = (gy + 0.5) * ts
        local tdata = world:getEffectiveTileAtPixel(cx, cy, 0)
        if tdata then return tdata.flags, tdata end
    end
    if world.layers then
        for l = 3, 1, -1 do
            local tdata = world:getTileData(gx, gy, l)
            if tdata and tdata.typeId then
                return tdata.flags, tdata
            end
        end
    end
    local tdata = world:getTileData(gx, gy)
    return tdata and tdata.flags, tdata
end

function DebugOverlay.drawWorld(world)
    if not DebugOverlay.enabled or not world then return end

    local ts = world.tileSize or 16
    local sw, sh = love.graphics.getDimensions()
    local x0, y0 = Camera:screenToWorld(0, 0)
    local x1, y1 = Camera:screenToWorld(sw, sh)
    local minGx = math.floor(x0 / ts)
    local maxGx = math.floor(x1 / ts)
    local minGy = math.floor(y0 / ts)
    local maxGy = math.floor(y1 / ts)

    love.graphics.setLineWidth(1)

    -- 1. Tile grid + effective L1..L3 solid / transition overlay
    if DebugOverlay.layers.grid then
        for gy = minGy, maxGy do
            for gx = minGx, maxGx do
                local flags = getEffectiveTileFlags(world, gx, gy, ts)
                if flags then
                    if flags.isSceneTransition then
                        love.graphics.setColor(0.2, 0.8, 1.0, 0.35)
                        love.graphics.rectangle("fill", gx * ts, gy * ts, ts, ts)
                    elseif flags.solid then
                        love.graphics.setColor(1.0, 0.25, 0.25, 0.22)
                        love.graphics.rectangle("fill", gx * ts, gy * ts, ts, ts)
                    end
                end
            end
        end
        love.graphics.setColor(1, 1, 1, 0.08)
        local topY, botY = minGy * ts, (maxGy + 1) * ts
        local leftX, rightX = minGx * ts, (maxGx + 1) * ts
        for gx = minGx, maxGx + 1 do
            local px = gx * ts
            love.graphics.line(px, topY, px, botY)
        end
        for gy = minGy, maxGy + 1 do
            local py = gy * ts
            love.graphics.line(leftX, py, rightX, py)
        end
    end

    -- 2. Entity Colliders & Z-Axis Elevation Visualizer
    if DebugOverlay.layers.colliders or DebugOverlay.layers.z_axis then
        for id, comps in pairs(Registry.entities) do
            local t = comps.Transform
            if t then
                local z = t.z or 0
                local isSel = (DebugOverlay.inspected.entityId == id)

                if DebugOverlay.layers.z_axis and (z ~= 0 or isSel) then
                    -- Ground footprint (actual collision XY plane)
                    love.graphics.setColor(1.0, 0.78, 0.2, 0.55)
                    love.graphics.rectangle("line", t.x, t.y, t.w, t.h)
                    -- Vertical connector from ground to elevated body
                    local cx = t.x + t.w * 0.5
                    love.graphics.setColor(1.0, 0.85, 0.3, 0.8)
                    love.graphics.line(cx, t.y + t.h * 0.5, cx, t.y + t.h * 0.5 - z)
                    love.graphics.print(string.format("z:%.0f", z), t.x + t.w + 4, t.y - z)
                end

                if DebugOverlay.layers.colliders then
                    -- Visual elevated Transform box
                    love.graphics.setColor(isSel and 1 or 0.3, isSel and 0.9 or 0.6, isSel and 0.2 or 1.0, isSel and 0.95 or 0.65)
                    love.graphics.rectangle("line", t.x, t.y - z, t.w, t.h)

                    local c = comps.Collider
                    if c then
                        local cx = t.x + (c.ox or 0)
                        local cy = t.y + (c.oy or 0)
                        love.graphics.setColor(0.2, 1.0, 0.4, 0.9)
                        love.graphics.rectangle("line", cx, cy, c.w, c.h)
                        if c.r and c.r > 0 then
                            love.graphics.setColor(0.2, 0.85, 1.0, 0.85)
                            love.graphics.circle("line", t.x + (c.rox or t.w / 2), t.y + (c.roy or t.h / 2), c.r)
                        end
                    end
                end
            end
        end
    end

    -- 3. Highlight inspected tile
    if DebugOverlay.inspected.gx and DebugOverlay.inspected.gy then
        love.graphics.setColor(1, 0.9, 0.2, 0.9)
        love.graphics.rectangle("line", DebugOverlay.inspected.gx * ts, DebugOverlay.inspected.gy * ts, ts, ts)
    end

    -- 4. Plugin-provided world debug overlays (e.g. Redstone power values)
    if DebugOverlay.layers.plugins then
        PluginLoader.runSystems("debug_world")
    end

    love.graphics.setColor(1, 1, 1, 1)
end

local function drawBlockBtn(x, y, w, h, label, active, onClick)
    table.insert(DebugOverlay._buttons, { x = x, y = y, w = w, h = h, onClick = onClick })
    if active then
        love.graphics.setColor(0.18, 0.56, 0.34, 0.95)
    else
        love.graphics.setColor(0.12, 0.13, 0.16, 0.92)
    end
    love.graphics.rectangle("fill", x, y, w, h)
    love.graphics.setColor(active and 0.38 or 0.28, active and 0.85 or 0.31, active and 0.55 or 0.37, 1)
    love.graphics.rectangle("line", x, y, w, h)
    love.graphics.setColor(0.92, 0.94, 0.96, 1)
    love.graphics.print(label, x + 7, y + 4)
end

local function drawInspector(game, sw, sh)
    local entId = DebugOverlay.inspected.entityId
    local gx, gy = DebugOverlay.inspected.gx, DebugOverlay.inspected.gy
    if not entId and not gx then return end

    local lines = {}
    if entId and Registry.entities[entId] then
        local c = Registry.entities[entId]
        table.insert(lines, "ENT #" .. tostring(entId))
        if c.Transform then
            local t = c.Transform
            table.insert(lines, string.format("POS %.0f,%.0f  Z:%.0f  %dx%d", t.x, t.y, t.z or 0, t.w or 0, t.h or 0))
        end
        if c.Velocity then
            local v = c.Velocity
            table.insert(lines, string.format("VEL %.1f,%.1f  VZ:%.0f  %s", v.dx or 0, v.dy or 0, v.vz or 0, tostring(v.facing or "-")))
        end
        if c.Health then
            table.insert(lines, string.format("HP  %g/%g", c.Health.current or 0, c.Health.max or 0))
        end
    end

    if gx and gy and game and game.world then
        table.insert(lines, string.format("TILE %d,%d", gx, gy))
        for l = 1, 4 do
            local cell = game.world:getTileData(gx, gy, l)
            if cell and (cell.typeId or cell.subTiles) then
                local subCount = 0
                if cell.subTiles then
                    for _ in pairs(cell.subTiles) do subCount = subCount + 1 end
                end
                table.insert(lines, string.format(" L%d %s%s", l, tostring(cell.typeId or "-"), subCount > 0 and (" +" .. subCount) or ""))
            end
        end
    end

    if #lines == 0 then return end
    local font = love.graphics.getFont()
    local lineH = (font and font:getHeight() or 12) + 6
    local maxW = 160
    for _, ln in ipairs(lines) do
        local w = font and font:getWidth(ln) or (#ln * 8)
        if w > maxW then maxW = w end
    end
    local boxW = maxW + 24
    local boxH = #lines * lineH + 18
    local bx = sw - boxW - 12
    local by = sh - boxH - 12
    love.graphics.setColor(0.07, 0.08, 0.10, 0.90)
    love.graphics.rectangle("fill", bx, by, boxW, boxH)
    love.graphics.setColor(0.45, 0.48, 0.55, 0.95)
    love.graphics.rectangle("line", bx, by, boxW, boxH)
    love.graphics.setColor(0.92, 0.93, 0.95, 1)
    for i, ln in ipairs(lines) do
        love.graphics.print(ln, bx + 12, by + 10 + (i - 1) * lineH)
    end
end

function DebugOverlay.drawHUD(game)
    if not DebugOverlay.enabled then return end
    DebugOverlay._buttons = {}

    local sw, sh = love.graphics.getDimensions()
    local entCount = 0
    for _ in pairs(Registry.entities) do entCount = entCount + 1 end

    local gx, gy, pz = 0, 0, 0
    if game and game.playerId then
        local t = Registry.get(game.playerId, "Transform")
        local ts = (game.world and game.world.tileSize) or 16
        if t then
            pz = t.z or 0
            gx = math.floor((t.x + t.w / 2) / ts)
            gy = math.floor((t.y + t.h / 2) / ts)
        end
    end

    local lines = {
        string.format("%d FPS  |  %d ENT  |  %s%s %.1fx",
            love.timer.getFPS(), entCount,
            tostring(game and game.currentMapName or "?"),
            (game and game.world and game.world._isIsolated) and " [ISO]" or "",
            Camera.scale or 1),
        string.format("GRID (%d, %d)  |  Z: %.0f  |  %s%s",
            gx, gy, pz,
            tostring(PluginLoader.activeMode or "rpg"),
            DebugOverlay.interactive and "  |  INSPECT" or ""),
    }

    local btns = {
        { label = "GRID", active = DebugOverlay.layers.grid,      fn = function() DebugOverlay.layers.grid      = not DebugOverlay.layers.grid end },
        { label = "COL",  active = DebugOverlay.layers.colliders, fn = function() DebugOverlay.layers.colliders = not DebugOverlay.layers.colliders end },
        { label = "Z",    active = DebugOverlay.layers.z_axis,    fn = function() DebugOverlay.layers.z_axis    = not DebugOverlay.layers.z_axis end },
        { label = "PLG",  active = DebugOverlay.layers.plugins,   fn = function() DebugOverlay.layers.plugins   = not DebugOverlay.layers.plugins end, gapAfter = 10 },
        { label = DebugOverlay.sim.paused and "PLAY" or "||", active = DebugOverlay.sim.paused, fn = function()
            DebugOverlay.sim.paused = not DebugOverlay.sim.paused
        end },
        { label = ">|",   active = false, fn = function()
            DebugOverlay.sim.paused = true
            DebugOverlay.sim.stepRequested = true
        end },
        { label = string.format("%gx", DebugOverlay.sim.timeScale), active = DebugOverlay.sim.timeScale ~= 1.0, fn = cycleTimeScale, gapAfter = 10 },
        { label = "-Z",   active = false, fn = function() DebugOverlay.nudgePlayerZ(game, -8) end },
        { label = "+Z",   active = false, fn = function() DebugOverlay.nudgePlayerZ(game, 8) end },
        { label = "Z0",   active = false, fn = function() DebugOverlay.resetPlayerZ(game) end },
    }

    local font = love.graphics.getFont()
    local lineH = (font and font:getHeight() or 12) + 6
    local btnH  = (font and font:getHeight() or 12) + 8

    local barW = 0
    for i, b in ipairs(btns) do
        b.w = (font and font:getWidth(b.label) or (#b.label * 8)) + 14
        barW = barW + b.w + (i < #btns and (b.gapAfter or 5) or 0)
    end

    local maxTextW = barW
    for _, line in ipairs(lines) do
        local w = font and font:getWidth(line) or (#line * 8)
        if w > maxTextW then maxTextW = w end
    end

    local padX = 12
    local padY = 10
    local boxW = maxTextW + padX * 2
    local boxH = #lines * lineH + btnH + padY * 2 + 6
    local bx = sw - boxW - 12
    local by = 12

    love.graphics.setColor(0.07, 0.08, 0.10, 0.88)
    love.graphics.rectangle("fill", bx, by, boxW, boxH)
    love.graphics.setColor(0.28, 0.31, 0.37, 0.95)
    love.graphics.rectangle("line", bx, by, boxW, boxH)

    love.graphics.setColor(0.86, 0.90, 0.94, 1)
    for i, line in ipairs(lines) do
        love.graphics.print(line, bx + padX, by + padY + (i - 1) * lineH)
    end

    local pyBar = by + padY + #lines * lineH + 4
    local curX = bx + padX
    for _, b in ipairs(btns) do
        drawBlockBtn(curX, pyBar, b.w, btnH, b.label, b.active, b.fn)
        curX = curX + b.w + (b.gapAfter or 5)
    end

    if DebugOverlay.layers.plugins then
        PluginLoader.runSystems("debug_hud")
    end

    drawInspector(game, sw, sh)
    love.graphics.setColor(1, 1, 1, 1)
end

function DebugOverlay.keypressed(key, game)
    if key == "f3" then
        if love.keyboard and (love.keyboard.isDown("lshift") or love.keyboard.isDown("rshift")) then
            DebugOverlay.toggleInteractive()
        else
            DebugOverlay.toggle()
        end
        return true
    end
    if not DebugOverlay.enabled then return false end
    if key == "[" then return DebugOverlay.nudgePlayerZ(game, -8) end
    if key == "]" then return DebugOverlay.nudgePlayerZ(game, 8) end
    return false
end

function DebugOverlay.mousepressed(x, y, btn, game)
    if not DebugOverlay.enabled or btn ~= 1 then return false end

    for _, b in ipairs(DebugOverlay._buttons) do
        if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
            if b.onClick then b.onClick() end
            return true
        end
    end

    if not DebugOverlay.interactive or not game or not game.world then
        return false
    end

    local wx, wy = Camera:screenToWorld(x, y)
    local ts = game.world.tileSize or 16
    DebugOverlay.inspected.gx = math.floor(wx / ts)
    DebugOverlay.inspected.gy = math.floor(wy / ts)
    DebugOverlay.inspected.entityId = nil

    for id, comps in pairs(Registry.entities) do
        local t = comps.Transform
        if t then
            local z = t.z or 0
            if wx >= t.x and wx <= t.x + t.w and wy >= (t.y - z) and wy <= (t.y - z + t.h) then
                DebugOverlay.inspected.entityId = id
                break
            end
        end
    end
    return true
end

return DebugOverlay
