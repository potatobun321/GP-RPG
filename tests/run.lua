-- tests/run.lua
-- Minimal test runner. Run from the project root with:
--   lua tests/run.lua
--
-- Does NOT require Love2D — pure Lua 5.1+ only.
-- Love2D-specific modules (love.graphics etc.) are NOT available here.

local PASS = 0
local FAIL = 0
local ERRORS = {}

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        PASS = PASS + 1
        print(string.format("  [PASS] %s", name))
    else
        FAIL = FAIL + 1
        table.insert(ERRORS, {name = name, err = err})
        print(string.format("  [FAIL] %s\n         %s", name, tostring(err)))
    end
end

local function eq(a, b, msg)
    if a ~= b then
        error((msg or "assert_eq") .. string.format(": expected %s, got %s",
            tostring(b), tostring(a)), 2)
    end
end

local function truthy(v, msg)
    if not v then error((msg or "assert") .. ": expected truthy, got " .. tostring(v), 2) end
end

local function falsy(v, msg)
    if v then error((msg or "assert_false") .. ": expected falsy, got " .. tostring(v), 2) end
end

-- ── Add project root to package path ─────────────────────────────────────────
-- Run this file from the GP-RPGV6 directory, e.g.:
--   cd GP-RPGV6 && lua tests/run.lua
package.path = package.path .. ";./?.lua;./?/init.lua"

-- Stub out love.* so non-graphics modules can be required safely
love = love or {}
love.filesystem = love.filesystem or {
    getDirectoryItems = function() return {} end,
    load = function() return function() return {} end end,
}

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Registry ===")
-- ─────────────────────────────────────────────────────────────────────────────
local Registry = require("engine.ecs.registry")

test("create() returns unique IDs", function()
    Registry.clear()
    local a = Registry.create()
    local b = Registry.create()
    truthy(a ~= b, "IDs should differ")
end)

test("add() and get() round-trip", function()
    Registry.clear()
    local id = Registry.create()
    Registry.add(id, "Health", {current = 100, max = 100})
    local h = Registry.get(id, "Health")
    eq(h.current, 100, "health.current")
    eq(h.max,     100, "health.max")
end)

test("has() returns true after add, false before", function()
    Registry.clear()
    local id = Registry.create()
    falsy(Registry.has(id, "Velocity"), "should not have Velocity yet")
    Registry.add(id, "Velocity", {dx=0, dy=0, baseSpeed=200})
    truthy(Registry.has(id, "Velocity"), "should have Velocity after add")
end)

test("remove() deletes entity from all queries", function()
    Registry.clear()
    local id = Registry.create()
    Registry.add(id, "Transform",  {x=0,y=0,w=32,h=32})
    Registry.add(id, "Renderable", {kind="tile"})
    local before = Registry.query("Transform", "Renderable")
    eq(#before, 1, "one entity before remove")
    Registry.remove(id)
    local after = Registry.query("Transform", "Renderable")
    eq(#after, 0, "zero entities after remove")
end)

test("query() cache invalidates after remove", function()
    Registry.clear()
    local a = Registry.create()
    local b = Registry.create()
    Registry.add(a, "Health", {current=50, max=100})
    Registry.add(b, "Health", {current=80, max=100})
    local q1 = Registry.query("Health")
    eq(#q1, 2, "two entities with Health")
    Registry.remove(a)
    -- Cache must be cold after remove
    local q2 = Registry.query("Health")
    eq(#q2, 1, "one entity after remove")
end)

test("query() returns same IDs in deterministic order", function()
    Registry.clear()
    for i = 1, 5 do
        local id = Registry.create()
        Registry.add(id, "Tag", {})
    end
    local r1 = Registry.query("Tag")
    local r2 = Registry.query("Tag")
    eq(#r1, 5)
    for i = 1, 5 do eq(r1[i], r2[i], "order mismatch at " .. i) end
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Context ===")
-- ─────────────────────────────────────────────────────────────────────────────
local Context = require("engine.core.context")

test("Context.transitioning starts false", function()
    falsy(Context.transitioning, "should start false")
end)

test("Context fields can be written and read back", function()
    Context.lastTeleportTile = {x = 3, y = 7}
    eq(Context.lastTeleportTile.x, 3)
    eq(Context.lastTeleportTile.y, 7)
    Context.lastTeleportTile = nil   -- clean up
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Console numarg validation ===")
-- ─────────────────────────────────────────────────────────────────────────────
-- We test the validation logic directly without loading the full console.
local function numarg(val, name, logFn)
    local n = tonumber(val)
    if not n then
        logFn("ERR: " .. (name or "arg") .. " must be a number (got: " .. tostring(val) .. ")")
    end
    return n
end

test("numarg accepts valid integer", function()
    local logged = {}
    local n = numarg("42", "atk", function(m) table.insert(logged, m) end)
    eq(n, 42)
    eq(#logged, 0, "no error logged")
end)

test("numarg accepts valid float", function()
    local logged = {}
    local n = numarg("3.14", "spd", function(m) table.insert(logged, m) end)
    truthy(math.abs(n - 3.14) < 0.001, "float value")
    eq(#logged, 0, "no error logged")
end)

test("numarg rejects string 'banana'", function()
    local logged = {}
    local n = numarg("banana", "atk", function(m) table.insert(logged, m) end)
    falsy(n, "should return nil")
    eq(#logged, 1, "should log one error")
    truthy(logged[1]:find("banana"), "error message should mention bad value")
end)

test("numarg rejects nil", function()
    local logged = {}
    local n = numarg(nil, "hp", function(m) table.insert(logged, m) end)
    falsy(n, "should return nil for nil input")
    eq(#logged, 1, "one error logged")
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Validator & TokenSystem ===")
-- ─────────────────────────────────────────────────────────────────────────────
local Validator = require("engine.core.validator")

test("Validator accepts string, Prefix_Arg, and table reactions", function()
    local preset = {
        Tokens = {
            PlaySound = { consumes = {} },
            ReplaceComposite = { consumes = {} },
            PlayLoveInk = { consumes = {"story_id"} },
        },
        Composites = {
            NPC = {
                Attributes = {},
                Reactions = {
                    TriggerOnClick = {
                        "PlaySound_click",
                        "ReplaceComposite_Spent",
                        { token = "PlayLoveInk", story_id = "intro" },
                    }
                }
            }
        }
    }
    truthy(Validator.validate("test", preset))
end)

test("Validator rejects missing required attribute", function()
    local ok = pcall(Validator.validate, "bad", {
        Tokens = { PlayLoveInk = { consumes = {"story_id"} } },
        Composites = {
            NPC = { Attributes = {}, Reactions = { TriggerOnClick = { "PlayLoveInk" } } }
        }
    })
    falsy(ok, "should error on missing story_id")
end)

-- Stub lightweight modules needed by Systems in headless Lua
package.loaded["engine.core.theme"] = package.loaded["engine.core.theme"] or { get = function() return {} end }
local mockCtx = { registry = Registry }
local mockPlugins = {
    tokens = {},
    buildContext = function() return mockCtx end,
}
package.loaded["engine.core.plugin_loader"] = mockPlugins
local mockPreset = { activePreset = { Tokens = {} } }
package.loaded["engine.core.preset_loader"] = mockPreset

local Systems = require("engine.ecs.systems")

test("TokenSystem dispatches Reactions, Prefix_Arg, and table args uniformly", function()
    Registry.clear()
    local calls = {}
    mockPlugins.tokens = {
        Greet = {
            execute = function(eid, ctx, args)
                table.insert(calls, { name = "Greet", id = eid, arg = args and args.arg, who = args and args.who })
            end
        },
        My_Underscore_Token = {
            execute = function(eid, ctx, args)
                table.insert(calls, { name = "My_Underscore_Token", id = eid, hasArgs = args ~= nil })
            end
        },
    }

    local id = Registry.create()
    Registry.add(id, "Reactions", {
        TriggerOnClick = { "Greet_hello", { token = "Greet", who = "world" }, "My_Underscore_Token" }
    })
    Registry.add(id, "TokenQueue", { "TriggerOnClick" })

    Systems.TokenSystem(0.016)

    eq(#calls, 3, "three reactions executed")
    eq(calls[1].name, "Greet")
    eq(calls[1].arg, "hello")
    eq(calls[2].who, "world")
    eq(calls[3].name, "My_Underscore_Token")
    eq(calls[3].hasArgs, false)
    eq(#Registry.get(id, "TokenQueue"), 0, "queue drained")
end)

test("TokenSystem stops processing if execute replaces TokenQueue", function()
    Registry.clear()
    local afterRan = false
    mockPlugins.tokens = {
        Mutate = {
            execute = function(eid)
                Registry.add(eid, "TokenQueue", {})
            end
        },
        After = {
            execute = function() afterRan = true end
        }
    }

    local id = Registry.create()
    Registry.add(id, "TokenQueue", { "Mutate", "After" })
    Systems.TokenSystem(0.016)
    falsy(afterRan, "After should not run after queue replacement")
end)

test("Validator.validatePlugin checks plugin composites against tokenPool", function()
    local okGood = Validator.validatePlugin({
        id = "p1",
        tokens = { LocalTok = { consumes = {} } },
        composites = {
            Trigger = { Reactions = { TriggerOnInteract = { "LocalTok", "SharedTok" } } }
        }
    }, { SharedTok = { consumes = {} } })
    truthy(okGood)

    local okBad = Validator.validatePlugin({
        id = "p2",
        composites = {
            Broken = { Reactions = { TriggerOnInteract = { "MissingTok" } } }
        }
    }, {})
    falsy(okBad, "should fail when plugin composite references missing token")
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== LayerStack & PluginLoader ===")
-- ─────────────────────────────────────────────────────────────────────────────
local LayerStack = require("engine.core.layer_stack")

test("LayerStack dispatches top-down and respects blocksInput/blocksUpdate", function()
    local stack = LayerStack.new()
    local log = {}
    stack:push({
        blocksInput = function() return true end,
        blocksUpdate = function() return true end,
        update = function() table.insert(log, "top_u") end,
        keypressed = function() table.insert(log, "top_k") end,
    })
    stack:push({
        update = function() table.insert(log, "bot_u") end,
        keypressed = function() table.insert(log, "bot_k") end,
    })
    stack:update(0.016)
    stack:dispatch("keypressed", "a")
    eq(#log, 2, "bottom layer should be blocked for both update and input")
    eq(log[1], "top_u")
    eq(log[2], "top_k")
end)

-- Load real PluginLoader with lightweight stubs
package.loaded["engine.core.plugin_loader"] = nil
package.loaded["engine.core.preset_loader"] = { activePreset = { Tokens = {} }, activeComposites = {} }
package.loaded["scenes.game"] = {}
package.loaded["engine.core.camera"] = { getZoom = function() return 1 end, clearTarget = function() end, clearFit = function() end, setUnbounded = function() end, setZoom = function() end }
package.loaded["engine.state.flag_manager"] = {}
package.loaded["engine.core.console"] = { log = function() end }
package.loaded["engine.core.audio"] = {}
love.filesystem.getInfo = function(path)
    if path == "content/plugins" then return { type = "directory" } end
    return { type = "file" }
end
love.filesystem.getDirectoryItems = function() return { "alpha.lua", "beta.lua" } end
local fakePlugins = {
    ["content/plugins/alpha.lua"] = function()
        return { id = "alpha", tokens = { SharedTok = { execute = function() end } } }
    end,
    ["content/plugins/beta.lua"] = function()
        return { id = "beta", requires = { "alpha" }, tokens = { SharedTok = { execute = function() end } } }
    end,
}
love.filesystem.load = function(path) return fakePlugins[path] end

local RealPluginLoader = require("engine.core.plugin_loader")

test("PluginLoader loads plugins, resolves requires, and tracks collisions", function()
    RealPluginLoader.loadAll()
    truthy(RealPluginLoader.get("alpha") ~= nil, "alpha loaded")
    truthy(RealPluginLoader.get("beta") ~= nil, "beta loaded")
    eq(RealPluginLoader._owners.tokens.SharedTok, "beta", "collision ownership updated to beta")
end)

test("PluginLoader.runSystems runs by priority, respects enable/disable, and loadAll filters by pack", function()
    local execOrder = {}
    love.filesystem.getDirectoryItems = function() return { "p_low.lua", "p_high.lua", "p_skip.lua" } end
    fakePlugins["content/plugins/p_low.lua"] = function()
        return {
            id = "p_low",
            systems = {
                { phase = "update", priority = 100, fn = function(dt) table.insert(execOrder, "low:" .. tostring(dt)) end }
            }
        }
    end
    fakePlugins["content/plugins/p_high.lua"] = function()
        return {
            id = "p_high",
            systems = {
                { phase = "update", priority = 10, fn = function(dt) table.insert(execOrder, "high:" .. tostring(dt)) end }
            }
        }
    end
    fakePlugins["content/plugins/p_skip.lua"] = function()
        return { id = "p_skip" }
    end

    RealPluginLoader.loadAll({ "p_low", "p_high" })
    truthy(RealPluginLoader.get("p_low") ~= nil)
    truthy(RealPluginLoader.get("p_high") ~= nil)
    eq(RealPluginLoader.get("p_skip"), nil, "filtered out by pack list")

    RealPluginLoader.runSystems("update", 0.5)
    eq(#execOrder, 2)
    eq(execOrder[1], "high:0.5", "priority 10 runs before 100")
    eq(execOrder[2], "low:0.5")

    execOrder = {}
    RealPluginLoader.disable("p_high")
    RealPluginLoader.runSystems("update", 0.5)
    eq(#execOrder, 1, "disabled plugin system skipped")
    eq(execOrder[1], "low:0.5")

    -- Verify pre_update phase survives loadAll reset and receives dt
    local preDt = nil
    love.filesystem.getDirectoryItems = function() return { "p_pre.lua" } end
    fakePlugins["content/plugins/p_pre.lua"] = function()
        return {
            id = "p_pre",
            systems = { { phase = "pre_update", priority = 10, fn = function(dt) preDt = dt end } },
        }
    end
    RealPluginLoader.loadAll({ "p_pre" })
    RealPluginLoader.runSystems("pre_update", 0.1)
    eq(preDt, 0.1, "pre_update phase registered after loadAll() and receives dt")
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== 4-Layer Tilemap ===")
-- ─────────────────────────────────────────────────────────────────────────────
package.loaded["engine.core.factory"] = {
    getTile = function(id)
        if id == "wall" then return { id = "wall", flags = { solid = true, z = 0 } } end
        if id == "bridge" then return { id = "bridge", flags = { solid = true, z = 16 } } end
        return { id = id or "void", flags = { solid = false, z = 0 } }
    end,
    spawnMapEntity = function() end,
}
local Tilemap = require("engine.world.tilemap")

test("Tilemap stores 4 independent layers and keeps grid as layer 1 alias", function()
    local map = Tilemap.new(10, 10, 32)
    map:setTile(0, 0, "grass")
    map:setTile(0, 0, "wall", nil, 2)
    map:setTile(0, 0, "bridge", nil, 3)

    eq(map:getTileData(0, 0).typeId, "grass", "default layer 1")
    eq(map.grid[0][0].typeId, "grass", "grid aliases layer 1")
    eq(map:getTileData(0, 0, 2).typeId, "wall", "layer 2")
    eq(map:getTileData(0, 0, 3).typeId, "bridge", "layer 3")
    eq(map:getTileData(0, 0, 4), nil, "empty layer 4")

    map:setTile(0, 0, nil, nil, 2)
    eq(map:getTileData(0, 0, 2), nil, "layer 2 cleared with nil")
end)

test("Tilemap:isSolidPixel checks upper layers and z height", function()
    local map = Tilemap.new(10, 10, 32)
    map:setTile(1, 1, "grass")
    falsy(map:isSolidPixel(32, 32, 16, 16, 0), "ground grass passable at z=0")

    map:setTile(1, 1, "bridge", { solid = true, z = 16 }, 3)
    truthy(map:isSolidPixel(32, 32, 16, 16, 0), "blocked by layer 3 bridge at z=0")
    falsy(map:isSolidPixel(32, 32, 16, 16, 16), "walkable when standing on layer 3 bridge at z=16")
    falsy(map:isSolidPixel(32, 32, 16, 16, 20), "passes over layer 3 bridge at z=20")

    map:setTile(2, 2, "grass")
    map:setTile(2, 2, "wall", { solid = true, z = 0 }, 4)
    falsy(map:isSolidPixel(64, 64, 16, 16, 0), "layer 4 overhead never blocks ground movement")

    map:setTile(3, 3, "grass")
    map:setTile(3, 3, "wall", { solid = true, z = 0, height = 64 }, 2)
    truthy(map:isSolidPixel(96, 96, 16, 16, 40), "height=64 wall blocks mid-jump at z=40")

    map:setTile(4, 4, "grass")
    map:setTile(4, 4, "fence", { solid = true, z = 0, height = 16 }, 2)
    truthy(map:isSolidPixel(128, 128, 16, 16, 0), "height=16 fence blocks at z=0")
    falsy(map:isSolidPixel(128, 128, 16, 16, 16), "height=16 fence is clear/walkable at z=16")
end)

test("Tilemap sparse sub-tiling clamps tileSize 16..128 and collides per sub-cell", function()
    local map = Tilemap.new(10, 10, 64)
    eq(map.tileSize, 64)
    eq(map.subTileSize, 16)
    eq(map.subDiv, 4, "64px tile -> 4x4 sub-grid of 16px")

    local huge = Tilemap.new(10, 10, 256)
    eq(huge.tileSize, 128, "clamped to max 128")
    eq(huge.subDiv, 8, "128px tile -> 8x8 sub-grid")

    map:setTile(0, 0, "grass")
    -- Place a 16x16 solid wall at sub-cell (sx=1, sy=1) -> pixels [16..32, 16..32)
    truthy(map:setSubTile(0, 0, 1, 1, "wall", { solid = true, z = 0 }, 2))
    falsy(map:setSubTile(0, 0, 4, 0, "wall"), "out-of-bounds sub-cell rejected")

    -- Top-left sub-cell (0,0) -> pixels [2..14, 2..14) should be passable
    falsy(map:isSolidPixel(2, 2, 12, 12, 0), "empty sub-cell is walkable")
    -- Sub-cell (1,1) -> pixels [18..30, 18..30) should be solid
    truthy(map:isSolidPixel(18, 18, 12, 12, 0), "solid sub-cell blocks collision")

    -- Clearing sub-cell restores walkability and cleans up sparse container
    truthy(map:setSubTile(0, 0, 1, 1, nil, nil, 2))
    falsy(map:isSolidPixel(18, 18, 12, 12, 0), "cleared sub-cell is walkable")
    eq(map:getTileData(0, 0, 2), nil, "empty upper-layer container removed")
end)

test("Tilemap:getEffectiveTileAtPixel resolves sub-tiles and layers 1..3 (ignoring L4)", function()
    local map = Tilemap.new(10, 10, 32)
    map:setTile(0, 0, "grass", { speedMod = 1.0 })
    map:setSubTile(0, 0, 1, 0, "water", { speedMod = 0.6 }, 2)
    map:setTile(0, 0, "wall", { solid = true, speedMod = 0.0 }, 4)

    -- Sub-cell (0,0) -> pixels (4, 4) falls back to Layer 1 grass
    local t0 = map:getEffectiveTileAtPixel(4, 4, 0)
    eq(t0.typeId, "grass")
    eq(t0.flags.speedMod, 1.0)

    -- Sub-cell (1,0) -> pixels (20, 4) resolves Layer 2 water sub-tile (and ignores L4)
    local t1 = map:getEffectiveTileAtPixel(20, 4, 0)
    eq(t1.typeId, "water")
    eq(t1.flags.speedMod, 0.6)
end)

test("RenderSystem offsets drawY by z and draws ground shadow when z > 0", function()
    Registry.clear()
    local drawnRects, drawnEllipses = {}, {}
    love.graphics = {
        setColor = function() end,
        rectangle = function(_, x, y, w, h) table.insert(drawnRects, { x = x, y = y, w = w, h = h }) end,
        ellipse = function(_, x, y, rx, ry) table.insert(drawnEllipses, { x = x, y = y, rx = rx, ry = ry }) end,
    }

    local grounded = Registry.create()
    Registry.add(grounded, "Transform", { x = 10, y = 50, w = 24, h = 24, z = 0 })
    Registry.add(grounded, "Renderable", { type = "character", colorKey = "player" })

    local airborne = Registry.create()
    Registry.add(airborne, "Transform", { x = 100, y = 50, w = 24, h = 24, z = 20 })
    Registry.add(airborne, "Renderable", { type = "character", colorKey = "player" })

    Systems.RenderSystem()

    eq(#drawnRects, 2, "two characters drawn")
    eq(#drawnEllipses, 1, "only airborne character casts shadow")
    eq(drawnRects[1].y, 50, "grounded drawn at y")
    eq(drawnRects[2].y, 30, "airborne drawn at y - z (50 - 20)")
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Neofetch ===")
-- ─────────────────────────────────────────────────────────────────────────────
local Neofetch = require("tools.neofetch")

test("Neofetch.buildLines formats customizable logo and live game stats", function()
    local map = Tilemap.new(10, 10, 32)
    map:setTile(0, 0, "grass")
    map:setSubTile(0, 0, 0, 0, "wall", nil, 2)
    local lines = Neofetch.buildLines({ currentMapName = "testmap", world = map })
    truthy(#lines >= 9, "logo + stats lines generated")
    local joined = ""
    for _, l in ipairs(lines) do joined = joined .. l.text .. "\n" end
    truthy(joined:find("testmap") ~= nil, "includes active map name")
    truthy(joined:find("1 placed %(1 sub%)") ~= nil, "includes placed tile and sub-tile counts")
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Input & PlayerInputSystem ===")
-- ─────────────────────────────────────────────────────────────────────────────
local Input = require("engine.core.input")
local Components = require("engine.ecs.components")
local CoreRPG = require("content.plugins.core_rpg")

test("CoreRPG.PlayerInputSystem reads Input.bindings (WASD, arrow keys, and custom bind)", function()
    local pl = package.loaded["engine.core.plugin_loader"]
    local origHasExcl = pl and pl.hasExclusiveInput
    if pl and not pl.hasExclusiveInput then
        pl.hasExclusiveInput = function() return false end
    end

    local downKeys = {}
    love.keyboard = {
        isDown = function(...)
            for i = 1, select("#", ...) do
                if downKeys[select(i, ...)] then return true end
            end
            return false
        end
    }

    Registry.clear()
    local pid = Registry.create()
    Registry.add(pid, "Velocity", Components.Velocity(0, 0, 100))
    Registry.add(pid, "PlayerInput", Components.PlayerInput())

    -- Arrow keys work out of the box via Input.bindings
    downKeys = { right = true }
    CoreRPG.PlayerInputSystem(0.016)
    local vel = Registry.get(pid, "Velocity")
    eq(vel.dx, 1, "right arrow sets dx = 1")
    eq(vel.dy, 0, "dy stays 0")
    eq(vel.facing, "right", "facing updates to right")

    -- Diagonal normalization via WASD
    downKeys = { a = true, w = true }
    CoreRPG.PlayerInputSystem(0.016)
    truthy(vel.dx < -0.70 and vel.dx > -0.71, "diagonal dx normalized")
    truthy(vel.dy < -0.70 and vel.dy > -0.71, "diagonal dy normalized")
    eq(vel.facing, "up", "facing updates to up")

    -- Custom rebinding via Input.bind
    local origLeft = Input.bindings.move_left
    Input.bind("move_left", { keys = { "j" } })
    downKeys = { j = true }
    CoreRPG.PlayerInputSystem(0.016)
    eq(vel.dx, -1, "rebound move_left key works")
    eq(vel.facing, "left", "rebound move_left updates facing")

    Input.bind("move_left", origLeft)
    if pl then pl.hasExclusiveInput = origHasExcl end
    Registry.clear()
end)

test("CoreRPG.InteractionSystem prioritizes faced entity and respects z-level", function()
    local prevConsole = package.loaded["engine.core.console"]
    package.loaded["engine.core.console"] = { log = function() end }

    Registry.clear()
    local map = Tilemap.new(6, 6, 32)
    local p = Registry.create()
    Registry.add(p, "Transform", Components.Transform(32, 32, 24, 24, 0))
    Registry.add(p, "Velocity", Components.Velocity(0, 0, 100))
    Registry.get(p, "Velocity").facing = "right"

    -- Entity 1 is above player (not faced)
    local eUp = Registry.create()
    Registry.add(eUp, "Transform", Components.Transform(32, 0, 24, 24, 0))
    Registry.add(eUp, "Flags", Components.Flags({ is_interactable = true }))
    Registry.add(eUp, "TokenQueue", Components.TokenQueue())

    -- Entity 2 is to the right (faced)
    local eRight = Registry.create()
    Registry.add(eRight, "Transform", Components.Transform(64, 32, 24, 24, 0))
    Registry.add(eRight, "Flags", Components.Flags({ is_interactable = true }))
    Registry.add(eRight, "TokenQueue", Components.TokenQueue())

    -- Entity 3 is also to the right, but way up at z=40 (ignored)
    local eHigh = Registry.create()
    Registry.add(eHigh, "Transform", Components.Transform(64, 32, 24, 24, 40))
    Registry.add(eHigh, "Flags", Components.Flags({ is_interactable = true }))
    Registry.add(eHigh, "TokenQueue", Components.TokenQueue())

    local ok = CoreRPG.InteractionSystem(p, map)
    truthy(ok, "interaction succeeded")
    eq(#Registry.get(eRight, "TokenQueue"), 1, "faced entity received TriggerOnInteract")
    eq(#Registry.get(eUp, "TokenQueue"), 0, "non-faced entity did not trigger")
    eq(#Registry.get(eHigh, "TokenQueue"), 0, "high-z entity ignored")

    package.loaded["engine.core.console"] = prevConsole
    Registry.clear()
end)

test("CoreRPG.TileEffectSystem damages non-player Health entities without triggering scene transitions", function()
    local prevAudio = package.loaded["engine.core.audio"]
    package.loaded["engine.core.audio"] = { playSFX = function() end }

    Registry.clear()
    local map = Tilemap.new(4, 4, 32)
    map:setTile(0, 0, "lava", { healthAffectInstant = -25, immunityDuration = 0.5, isSceneTransition = true })

    local npc = Registry.create()
    Registry.add(npc, "Transform", Components.Transform(4, 4, 24, 24, 0))
    Registry.add(npc, "Health", Components.Health(100, 100))

    CoreRPG.TileEffectSystem(0.1, { world = map })
    local hp = Registry.get(npc, "Health")
    eq(hp.current, 75, "NPC took instant hazard damage")
    eq(hp.immunityTimer, 0.5, "custom immunityDuration applied")

    package.loaded["engine.core.audio"] = prevAudio
    Registry.clear()
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Tileset Manifest & Quad Rendering ===")
-- ─────────────────────────────────────────────────────────────────────────────
test("Factory.loadTileset registers tiles with computed Quads and flags", function()
    local prevFactory = package.loaded["engine.core.factory"]
    local prevAssets  = package.loaded["engine.core.assets"]
    local prevLoad    = love.filesystem and love.filesystem.load
    local prevNewQuad = love.graphics and love.graphics.newQuad

    local mockTex = {
        getDimensions = function() return 128, 128 end,
        getWidth = function() return 128 end,
        getHeight = function() return 128 end,
    }
    package.loaded["engine.core.assets"] = {
        getImage = function(path) return mockTex end
    }
    love.filesystem = love.filesystem or {}
    love.filesystem.load = function(path)
        if path == "content/tiles/flagTable.lua" then
            return function() return { solid = false, z = 0 } end
        end
        return nil
    end
    love.graphics = love.graphics or {}
    love.graphics.newQuad = function(x, y, w, h, iw, ih)
        return { x = x, y = y, w = w, h = h, iw = iw, ih = ih, getViewport = function(self) return self.x, self.y, self.w, self.h end }
    end

    package.loaded["engine.core.factory"] = nil
    local RealFactory = require("engine.core.factory")
    local count = RealFactory.loadTileset({
        id = "test_sheet",
        texturePath = "content/assets/test.png",
        tileW = 16,
        tileH = 16,
        spacing = 2,
        margin = 1,
        tiles = {
            ts_grass = { col = 1, row = 1 },
            ts_wall  = { col = 2, row = 3, flags = { solid = true } },
        }
    })

    eq(count, 2, "registers 2 tiles from manifest")
    local g = RealFactory.getTile("ts_grass")
    eq(g.tileset, "test_sheet", "records tileset id")
    eq(g._quad.x, 1, "col 1 with margin 1 -> x=1")
    eq(g._quad.y, 1, "row 1 with margin 1 -> y=1")
    eq(g._qw, 16, "quad width 16")
    eq(g.flags.solid, false, "inherits default solid=false")

    local w = RealFactory.getTile("ts_wall")
    eq(w._quad.x, 19, "col 2 with margin 1, spacing 2, w 16 -> x=19")
    eq(w._quad.y, 37, "row 3 with margin 1, spacing 2, h 16 -> y=37")
    eq(w.flags.solid, true, "preserves custom solid=true")

    package.loaded["engine.core.factory"] = prevFactory
    package.loaded["engine.core.assets"]  = prevAssets
    if love.filesystem then love.filesystem.load = prevLoad end
    if love.graphics then love.graphics.newQuad = prevNewQuad end
end)

test("Tilemap batches quad tiles with quad dimensions", function()
    local prevFactory = package.loaded["engine.core.factory"]
    local prevCamera  = package.loaded["engine.core.camera"]
    package.loaded["engine.core.camera"] = {
        screenToWorld = function(_, x, y) return x, y end,
    }
    local mockTex = {
        getDimensions = function() return 128, 128 end,
        getWidth = function() return 128 end,
        getHeight = function() return 128 end,
    }
    local mockQuad = { getViewport = function() return 16, 0, 16, 16 end }
    local addedCalls = {}
    love.graphics = love.graphics or {}
    love.graphics.newSpriteBatch = function()
        return {
            add = function(_, ...) table.insert(addedCalls, {...}) end,
        }
    end
    love.graphics.draw = function() end
    love.graphics.setColor = function() end
    love.graphics.getDimensions = function() return 800, 600 end

    package.loaded["engine.core.factory"].getTile = function(id)
        if id == "ts_quad" then
            return { id = "ts_quad", texture = mockTex, _quad = mockQuad, _qw = 16, _qh = 16, flags = {} }
        end
        return { id = id or "void", flags = {} }
    end

    local map = Tilemap.new(4, 4, 32)
    map:setTile(0, 0, "ts_quad")
    map:draw(1, 1)

    eq(#addedCalls, 1, "added 1 quad sprite to batch")
    eq(addedCalls[1][1], mockQuad, "first arg to batch:add is the quad")
    eq(addedCalls[1][5], 2, "scaleX = tileSize(32) / qw(16) = 2")
    eq(addedCalls[1][6], 2, "scaleY = tileSize(32) / qh(16) = 2")

    package.loaded["engine.core.factory"] = prevFactory
    package.loaded["engine.core.camera"]  = prevCamera
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Console UX & REPL ===")
-- ─────────────────────────────────────────────────────────────────────────────
test("Console logs print(), formats tables, splits newlines, resets scroll, and cycles Tab", function()
    local prevTheme = package.loaded["engine.core.theme"]
    package.loaded["engine.core.theme"] = { get = function() return {} end }
    package.loaded["utf8"] = package.loaded["utf8"] or { offset = function(s, n) return #s + n + 1 end }
    package.loaded["engine.core.console"] = nil
    local RealConsole = require("engine.core.console")

    RealConsole.clear()
    RealConsole.scrollOffset = 5
    RealConsole.execute("print('hi', { a = 1 })")
    eq(RealConsole.scrollOffset, 0, "execute resets scrollOffset to 0")
    truthy(#RealConsole.logs >= 2, "logged command and print output")
    truthy(RealConsole.logs[#RealConsole.logs].text:find("a=1") ~= nil, "print formats tables")

    RealConsole.clear()
    RealConsole.log("line1\nline2")
    eq(#RealConsole.logs, 2, "newlines split into separate log lines")
    eq(RealConsole.logs[1].text, "line1")
    eq(RealConsole.logs[2].text, "line2")

    RealConsole.input = "plugin."
    RealConsole.keypressed("tab")
    local first = RealConsole.input
    RealConsole.keypressed("tab")
    local second = RealConsole.input
    truthy(first ~= "plugin." and second ~= first, "Tab cycles through matching commands")

    package.loaded["engine.core.theme"] = prevTheme
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Aether Circuitry Plugin & Tileset ===")
-- ─────────────────────────────────────────────────────────────────────────────
test("Circuit tileset manifest registers all 14 tiles and solid/height flags", function()
    local prevFactory = package.loaded["engine.core.factory"]
    local prevAssets  = package.loaded["engine.core.assets"]
    local prevLoad    = love.filesystem and love.filesystem.load
    local prevNewQuad = love.graphics and love.graphics.newQuad

    love.filesystem = love.filesystem or {}
    love.filesystem.load = function(path) return loadfile(path) end
    love.graphics = love.graphics or {}
    love.graphics.newQuad = function(x, y, w, h) return { x = x, y = y, w = w, h = h } end
    package.loaded["engine.core.assets"] = {
        getImage = function() return { getDimensions = function() return 32, 112 end } end,
    }
    package.loaded["engine.core.factory"] = nil

    local RealFactory = require("engine.core.factory")
    local manifest = dofile("content/tilesets/circuit.lua")
    local count = RealFactory.loadTileset(manifest)
    eq(count, 14, "registered 14 circuit tiles")
    truthy(RealFactory.getTile("ac_barrier").flags.solid == true, "ac_barrier is solid")
    truthy(RealFactory.getTile("ac_barrier").flags.height == 64, "ac_barrier has height 64")
    truthy(RealFactory.getTile("ac_barrier_on").flags.solid == false, "ac_barrier_on is non-solid")
    truthy(RealFactory.getTile("ac_beacon").flags.solid == true, "ac_beacon is solid")

    package.loaded["engine.core.factory"] = prevFactory
    package.loaded["engine.core.assets"]  = prevAssets
    if love.filesystem then love.filesystem.load = prevLoad end
    if love.graphics then love.graphics.newQuad = prevNewQuad end
end)

test("Circuit 10Hz simulation supports full tiles AND 16x16 subTiles", function()
    local Registry = require("engine.ecs.registry")
    local Circuit  = require("content.plugins.circuit")

    Circuit.onMapChange()

    local mockWorld = {
        tileSize = 32,
        subTileSize = 16,
        subDiv = 2,
        layers = { [1] = {} },
        getTileData = function(self, gx, gy, layer)
            local grid = self.layers[layer or 1]
            return grid and grid[gy] and grid[gy][gx] or nil
        end,
        setTile = function(self, gx, gy, typeId, _, layer)
            local l = layer or 1
            self.layers[l] = self.layers[l] or {}
            self.layers[l][gy] = self.layers[l][gy] or {}
            self.layers[l][gy][gx] = self.layers[l][gy][gx] or {}
            self.layers[l][gy][gx].typeId = typeId
        end,
        setSubTile = function(self, gx, gy, sx, sy, typeId, _, layer)
            local l = layer or 1
            self.layers[l] = self.layers[l] or {}
            self.layers[l][gy] = self.layers[l][gy] or {}
            self.layers[l][gy][gx] = self.layers[l][gy][gx] or {}
            local cell = self.layers[l][gy][gx]
            cell.subTiles = cell.subTiles or {}
            cell.subTiles[sy] = cell.subTiles[sy] or {}
            cell.subTiles[sy][sx] = { typeId = typeId }
        end,
    }

    -- Sub-tile circuit inside (0,0) and (1,0): switch(0,0, sx=0,sy=0) -> conduit(0,0, sx=1,sy=0) -> barrier(1,0, sx=0,sy=0)
    mockWorld:setSubTile(0, 0, 0, 0, "ac_switch",  nil, 1)
    mockWorld:setSubTile(0, 0, 1, 0, "ac_conduit", nil, 1)
    mockWorld:setSubTile(1, 0, 0, 0, "ac_barrier", nil, 1)
    -- Plus crystal inverter at full tile (5,5) and pad at (10,10)
    mockWorld:setTile(5, 5, "ac_inverter", nil, 1)
    mockWorld:setTile(10, 10, "ac_pad", nil, 1)

    local eid = Registry.create()
    Registry.add(eid, "Transform", { x = 10 * 32 + 2, y = 10 * 32 + 2, w = 12, h = 12 })

    -- Flip sub-tile switch ON
    truthy(Circuit._toggleSwitchAt(mockWorld, 0, 0, 4, 4), "sub-tile switch toggled on")
    eq(mockWorld:getTileData(0, 0, 1).subTiles[0][0].typeId, "ac_switch_on", "sub-tile flipped to ac_switch_on")

    -- Tick 1: switch=15, inverter=15, pad=15
    Circuit._stepSimulation(mockWorld)
    eq(Circuit._state.prevPower[0][0], 15, "sub-tile switch emits 15")
    eq(Circuit._state.prevPower[10][10], 15, "unpowered inverter emits 15")
    eq(Circuit._state.prevPower[20][20], 15, "occupied pad emits 15")
    eq(mockWorld:getTileData(1, 0, 1).subTiles[0][0].typeId, "ac_barrier", "sub-tile barrier still shut on tick 1")

    -- Tick 2: conduit(1,0) receives 14
    Circuit._stepSimulation(mockWorld)
    eq(Circuit._state.prevPower[0][1], 14, "sub-tile conduit decays to 14")

    -- Tick 3: sub-tile barrier opens
    Circuit._stepSimulation(mockWorld)
    eq(mockWorld:getTileData(1, 0, 1).subTiles[0][0].typeId, "ac_barrier_on", "sub-tile barrier opens on tick 3")

    Registry.remove(eid)
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== DebugOverlay Dev Tool ===")
-- ─────────────────────────────────────────────────────────────────────────────
test("DebugOverlay filterDt, Z-nudge, and click-to-inspect work cleanly", function()
    local Registry     = require("engine.ecs.registry")
    local Camera       = require("engine.core.camera")
    local DebugOverlay = require("engine.core.debug_overlay")

    local prevScreenToWorld = Camera.screenToWorld
    Camera.screenToWorld = function(_, x, y) return x, y end

    local pid = Registry.create()
    Registry.add(pid, "Transform", { x = 32, y = 48, z = 0, w = 16, h = 16 })
    local mockGame = {
        playerId = pid,
        world = {
            tileSize = 16,
            getTileData = function() return nil end,
        },
    }

    -- Disabled: filterDt passes dt through unchanged
    DebugOverlay.enabled = false
    eq(DebugOverlay.filterDt(0.016), 0.016, "disabled passes dt through")

    -- Enabled + paused + step
    DebugOverlay.toggle()
    DebugOverlay.sim.paused = true
    eq(DebugOverlay.filterDt(0.016), 0, "paused returns 0")
    DebugOverlay.sim.stepRequested = true
    eq(DebugOverlay.filterDt(0.016), DebugOverlay.sim.stepDt, "step returns stepDt")
    DebugOverlay.endUpdate()
    eq(DebugOverlay.filterDt(0.016), 0, "endUpdate clears stepRequested")

    -- TimeScale
    DebugOverlay.sim.paused = false
    DebugOverlay.sim.timeScale = 0.5
    eq(DebugOverlay.filterDt(0.1), 0.05, "timeScale scales dt")
    DebugOverlay.sim.timeScale = 1.0

    -- Z-nudge & reset
    truthy(DebugOverlay.nudgePlayerZ(mockGame, 16), "nudgePlayerZ +16")
    eq(Registry.get(pid, "Transform").z, 16, "player z is 16")
    truthy(DebugOverlay.nudgePlayerZ(mockGame, -24), "nudgePlayerZ -24 clamps at 0")
    eq(Registry.get(pid, "Transform").z, 0, "player z clamped to 0")

    -- Click-to-inspect (elevated entity)
    Registry.get(pid, "Transform").z = 8
    DebugOverlay.interactive = true
    DebugOverlay._buttons = {}
    -- Entity is at x=32..48, visual y = 48 - 8 = 40..56
    truthy(DebugOverlay.mousepressed(40, 44, 1, mockGame), "click hits elevated entity")
    eq(DebugOverlay.inspected.entityId, pid, "inspected entityId matches player")

    DebugOverlay.enabled = false
    DebugOverlay.interactive = false
    Camera.screenToWorld = prevScreenToWorld
    Registry.remove(pid)
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Engine Bugfix Regressions ===")
-- ─────────────────────────────────────────────────────────────────────────────
test("AnimationControllerSystem reaches 5th/6th fallback keys and MovementSystem respects z tolerance", function()
    local Registry = require("engine.ecs.registry")
    local Systems  = require("engine.ecs.systems")

    -- 1. Fallback animation test (only 'default' present when idle)
    local animCalled = nil
    local aid = Registry.create()
    Registry.add(aid, "Velocity", { dx = 0, dy = 0, facing = "down", baseSpeed = 100 })
    Registry.add(aid, "Animator", {
        current = nil,
        animations = {
            default = { gotoFrame = function(_, f) animCalled = f end, update = function() end },
        },
    })
    Systems.AnimationControllerSystem()
    eq(Registry.get(aid, "Animator").current, "default", "idle falls back to 6th arg 'default'")
    eq(animCalled, 1, "gotoFrame(1) called on fallback")
    Registry.remove(aid)

    -- 2. Entity z-tolerance collision test
    local mockWorld = {
        tileSize = 16,
        isSolidPixel = function() return false end,
        getTileData  = function() return nil end,
    }
    local blocker = Registry.create()
    Registry.add(blocker, "Transform", { x = 16, y = 0, z = 0, w = 16, h = 16 })
    Registry.add(blocker, "Collider",  { ox = 0, oy = 0, w = 16, h = 16 })

    local mover = Registry.create()
    Registry.add(mover, "Transform", { x = 0, y = 0, z = 2, w = 16, h = 16 })
    Registry.add(mover, "Collider",  { ox = 0, oy = 0, w = 16, h = 16 })
    Registry.add(mover, "Velocity",  { dx = 1, dy = 0, baseSpeed = 100 })

    Systems.MovementSystem(0.1, mockWorld)
    eq(Registry.get(mover, "Transform").x, 0, "z=2 entity blocked by z=0 entity within tolerance")

    Registry.get(mover, "Transform").z = 20
    Systems.MovementSystem(0.1, mockWorld)
    truthy(Registry.get(mover, "Transform").x > 0, "z=20 entity clears z=0 entity")

    Registry.remove(blocker)
    Registry.remove(mover)
end)

test("Circuit onMapChange clears state and Transition ignores Layer 4 scene tiles", function()
    local Circuit = require("content.plugins.circuit")
    Circuit._state.switchOn[1] = { [1] = true }
    Circuit._state.prevPower[1] = { [1] = 15 }
    Circuit.onMapChange("map2")
    eq(next(Circuit._state.switchOn), nil, "onMapChange clears switchOn")
    eq(next(Circuit._state.prevPower), nil, "onMapChange clears prevPower")

    local prevAssets = package.loaded["engine.core.assets"]
    local prevFactory = package.loaded["engine.core.factory"]
    package.loaded["engine.core.assets"] = {
        getMapData = function()
            return {
                tiles = {
                    { id = "scene", x = 3, y = 4, layer = 4, flags = { linkId = "A" } },
                    { id = "scene", x = 7, y = 8, layer = 2, flags = { linkId = "A" } },
                }
            }
        end
    }
    package.loaded["engine.core.factory"] = {
        getTile = function() return { flags = { linkId = "A" } } end
    }
    package.loaded["engine.core.transition"] = nil
    local Transition = require("engine.core.transition")
    local rx, ry = Transition.findReturnTile("other_map", "map1", "A")
    eq(rx, 7, "ignores layer 4 and finds layer 2 scene tile x")
    eq(ry, 8, "ignores layer 4 and finds layer 2 scene tile y")

    package.loaded["engine.core.assets"] = prevAssets
    package.loaded["engine.core.factory"] = prevFactory
end)

test("PluginLoader.keypressed respects keyPriority so redstone toggles levers before grass prompt", function()
    local PluginLoader = require("engine.core.plugin_loader")
    local coreCalled = false
    local rsCalled = false

    local prevPlugins, prevOrder, prevEnabled = PluginLoader.plugins, PluginLoader.order, PluginLoader.enabled
    PluginLoader.plugins = {
        core_rpg = { keyPriority = 100, onKeypressed = function() coreCalled = true; return true end },
        redstone = { onKeypressed = function() rsCalled = true; return true end },
    }
    PluginLoader.order   = { "core_rpg", "redstone" }
    PluginLoader.enabled = { core_rpg = true, redstone = true }

    truthy(PluginLoader.keypressed("e"), "keypressed returns true")
    truthy(rsCalled, "redstone (priority 50) runs before core_rpg (priority 100)")
    falsy(coreCalled, "core_rpg grass prompt is not triggered when redstone consumes E")

    PluginLoader.plugins, PluginLoader.order, PluginLoader.enabled = prevPlugins, prevOrder, prevEnabled
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== UI Pack, MenuRuntime & CutsceneEditor ===")
-- ─────────────────────────────────────────────────────────────────────────────
test("UI Pack loads content/ui/pack.lua with 9-slice and icon quads", function()
    local prevAssets = package.loaded["engine.core.assets"]
    local prevNewQuad = love.graphics and love.graphics.newQuad
    love.graphics = love.graphics or {}
    love.graphics.newQuad = function(x, y, w, h) return { x = x, y = y, w = w, h = h } end
    package.loaded["engine.core.assets"] = {
        getImage = function() return { getDimensions = function() return 128, 64 end } end,
    }
    package.loaded["engine.ui.pack"] = nil
    local Pack = require("engine.ui.pack")
    truthy(Pack.load("content/ui/pack.lua"), "loads content/ui/pack.lua")
    truthy(Pack.has("panel_dark"), "has 9-slice panel_dark")
    truthy(Pack.has("btn_normal"), "has 9-slice btn_normal")
    truthy(Pack.has("icon_play"), "has icon_play")
    eq(#Pack.elements.panel_dark._quads, 3, "panel_dark builds 3x3 9-slice quads")

    package.loaded["engine.core.assets"] = prevAssets
    if love.graphics then love.graphics.newQuad = prevNewQuad end
end)

test("MenuRuntime loads title/pause JSON menus and dispatches resume/open_menu", function()
    local MenuRuntime = require("engine.ui.menu_runtime")
    truthy(MenuRuntime.open("title"), "opens title.json")
    eq(MenuRuntime.activeId, "title", "activeId is title")
    truthy(#MenuRuntime.activeMenu.widgets >= 4, "title menu has widgets")
    truthy(MenuRuntime.dispatchAction("open_menu:pause"), "switches to pause.json")
    eq(MenuRuntime.activeId, "pause", "activeId is pause")
    truthy(MenuRuntime.dispatchAction("resume"), "resume closes active menu")
    falsy(MenuRuntime.isActive(), "menu closed after resume")
end)

test("CutsceneEditor saves and loads JSON cutscene steps cleanly", function()
    local CutsceneEditor = require("tools.directors_cut.editor")
    local sampleSteps = {
        { type = "cam", x = 100, y = 200, zoom = 2, duration = 1.0, ease = "inOut" },
        { type = "wait", duration = 0.5 },
    }
    local ok = CutsceneEditor.save("_test_cutscene", sampleSteps)
    truthy(ok, "saves _test_cutscene.json")
    local loaded = CutsceneEditor.load("_test_cutscene")
    eq(#loaded, 2, "loaded 2 steps")
    eq(loaded[1].type, "cam", "step 1 is cam")
    eq(loaded[1].x, 100, "step 1 x=100")
    os.remove("content/cutscenes/_test_cutscene.json")
end)

-- ─────────────────────────────────────────────────────────────────────────────
print("\n=== Summary ===")
-- ─────────────────────────────────────────────────────────────────────────────
print(string.format("  Passed: %d  |  Failed: %d  |  Total: %d",
    PASS, FAIL, PASS + FAIL))

if FAIL > 0 then
    print("\nFailed tests:")
    for _, e in ipairs(ERRORS) do
        print("  - " .. e.name)
    end
    os.exit(1)
else
    print("\nAll tests passed.")
    os.exit(0)
end
