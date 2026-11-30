-- tools/directors_cut/editor.lua
-- Visual waypoint & step-list cutscene authorer exporting to content/cutscenes/*.json.

local json   = require('lib.json')
local Camera = require('engine.core.camera')
local UI     = require('engine.ui.init')

local CutsceneEditor = {
    isActive    = false,
    name        = "intro_cutscene",
    steps       = {},
    selectedIdx = nil,
    draggingIdx = nil,
    barH        = 108,
}

function CutsceneEditor.load(name)
    local id = (name and name ~= "") and name or "intro_cutscene"
    local path = "content/cutscenes/" .. id .. ".json"
    local raw = nil
    if love and love.filesystem and love.filesystem.read and love.filesystem.getInfo and love.filesystem.getInfo(path) then
        raw = love.filesystem.read(path)
    else
        local f = io.open(path, "rb")
        if f then raw = f:read("*a"); f:close() end
    end
    if raw then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == "table" and type(data.steps) == "table" then
            return data.steps
        end
    end
    return {}
end

function CutsceneEditor.save(name, steps)
    local id = (name and name ~= "") and name or "intro_cutscene"
    local payload = json.encode({ id = id, steps = steps or {} })
    local devPath = (love and love.filesystem and love.filesystem.getSource and love.filesystem.getSource() or ".")
        .. "/content/cutscenes/" .. id .. ".json"
    if love and love.filesystem and love.filesystem.createDirectory then
        love.filesystem.createDirectory("content/cutscenes")
    end
    local f = io.open(devPath, "wb")
    if f then
        f:write(payload)
        f:close()
        return true, devPath
    end
    if love and love.filesystem and love.filesystem.write then
        love.filesystem.createDirectory("cutscenes")
        local ok = love.filesystem.write("cutscenes/" .. id .. ".json", payload)
        return ok, "cutscenes/" .. id .. ".json"
    end
    return false, "Could not save cutscene"
end

function CutsceneEditor.toggle(name)
    CutsceneEditor.isActive = not CutsceneEditor.isActive
    if CutsceneEditor.isActive then
        CutsceneEditor.name = (name and name ~= "") and name or CutsceneEditor.name
        CutsceneEditor.steps = CutsceneEditor.load(CutsceneEditor.name)
        CutsceneEditor.selectedIdx = (#CutsceneEditor.steps > 0) and 1 or nil
    end
    return CutsceneEditor.isActive
end

function CutsceneEditor.play()
    local PluginLoader = require('engine.core.plugin_loader')
    local dc = PluginLoader.plugins and PluginLoader.plugins.directors_cut
    if dc and dc.commands and dc.commands.play and #CutsceneEditor.steps > 0 then
        local script = { { cmd = "bars", show = true, height = 56 } }
        for _, s in ipairs(CutsceneEditor.steps) do
            if s.type == "cam" then
                table.insert(script, {
                    cmd      = "camera",
                    x        = s.x,
                    y        = s.y,
                    scale    = s.zoom or 2.0,
                    duration = s.duration or 1.0,
                    ease     = s.ease or "inOut",
                })
            elseif s.type == "wait" then
                table.insert(script, { cmd = "wait", duration = s.duration or 1.0 })
            end
        end
        table.insert(script, { cmd = "bars", show = false })
        table.insert(script, { cmd = "release" })

        PluginLoader.enabled.directors_cut = true
        CutsceneEditor.isActive = false
        dc.commands.play(script)
        return true
    end
    return false
end

function CutsceneEditor.update(dt)
    if not CutsceneEditor.isActive then return end
    UI.update(dt)
end

function CutsceneEditor.drawWorld()
    if not CutsceneEditor.isActive then return end
    local prevX, prevY = nil, nil
    for i, s in ipairs(CutsceneEditor.steps) do
        if s.type == "cam" and s.x and s.y then
            if prevX and prevY then
                love.graphics.setColor(0, 0.85, 1, 0.55)
                love.graphics.line(prevX, prevY, s.x, s.y)
            end
            local isSel = (CutsceneEditor.selectedIdx == i)
            love.graphics.setColor(isSel and { 1, 0.85, 0.2, 0.95 } or { 0, 0.85, 1, 0.9 })
            love.graphics.circle("fill", s.x, s.y, isSel and 8 or 6)
            love.graphics.setColor(0.08, 0.1, 0.14, 1)
            love.graphics.print(tostring(i), s.x - 3, s.y - 6)
            prevX, prevY = s.x, s.y
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function CutsceneEditor.draw()
    if not CutsceneEditor.isActive then return end
    local sw, sh = love.graphics.getDimensions()
    local by = sh - CutsceneEditor.barH
    local pad = 16
    UI.NineSlice("panel_dark", 0, by, sw, CutsceneEditor.barH)

    -- Top Row: Title + Transport Controls
    love.graphics.setColor(0.95, 0.95, 0.95, 1)
    love.graphics.print("DIRECTOR'S CUT  |  " .. tostring(CutsceneEditor.name) .. "  (Click map to add waypoint)", pad, by + 16)

    local topY = by + 10
    local rx = sw - 388
    if UI.Button("dc_wait", "+ Wait", rx, topY, 72, 32) then
        table.insert(CutsceneEditor.steps, { type = "wait", duration = 1.0 })
        CutsceneEditor.selectedIdx = #CutsceneEditor.steps
    end
    if UI.Button("dc_del", "Delete", rx + 80, topY, 72, 32) and CutsceneEditor.selectedIdx then
        table.remove(CutsceneEditor.steps, CutsceneEditor.selectedIdx)
        CutsceneEditor.selectedIdx = (#CutsceneEditor.steps > 0) and 1 or nil
    end
    if UI.Button("dc_play", "Play", rx + 160, topY, 68, 32) then
        CutsceneEditor.play()
    end
    if UI.Button("dc_save", "Save", rx + 236, topY, 68, 32) then
        CutsceneEditor.save(CutsceneEditor.name, CutsceneEditor.steps)
    end
    if UI.Button("dc_close", "Exit", rx + 312, topY, 60, 32) then
        CutsceneEditor.isActive = false
    end

    -- Divider
    love.graphics.setColor(0.3, 0.3, 0.3, 1)
    love.graphics.rectangle("fill", pad, by + 48, sw - pad * 2, 1)

    -- Bottom Row: Spacious Step Chips
    local cx = pad
    local cy = by + 58
    for i, s in ipairs(CutsceneEditor.steps) do
        local label = string.format("%d. %s", i, tostring(s.type))
        local bw = math.max(76, love.graphics.getFont():getWidth(label) + 22)
        if cx + bw > sw - pad then break end
        if UI.Button("dc_step_" .. i, label, cx, cy, bw, 36, {
            skin = (CutsceneEditor.selectedIdx == i) and "btn_hover" or "btn_normal"
        }) then
            CutsceneEditor.selectedIdx = i
        end
        cx = cx + bw + 8
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function CutsceneEditor.mousepressed(x, y, button)
    if not CutsceneEditor.isActive or button ~= 1 then return false end
    local _, sh = love.graphics.getDimensions()
    if y >= sh - CutsceneEditor.barH then return true end

    local wx, wy = Camera:screenToWorld(x, y)
    for i, s in ipairs(CutsceneEditor.steps) do
        if s.type == "cam" and s.x and s.y then
            if (wx - s.x)^2 + (wy - s.y)^2 <= 144 then
                CutsceneEditor.selectedIdx = i
                CutsceneEditor.draggingIdx = i
                return true
            end
        end
    end

    table.insert(CutsceneEditor.steps, {
        type = "cam", x = math.floor(wx), y = math.floor(wy),
        zoom = 2, duration = 1.0, ease = "inOut",
    })
    CutsceneEditor.selectedIdx = #CutsceneEditor.steps
    return true
end

function CutsceneEditor.mousemoved(x, y)
    if not CutsceneEditor.isActive or not CutsceneEditor.draggingIdx then return end
    local s = CutsceneEditor.steps[CutsceneEditor.draggingIdx]
    if s and s.type == "cam" then
        local wx, wy = Camera:screenToWorld(x, y)
        s.x, s.y = math.floor(wx), math.floor(wy)
    end
end

function CutsceneEditor.mousereleased()
    CutsceneEditor.draggingIdx = nil
end

return CutsceneEditor
