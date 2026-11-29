-- content/plugins/parkour.lua
-- z-Axis Parkour plugin: jumping, gravity, coyote time, wall-vaults, and dust particles.
-- Works anytime in gameplay with [SPACE], or run `plugin.run parkour` in ~ console to spawn a test course.

local GRAVITY     = 760
local JUMP_VEL    = 250
local VAULT_VEL   = 220
local MAX_FALL    = 520

local state = {
    vz          = 0,
    grounded    = true,
    coyote      = 0,
    canVault    = true,
    courseBuilt = false,
    particles   = {},
}

local function spawnDust(x, y, count)
    for i = 1, (count or 6) do
        local ang = (i / (count or 6)) * math.pi * 2 + love.math.random() * 0.4
        local spd = 25 + love.math.random() * 45
        table.insert(state.particles, {
            x = x, y = y,
            vx = math.cos(ang) * spd,
            vy = math.sin(ang) * spd * 0.5,
            r = 2 + love.math.random() * 2,
            life = 0.25 + love.math.random() * 0.15,
            maxLife = 0.4,
        })
    end
end

local function getFloorZ(world, t, currentZ)
    if not world then return 0 end
    local ts = world.tileSize
    local cx = t.x + t.w * 0.5
    local cy = t.y + t.h * 0.5
    local gx = math.floor(cx / ts)
    local gy = math.floor(cy / ts)
    local bestZ = 0

    for l = 1, 3 do
        local cell = world:getTileData(gx, gy, l)
        if cell and cell.flags and cell.flags.z and cell.flags.z > bestZ and currentZ >= cell.flags.z - 4 then
            bestZ = cell.flags.z
        end
    end
    return bestZ
end

local function isNearSolidWall(world, t, z)
    if not world then return false end
    local pad = 4
    return world:isSolidPixel(t.x - pad, t.y - pad, t.w + pad * 2, t.h + pad * 2, z)
end

local function buildParkourCourse(ctx)
    if not ctx.world or state.courseBuilt then return end
    state.courseBuilt = true
    local w = ctx.world

    -- Stepping stones & elevated platforms (Layer 3 with z = 16) + L4 overhead arch
    for gx = 3, 8 do
        w:setTile(gx, 0, "grass", { solid = false }, 1)
    end
    -- Low wall to jump over (z = 0, jump height reaches > 40)
    w:setTile(4, 0, "wall", { solid = true, z = 0 }, 2)
    -- Elevated platform on Layer 3 (walkable at z >= 16)
    w:setTile(6, 0, "wood", { solid = true, z = 16 }, 3)
    w:setTile(7, 0, "wood", { solid = true, z = 16 }, 3)
    -- Overhead arch on Layer 4 (walkable underneath)
    w:setTile(5, -1, "wood", { solid = true }, 4)
    w:setTile(5, 0,  "wood", { solid = true }, 4)
    -- 16x16 sub-tile hurdle on Layer 2
    if w.setSubTile then
        w:setSubTile(8, 0, 0, 0, "wall", { solid = true, z = 0 }, 2)
        w:setSubTile(8, 0, 1, 1, "water", { speedMod = 0.6 }, 2)
    end

    if ctx.console and ctx.console.log then
        ctx.console.log("Parkour course spawned east of origin (gx 3..8, gy 0)! Press SPACE to jump.", {0.4, 1, 0.6})
    end
end

return {
    id               = "parkour",
    name             = "z-Axis Parkour",
    version          = "1.0",
    description      = "Adds z-axis jumping, gravity, coyote time, ledge-vaulting, and dust particles.",
    enabledByDefault = true,

    world = {
        isolated            = false,
        exclusiveInput      = false,
        hideDefaultEntities = false,
    },

    tokens = {
        LaunchParkour = {
            description = "Spawns the parkour test course and activates parkour mode.",
            consumes    = {},
            execute     = function(entityId, ctx)
                buildParkourCourse(ctx)
            end
        }
    },

    commands = {
        course = function()
            local PluginLoader = require('engine.core.plugin_loader')
            buildParkourCourse(PluginLoader.buildContext())
        end
    },

    systems = {
        {
            phase = "update",
            priority = 30,
            fn = function(dt, ctx)
                local pid = ctx.game and ctx.game.playerId
                if not pid then return end
                local t = ctx.registry.get(pid, "Transform")
                if not t then return end

                local z = t.z or 0
                local floorZ = getFloorZ(ctx.world, t, z)

                if not state.grounded or z > floorZ then
                    state.vz = math.max(-MAX_FALL, state.vz - GRAVITY * dt)
                    z = z + state.vz * dt
                    floorZ = getFloorZ(ctx.world, t, z)

                    if z <= floorZ then
                        z = floorZ
                        if state.vz < -80 then
                            spawnDust(t.x + t.w * 0.5, t.y + t.h - 2, 7)
                        end
                        state.vz = 0
                        state.grounded = true
                        state.coyote = 0.10
                        state.canVault = true
                    else
                        state.grounded = false
                    end
                else
                    z = floorZ
                    state.coyote = 0.10
                    state.canVault = true
                end

                if not state.grounded and state.coyote > 0 then
                    state.coyote = state.coyote - dt
                end

                t.z = z

                -- Update dust particles
                for i = #state.particles, 1, -1 do
                    local p = state.particles[i]
                    p.x = p.x + p.vx * dt
                    p.y = p.y + p.vy * dt
                    p.life = p.life - dt
                    if p.life <= 0 then
                        table.remove(state.particles, i)
                    end
                end
            end
        },
        {
            phase = "draw",
            priority = 30,
            fn = function(ctx)
                for _, p in ipairs(state.particles) do
                    local alpha = math.max(0, p.life / p.maxLife) * 0.7
                    love.graphics.setColor(0.9, 0.9, 0.85, alpha)
                    love.graphics.circle("fill", p.x, p.y, p.r)
                end
                love.graphics.setColor(1, 1, 1, 1)
            end
        }
    },

    onEnter = function(ctx)
        buildParkourCourse(ctx)
    end,

    onKeypressed = function(key, ctx)
        if ctx.Context and ctx.Context.editor and ctx.Context.editor.isActive then return end
        if key ~= "space" then return end

        local pid = ctx.game and ctx.game.playerId
        if not pid then return end
        local t = ctx.registry.get(pid, "Transform")
        if not t then return end

        local z = t.z or 0
        if state.grounded or state.coyote > 0 then
            state.vz = JUMP_VEL
            state.grounded = false
            state.coyote = 0
            spawnDust(t.x + t.w * 0.5, t.y + t.h - 2, 6)
        elseif state.canVault and isNearSolidWall(ctx.world, t, z) then
            state.vz = VAULT_VEL
            state.canVault = false
            spawnDust(t.x + t.w * 0.5, t.y + t.h - 2, 8)
        end
    end,
}
