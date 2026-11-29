-- tools/editor/palette.lua
-- Tile/composite palette panel, tileset filter, layer view dimming, and dual-button binding.

local Factory = require('engine.core.factory')
local UI      = require('engine.ui.init')

local Palette = {}

function Palette.rebuildTileCache(Editor)
    local groupsMap = {}
    local groupList = { "All" }
    for _, def in pairs(Factory.tiles) do
        local g = def.tileset or "Core"
        if not groupsMap[g] then
            groupsMap[g] = true
            table.insert(groupList, g)
        end
    end
    table.sort(groupList, function(a, b)
        if a == "All" then return true end
        if b == "All" then return false end
        if a == "Core" then return true end
        if b == "Core" then return false end
        return a < b
    end)
    Editor._tilesetGroups = groupList
    if not Editor._tilesetFilter or (Editor._tilesetFilter ~= "All" and not groupsMap[Editor._tilesetFilter]) then
        Editor._tilesetFilter = "All"
    end

    Editor._cachedTileIds = {}
    for id, def in pairs(Factory.tiles) do
        if Editor._tilesetFilter == "All" or (def.tileset or "Core") == Editor._tilesetFilter then
            table.insert(Editor._cachedTileIds, id)
        end
    end
    table.sort(Editor._cachedTileIds)
end

function Palette.rebuildCompositeCache(Editor)
    local PresetLoader = require('engine.core.preset_loader')
    Editor._cachedComposites = {}
    for name in pairs(PresetLoader.activeComposites or {}) do
        table.insert(Editor._cachedComposites, name)
    end
    table.sort(Editor._cachedComposites)
    if #Editor._cachedComposites > 0 and not PresetLoader.getComposite(Editor.selectedComposite) then
        Editor.selectedComposite = Editor._cachedComposites[1]
    end
end

function Palette.getLayerAlphas(Editor)
    local mode = Editor.layerViewMode or "dim"
    if mode == "all" then return nil end
    local active = Editor.activeLayer or 1
    local alphas = {}
    for l = 1, 4 do
        if l == active then
            alphas[l] = 1.0
        elseif mode == "solo" then
            alphas[l] = 0
        else -- "dim"
            alphas[l] = (l < active) and 0.45 or 0.25
        end
    end
    return alphas
end

function Palette.draw(Editor, colors, sw, sh, my)
    -- Panel background
    love.graphics.setColor(0.1, 0.1, 0.1, 0.98)
    love.graphics.rectangle("fill", Editor.animX, 0, Editor.panelWidth, sh)

    -- Left-edge accent line
    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.setLineWidth(2)
    love.graphics.line(Editor.animX, 0, Editor.animX, sh)
    love.graphics.setLineWidth(1)

    -- Section header
    love.graphics.setColor(0.95, 0.95, 0.95, 1)
    local headerText = (Editor.toolMode == "entity") and "MAP EDITOR (ENTITIES)" or "MAP EDITOR"
    love.graphics.print(headerText, Editor.animX + 16, 16)

    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.rectangle("fill", Editor.animX + 16, 38, Editor.panelWidth - 32, 1)

    -- Layer selector (1..4) + Sub-Tile toggle
    local layerBtnW = math.floor((Editor.panelWidth - 40) / 5)
    for l = 1, 4 do
        local bx = Editor.animX + 12 + (l - 1) * (layerBtnW + 4)
        if UI.Button("layer_" .. l, "L" .. l, bx, 44, layerBtnW, 24) then
            Editor.activeLayer = l
        end
        if Editor.activeLayer == l then
            love.graphics.setColor(0.3, 0.8, 0.4, 1)
            love.graphics.setLineWidth(2)
            love.graphics.rectangle("line", bx, 44, layerBtnW, 24)
            love.graphics.setLineWidth(1)
        end
    end
    local subBx = Editor.animX + 12 + 4 * (layerBtnW + 4)
    if UI.Button("btn_subtile", "SUB", subBx, 44, layerBtnW, 24) then
        Editor.subTileMode = not Editor.subTileMode
    end
    if Editor.subTileMode then
        love.graphics.setColor(0.3, 0.9, 1.0, 1)
        love.graphics.setLineWidth(2)
        love.graphics.rectangle("line", subBx, 44, layerBtnW, 24)
        love.graphics.setLineWidth(1)
    end

    -- Palette controls (Tileset filter + Layer view mode)
    local hasFilter = (Editor.toolMode ~= "entity" and Editor._tilesetGroups and #Editor._tilesetGroups > 1)
    local rowCtrlY = 74
    local innerW   = Editor.panelWidth - 24
    local viewW    = 84
    if hasFilter then
        local filterW = innerW - viewW - 6
        local filterLabel = "Set: " .. tostring(Editor._tilesetFilter or "All")
        if UI.Button("btn_tileset_filter", filterLabel, Editor.animX + 12, rowCtrlY, filterW, 22) then
            local groups = Editor._tilesetGroups
            local idx = 1
            for i, g in ipairs(groups) do
                if g == Editor._tilesetFilter then idx = i; break end
            end
            Editor._tilesetFilter = groups[(idx % #groups) + 1]
            Editor.scrollY = 0
            Palette.rebuildTileCache(Editor)
        end
    end
    local viewX = hasFilter and (Editor.animX + 12 + innerW - viewW) or (Editor.animX + 12)
    local viewBtnW = hasFilter and viewW or innerW
    local viewLabel = string.upper(Editor.layerViewMode or "dim")
    if UI.Button("btn_layer_view", viewLabel, viewX, rowCtrlY, viewBtnW, 22) then
        local order = { dim = "solo", solo = "all", all = "dim" }
        Editor.layerViewMode = order[Editor.layerViewMode or "dim"] or "dim"
    end

    -- Palette list (Composites in entity mode, Tiles otherwise)
    local listTop = 102
    local listH   = sh - listTop - 8
    local listBot = listTop + listH
    local itemCount = (Editor.toolMode == "entity") and #(Editor._cachedComposites or {}) or #(Editor._cachedTileIds or {})
    local maxScroll = math.max(0, itemCount * 34 - listH)
    Editor.scrollY = math.max(-maxScroll, math.min(0, Editor.scrollY or 0))

    local mouseInList = (my >= listTop and my <= listBot)

    love.graphics.setScissor(Editor.animX, listTop, Editor.panelWidth, listH)
    local y = listTop + 4 + Editor.scrollY
    if Editor.toolMode == "entity" then
        local comps = Editor._cachedComposites or {}
        for _, name in ipairs(comps) do
            local rowX = Editor.animX + 12
            local rowW = Editor.panelWidth - 24
            local rowTop = y - 4
            local rowBot = rowTop + 30
            if rowBot >= listTop and rowTop <= listBot then
                if mouseInList and UI.Button("comp_" .. name, "", rowX, rowTop, rowW, 30) then
                    Editor.selectedComposite = name
                end
                if Editor.selectedComposite == name then
                    love.graphics.setColor(0.4, 0.9, 0.5, 1)
                    love.graphics.setLineWidth(2)
                    love.graphics.rectangle("line", rowX, rowTop, rowW, 30)
                    love.graphics.setLineWidth(1)
                    love.graphics.setColor(0.95, 0.95, 0.95, 1)
                else
                    love.graphics.setColor(0.7, 0.7, 0.7, 1)
                end
                love.graphics.print(name, rowX + 12, y + 5)
            end
            y = y + 34
        end
    else
        local tileIds = Editor._cachedTileIds or {}
        for _, id in ipairs(tileIds) do
            local def    = Factory.tiles[id]
            local rowX   = Editor.animX + 12
            local rowW   = Editor.panelWidth - 24
            local rowTop = y - 4
            local rowBot = rowTop + 30

            if rowBot >= listTop and rowTop <= listBot then
                if mouseInList and UI.Button("tile_"..id, "", rowX, rowTop, rowW, 30) then
                    Editor.selectedTileId = id
                end
                if mouseInList and Editor._rightClickPanel then
                    local rx, ry = Editor._rightClickPanel.x, Editor._rightClickPanel.y
                    if rx >= rowX and rx <= rowX + rowW and ry >= rowTop and ry <= rowBot then
                        Editor.rightTileId = id
                        Editor._rightClickPanel = nil
                    end
                end

                local isLeft  = (Editor.selectedTileId == id)
                local isRight = (Editor.rightTileId == id)
                if isLeft or isRight then
                    if isLeft and isRight then
                        love.graphics.setColor(0.85, 0.85, 0.3, 1)
                    elseif isLeft then
                        love.graphics.setColor(0.35, 0.85, 0.45, 1)
                    else
                        love.graphics.setColor(0.3, 0.75, 0.95, 1)
                    end
                    love.graphics.setLineWidth(2)
                    love.graphics.rectangle("line", rowX, rowTop, rowW, 30)
                    love.graphics.setLineWidth(1)
                end

                if def.texture then
                    love.graphics.setColor(1, 1, 1, 1)
                    if def._quad then
                        local qw = def._qw or select(3, def._quad:getViewport())
                        local qh = def._qh or select(4, def._quad:getViewport())
                        love.graphics.draw(def.texture, def._quad, rowX + 9, y + 3, 0, 16 / qw, 16 / qh)
                    else
                        love.graphics.draw(def.texture, rowX + 9, y + 3, 0, 16 / def.texture:getWidth(), 16 / def.texture:getHeight())
                    end
                    love.graphics.setColor(0, 0, 0, 0.6)
                    love.graphics.rectangle("line", rowX + 9, y + 3, 16, 16)
                else
                    local tc = colors[def.colorKey] or {0.55, 0.55, 0.55}
                    local swatchY = y + 4
                    if def.draw_style == "line" then
                        love.graphics.setColor(tc[1], tc[2], tc[3], 0.7)
                        love.graphics.setLineWidth(2)
                        love.graphics.rectangle("line", rowX + 10, swatchY, 14, 14)
                        love.graphics.setLineWidth(1)
                    else
                        love.graphics.setColor(tc)
                        love.graphics.rectangle("fill", rowX + 10, swatchY, 14, 14)
                    end
                    love.graphics.setColor(0, 0, 0, 0.6)
                    love.graphics.rectangle("line", rowX + 10, swatchY, 14, 14)
                end

                if isLeft then
                    love.graphics.setColor(0.95, 0.95, 0.95, 1)
                else
                    love.graphics.setColor(0.7, 0.7, 0.7, 1)
                end
                local clipY = math.max(listTop, rowTop)
                local clipH = math.max(0, math.min(listBot, rowBot) - clipY)
                local badgeReserve = (isLeft or isRight) and 28 or 6
                if clipH > 0 then
                    love.graphics.setScissor(rowX, clipY, rowW - badgeReserve, clipH)
                    love.graphics.print(def.name .. " [" .. id .. "]", rowX + 34, y + 5)
                    if isLeft or isRight then
                        love.graphics.setScissor(rowX, clipY, rowW, clipH)
                        local tag = (isLeft and isRight) and "LR" or (isLeft and "L" or "R")
                        if isLeft and isRight then
                            love.graphics.setColor(0.85, 0.85, 0.3, 1)
                        elseif isLeft then
                            love.graphics.setColor(0.35, 0.85, 0.45, 1)
                        else
                            love.graphics.setColor(0.3, 0.75, 0.95, 1)
                        end
                        love.graphics.print(tag, rowX + rowW - (isLeft and isRight and 22 or 14), y + 5)
                    end
                end
                love.graphics.setScissor(Editor.animX, listTop, Editor.panelWidth, listH)
            end

            y = y + 34
        end
    end
    Editor._rightClickPanel = nil
    love.graphics.setScissor()
end

return Palette
