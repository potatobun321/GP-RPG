-- main.lua
local Context   = require('engine.core.context')
local SceneGame = require("scenes.game")

local Factory = require('engine.core.factory')

function love.load()
    love.graphics.setDefaultFilter("nearest", "nearest")
    local success, f = pcall(love.graphics.newFont, "fonts/PressStart2P.ttf", 12)
    if success then love.graphics.setFont(f) end

    _G.Event = require('engine.core.event')  -- kept global: event bus used across all modules

    Factory.load()

    local pack = nil
    if love.filesystem.getInfo("content/pack.lua") then
        local ok, loaded = pcall(love.filesystem.load("content/pack.lua"))
        if ok and type(loaded) == "table" then
            pack = loaded
        end
    end
    Context.pack = pack

    if not pack or pack.preset ~= false then
        local PresetLoader = require('engine.core.preset_loader')
        PresetLoader.load((pack and pack.preset) or "CoreRPG_MVP")
    end

    local PluginLoader = require('engine.core.plugin_loader')
    PluginLoader.loadAll(pack and pack.plugins or nil)

    local AnimationManager = require('engine.core.animation')
    AnimationManager.verifyAll(Factory)

    local Audio = require('engine.core.audio')
    Audio.load()

    Context.scene = SceneGame
    _G.game       = SceneGame   -- console REPL alias only
    Context.scene:load()

    if pack and pack.enter then
        PluginLoader.enter(pack.enter)
    end
end

function love.quit()
    local s = Context.scene
    if s and s.world and not s.world._isIsolated and s.currentMapName
       and Context.editor and Context.editor.hasUnsavedEdits then
        s.world:saveMap(s.currentMapName)
    end
    return false
end

function love.update(dt)
    dt = math.min(dt, 0.033) -- Cap dt to 30fps equivalent to prevent teleporting/stuttering during lag spikes
    require('engine.core.audio').update(dt)
    local s = Context.scene
    if s and s.update then s:update(dt) end
end

function love.draw()
    local s = Context.scene
    if s and s.draw then s:draw() end
end

function love.keypressed(key)
    if key == "escape" then
        local Console = require('engine.core.console')
        if Console.isOpen then Console.toggle(); return end
        local MenuEditor = require('tools.menu_editor.editor')
        if MenuEditor.isActive then MenuEditor.isActive = false; return end
        local CutsceneEditor = require('tools.directors_cut.editor')
        if CutsceneEditor.isActive then CutsceneEditor.isActive = false; return end
        local MenuRuntime = require('engine.ui.menu_runtime')
        if MenuRuntime.isActive() then MenuRuntime.close(); return end
        local Editor = require('tools.editor.editor')
        if Editor.showPopup then Editor.showPopup = false; return end
        if Editor.isActive then Editor.toggle(); return end
        love.event.quit()
        return
    end
    if key == "f11" then
        love.window.setFullscreen(not love.window.getFullscreen(), "desktop")
        return
    end
    local s = Context.scene
    if s and s.keypressed then s:keypressed(key) end
end

function love.textinput(t)
    local s = Context.scene
    if s and s.textinput then s:textinput(t) end
end

function love.wheelmoved(x, y)
    local s = Context.scene
    if s and s.wheelmoved then s:wheelmoved(x, y) end
end

function love.mousepressed(x, y, button, istouch, presses)
    local s = Context.scene
    if s and s.mousepressed then s:mousepressed(x, y, button, istouch, presses) end
end

function love.mousemoved(x, y, dx, dy, istouch)
    local s = Context.scene
    if s and s.mousemoved then s:mousemoved(x, y, dx, dy, istouch) end
end

function love.mousereleased(x, y, button, istouch, presses)
    local s = Context.scene
    if s and s.mousereleased then s:mousereleased(x, y, button, istouch, presses) end
end

function love.filedropped(file)
    local s = Context.scene
    if s and s.filedropped then s:filedropped(file) end
end

function love.resize(w, h)
    local s = Context.scene
    if s and s.resize then s:resize(w, h) end
end
