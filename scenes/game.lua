-- scenes/game.lua
local Context      = require('engine.core.context')
local Tilemap      = require('engine.world.tilemap')
local Camera       = require('engine.core.camera')
local Console      = require('engine.core.console')
local Registry     = require('engine.ecs.registry')
local Factory      = require('engine.core.factory')
local Systems      = require('engine.ecs.systems')
local Theme        = require('engine.core.theme')
local Components   = require('engine.ecs.components')
local Editor       = require('tools.editor.editor')
local StoryManager = require('engine.narrative.story_manager')
local PluginLoader = require('engine.core.plugin_loader')
local LayerStack     = require('engine.core.layer_stack')
local DebugOverlay   = require('engine.core.debug_overlay')
local Input          = require('engine.core.input')
local MenuRuntime    = require('engine.ui.menu_runtime')
local MenuEditor     = require('tools.menu_editor.editor')
local CutsceneEditor = require('tools.directors_cut.editor')

local Game = {}

function Game:spawnDefaultEntities()
    if self.playerId and Registry.entities[self.playerId] then return end

    local pCfg = (Context.pack and type(Context.pack.player) == "table") and Context.pack.player or {}
    if not Context.pack or Context.pack.player ~= false then
        self.playerId = Factory.createCharacterEntity(pCfg.x or 0, pCfg.y or 0, pCfg.character or "player")
        local pTrans = Registry.get(self.playerId, "Transform")
        if pTrans and pCfg.z then pTrans.z = pCfg.z end
        Registry.add(self.playerId, "PlayerInput", Components.PlayerInput())
    end

    -- Optional fallback NPC only if explicitly enabled in pack.lua and map has no entities
    local npcCfg = Context.pack and Context.pack.fallbackNpc
    if npcCfg and (not self.world.entities or #self.world.entities == 0) then
        local nx = (type(npcCfg) == "table" and npcCfg.x) or -64
        local ny = (type(npcCfg) == "table" and npcCfg.y) or -32
        local nChar = (type(npcCfg) == "table" and npcCfg.character) or "player"
        local nComp = (type(npcCfg) == "table" and npcCfg.composite) or "InteractiveNPC"
        self.npcId = Factory.createCharacterEntity(nx, ny, nChar)
        Factory.applyComposite(self.npcId, nComp)
        local npcTrans = Registry.get(self.npcId, "Transform")
        if npcTrans then
            npcTrans.x = nx
            npcTrans.y = ny
        end
    end

    local pTrans = self.playerId and Registry.get(self.playerId, "Transform")
    if pTrans then
        Context.lastTeleportTile = {
            x = math.floor((pTrans.x + pTrans.w / 2) / self.world.tileSize),
            y = math.floor((pTrans.y + pTrans.h / 2) / self.world.tileSize)
        }
    end
end

function Game:clearDefaultEntities()
    if self.playerId then
        Registry.remove(self.playerId)
        self.playerId = nil
    end
    if self.npcId then
        Registry.remove(self.npcId)
        self.npcId = nil
    end
end

function Game:buildLayers()
    self.layers = LayerStack.new()

    -- 1. Developer Console (top modal)
    self.layers:push({
        blocksUpdate = function() return Console.isOpen end,
        blocksInput  = function() return Console.isOpen end,
        update       = function(dt) Console.update(dt) end,
        draw         = function() Console.draw() end,
        textinput    = function(t) if Console.isOpen then Console.textinput(t); return true end end,
        wheelmoved   = function(x, y) if Console.isOpen then Console.wheelmoved(x, y); return true end end,
        keypressed   = function(key)
            if key == "`" or key == "~" or key == "f1" then
                Console.toggle()
                return true
            end
            if Console.isOpen then
                Console.keypressed(key, self)
                return true
            end
            if DebugOverlay.keypressed(key, self) then
                return true
            end
        end,
        mousepressed = function(x, y, btn)
            if not Console.isOpen then
                return DebugOverlay.mousepressed(x, y, btn, self)
            end
        end,
    })

    -- 2a. Menu Editor & Cutscene Editor (modal tools)
    self.layers:push({
        blocksUpdate  = function() return MenuEditor.isActive end,
        blocksInput   = function() return MenuEditor.isActive or CutsceneEditor.isActive end,
        update        = function(dt)
            MenuEditor.update(dt)
            CutsceneEditor.update(dt)
        end,
        draw          = function()
            MenuEditor.draw()
            CutsceneEditor.draw()
        end,
        mousepressed  = function(x, y, btn)
            if MenuEditor.isActive then return MenuEditor.mousepressed(x, y, btn) end
            if CutsceneEditor.isActive then return CutsceneEditor.mousepressed(x, y, btn) end
        end,
        mousemoved    = function(x, y)
            MenuEditor.mousemoved(x, y)
            CutsceneEditor.mousemoved(x, y)
        end,
        mousereleased = function()
            MenuEditor.mousereleased()
            CutsceneEditor.mousereleased()
        end,
    })

    -- 2b. Data-Driven Game Menu Runtime
    self.layers:push({
        blocksUpdate = function() return MenuRuntime.isActive() end,
        blocksInput  = function() return MenuRuntime.isActive() end,
        draw         = function() MenuRuntime.draw() end,
        keypressed   = function(key) return MenuRuntime.keypressed(key, self) end,
        mousepressed = function(x, y, btn) return MenuRuntime.mousepressed(x, y, btn, self) end,
    })

    -- 2. In-Game Map Editor
    self.layers:push({
        update        = function(dt) Editor.update(dt, self.world) end,
        draw          = function() Editor.draw(self.world) end,
        wheelmoved    = function(x, y) if Editor.isActive then Editor.wheelmoved(x, y); return true end end,
        mousepressed  = function(x, y, btn, istouch, presses)
            return Editor.mousepressed(x, y, btn, istouch, presses, self.world)
        end,
        mousereleased = function(x, y, btn, istouch, presses)
            if Editor.isActive then Editor.mousereleased(x, y, btn, istouch, presses) end
        end,
        mousemoved    = function(x, y, dx, dy, istouch)
            if Editor.isActive then Editor.mousemoved(x, y, dx, dy, istouch) end
        end,
    })

    -- 3. LoveInk Story / Dialogue
    self.layers:push({
        blocksUpdate = function() return StoryManager.isActive() end,
        blocksInput  = function() return StoryManager.isActive() end,
        update       = function(dt)
            StoryManager.update(dt)
            if StoryManager.isActive() then Systems.AnimationSystem(dt) end
        end,
        draw         = function() StoryManager.draw() end,
        keypressed   = function(key)
            if StoryManager.isActive() then StoryManager.keypressed(key); return true end
        end,
        mousepressed = function(x, y, btn)
            if StoryManager.isActive() then StoryManager.mousepressed(x, y, btn); return true end
        end,
    })

    -- 4. Active Plugins
    self.layers:push({
        blocksInput   = function() return PluginLoader.hasExclusiveInput() end,
        update        = function(dt)
            local effDt = DebugOverlay.filterDt(dt)
            if effDt > 0 then PluginLoader.update(effDt) end
        end,
        draw          = function() PluginLoader.draw() end,
        keypressed    = function(key) return PluginLoader.keypressed(key) end,
        mousepressed  = function(x, y, btn, istouch, presses) return PluginLoader.mousepressed(x, y, btn, istouch, presses) end,
        mousereleased = function(x, y, btn, istouch, presses) return PluginLoader.mousereleased(x, y, btn, istouch, presses) end,
        mousemoved    = function(x, y, dx, dy, istouch) PluginLoader.mousemoved(x, y, dx, dy, istouch) end,
        wheelmoved    = function(x, y) return PluginLoader.wheelmoved(x, y) end,
    })

    -- 5. Core Gameplay & ECS (bottom layer)
    self.layers:push({
        update = function(dt)
            local effDt = DebugOverlay.filterDt(dt)
            if effDt > 0 then
                PluginLoader.runSystems("pre_update", effDt)
                Systems.MovementSystem(effDt, self.world)
                Systems.AnimationControllerSystem()
                Systems.AnimationSystem(effDt)
                Systems.HoverSystem(effDt)
                Systems.TokenSystem(effDt)
                PluginLoader.runSystems("update", effDt)
                if self.world and self.world.update then self.world:update(effDt) end
            end

            local trans = self.playerId and Registry.get(self.playerId, "Transform") or nil
            local tx = Camera.x
            local ty = Camera.y
            if trans then
                Camera.setTempZoom(Input.isActionDown("temp_zoom"))
                tx = trans.x + trans.w / 2
                ty = trans.y + trans.h / 2
            end
            Camera:update(dt, tx, ty, self.world)
        end,
        draw = function()
            PluginLoader.runSystems("ui")
        end,
        keypressed = function(key)
            if Input.matchesKey("free_cam", key) then
                Camera.isFreeCam = not Camera.isFreeCam
                Console.log("Free Camera: " .. tostring(Camera.isFreeCam), {0.5, 1, 0.5})
                return true
            end
        end,
        mousepressed = function(x, y, button)
            if button == 1 then
                local wx, wy = Camera:screenToWorld(x, y)
                Systems.ClickInteractionSystem(wx, wy)
                return true
            end
        end,
    })
end

function Game:load()
    Registry.clear()
    StoryManager.init()

    self.currentMapName = (Context.pack and Context.pack.startMap) or "map1"
    self.world = Tilemap.new(31, 31, 32)
    self.world:loadMap(self.currentMapName)
    if self.world.mapZoomLevel then
        Camera.profiles.gameplay.zoomLevel = self.world.mapZoomLevel
        Camera.profiles.gameplay.targetZoomLevel = self.world.mapZoomLevel
    end
    Camera.customBounds = self.world.customBounds

    if not self._mapEventRegistered then
        self._mapEventRegistered = true
        Event.on("change_map", function(targetMap, targetX, targetY)
            if Editor and Editor.hasUnsavedEdits then
                self.world:saveMap(self.currentMapName)
            end
            self.currentMapName = targetMap
            self.world:loadMap(self.currentMapName)

            if self.world.mapZoomLevel then
                Camera.profiles.gameplay.zoomLevel = self.world.mapZoomLevel
                Camera.profiles.gameplay.targetZoomLevel = self.world.mapZoomLevel
            end
            Camera.customBounds = self.world.customBounds

            if self.playerId then
                local trans = Registry.get(self.playerId, "Transform")
                if trans then
                    trans.x = (targetX or 0) * self.world.tileSize
                    trans.y = (targetY or 0) * self.world.tileSize
                    local ts = self.world.tileSize or 32
                    local destTile = self.world.getEffectiveTileAtPixel
                        and self.world:getEffectiveTileAtPixel((targetX or 0) * ts + ts * 0.5, (targetY or 0) * ts + ts * 0.5, 0)
                        or (self.world.getTileData and self.world:getTileData(targetX or 0, targetY or 0))
                    trans.z = (destTile and destTile.flags and destTile.flags.z) or 0
                end
            end
            if PluginLoader.notifyMapChange then
                PluginLoader.notifyMapChange(self.currentMapName)
            end
            Context.lastTeleportTile = {x = targetX or 0, y = targetY or 0}
            Context.transitioning    = false
        end)
    end

    self:spawnDefaultEntities()
    self:buildLayers()
    Console.setupGlobals(self)

    Console.log("Engine Loaded in Minimalist Object ECS Mode.")
    Console.log("Current Theme: " .. Theme.current)
end

function Game:update(dt)
    self.layers:update(dt)
    DebugOverlay.endUpdate()
end

function Game:draw()
    Camera:attach()
    local layerAlphas = Editor.isActive and Editor.getLayerAlphas and Editor.getLayerAlphas() or nil
    self.world:draw(1, 3, layerAlphas)
    Systems.RenderSystem()
    PluginLoader.runSystems("draw")
    self.world:draw(4, 4, layerAlphas)
    CutsceneEditor.drawWorld()
    DebugOverlay.drawWorld(self.world)
    Camera:detach()

    self.layers:draw()
    DebugOverlay.drawHUD(self)
end

function Game:textinput(t)
    self.layers:dispatch("textinput", t)
end

function Game:wheelmoved(x, y)
    self.layers:dispatch("wheelmoved", x, y)
end

function Game:keypressed(key)
    self.layers:dispatch("keypressed", key)
end

function Game:mousepressed(x, y, button, istouch, presses)
    self.layers:dispatch("mousepressed", x, y, button, istouch, presses)
end

function Game:mousereleased(x, y, button, istouch, presses)
    self.layers:dispatch("mousereleased", x, y, button, istouch, presses)
end

function Game:mousemoved(x, y, dx, dy, istouch)
    self.layers:dispatch("mousemoved", x, y, dx, dy, istouch)
end

function Game:resize(w, h)
    StoryManager.resize(w, h)
end

return Game
