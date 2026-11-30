-- tools/menu_editor/editor.lua
-- Visual drag-and-drop menu builder exporting to content/menus/*.json.

local UI          = require('engine.ui.init')
local MenuRuntime = require('engine.ui.menu_runtime')

local MenuEditor = {
    isActive    = false,
    previewMode = false,
    menuId      = "pause",
    menuData    = nil,
    selectedIdx = nil,
    dragging    = false,
    resizing    = false,
    dragOffX    = 0,
    dragOffY    = 0,
    panelW      = 340,
    gridSnap    = 16,
}

local SKINS   = { "panel_dark", "panel_light", "btn_normal", "btn_hover", "bar_frame" }
local ACTIONS = { "resume", "new_game", "save:slot1", "load:slot1", "open_menu:title", "open_menu:pause", "quit" }

local function snap(v)
    local g = MenuEditor.gridSnap
    return math.floor((v + g * 0.5) / g) * g
end

local function cycleValue(list, current)
    for i, v in ipairs(list) do
        if v == current then return list[(i % #list) + 1] end
    end
    return list[1]
end

local function getCanvasTransform()
    local sw, sh = love.graphics.getDimensions()
    local availW = sw - MenuEditor.panelW
    local scale = math.min(availW / MenuRuntime.virtualW, sh / MenuRuntime.virtualH)
    local ox = (availW - MenuRuntime.virtualW * scale) * 0.5
    local oy = (sh - MenuRuntime.virtualH * scale) * 0.5
    return ox, oy, scale, availW, sw, sh
end

function MenuEditor.toggle(menuId)
    MenuEditor.isActive = not MenuEditor.isActive
    if MenuEditor.isActive then
        MenuEditor.previewMode = false
        MenuEditor.menuId = (menuId and menuId ~= "") and menuId or MenuEditor.menuId or "pause"
        MenuEditor.menuData = MenuRuntime.load(MenuEditor.menuId) or {
            id = MenuEditor.menuId,
            widgets = {
                { type = "panel", skin = "panel_dark", x = 440, y = 160, w = 400, h = 380 },
                { type = "label", text = "PAUSE MENU", x = 570, y = 188, w = 140, h = 24 },
                { type = "button", skin = "btn_normal", text = "Resume", action = "resume", x = 520, y = 240, w = 240, h = 44 },
            },
        }
        MenuEditor.selectedIdx = (#MenuEditor.menuData.widgets > 0) and 1 or nil
    end
    return MenuEditor.isActive
end

function MenuEditor.update(dt)
    if not MenuEditor.isActive then return end
    UI.update(dt)
end

function MenuEditor.draw()
    if not MenuEditor.isActive or not MenuEditor.menuData then return end
    local ox, oy, scale, availW, sw, sh = getCanvasTransform()

    -- Canvas backdrop
    love.graphics.setColor(0.06, 0.07, 0.09, 0.96)
    love.graphics.rectangle("fill", 0, 0, availW, sh)
    love.graphics.setColor(0.2, 0.25, 0.35, 1)
    love.graphics.rectangle("line", ox, oy, MenuRuntime.virtualW * scale, MenuRuntime.virtualH * scale)

    MenuRuntime.drawWidgets(MenuEditor.menuData, ox, oy, scale, nil, MenuEditor.previewMode)

    -- Selection gizmo
    if not MenuEditor.previewMode and MenuEditor.selectedIdx then
        local w = MenuEditor.menuData.widgets[MenuEditor.selectedIdx]
        if w then
            local x = ox + (w.x or 0) * scale
            local y = oy + (w.y or 0) * scale
            local ww = (w.w or 120) * scale
            local hh = (w.h or 36) * scale
            love.graphics.setColor(0, 0.9, 1, 0.95)
            love.graphics.rectangle("line", x, y, ww, hh)
            love.graphics.rectangle("fill", x + ww - 8, y + hh - 8, 8, 8)
        end
    end

    -- Right Inspector Panel (Anim8tor-style spacious layout)
    local px = availW
    local pad = 16
    local innerW = MenuEditor.panelW - pad * 2
    UI.NineSlice("panel_dark", px, 0, MenuEditor.panelW, sh)
    love.graphics.setColor(0.95, 0.95, 0.95, 1)
    love.graphics.print("MENU EDITOR  |  " .. tostring(MenuEditor.menuId), px + pad, 16)
    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.rectangle("fill", px + pad, 40, innerW, 1)

    local y = 54
    local bw = (innerW - 10) / 2
    if UI.Button("me_add_panel", "+ Panel", px + pad, y, bw, 34) then
        table.insert(MenuEditor.menuData.widgets, { type = "panel", skin = "panel_dark", x = 480, y = 200, w = 320, h = 240 })
        MenuEditor.selectedIdx = #MenuEditor.menuData.widgets
    end
    if UI.Button("me_add_btn", "+ Button", px + pad + bw + 10, y, bw, 34) then
        table.insert(MenuEditor.menuData.widgets, { type = "button", skin = "btn_normal", text = "Button", action = "resume", x = 520, y = 280, w = 220, h = 48 })
        MenuEditor.selectedIdx = #MenuEditor.menuData.widgets
    end
    y = y + 44
    if UI.Button("me_add_lbl", "+ Label", px + pad, y, bw, 34) then
        table.insert(MenuEditor.menuData.widgets, { type = "label", text = "Label", x = 560, y = 220, w = 120, h = 24 })
        MenuEditor.selectedIdx = #MenuEditor.menuData.widgets
    end
    if UI.Button("me_del", "Delete", px + pad + bw + 10, y, bw, 34) and MenuEditor.selectedIdx then
        table.remove(MenuEditor.menuData.widgets, MenuEditor.selectedIdx)
        MenuEditor.selectedIdx = (#MenuEditor.menuData.widgets > 0) and 1 or nil
    end

    y = y + 52
    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.rectangle("fill", px + pad, y, innerW, 1)
    y = y + 14

    local sel = MenuEditor.selectedIdx and MenuEditor.menuData.widgets[MenuEditor.selectedIdx]
    if sel then
        love.graphics.setColor(0.88, 0.88, 0.88, 1)
        love.graphics.print(string.format("SELECTED: %s", string.upper(sel.type)), px + pad, y)
        y = y + 22
        love.graphics.setColor(0.65, 0.65, 0.65, 1)
        love.graphics.print(string.format("Pos: %d, %d   Size: %dx%d", sel.x or 0, sel.y or 0, sel.w or 0, sel.h or 0), px + pad, y)
        y = y + 28
        if sel.skin or sel.type == "panel" or sel.type == "button" then
            if UI.Button("me_skin", "Skin: " .. tostring(sel.skin or "btn_normal"), px + pad, y, innerW, 34) then
                sel.skin = cycleValue(SKINS, sel.skin or "btn_normal")
            end
            y = y + 44
        end
        if sel.type == "button" then
            if UI.Button("me_act", "Action: " .. tostring(sel.action or "resume"), px + pad, y, innerW, 34) then
                sel.action = cycleValue(ACTIONS, sel.action or "resume")
            end
            y = y + 44
        end
    else
        love.graphics.setColor(0.55, 0.55, 0.55, 1)
        love.graphics.print("Click a widget to inspect", px + pad, y)
    end

    local botY = sh - 100
    if UI.Button("me_prev", MenuEditor.previewMode and "Mode: PREVIEW" or "Mode: EDIT", px + pad, botY, innerW, 36) then
        MenuEditor.previewMode = not MenuEditor.previewMode
    end
    if UI.Button("me_save", "Save JSON", px + pad, botY + 46, bw, 36) then
        MenuRuntime.save(MenuEditor.menuId, MenuEditor.menuData)
    end
    if UI.Button("me_close", "Close", px + pad + bw + 10, botY + 46, bw, 36) then
        MenuEditor.isActive = false
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function MenuEditor.mousepressed(x, y, button)
    if not MenuEditor.isActive or button ~= 1 then return false end
    local ox, oy, scale, availW = getCanvasTransform()
    if x >= availW then return true end
    if MenuEditor.previewMode then
        return MenuRuntime.mousepressed(x, y, button, _G.game)
    end

    local vx = (x - ox) / scale
    local vy = (y - oy) / scale
    for i = #MenuEditor.menuData.widgets, 1, -1 do
        local w = MenuEditor.menuData.widgets[i]
        local wx, wy, ww, hh = w.x or 0, w.y or 0, w.w or 120, w.h or 36
        if vx >= wx and vx <= wx + ww and vy >= wy and vy <= wy + hh then
            MenuEditor.selectedIdx = i
            if vx >= wx + ww - 16 and vy >= wy + hh - 16 then
                MenuEditor.resizing = true
            else
                MenuEditor.dragging = true
                MenuEditor.dragOffX = vx - wx
                MenuEditor.dragOffY = vy - wy
            end
            return true
        end
    end
    MenuEditor.selectedIdx = nil
    return true
end

function MenuEditor.mousemoved(x, y)
    if not MenuEditor.isActive or MenuEditor.previewMode or not MenuEditor.selectedIdx then return end
    local w = MenuEditor.menuData.widgets[MenuEditor.selectedIdx]
    if not w then return end
    local ox, oy, scale = getCanvasTransform()
    local vx = (x - ox) / scale
    local vy = (y - oy) / scale
    if MenuEditor.dragging then
        w.x = snap(vx - MenuEditor.dragOffX)
        w.y = snap(vy - MenuEditor.dragOffY)
    elseif MenuEditor.resizing then
        w.w = math.max(32, snap(vx - (w.x or 0)))
        w.h = math.max(20, snap(vy - (w.y or 0)))
    end
end

function MenuEditor.mousereleased()
    MenuEditor.dragging = false
    MenuEditor.resizing = false
end

return MenuEditor
