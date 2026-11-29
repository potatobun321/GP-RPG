-- tools/editor/popups.lua
-- Map-link selection modal popup for the Map Editor.

local MapRegistry = require('engine.world.map_registry')
local UI          = require('engine.ui.init')
local History     = require('tools.editor.history')

local Popups = {}

function Popups.rebuildMapOptions(Editor)
    Editor.mapOptions = MapRegistry.getPlayableMaps()
    if #Editor.mapOptions == 0 then Editor.mapOptions = { "map1" } end
end

function Popups.draw(Editor, world, sw, sh, mx, my)
    if not Editor.showPopup then return end

    local options = (Editor.popupStep == 1) and Editor.mapOptions or Editor.linkOptions
    local ROW_H = 54
    local mw    = 380
    local mh    = 70 + #options * ROW_H + 24
    local bx    = math.floor(sw / 2 - mw / 2)
    local bby   = math.floor(sh / 2 - mh / 2)

    love.graphics.setColor(0, 0, 0, 0.85)
    love.graphics.rectangle("fill", 0, 0, sw, sh)

    love.graphics.setColor(0.04, 0.04, 0.04)
    love.graphics.rectangle("fill", bx, bby, mw, mh)
    love.graphics.setColor(0.3, 0.3, 0.3)
    love.graphics.setLineWidth(1)
    love.graphics.rectangle("line", bx, bby, mw, mh)

    love.graphics.setColor(0.9, 0.9, 0.9)
    local title = (Editor.popupStep == 1) and "SELECT MAP" or "SELECT LINK"
    local font = love.graphics.getFont()
    local tw = font:getWidth(title)
    love.graphics.print(title, bx + (mw / 2) - (tw / 2), bby + 24)

    local rowY = bby + 70
    for _, opt in ipairs(options) do
        if UI.Button("pop_" .. opt, opt, bx + 24, rowY, mw - 48, ROW_H - 12) then
            if Editor.popupStep == 1 then
                Editor.popupTargetMap = opt
                Editor.popupStep = 2
            else
                local newFlags = { targetMap = Editor.popupTargetMap, linkId = opt }
                world:setTile(Editor.popupGx, Editor.popupGy, "scene", newFlags)

                if Editor._pendingHistory then
                    local ph = Editor._pendingHistory
                    History.push(Editor, {{
                        gx = ph.gx, gy = ph.gy,
                        oldId = ph.oldId, oldFlags = ph.oldFlags,
                        newId = "scene", newFlags = newFlags
                    }})
                    Editor._pendingHistory = nil
                end
                Editor.showPopup = false
            end
        end
        rowY = rowY + ROW_H
    end

    if UI.mouseClicked and not Editor._justOpenedPopup then
        if mx < bx or mx > bx + mw or my < bby or my > bby + mh then
            Editor.showPopup = false
        end
    end

    if not UI.mouseDown then
        Editor._justOpenedPopup = false
    end
end

return Popups
