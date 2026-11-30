-- content/plugins/core_rpg.lua
-- Core RPG gameplay systems: player movement input, tile effects, interactions, and HP HUD.

local Registry = require('engine.ecs.registry')
local Context  = require('engine.core.context')
local Input    = require('engine.core.input')

local Q_PLAYER_INPUT = { sig = "Velocity|PlayerInput", req = { "Velocity", "PlayerInput" } }
local Q_TILE_EFFECT  = { sig = "Transform|Health", req = { "Transform", "Health" } }
local Q_UI_HEALTH    = { sig = "Health|PlayerInput", req = { "Health", "PlayerInput" } }

local function PlayerInputSystem(dt)
    local PluginLoader = require('engine.core.plugin_loader')
    if PluginLoader.hasExclusiveInput() then return end

    local players = Registry.queryCached(Q_PLAYER_INPUT.sig, Q_PLAYER_INPUT.req)
    for _, id in ipairs(players) do
        local vel = Registry.get(id, "Velocity")
        vel.dx = Input.getActionAxis("move_left", "move_right")
        vel.dy = Input.getActionAxis("move_up", "move_down")
        if vel.dx ~= 0 and vel.dy ~= 0 then
            local l = math.sqrt(vel.dx^2 + vel.dy^2)
            vel.dx, vel.dy = vel.dx / l, vel.dy / l
        end
        if Input.isActionDown("move_down") then      vel.facing = "down"
        elseif Input.isActionDown("move_up") then    vel.facing = "up"
        elseif Input.isActionDown("move_left") then  vel.facing = "left"
        elseif Input.isActionDown("move_right") then vel.facing = "right"
        end
    end
end

local function TileEffectSystem(dt, ctx)
    local world = ctx and ctx.world
    if not world then return end
    local Audio = require('engine.core.audio')

    local entities = Registry.queryCached(Q_TILE_EFFECT.sig, Q_TILE_EFFECT.req)
    for _, id in ipairs(entities) do
        local trans  = Registry.get(id, "Transform")
        local health = Registry.get(id, "Health")
        local isPlayer = Registry.has(id, "PlayerInput")

        if health.immunityTimer > 0 then
            health.immunityTimer = health.immunityTimer - dt
        end

        local cx = trans.x + trans.w / 2
        local cy = trans.y + trans.h / 2
        local gx = math.floor(cx / world.tileSize)
        local gy = math.floor(cy / world.tileSize)

        if isPlayer and Context.lastTeleportTile and (Context.lastTeleportTile.x ~= gx or Context.lastTeleportTile.y ~= gy) then
            Context.lastTeleportTile = nil
        end

        local tileData = world.getEffectiveTileAtPixel
            and world:getEffectiveTileAtPixel(cx, cy, trans.z or 0)
            or  world:getTileData(gx, gy)

        if tileData and tileData.flags then
            if isPlayer and tileData.flags.footstepSound then
                local vel = Registry.get(id, "Velocity")
                if vel and (vel.dx ~= 0 or vel.dy ~= 0) then
                    vel._stepTimer = (vel._stepTimer or 0) - dt
                    if vel._stepTimer <= 0 then
                        Audio.playSFX(tileData.flags.footstepSound, { jitter = 0.08 })
                        vel._stepTimer = 0.28
                    end
                end
            end
            if tileData.flags.healthAffect then
                health.current = math.max(0, math.min(health.max, health.current + tileData.flags.healthAffect * dt))
            end
            if tileData.flags.healthAffectInstant and health.immunityTimer <= 0 then
                health.current = math.max(0, math.min(health.max, health.current + tileData.flags.healthAffectInstant))
                health.immunityTimer = tileData.flags.immunityDuration or 1.0
            end
            if isPlayer and tileData.flags.isSceneTransition then
                if not Context.lastTeleportTile then
                    local Transition = require('engine.core.transition')
                    Context.lastTeleportTile = { x = gx, y = gy }
                    Transition.execute(tileData, gx, gy)
                end
            end
        end
    end
end

local FACING_OFFSET = {
    down  = { 0,  1 },
    up    = { 0, -1 },
    left  = { -1, 0 },
    right = { 1,  0 },
}

local function InteractionSystem(playerId, world)
    if not playerId or not world then return false end
    local trans = Registry.get(playerId, "Transform")
    if not trans then return false end

    local vel    = Registry.get(playerId, "Velocity")
    local facing = (vel and vel.facing) or "down"
    local fOff   = FACING_OFFSET[facing] or FACING_OFFSET.down

    local cx = trans.x + trans.w / 2
    local cy = trans.y + trans.h / 2
    local gx = math.floor(cx / world.tileSize)
    local gy = math.floor(cy / world.tileSize)
    local fx = gx + fOff[1]
    local fy = gy + fOff[2]
    local pz = trans.z or 0

    -- Collect interactable entities within 1 tile and compatible z-level, prioritizing faced tile > distance > id
    local candidates = {}
    local interactables = Registry.queryCached("Transform|Flags", { "Transform", "Flags" })
    for _, id in ipairs(interactables) do
        if id ~= playerId then
            local etrans = Registry.get(id, "Transform")
            local eflags = Registry.get(id, "Flags")
            if etrans and eflags and eflags.is_interactable then
                local ez = etrans.z or 0
                if math.abs(pz - ez) <= 16 then
                    local ecx = etrans.x + etrans.w / 2
                    local ecy = etrans.y + etrans.h / 2
                    local egx = math.floor(ecx / world.tileSize)
                    local egy = math.floor(ecy / world.tileSize)
                    if math.abs(gx - egx) <= 1 and math.abs(gy - egy) <= 1 then
                        local isFaced = (egx == fx and egy == fy) and 0 or 1
                        local distSq  = (ecx - cx)^2 + (ecy - cy)^2
                        table.insert(candidates, { id = id, faced = isFaced, distSq = distSq })
                    end
                end
            end
        end
    end

    if #candidates > 0 then
        table.sort(candidates, function(a, b)
            if a.faced ~= b.faced then return a.faced < b.faced end
            if a.distSq ~= b.distSq then return a.distSq < b.distSq end
            return a.id < b.id
        end)
        local bestId = candidates[1].id
        local q = Registry.get(bestId, "TokenQueue")
        if q then
            table.insert(q, "TriggerOnInteract")
            local Console = require('engine.core.console')
            Console.log("Emitted TriggerOnInteract to entity " .. bestId)
            return true
        end
    end

    -- Check faced tile first (so solid signs/doors in front of player work), then standing tile
    local facedPixelX = (fx + 0.5) * world.tileSize
    local facedPixelY = (fy + 0.5) * world.tileSize
    local fdata = world.getEffectiveTileAtPixel
        and world:getEffectiveTileAtPixel(facedPixelX, facedPixelY, pz)
        or  world:getTileData(fx, fy)
    if fdata and fdata.flags and fdata.flags.interactMessage then
        local StoryManager = require('engine.narrative.story_manager')
        StoryManager.startInteraction(fdata.flags.interactMessage)
        return true
    end

    local tdata = world.getEffectiveTileAtPixel
        and world:getEffectiveTileAtPixel(cx, cy, pz)
        or  world:getTileData(gx, gy)
    if tdata and tdata.flags and tdata.flags.interactMessage then
        local StoryManager = require('engine.narrative.story_manager')
        StoryManager.startInteraction(tdata.flags.interactMessage)
        return true
    end
    return false
end

local function UISystem()
    local players = Registry.queryCached(Q_UI_HEALTH.sig, Q_UI_HEALTH.req)
    for _, id in ipairs(players) do
        local health = Registry.get(id, "Health")

        love.graphics.setColor(0, 0, 0, 0.7)
        love.graphics.rectangle("fill", 18, 18, 204, 24)

        local hpPercent = health.current / health.max
        if     hpPercent > 0.5  then love.graphics.setColor(0.2, 0.8, 0.2, 1)
        elseif hpPercent > 0.25 then love.graphics.setColor(0.8, 0.8, 0.2, 1)
        else                         love.graphics.setColor(0.8, 0.2, 0.2, 1)
        end
        love.graphics.rectangle("fill", 20, 20, 200 * hpPercent, 20)

        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.rectangle("line", 20, 20, 200, 20)
        love.graphics.print("HP: " .. math.ceil(health.current) .. "/" .. health.max, 25, 46)
    end
end

return {
    id = "core_rpg",
    name = "Core RPG",
    description = "Player movement input, tile effects, interactions, and HP HUD.",
    enabledByDefault = true,
    keyPriority = 100,

    PlayerInputSystem = PlayerInputSystem,
    TileEffectSystem  = TileEffectSystem,
    InteractionSystem = InteractionSystem,
    UISystem          = UISystem,

    systems = {
        { phase = "pre_update", priority = 10,  fn = PlayerInputSystem },
        { phase = "update",     priority = 30,  fn = TileEffectSystem },
        { phase = "ui",         priority = 100, fn = UISystem },
    },

    onKeypressed = function(key, ctx)
        if Input.matchesKey("interact", key) and ctx and ctx.game then
            return InteractionSystem(ctx.game.playerId, ctx.world)
        end
    end,
}
