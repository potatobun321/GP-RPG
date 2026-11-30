-- engine/ui/menu_runtime.lua
-- Data-driven runtime for JSON menus (content/menus/*.json) skinned with engine.ui.pack.

local json = require('lib.json')
local UI   = require('engine.ui.init')

local MenuRuntime = {
    activeMenu   = nil,
    activeId     = nil,
    selectedIdx  = 1,
    virtualW     = 1280,
    virtualH     = 720,
    _buttonRects = {},
}

local function readJsonFile(path)
    if love and love.filesystem and love.filesystem.read and love.filesystem.getInfo and love.filesystem.getInfo(path) then
        local raw = love.filesystem.read(path)
        if raw then
            local ok, data = pcall(json.decode, raw)
            if ok and type(data) == "table" then return data end
        end
    else
        local f = io.open(path, "rb")
        if f then
            local raw = f:read("*a")
            f:close()
            local ok, data = pcall(json.decode, raw)
            if ok and type(data) == "table" then return data end
        end
    end
    return nil
end

function MenuRuntime.load(menuId)
    local id = (menuId and menuId ~= "") and menuId or "pause"
    return readJsonFile("content/menus/" .. id .. ".json")
end

function MenuRuntime.save(menuId, data)
    local id = (menuId and menuId ~= "") and menuId or "pause"
    local str = json.encode(data)
    local devPath = (love and love.filesystem and love.filesystem.getSource and love.filesystem.getSource() or ".")
        .. "/content/menus/" .. id .. ".json"
    local f = io.open(devPath, "wb")
    if f then
        f:write(str)
        f:close()
        return true, devPath
    end
    if love and love.filesystem and love.filesystem.write then
        love.filesystem.createDirectory("menus")
        local ok = love.filesystem.write("menus/" .. id .. ".json", str)
        return ok, "menus/" .. id .. ".json"
    end
    return false, "Could not write menu file"
end

function MenuRuntime.isActive()
    return MenuRuntime.activeMenu ~= nil
end

function MenuRuntime.open(menuId)
    local data = MenuRuntime.load(menuId)
    if not data then return false end
    MenuRuntime.activeMenu = data
    MenuRuntime.activeId = menuId
    MenuRuntime.selectedIdx = 1
    return true
end

function MenuRuntime.close()
    MenuRuntime.activeMenu = nil
    MenuRuntime.activeId = nil
end

function MenuRuntime.dispatchAction(action, game)
    if not action or action == "" then return false end
    if action == "resume" or action == "close" then
        MenuRuntime.close()
        return true
    elseif action == "quit" then
        love.event.quit()
        return true
    elseif action == "new_game" then
        MenuRuntime.close()
        if game and game.world then
            local startMap = (require('engine.core.context').pack and require('engine.core.context').pack.startMap) or "map1"
            game.currentMapName = startMap
            game.world:loadMap(startMap)
            if game.clearDefaultEntities then game:clearDefaultEntities() end
            if game.spawnDefaultEntities then game:spawnDefaultEntities() end
        end
        return true
    elseif action:sub(1, 10) == "open_menu:" then
        return MenuRuntime.open(action:sub(11))
    elseif action:sub(1, 5) == "save:" then
        local SaveManager = require('engine.state.save_manager')
        SaveManager.save(action:sub(6), game)
        MenuRuntime.close()
        return true
    elseif action:sub(1, 5) == "load:" then
        local SaveManager = require('engine.state.save_manager')
        SaveManager.load(action:sub(6), game)
        MenuRuntime.close()
        return true
    else
        local Console = require('engine.core.console')
        Console.execute(action)
        return true
    end
end

local function getViewportTransform(sw, sh)
    local vw, vh = MenuRuntime.virtualW, MenuRuntime.virtualH
    local scale = math.min(sw / vw, sh / vh)
    local ox = (sw - vw * scale) * 0.5
    local oy = (sh - vh * scale) * 0.5
    return ox, oy, scale
end

function MenuRuntime.drawWidgets(menu, ox, oy, scale, selectedIdx, interactive)
    if not menu or not menu.widgets then return end
    MenuRuntime._buttonRects = {}
    local btnIndex = 0

    for i, w in ipairs(menu.widgets) do
        local x = ox + (w.x or 0) * scale
        local y = oy + (w.y or 0) * scale
        local ww = (w.w or 120) * scale
        local hh = (w.h or 36) * scale

        if w.type == "panel" then
            UI.NineSlice(w.skin or "panel_dark", x, y, ww, hh)
        elseif w.type == "button" then
            btnIndex = btnIndex + 1
            local isSel = (selectedIdx == btnIndex)
            local mx, my = love.mouse.getPosition()
            local hovered = interactive and mx >= x and mx <= x + ww and my >= y and my <= y + hh
            local skin = w.skin or (hovered and "btn_hover" or (isSel and "btn_hover" or "btn_normal"))
            UI.NineSlice(skin, x, y, ww, hh)

            if w.icon then
                UI.Icon(w.icon, x + 14 * scale, y + (hh - 16 * scale) * 0.5, scale)
            end
            if w.text and w.text ~= "" then
                local font = love.graphics.getFont()
                local tw = font:getWidth(w.text)
                local th = font:getHeight()
                local textOffX = w.icon and (10 * scale) or 0
                love.graphics.setColor(isSel and { 1, 0.92, 0.5, 1 } or { 0.94, 0.94, 0.94, 1 })
                love.graphics.print(w.text, x + textOffX + (ww - tw) * 0.5, y + (hh - th) * 0.5)
            end
            table.insert(MenuRuntime._buttonRects, {
                index = btnIndex, x = x, y = y, w = ww, h = hh, action = w.action, widgetIndex = i
            })
        elseif w.type == "label" then
            love.graphics.setColor(0.95, 0.97, 1, 1)
            love.graphics.print(w.text or "", x, y)
        elseif w.type == "icon" and w.icon then
            UI.Icon(w.icon, x, y, scale)
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function MenuRuntime.draw()
    if not MenuRuntime.activeMenu then return end
    local sw, sh = love.graphics.getDimensions()
    love.graphics.setColor(0, 0, 0, 0.65)
    love.graphics.rectangle("fill", 0, 0, sw, sh)
    local ox, oy, scale = getViewportTransform(sw, sh)
    MenuRuntime.drawWidgets(MenuRuntime.activeMenu, ox, oy, scale, MenuRuntime.selectedIdx, true)
end

function MenuRuntime.keypressed(key, game)
    if not MenuRuntime.activeMenu then return false end
    if key == "escape" then
        MenuRuntime.close()
        return true
    end
    local count = #MenuRuntime._buttonRects
    if count > 0 then
        if key == "down" or key == "s" then
            MenuRuntime.selectedIdx = (MenuRuntime.selectedIdx % count) + 1
            return true
        elseif key == "up" or key == "w" then
            MenuRuntime.selectedIdx = ((MenuRuntime.selectedIdx - 2) % count) + 1
            return true
        elseif key == "return" or key == "space" then
            local b = MenuRuntime._buttonRects[MenuRuntime.selectedIdx]
            if b then MenuRuntime.dispatchAction(b.action, game) end
            return true
        end
    end
    return true
end

function MenuRuntime.mousepressed(x, y, button, game)
    if not MenuRuntime.activeMenu or button ~= 1 then return false end
    for _, b in ipairs(MenuRuntime._buttonRects) do
        if x >= b.x and x <= b.x + b.w and y >= b.y and y <= b.y + b.h then
            MenuRuntime.selectedIdx = b.index
            MenuRuntime.dispatchAction(b.action, game)
            return true
        end
    end
    return true
end

return MenuRuntime
