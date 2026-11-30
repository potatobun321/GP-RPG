-- ecs/systems.lua
local Registry = require('engine.ecs.registry')
local Theme    = require('engine.core.theme')

local _Camera, _PluginLoader
local function getCamera()       if not _Camera       then _Camera       = require('engine.core.camera') end; return _Camera end
local function getPluginLoader() if not _PluginLoader then _PluginLoader = require('engine.core.plugin_loader') end; return _PluginLoader end

local SYS_QUERIES = {
    Movement    = { sig = "Transform|Velocity", req = {"Transform", "Velocity"} },
    Animation   = { sig = "Animator", req = {"Animator"} },
    AnimControl = { sig = "Animator|Velocity", req = {"Animator", "Velocity"} },
    Render      = { sig = "Transform|Renderable", req = {"Transform", "Renderable"} },
}

local Systems = {}

local SpatialHash = {}
local SpatialCache = {}
local CELL_SIZE = 64
local _currentIds = {}
local _checkedIds = {}
local ENTITY_Z_TOLERANCE = 16

local function addToHash(id, minC, maxC, minR, maxR)
    for r = minR, maxR do
        local row = SpatialHash[r]
        if not row then row = {}; SpatialHash[r] = row end
        for c = minC, maxC do
            local cell = row[c]
            if not cell then cell = {}; row[c] = cell end
            cell[id] = true
        end
    end
end

local function removeFromHash(id, minC, maxC, minR, maxR)
    for r = minR, maxR do
        local row = SpatialHash[r]
        if row then
            for c = minC, maxC do
                local cell = row[c]
                if cell then cell[id] = nil end
            end
        end
    end
end

local function updateSpatialHash()
    local colliders = Registry.queryCached("Transform|Collider", {"Transform", "Collider"})
    for k in pairs(_currentIds) do _currentIds[k] = nil end
    
    for _, cid in ipairs(colliders) do
        _currentIds[cid] = true
        local ct = Registry.get(cid, "Transform")
        local cc = Registry.get(cid, "Collider")
        local cx = ct.x + (cc.ox or 0)
        local cy = ct.y + (cc.oy or 0)
        
        local minCol = math.floor(cx / CELL_SIZE)
        local maxCol = math.floor((cx + cc.w) / CELL_SIZE)
        local minRow = math.floor(cy / CELL_SIZE)
        local maxRow = math.floor((cy + cc.h) / CELL_SIZE)
        
        local cache = SpatialCache[cid]
        if not cache then
            SpatialCache[cid] = {minCol, maxCol, minRow, maxRow}
            addToHash(cid, minCol, maxCol, minRow, maxRow)
        elseif cache[1] ~= minCol or cache[2] ~= maxCol or cache[3] ~= minRow or cache[4] ~= maxRow then
            removeFromHash(cid, cache[1], cache[2], cache[3], cache[4])
            cache[1], cache[2], cache[3], cache[4] = minCol, maxCol, minRow, maxRow
            addToHash(cid, minCol, maxCol, minRow, maxRow)
        end
    end
    
    for cid, cache in pairs(SpatialCache) do
        if not _currentIds[cid] then
            removeFromHash(cid, cache[1], cache[2], cache[3], cache[4])
            SpatialCache[cid] = nil
        end
    end
end

local function checkEntityCollision(id, nx, ny, w, h, entityZ)
    local ez = entityZ or 0
    local minCol = math.floor(nx / CELL_SIZE)
    local maxCol = math.floor((nx + w) / CELL_SIZE)
    local minRow = math.floor(ny / CELL_SIZE)
    local maxRow = math.floor((ny + h) / CELL_SIZE)
    
    for k in pairs(_checkedIds) do _checkedIds[k] = nil end
    
    for r = minRow, maxRow do
        if SpatialHash[r] then
            for c = minCol, maxCol do
                local cell = SpatialHash[r][c]
                if cell then
                    for cid in pairs(cell) do
                        if cid ~= id and not _checkedIds[cid] then
                            _checkedIds[cid] = true
                            local ct = Registry.get(cid, "Transform")
                            local cc = Registry.get(cid, "Collider")
                            if math.abs((ct.z or 0) - ez) < ENTITY_Z_TOLERANCE then
                                local cx = ct.x + (cc.ox or 0)
                                local cy = ct.y + (cc.oy or 0)
                                if nx < cx + cc.w and nx + w > cx and
                                   ny < cy + cc.h and ny + h > cy then
                                    return true
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

function Systems.MovementSystem(dt, world)
    updateSpatialHash()
    local entities = Registry.queryCached(SYS_QUERIES.Movement.sig, SYS_QUERIES.Movement.req)
    for _, id in ipairs(entities) do
        local trans = Registry.get(id, "Transform")
        local vel   = Registry.get(id, "Velocity")

        local cx = trans.x + trans.w/2
        local cy = trans.y + trans.h/2
        local gx = math.floor(cx / world.tileSize)
        local gy = math.floor(cy / world.tileSize)

        local tileData = world.getEffectiveTileAtPixel
            and world:getEffectiveTileAtPixel(cx, cy, trans.z or 0)
            or  world:getTileData(gx, gy)
        local speedMod = 1.0
        if tileData and tileData.flags and tileData.flags.speedMod then
            speedMod = tileData.flags.speedMod
        end

        vel.currentSpeed = vel.baseSpeed * speedMod

        local targetX = trans.x + vel.dx * vel.currentSpeed * dt
        local targetY = trans.y + vel.dy * vel.currentSpeed * dt

        local collW, collH, collOx, collOy = trans.w, trans.h, 0, 0
        local coll = Registry.get(id, "Collider")
        if coll then
            collW, collH = coll.w, coll.h
            collOx, collOy = coll.ox or 0, coll.oy or 0
        end

        -- Sub-stepping to prevent tunneling
        local dist = math.sqrt((targetX - trans.x)^2 + (targetY - trans.y)^2)
        local maxStep = math.min(collW, collH) / 2
        local steps = math.ceil(dist / maxStep)
        if steps == 0 then steps = 1 end
        
        local stepX = (targetX - trans.x) / steps
        local stepY = (targetY - trans.y) / steps
        
        local ez = trans.z or 0
        for i = 1, steps do
            local nextX = trans.x + stepX
            local nextY = trans.y + stepY
            
            if not world:isSolidPixel(nextX + collOx, trans.y + collOy, collW, collH, ez)
               and not checkEntityCollision(id, nextX + collOx, trans.y + collOy, collW, collH, ez) then
                trans.x = nextX
            else
                stepX = 0
            end
            
            if not world:isSolidPixel(trans.x + collOx, nextY + collOy, collW, collH, ez)
               and not checkEntityCollision(id, trans.x + collOx, nextY + collOy, collW, collH, ez) then
                trans.y = nextY
            else
                stepY = 0
            end
            
            if stepX == 0 and stepY == 0 then break end
        end
    end
end

function Systems.AnimationSystem(dt)
    local entities = Registry.queryCached(SYS_QUERIES.Animation.sig, SYS_QUERIES.Animation.req)
    for _, id in ipairs(entities) do
        local anim = Registry.get(id, "Animator")
        if anim.current and anim.animations[anim.current] then
            anim.animations[anim.current]:update(dt)
        end
    end
end

-- Resolve an animation key using the fallback chain.
local function resolveAnim(animations, a, b, c, d, e, f)
    if a and animations[a] then return a end
    if b and animations[b] then return b end
    if c and animations[c] then return c end
    if d and animations[d] then return d end
    if e and animations[e] then return e end
    if f and animations[f] then return f end
    return nil
end

local AnimKeyCache = {}
local function getAnimKey(action, facing)
    if not AnimKeyCache[action] then AnimKeyCache[action] = {} end
    if not AnimKeyCache[action][facing] then
        AnimKeyCache[action][facing] = action .. "_" .. facing
    end
    return AnimKeyCache[action][facing]
end

function Systems.AnimationControllerSystem()
    local entities = Registry.queryCached(SYS_QUERIES.AnimControl.sig, SYS_QUERIES.AnimControl.req)
    for _, id in ipairs(entities) do
        local anim   = Registry.get(id, "Animator")
        local vel    = Registry.get(id, "Velocity")
        local state  = Registry.get(id, "State")
        local action = state and state.current or "idle"
        local f      = vel.facing or "down"
        local moving = (vel.dx ~= 0 or vel.dy ~= 0)

        local target
        if action ~= "idle" then
            target = resolveAnim(anim.animations, getAnimKey(action, f), action, "default")
        elseif moving then
            target = resolveAnim(anim.animations, getAnimKey("walk", f), "walk", "default")
        else
            target = resolveAnim(anim.animations, getAnimKey("idle", f), "idle", getAnimKey("walk", f), "walk", "default")
        end

        if target and target ~= anim.current then
            anim.current = target
            anim.animations[target]:gotoFrame(1)
        end
    end
end

local DEFAULT_COLOR = {1, 1, 1}

local _renderOrder = {}
local function sortByDepth(a, b)
    local ta = Registry.get(a, "Transform")
    local tb = Registry.get(b, "Transform")
    local za = ta.z or 0
    local zb = tb.z or 0
    if za ~= zb then return za < zb end
    return (ta.y + ta.h) < (tb.y + tb.h)
end

function Systems.RenderSystem()
    local entities = Registry.queryCached(SYS_QUERIES.Render.sig, SYS_QUERIES.Render.req)
    local colors   = Theme.get()
    local cam      = getCamera()
    local s        = (cam and cam.scale and cam.scale > 0) and cam.scale or 1

    for i = 1, #entities do _renderOrder[i] = entities[i] end
    for i = #entities + 1, #_renderOrder do _renderOrder[i] = nil end
    table.sort(_renderOrder, sortByDepth)

    -- Draw characters sorted by (z, y + h)
    for _, id in ipairs(_renderOrder) do
        local r = Registry.get(id, "Renderable")
        if r.type == "character" then
            local t     = Registry.get(id, "Transform")
            local anim  = Registry.get(id, "Animator")
            local c     = colors[r.colorKey] or DEFAULT_COLOR
            local z     = t.z or 0
            local drawX = math.floor(t.x * s + 0.5) / s
            local drawY = math.floor((t.y - z) * s + 0.5) / s

            if z > 0 then
                local shadowScale = math.max(0.35, 1 - z / 128)
                local shadowAlpha = math.max(0.15, 0.45 - z / 256)
                love.graphics.setColor(0, 0, 0, shadowAlpha)
                love.graphics.ellipse("fill", drawX + t.w * 0.5, math.floor((t.y + t.h - 2) * s + 0.5) / s, (t.w * 0.4) * shadowScale, (t.h * 0.18) * shadowScale)
            end

            if anim and anim.current and anim.animations[anim.current] and r.texture then
                if not r.scaleX or not r.scaleY then
                    local w, h = anim.animations[anim.current]:getDimensions()
                    r.scaleX = t.w / w
                    r.scaleY = t.h / h
                end
                love.graphics.setColor(1, 1, 1, 1)
                anim.animations[anim.current]:draw(r.texture, drawX, drawY, 0, r.scaleX, r.scaleY)
            elseif r.texture then
                if not r.scaleX or not r.scaleY then
                    r.scaleX = t.w / r.texture:getWidth()
                    r.scaleY = t.h / r.texture:getHeight()
                end
                love.graphics.setColor(1, 1, 1, 1)
                love.graphics.draw(r.texture, drawX, drawY, 0, r.scaleX, r.scaleY)
            else
                love.graphics.setColor(c)
                love.graphics.rectangle("fill", drawX, drawY, t.w, t.h)
            end
        end
    end
end

function Systems.HoverSystem(dt)
    local mx, my = love.mouse.getPosition()
    local wx, wy = getCamera():screenToWorld(mx, my)

    local entities = Registry.queryCached("Transform|Flags", {"Transform", "Flags"})
    for _, id in ipairs(entities) do
        local flags = Registry.get(id, "Flags")
        if flags.is_hoverable then
            local t = Registry.get(id, "Transform")
            local isHovered = wx >= t.x and wx <= t.x + t.w and wy >= t.y and wy <= t.y + t.h
            
            if isHovered then
                if not flags.is_hovered then
                    flags.is_hovered = true
                    local q = Registry.get(id, "TokenQueue")
                    if q then table.insert(q, "TriggerOnHoverEnter") end
                end
            else
                if flags.is_hovered then
                    flags.is_hovered = false
                    local q = Registry.get(id, "TokenQueue")
                    if q then table.insert(q, "TriggerOnHoverExit") end
                end
            end
        end
    end
end

local _PresetLoader
local function getPresetLoader() if not _PresetLoader then _PresetLoader = require('engine.core.preset_loader') end; return _PresetLoader end

local function resolveTokenDef(name)
    local PluginLoader = getPluginLoader()
    if PluginLoader.tokens and PluginLoader.tokens[name] then
        return PluginLoader.tokens[name]
    end
    local PresetLoader = getPresetLoader()
    if PresetLoader.activePreset and PresetLoader.activePreset.Tokens then
        return PresetLoader.activePreset.Tokens[name]
    end
    return nil
end

local function parseTokenEntry(entry)
    if type(entry) == "table" then
        local name = entry.token or entry[1]
        local args = {}
        for k, v in pairs(entry) do
            if k ~= "token" then
                if type(k) == "number" and not entry.token then
                    if k > 1 then args[k - 1] = v end
                else
                    args[k] = v
                end
            end
        end
        if args[1] ~= nil and args.arg == nil then
            args.arg = args[1]
        end
        return name, args
    elseif type(entry) == "string" then
        if resolveTokenDef(entry) then
            return entry, nil
        end
        local prefix, suffix = entry:match("^([^_]+)_(.+)$")
        if prefix and resolveTokenDef(prefix) then
            return prefix, { suffix, arg = suffix }
        end
        return entry, nil
    end
    return nil, nil
end

function Systems.TokenSystem(dt)
    local qEntities = Registry.queryCached("TokenQueue", {"TokenQueue"})
    for _, id in ipairs(qEntities) do
        local q = Registry.get(id, "TokenQueue")
        local rx = Registry.get(id, "Reactions")
        while q and #q > 0 do
            local entry = table.remove(q, 1)
            local tokenName, args = parseTokenEntry(entry)

            if tokenName and rx and rx[tokenName] then
                for _, reaction in ipairs(rx[tokenName]) do
                    table.insert(q, reaction)
                end
            elseif tokenName then
                local tokenDef = resolveTokenDef(tokenName)
                if tokenDef and tokenDef.execute then
                    tokenDef.execute(id, getPluginLoader().buildContext(), args)
                    -- Stop processing if execute mutated/replaced the entity's TokenQueue
                    if Registry.get(id, "TokenQueue") ~= q then
                        break
                    end
                end
            end
        end
    end
end

function Systems.ClickInteractionSystem(wx, wy)
    local Console = require('engine.core.console')
    local entities = Registry.queryCached("Transform|Flags", {"Transform", "Flags"})
    for _, id in ipairs(entities) do
        local flags = Registry.get(id, "Flags")
        if flags.is_hoverable then
            local t = Registry.get(id, "Transform")
            if wx >= t.x and wx <= t.x + t.w and wy >= t.y and wy <= t.y + t.h then
                local q = Registry.get(id, "TokenQueue")
                if q then
                    table.insert(q, "TriggerOnClick")
                    Console.log("Emitted TriggerOnClick to entity " .. id)
                end
            end
        end
    end
end

return Systems
