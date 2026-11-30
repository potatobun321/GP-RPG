-- engine/core/plugin_loader.lua
-- Drop-in table-driven plugin and rule loader (mirrors content/tiles/ discovery).

local Context = require('engine.core.context')

local PluginLoader = {
    plugins = {},       -- id -> plugin table
    order = {},         -- deterministic load order of ids
    enabled = {},       -- id -> boolean
    activeMode = nil,   -- currently entered plugin id (if any)
    savedState = {},    -- saved camera/entity state before entering a plugin
    tokens = {},        -- tokenName -> tokenDef (with optional execute fn)
    commands = {},      -- pluginId -> { cmdName -> fn }
    systems = { pre_update = {}, update = {}, draw = {}, ui = {}, debug_world = {}, debug_hud = {} },
    _owners = { tokens = {}, composites = {}, tiles = {} },
}

local PLUGIN_DEFAULTS = {
    world = {
        isolated = false,
        exclusiveInput = false,
        hideDefaultEntities = false,
        cameraZoomLevel = nil,
        cameraUnbounded = false,
    }
}

local _cachedCtx = nil

function PluginLoader.get(id)
    return PluginLoader.plugins[id]
end

function PluginLoader.call(pluginId, cmdName, ...)
    local p = PluginLoader.plugins[pluginId]
    if not p then return false, "Unknown plugin: " .. tostring(pluginId) end
    if PluginLoader.enabled[pluginId] == false then
        return false, "Plugin disabled: " .. tostring(pluginId)
    end
    local fn = p.commands and p.commands[cmdName]
    if type(fn) ~= "function" then
        return false, "Unknown command '" .. tostring(cmdName) .. "' on plugin '" .. tostring(pluginId) .. "'"
    end
    return true, fn(...)
end

function PluginLoader.buildContext()
    if not _cachedCtx then
        local game = require('scenes.game')
        _cachedCtx = {
            world    = game and game.world or nil,
            registry = require('engine.ecs.registry'),
            camera   = require('engine.core.camera'),
            flags    = require('engine.state.flag_manager'),
            events   = _G.Event,
            console  = require('engine.core.console'),
            audio    = require('engine.core.audio'),
            plugins  = PluginLoader.plugins,
            call     = PluginLoader.call,
            game     = game,
            Context  = Context,
        }
    else
        _cachedCtx.world   = _cachedCtx.game and _cachedCtx.game.world or nil
        _cachedCtx.events  = _G.Event
        _cachedCtx.plugins = PluginLoader.plugins
    end
    return _cachedCtx
end

local function applyDefaults(plugin)
    plugin.world = plugin.world or {}
    for k, v in pairs(PLUGIN_DEFAULTS.world) do
        if plugin.world[k] == nil then
            plugin.world[k] = v
        end
    end
end

local function registerPlugin(plugin)
    if type(plugin) ~= "table" or not plugin.id then
        return false, "Plugin must return a table with an 'id' field."
    end

    applyDefaults(plugin)

    local id = plugin.id
    PluginLoader.plugins[id] = plugin
    PluginLoader.enabled[id] = (plugin.enabledByDefault ~= false)

    local alreadyInOrder = false
    for _, existingId in ipairs(PluginLoader.order) do
        if existingId == id then
            alreadyInOrder = true
            break
        end
    end
    if not alreadyInOrder then
        table.insert(PluginLoader.order, id)
    end

    local function warnCollision(kind, key, ownerId)
        local prev = PluginLoader._owners[kind] and PluginLoader._owners[kind][key]
        if prev and prev ~= ownerId then
            print(string.format("PluginLoader warning: %s '%s' from '%s' overwrites '%s'", kind, tostring(key), tostring(ownerId), tostring(prev)))
        end
        if PluginLoader._owners[kind] then
            PluginLoader._owners[kind][key] = ownerId
        end
    end

    -- Register tokens into PluginLoader + active PresetLoader
    local PresetLoader = require('engine.core.preset_loader')
    if plugin.tokens then
        for tName, tDef in pairs(plugin.tokens) do
            warnCollision("tokens", tName, id)
            PluginLoader.tokens[tName] = tDef
            if PresetLoader.activePreset and PresetLoader.activePreset.Tokens then
                PresetLoader.activePreset.Tokens[tName] = tDef
            end
        end
    end

    -- Register composites into active PresetLoader
    if plugin.composites then
        for cName, cDef in pairs(plugin.composites) do
            warnCollision("composites", cName, id)
            PresetLoader.activeComposites[cName] = cDef
        end
    end

    -- Register plugin-provided tiles into Factory
    if plugin.tiles then
        local Factory = require('engine.core.factory')
        for tId, tDef in pairs(plugin.tiles) do
            if type(tDef) == "table" then
                if not tDef.id and type(tId) == "string" then
                    tDef.id = tId
                end
                warnCollision("tiles", tDef.id, id)
                Factory.registerTile(tDef)
            end
        end
    end

    -- Validate plugin composites against combined token pool
    if plugin.composites then
        local Validator = require('engine.core.validator')
        local pool = {}
        if PresetLoader.activePreset and PresetLoader.activePreset.Tokens then
            for k, v in pairs(PresetLoader.activePreset.Tokens) do pool[k] = v end
        end
        for k, v in pairs(PluginLoader.tokens) do pool[k] = v end
        local ok, err = Validator.validatePlugin(plugin, pool)
        if not ok then
            print("PluginLoader validation warning: " .. tostring(err))
        end
    end

    -- Register console commands
    if plugin.commands then
        PluginLoader.commands[id] = plugin.commands
    end

    -- Register plugin ECS/UI systems by phase & priority
    if plugin.systems then
        for _, sys in ipairs(plugin.systems) do
            if type(sys) == "table" and type(sys.fn) == "function" then
                local phase = sys.phase or "update"
                if PluginLoader.systems[phase] then
                    table.insert(PluginLoader.systems[phase], {
                        pluginId = id,
                        priority = sys.priority or 50,
                        order    = #PluginLoader.systems[phase] + 1,
                        fn       = sys.fn,
                    })
                    table.sort(PluginLoader.systems[phase], function(a, b)
                        if a.priority ~= b.priority then return a.priority < b.priority end
                        return a.order < b.order
                    end)
                end
            end
        end
    end

    return true
end

function PluginLoader.loadAll(filterList)
    PluginLoader.plugins = {}
    PluginLoader.order = {}
    PluginLoader.enabled = {}
    PluginLoader.tokens = {}
    PluginLoader.commands = {}
    PluginLoader.systems = { pre_update = {}, update = {}, draw = {}, ui = {}, debug_world = {}, debug_hud = {} }
    PluginLoader._owners = { tokens = {}, composites = {}, tiles = {} }

    local allowed = nil
    if type(filterList) == "table" then
        allowed = {}
        for _, pid in ipairs(filterList) do allowed[pid] = true end
    end

    local dir = "content/plugins"
    local info = love.filesystem.getInfo(dir)
    if not info or info.type ~= "directory" then
        return
    end

    local items = love.filesystem.getDirectoryItems(dir)
    table.sort(items)

    local discovered = {}
    for _, item in ipairs(items) do
        local fullPath = dir .. "/" .. item
        local itemInfo = love.filesystem.getInfo(fullPath)
        local chunk, err

        if itemInfo and itemInfo.type == "file" and item:sub(-4) == ".lua" then
            chunk, err = love.filesystem.load(fullPath)
        elseif itemInfo and itemInfo.type == "directory" then
            local initPath = fullPath .. "/init.lua"
            if love.filesystem.getInfo(initPath) then
                chunk, err = love.filesystem.load(initPath)
            end
        end

        if chunk then
            local ok, plugin = pcall(chunk)
            if ok and type(plugin) == "table" and plugin.id then
                if not allowed or allowed[plugin.id] then
                    discovered[plugin.id] = plugin
                end
            else
                print("PluginLoader error in " .. fullPath .. ": " .. tostring(plugin))
            end
        elseif err then
            print("PluginLoader load error in " .. fullPath .. ": " .. tostring(err))
        end
    end

    local ids = {}
    for id in pairs(discovered) do table.insert(ids, id) end
    table.sort(ids)

    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(ids) do
        local plugin = discovered[id]
        local depsOk = true
        if plugin.requires then
            for _, reqId in ipairs(plugin.requires) do
                if not discovered[reqId] then
                    local PresetLoader = require('engine.core.preset_loader')
                    if PresetLoader.activePresetName ~= reqId then
                        print("PluginLoader: skipping '" .. id .. "', missing dependency '" .. reqId .. "'")
                        depsOk = false
                        break
                    end
                end
            end
        end

        if depsOk then
            local ok, msg = registerPlugin(plugin)
            if ok and plugin.onLoad then
                plugin.onLoad(ctx)
            elseif not ok then
                print("PluginLoader: " .. tostring(msg))
            end
        end
    end
end

function PluginLoader.enter(id)
    local plugin = PluginLoader.plugins[id]
    if not plugin then return false, "Unknown plugin: " .. tostring(id) end

    if PluginLoader.activeMode then
        PluginLoader.exit(PluginLoader.activeMode)
    end

    local ctx = PluginLoader.buildContext()
    PluginLoader.activeMode = id
    PluginLoader.savedState = {
        zoomLevel = ctx.camera.getZoom(),
        hidDefaults = false,
        prevWorld = nil,
        prevBounds = ctx.camera.customBounds,
    }

    if plugin.world.isolated and ctx.game then
        local Tilemap = require('engine.world.tilemap')
        local tileSize = (ctx.game.world and ctx.game.world.tileSize) or 32
        local isolatedWorld = Tilemap.new(31, 31, tileSize)
        isolatedWorld._isIsolated = true
        PluginLoader.savedState.prevWorld = ctx.game.world
        ctx.game.world = isolatedWorld
        ctx.world = isolatedWorld
        ctx.camera.customBounds = nil
        Context.mapDirty = true
    end

    if plugin.world.hideDefaultEntities and ctx.game and ctx.game.clearDefaultEntities then
        ctx.game:clearDefaultEntities()
        PluginLoader.savedState.hidDefaults = true
    end

    if plugin.world.cameraZoomLevel ~= nil then
        ctx.camera.setZoom(plugin.world.cameraZoomLevel, true)
    end
    if plugin.world.cameraUnbounded then
        ctx.camera.setUnbounded(true)
    end

    if plugin.onEnter then
        plugin.onEnter(ctx)
    end
    return true
end

function PluginLoader.exit(id)
    local targetId = id or PluginLoader.activeMode
    if not targetId then return end
    local plugin = PluginLoader.plugins[targetId]
    local ctx = PluginLoader.buildContext()

    if plugin and plugin.onExit then
        plugin.onExit(ctx)
    end

    if PluginLoader.savedState.prevWorld and ctx.game then
        ctx.game.world = PluginLoader.savedState.prevWorld
        ctx.camera.customBounds = PluginLoader.savedState.prevBounds
        Context.mapDirty = true
    end

    ctx.camera.clearTarget()
    ctx.camera.clearFit()
    ctx.camera.setUnbounded(false)
    if PluginLoader.savedState.zoomLevel ~= nil then
        ctx.camera.setZoom(PluginLoader.savedState.zoomLevel, true)
    end
    if PluginLoader.savedState.hidDefaults and ctx.game and ctx.game.spawnDefaultEntities then
        ctx.game:spawnDefaultEntities()
    end

    PluginLoader.activeMode = nil
    PluginLoader.savedState = {}
end

function PluginLoader.enable(id)
    if not PluginLoader.plugins[id] then return false, "Unknown plugin: " .. tostring(id) end
    PluginLoader.enabled[id] = true
    return true
end

function PluginLoader.disable(id)
    if not PluginLoader.plugins[id] then return false, "Unknown plugin: " .. tostring(id) end
    PluginLoader.enabled[id] = false
    return true
end

function PluginLoader.runSystems(phase, ...)
    local list = PluginLoader.systems[phase]
    if not list or #list == 0 then return end
    local ctx = PluginLoader.buildContext()
    for _, entry in ipairs(list) do
        if PluginLoader.enabled[entry.pluginId] then
            if phase == "update" or phase == "pre_update" then
                local dt = ...
                entry.fn(dt, ctx)
            else
                entry.fn(ctx)
            end
        end
    end
end

function PluginLoader.update(dt)
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onUpdate then
            plugin.onUpdate(dt, ctx)
        end
    end
end

function PluginLoader.notifyMapChange(mapName)
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onMapChange then
            plugin.onMapChange(mapName, ctx)
        end
    end
end

function PluginLoader.draw()
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onDraw then
            plugin.onDraw(ctx)
        end
    end
end

function PluginLoader.keypressed(key)
    local ctx = PluginLoader.buildContext()
    local ordered = {}
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onKeypressed then
            table.insert(ordered, plugin)
        end
    end
    table.sort(ordered, function(a, b)
        return (a.keyPriority or 50) < (b.keyPriority or 50)
    end)
    for _, plugin in ipairs(ordered) do
        if plugin.onKeypressed(key, ctx) then
            return true
        end
    end
    return false
end

function PluginLoader.mousepressed(x, y, button, istouch, presses)
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onMousepressed then
            if plugin.onMousepressed(x, y, button, ctx, istouch, presses) then
                return true
            end
        end
    end
    return false
end

function PluginLoader.mousereleased(x, y, button, istouch, presses)
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onMousereleased then
            if plugin.onMousereleased(x, y, button, ctx, istouch, presses) then
                return true
            end
        end
    end
    return false
end

function PluginLoader.mousemoved(x, y, dx, dy, istouch)
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onMousemoved then
            plugin.onMousemoved(x, y, dx, dy, ctx, istouch)
        end
    end
end

function PluginLoader.wheelmoved(x, y)
    local ctx = PluginLoader.buildContext()
    for _, id in ipairs(PluginLoader.order) do
        local plugin = PluginLoader.plugins[id]
        if PluginLoader.enabled[id] and plugin and plugin.onWheelmoved then
            if plugin.onWheelmoved(x, y, ctx) then
                return true
            end
        end
    end
    return false
end

function PluginLoader.hasExclusiveInput()
    if not PluginLoader.activeMode then return false end
    local p = PluginLoader.plugins[PluginLoader.activeMode]
    return p and p.world and p.world.exclusiveInput == true
end

return PluginLoader
