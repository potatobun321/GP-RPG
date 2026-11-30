-- tools/editor/editor.lua
local Factory  = require('engine.core.factory')
local Camera   = require('engine.core.camera')
local Theme    = require('engine.core.theme')
local Context  = require('engine.core.context')
local UI       = require('engine.ui.init')
local Registry = require('engine.ecs.registry')
local History  = require('tools.editor.history')
local Palette  = require('tools.editor.palette')
local Popups   = require('tools.editor.popups')

local PANEL_W = 340

local Editor = {
    isActive          = false,
    hasUnsavedEdits   = false,
    activeLayer       = 1,
    layerViewMode     = "dim", -- "dim", "solo", "all"
    subTileMode       = false,
    selectedTileId    = "grass",
    rightTileId       = "void",
    selectedComposite = "InteractiveNPC",
    animX             = nil,
    scrollY           = 0,
    panelWidth        = PANEL_W,
    showPopup         = false,
    popupStep         = 1,
    popupGx           = 0,
    popupGy           = 0,
    popupTargetMap    = nil,
    mapOptions        = {},
    linkOptions       = { "A", "B", "C", "D", "E" },
    _cachedTileIds    = nil,
    _cachedComposites = nil,
    toolMode          = "brush",
    dragStartX        = nil,
    dragStartY        = nil,
    dragButton        = nil,
    wasDown           = false,
    history           = {},
    historyIdx        = 0,
}
Context.editor = Editor

function Editor.getLayerAlphas()
    return Palette.getLayerAlphas(Editor)
end

function Editor.pushHistory(action)
    History.push(Editor, action)
end

function Editor.undo(world)
    History.undo(Editor, world)
end

function Editor.redo(world)
    History.redo(Editor, world)
end

local function resolveBrushTile(button, layer, isSub)
    local id = (button == 2) and (Editor.rightTileId or "void") or Editor.selectedTileId
    if id == "void" and (isSub or (layer or 1) > 1) then
        return nil
    end
    return id
end

-- ── Lifecycle ─────────────────────────────────────────────────────────────────
function Editor.toggle()
    Editor.isActive = not Editor.isActive
    if Editor.isActive then
        Editor.animX = love.graphics.getWidth()
        Palette.rebuildTileCache(Editor)
        Palette.rebuildCompositeCache(Editor)
        Popups.rebuildMapOptions(Editor)
    end
end

function Editor.update(dt, world)
    if not Editor.animX then Editor.animX = love.graphics.getWidth() end
    if not Editor.isActive and Editor.animX >= love.graphics.getWidth() then return end

    UI.update(dt)

    local tx = Editor.isActive
        and (love.graphics.getWidth() - Editor.panelWidth)
        or   love.graphics.getWidth()
    Editor.animX = Editor.animX + (tx - Editor.animX) * 15 * dt

    local down1 = love.mouse.isDown(1)
    local down2 = love.mouse.isDown(2)
    local down = down1 or down2

    if Editor.wasDown and not down then
        if Editor.toolMode == "cbounds" and Editor.dragStartX and not Editor.showPopup and world then
            local mx, my = love.mouse.getPosition()
            local wx = (mx - love.graphics.getWidth() / 2) / Camera.scale + Camera.x
            local wy = (my - love.graphics.getHeight() / 2) / Camera.scale + Camera.y
            local gx = math.floor(wx / world.tileSize)
            local gy = math.floor(wy / world.tileSize)

            local minX = math.min(Editor.dragStartX, gx)
            local maxX = math.max(Editor.dragStartX, gx)
            local minY = math.min(Editor.dragStartY, gy)
            local maxY = math.max(Editor.dragStartY, gy)

            local CameraModule = require('engine.core.camera')
            local Console = require('engine.core.console')
            if Editor.dragButton == 2 then
                CameraModule.customBounds = nil
                world.customBounds = nil
                Editor.hasUnsavedEdits = true
                Console.log("Camera bounds cleared.", {0, 1, 0})
            else
                CameraModule.customBounds = {
                    minX * world.tileSize,
                    (maxX + 1) * world.tileSize,
                    minY * world.tileSize,
                    (maxY + 1) * world.tileSize
                }
                world.customBounds = CameraModule.customBounds
                Editor.hasUnsavedEdits = true
                Console.log("Camera bounds locked.", {0, 1, 0})
            end
        elseif Editor.toolMode == "area" and Editor.dragStartX and not Editor.showPopup and world then
            local mx, my = love.mouse.getPosition()
            local wx = (mx - love.graphics.getWidth() / 2) / Camera.scale + Camera.x
            local wy = (my - love.graphics.getHeight() / 2) / Camera.scale + Camera.y
            local gx = math.floor(wx / world.tileSize)
            local gy = math.floor(wy / world.tileSize)

            local minX = math.min(Editor.dragStartX, gx)
            local maxX = math.max(Editor.dragStartX, gx)
            local minY = math.min(Editor.dragStartY, gy)
            local maxY = math.max(Editor.dragStartY, gy)

            local action = {}
            local layer = Editor.activeLayer or 1
            local fillId = resolveBrushTile(Editor.dragButton, layer)

            if fillId ~= "scene" then
                for y = minY, maxY do
                    for x = minX, maxX do
                        local oldId, oldFlags = History.getTileInfo(Editor, world, x, y, layer)
                        if oldId ~= fillId then
                            table.insert(action, { gx = x, gy = y, layer = layer, oldId = oldId, oldFlags = oldFlags, newId = fillId, newFlags = nil })
                            world:setTile(x, y, fillId, nil, layer)
                        end
                    end
                end
                Editor.pushHistory(action)
            end
        end
        Editor.dragStartX = nil
        Editor.dragStartY = nil
        Editor.dragButton = nil
    end
    Editor.wasDown = down
end

-- ── Input ─────────────────────────────────────────────────────────────────────
function Editor.mousepressed(x, y, button, istouch, presses, world)
    if not Editor.isActive then return false end

    if UI.hot or Editor.showPopup or x >= Editor.animX then
        if x >= Editor.animX and button == 2 and not Editor.showPopup then
            Editor._rightClickPanel = { x = x, y = y }
        end
        return true
    end

    -- Panning (MMB or Space+LMB)
    if button == 3 or (button == 1 and love.keyboard.isDown("space")) then
        Editor.isPanning = true
        Editor.panStartX = x
        Editor.panStartY = y
        Editor.panStartCamX = Camera.profiles.editor.x
        Editor.panStartCamY = Camera.profiles.editor.y
        love.mouse.setCursor(love.mouse.getSystemCursor("hand"))
        return true
    end

    -- World-space tile painting
    if (button == 1 and not love.keyboard.isDown("space")) or button == 2 then
        local wx = (x - love.graphics.getWidth() / 2) / Camera.scale + Camera.x
        local wy = (y - love.graphics.getHeight() / 2) / Camera.scale + Camera.y
        local gx = math.floor(wx / world.tileSize)
        local gy = math.floor(wy / world.tileSize)

        local layer = Editor.activeLayer or 1
        local fillId = resolveBrushTile(button, layer)

        if Editor.toolMode == "entity" then
            world.entities = world.entities or {}
            local Console = require('engine.core.console')
            if button == 1 then
                local def = {
                    character = "player",
                    composite = Editor.selectedComposite,
                    gx = gx,
                    gy = gy,
                }
                table.insert(world.entities, def)
                Factory.spawnMapEntity(def, world.tileSize)
                Editor.hasUnsavedEdits = true
                Console.log(string.format("Placed entity [%s] at (%d, %d)", tostring(Editor.selectedComposite), gx, gy), {0.4, 0.9, 0.5})
            elseif button == 2 then
                local removed = 0
                for i = #world.entities, 1, -1 do
                    local e = world.entities[i]
                    if e.gx == gx and e.gy == gy then
                        table.remove(world.entities, i)
                        removed = removed + 1
                    end
                end
                for id, comps in pairs(Registry.entities) do
                    if not comps.Persistent and comps.Transform then
                        local egx = math.floor((comps.Transform.x + comps.Transform.w / 2) / world.tileSize)
                        local egy = math.floor((comps.Transform.y + comps.Transform.h / 2) / world.tileSize)
                        if egx == gx and egy == gy then
                            Registry.remove(id)
                        end
                    end
                end
                if removed > 0 then
                    Editor.hasUnsavedEdits = true
                    Console.log(string.format("Removed %d entity(s) at (%d, %d)", removed, gx, gy), {1, 0.7, 0.3})
                end
            end
            return true
        end

        if Editor.toolMode == "area" or Editor.toolMode == "cbounds" then
            if Editor.toolMode == "area" and fillId == "scene" then
                local Console = require('engine.core.console')
                Console.log("Link tile cannot be used with Area tool", {1, 0.5, 0})
                return true
            end
            Editor.dragStartX = gx
            Editor.dragStartY = gy
            Editor.dragButton = button
            return true
        end

        -- Brush mode (sub-tile or full-tile)
        if Editor.subTileMode and world.setSubTile then
            local subSize = world.subTileSize or 16
            local subDiv  = world.subDiv or math.max(1, math.floor(world.tileSize / subSize))
            local sx = math.max(0, math.min(subDiv - 1, math.floor((wx - gx * world.tileSize) / subSize)))
            local sy = math.max(0, math.min(subDiv - 1, math.floor((wy - gy * world.tileSize) / subSize)))
            local brushId = resolveBrushTile(button, layer, true)
            if brushId ~= "scene" then
                local existing = world.getSubTileData and world:getSubTileData(gx, gy, sx, sy, layer)
                local oldId = existing and existing.typeId or nil
                local oldFlags = existing and existing.flags or nil
                if oldId ~= brushId then
                    world:setSubTile(gx, gy, sx, sy, brushId, nil, layer)
                    Editor.pushHistory({{
                        isSub = true,
                        gx = gx, gy = gy, sx = sx, sy = sy, layer = layer,
                        oldId = oldId, oldFlags = oldFlags,
                        newId = brushId, newFlags = nil,
                    }})
                end
            end
            return true
        end

        local oldId, oldFlags = History.getTileInfo(Editor, world, gx, gy, layer)
        if fillId == "scene" then
            Editor.showPopup = true
            Editor.popupStep = 1
            Editor.popupGx   = gx
            Editor.popupGy   = gy
            Editor._justOpenedPopup = true
            Editor._pendingHistory = { gx = gx, gy = gy, layer = 1, oldId = oldId, oldFlags = oldFlags }
            Popups.rebuildMapOptions(Editor)
        else
            if oldId ~= fillId then
                world:setTile(gx, gy, fillId, nil, layer)
                Editor.pushHistory({{
                    gx = gx, gy = gy, layer = layer,
                    oldId = oldId, oldFlags = oldFlags,
                    newId = fillId, newFlags = nil
                }})
            end
        end
        return true
    end
    return false
end

function Editor.mousereleased(x, y, button, istouch, presses)
    if not Editor.isActive then return end
    if Editor.isPanning and (button == 3 or button == 1) then
        Editor.isPanning = false
        love.mouse.setCursor()
    end
end

function Editor.mousemoved(x, y, dx, dy, istouch)
    if not Editor.isActive or not Editor.isPanning then return end
    local p = Camera.profiles.editor
    p.x = Editor.panStartCamX - (x - Editor.panStartX) / p.scale
    p.y = Editor.panStartCamY - (y - Editor.panStartY) / p.scale
end

function Editor.wheelmoved(x, y)
    if not Editor.isActive or Editor.showPopup then return end
    local mx = love.mouse.getX()
    if Editor.animX and mx >= Editor.animX then
        Editor.scrollY = math.min(0, (Editor.scrollY or 0) + y * 28)
        return
    end
    local p = Camera.profiles.editor
    p.targetScale = math.max(0.1, math.min(10, p.targetScale + y * 0.2))
end

-- ── Draw ──────────────────────────────────────────────────────────────────────
function Editor.draw(world)
    if not Editor.animX then Editor.animX = love.graphics.getWidth() end
    if not Editor.isActive and Editor.animX >= love.graphics.getWidth() - 1 then return end

    local colors = Theme.get()
    local sw, sh = love.graphics.getWidth(), love.graphics.getHeight()
    local mx, my = love.mouse.getPosition()

    -- World hover highlight + coordinate overlay
    if Editor.isActive and mx < Editor.animX and not Editor.showPopup and world then
        local wx = (mx - sw / 2) / Camera.scale + Camera.x
        local wy = (my - sh / 2) / Camera.scale + Camera.y
        local gx = math.floor(wx / world.tileSize)
        local gy = math.floor(wy / world.tileSize)

        Camera:attach()

        if Camera.customBounds then
            local cb = Camera.customBounds
            love.graphics.setColor(0, 1, 1, 0.55)
            love.graphics.setLineWidth(2 / Camera.scale)
            love.graphics.rectangle("line", cb[1], cb[3], cb[2] - cb[1], cb[4] - cb[3])
        end

        if (Editor.toolMode == "area" or Editor.toolMode == "cbounds") and Editor.dragStartX and Editor.dragStartY then
            local minX = math.min(Editor.dragStartX, gx)
            local maxX = math.max(Editor.dragStartX, gx)
            local minY = math.min(Editor.dragStartY, gy)
            local maxY = math.max(Editor.dragStartY, gy)

            local alphaPulse = 0.4 + 0.6 * math.abs(math.sin(love.timer.getTime() * 5))
            if Editor.toolMode == "cbounds" then
                love.graphics.setColor(0, 1, 1, alphaPulse)
            else
                love.graphics.setColor(1, 1, 0, alphaPulse)
            end
            love.graphics.setLineWidth(3 / Camera.scale)
            love.graphics.rectangle("line",
                minX * world.tileSize, minY * world.tileSize,
                (maxX - minX + 1) * world.tileSize, (maxY - minY + 1) * world.tileSize)

            if Editor.toolMode == "cbounds" then
                love.graphics.setColor(0, 1, 1, 0.05)
            else
                love.graphics.setColor(1, 1, 0, 0.05)
            end
            love.graphics.rectangle("fill",
                minX * world.tileSize, minY * world.tileSize,
                (maxX - minX + 1) * world.tileSize, (maxY - minY + 1) * world.tileSize)
        elseif Editor.subTileMode and Editor.toolMode == "brush" then
            local subSize = world.subTileSize or 16
            local subDiv  = world.subDiv or math.max(1, math.floor(world.tileSize / subSize))
            local sx = math.max(0, math.min(subDiv - 1, math.floor((wx - gx * world.tileSize) / subSize)))
            local sy = math.max(0, math.min(subDiv - 1, math.floor((wy - gy * world.tileSize) / subSize)))
            local tileX = gx * world.tileSize
            local tileY = gy * world.tileSize

            love.graphics.setLineWidth(1 / Camera.scale)
            love.graphics.setColor(0.3, 0.9, 1.0, 0.25)
            for i = 0, subDiv - 1 do
                for j = 0, subDiv - 1 do
                    love.graphics.rectangle("line", tileX + i * subSize, tileY + j * subSize, subSize, subSize)
                end
            end
            love.graphics.setColor(0.3, 0.9, 1.0, 0.95)
            love.graphics.setLineWidth(2 / Camera.scale)
            love.graphics.rectangle("line", tileX + sx * subSize, tileY + sy * subSize, subSize, subSize)
        else
            love.graphics.setColor(1, 1, 0, 0.8)
            love.graphics.setLineWidth(2 / Camera.scale)
            love.graphics.rectangle("line", gx * world.tileSize, gy * world.tileSize, world.tileSize, world.tileSize)
        end
        love.graphics.setLineWidth(1)
        Camera:detach()

        -- Coordinate tooltip
        local txt = string.format("%d, %d", gx, gy)
        if Editor.subTileMode and Editor.toolMode == "brush" then
            local subSize = world.subTileSize or 16
            local subDiv  = world.subDiv or math.max(1, math.floor(world.tileSize / subSize))
            local sx = math.max(0, math.min(subDiv - 1, math.floor((wx - gx * world.tileSize) / subSize)))
            local sy = math.max(0, math.min(subDiv - 1, math.floor((wy - gy * world.tileSize) / subSize)))
            txt = string.format("%d,%d [%d,%d]", gx, gy, sx, sy)
        end
        local font = love.graphics.getFont()
        local tw = font:getWidth(txt)
        local th = font:getHeight()
        local ttX = math.min(mx + 14, Editor.animX - tw - 22)
        local ttY = math.max(10, my - 26)
        love.graphics.setColor(0, 0, 0, 0.8)
        love.graphics.rectangle("fill", ttX, ttY, tw + 16, th + 12, 4)
        love.graphics.setColor(0.3, 0.3, 0.3, 1)
        love.graphics.setLineWidth(1)
        love.graphics.rectangle("line", ttX, ttY, tw + 16, th + 12, 4)
        love.graphics.setColor(0.95, 0.95, 0.95, 1)
        love.graphics.print(txt, ttX + 8, ttY + 6)
    end

    Palette.draw(Editor, colors, sw, sh, my)

    -- Top center toolbar (Undo / Area / Cbounds / Entity / Redo)
    if Editor.isActive or Editor.animX < love.graphics.getWidth() - 1 then
        local progress = (love.graphics.getWidth() - Editor.animX) / Editor.panelWidth
        if progress > 0 then
            local menuY = -60 + 70 * progress
            local bw = 96
            local pad = 8
            local totalW = 5 * bw + 4 * pad
            local startX = math.floor(sw / 2 - totalW / 2)

            if UI.Button("btn_undo", "UNDO", startX, menuY, bw, 32) then
                Editor.undo(world)
            end

            if Editor.toolMode == "area" then
                love.graphics.setColor(1, 1, 0, 1)
                love.graphics.rectangle("fill", startX + bw + pad - 2, menuY - 2, bw + 4, 36)
            end
            if UI.Button("btn_area", "AREA", startX + bw + pad, menuY, bw, 32) then
                Editor.toolMode = Editor.toolMode == "area" and "brush" or "area"
            end

            if Editor.toolMode == "cbounds" then
                love.graphics.setColor(0, 1, 1, 1)
                love.graphics.rectangle("fill", startX + 2 * bw + 2 * pad - 2, menuY - 2, bw + 4, 36)
            end
            if UI.Button("btn_cbounds", "CBOUNDS", startX + 2 * bw + 2 * pad, menuY, bw, 32) then
                Editor.toolMode = Editor.toolMode == "cbounds" and "brush" or "cbounds"
            end

            if Editor.toolMode == "entity" then
                love.graphics.setColor(0.4, 0.9, 0.5, 1)
                love.graphics.rectangle("fill", startX + 3 * bw + 3 * pad - 2, menuY - 2, bw + 4, 36)
            end
            if UI.Button("btn_entity", "ENTITY", startX + 3 * bw + 3 * pad, menuY, bw, 32) then
                Editor.toolMode = Editor.toolMode == "entity" and "brush" or "entity"
            end

            if UI.Button("btn_redo", "REDO", startX + 4 * bw + 4 * pad, menuY, bw, 32) then
                Editor.redo(world)
            end
        end
    end

    Popups.draw(Editor, world, sw, sh, mx, my)
end

return Editor
