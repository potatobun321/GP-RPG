local Registry = require('engine.ecs.registry')
local Factory  = require('engine.core.factory')
local Context  = require('engine.core.context')

local _Theme, _Camera
local function getTheme()  if not _Theme  then _Theme  = require('engine.core.theme') end; return _Theme end
local function getCamera() if not _Camera then _Camera = require('engine.core.camera') end; return _Camera end

local CHUNK_SIZE = 16

local Tilemap = {}
Tilemap.__index = Tilemap
Tilemap.MAX_LAYERS = 4
Tilemap.MIN_SUBTILE_SIZE = 16
Tilemap.MAX_TILE_SIZE = 128

function Tilemap.new(w, h, size)
    local self = setmetatable({}, Tilemap)
    self.width    = w    or 31
    self.height   = h    or 31
    self.tileSize = math.max(Tilemap.MIN_SUBTILE_SIZE, math.min(Tilemap.MAX_TILE_SIZE, size or 32))
    self.subTileSize = Tilemap.MIN_SUBTILE_SIZE
    self.subDiv   = math.max(1, math.floor(self.tileSize / self.subTileSize))
    self.layers   = { {}, {}, {}, {} }
    self.grid     = self.layers[1]
    self.entities = {}
    self.chunks   = {}
    self.dirtyChunks = {}
    self.animClocks  = {}
    self._needsFullRebuild = true
    return self
end

function Tilemap:clear()
    local toRemove = {}
    for id, comps in pairs(Registry.entities) do
        if not comps.Persistent then
            table.insert(toRemove, id)
        end
    end
    for _, id in ipairs(toRemove) do
        Registry.remove(id)
    end
    self.layers = { {}, {}, {}, {} }
    self.grid   = self.layers[1]
    self.entities = {}
    self.chunks = {}
    self.dirtyChunks = {}
    self.animClocks = {}
    self._needsFullRebuild = true
    Context.mapDirty = true
end

function Tilemap:saveMap(mapName)
    local mapData = {
        name = mapName,
        width = self.width,
        height = self.height,
        tileSize = self.tileSize,
        zoomLevel = require('engine.core.camera').profiles.gameplay.zoomLevel,
        customBounds = require('engine.core.camera').customBounds,
        tiles = {}
    }
    if self.entities and #self.entities > 0 then
        mapData.entities = self.entities
    end
    
    local function flagsMatch(f1, f2)
        if f1 == nil and f2 == nil then return true end
        if f1 == nil or f2 == nil then return false end
        for k, v in pairs(f1) do if f2[k] ~= v then return false end end
        for k, v in pairs(f2) do if f1[k] ~= v then return false end end
        return true
    end

    for layer = 1, Tilemap.MAX_LAYERS do
        local grid = self.layers[layer]
        local layerTag = (layer > 1) and layer or nil
        for y, row in pairs(grid) do
            local sortedRow = {}
            for x, tdata in pairs(row) do
                if tdata.typeId then
                    local tDef = Factory.getTile(tdata.typeId)
                    local defaults = tDef.flags or {}
                    local customFlags = nil
                    if tdata.flags then
                        for k, v in pairs(tdata.flags) do
                            if defaults[k] ~= v then
                                if not customFlags then customFlags = {} end
                                customFlags[k] = v
                            end
                        end
                    end
                    table.insert(sortedRow, {x = x, id = tdata.typeId, flags = customFlags})
                end
                if tdata.subTiles then
                    for sy, subRow in pairs(tdata.subTiles) do
                        for sx, sub in pairs(subRow) do
                            local sDef = Factory.getTile(sub.typeId)
                            local defaults = sDef.flags or {}
                            local subFlags = nil
                            if sub.flags then
                                for k, v in pairs(sub.flags) do
                                    if defaults[k] ~= v then
                                        if not subFlags then subFlags = {} end
                                        subFlags[k] = v
                                    end
                                end
                            end
                            mapData.subTiles = mapData.subTiles or {}
                            table.insert(mapData.subTiles, {
                                gx = x, gy = y, sx = sx, sy = sy,
                                id = sub.typeId, flags = subFlags, layer = layerTag
                            })
                        end
                    end
                end
            end
            table.sort(sortedRow, function(a, b) return a.x < b.x end)
            
            local run = nil
            for _, t in ipairs(sortedRow) do
                if not run then
                    run = {x = t.x, y = y, len = 1, id = t.id, flags = t.flags, layer = layerTag}
                elseif t.x == run.x + run.len and t.id == run.id and flagsMatch(t.flags, run.flags) then
                    run.len = run.len + 1
                else
                    table.insert(mapData.tiles, run)
                    run = {x = t.x, y = y, len = 1, id = t.id, flags = t.flags, layer = layerTag}
                end
            end
            if run then table.insert(mapData.tiles, run) end
        end
    end
    
    local json = require('lib.json')
    local str = json.encode(mapData)
    
    local devPath = love.filesystem.getSource() .. "/content/maps/" .. mapName .. ".json"
    local f, err = io.open(devPath, "w")
    if f then
        f:write(str)
        f:close()
        print("Saved map (dev mode): " .. devPath)
    else
        love.filesystem.createDirectory("maps")
        local success, msg = love.filesystem.write("maps/" .. mapName .. ".json", str)
        if success then
            print("Saved map (save dir): maps/" .. mapName .. ".json")
        else
            print("Failed to save map: " .. tostring(msg))
        end
    end
    if Context.editor then Context.editor.hasUnsavedEdits = false end
end

function Tilemap:loadMap(mapName)
    self:clear()
    
    local Assets = require('engine.core.assets')
    local mapData = Assets.getMapData(mapName)
    
    if not mapData then
        print("Error: Map '" .. mapName .. "' not found.")
        return false
    end
    self.width = mapData.width
    self.height = mapData.height
    self.tileSize = math.max(Tilemap.MIN_SUBTILE_SIZE, math.min(Tilemap.MAX_TILE_SIZE, mapData.tileSize or 32))
    self.subTileSize = Tilemap.MIN_SUBTILE_SIZE
    self.subDiv = math.max(1, math.floor(self.tileSize / self.subTileSize))
    
    self.mapZoomLevel = nil
    if mapData.zoomLevel then
        self.mapZoomLevel = mapData.zoomLevel
    elseif mapData.baseScale then
        -- Legacy support: convert baseScale float directly to discrete zoomLevel ladder
        self.mapZoomLevel = math.floor(mapData.baseScale - 1.0 + 0.5)
    end
    self.customBounds = mapData.customBounds or nil
    
    for k, v in pairs(mapData.tiles) do
        if type(k) == "string" then
            local x, y = k:match("([^,]+),([^,]+)")
            x, y = tonumber(x), tonumber(y)
            local typeId = type(v) == "string" and v or v.id
            local customFlags = type(v) == "table" and v.flags or nil
            local layer = type(v) == "table" and v.layer or 1
            self:setTile(x, y, typeId, customFlags, layer)
        else
            local x, y = v.x, v.y
            local length = v.len or 1
            local layer = v.layer or 1
            for i = 0, length - 1 do
                self:setTile(x + i, y, v.id, v.flags, layer)
            end
        end
    end
    if mapData.subTiles then
        for _, s in ipairs(mapData.subTiles) do
            self:setSubTile(s.gx, s.gy, s.sx, s.sy, s.id, s.flags, s.layer or 1)
        end
    end
    Context.mapDirty = true
    self._needsFullRebuild = true
    self.entities = mapData.entities or {}
    for _, entDef in ipairs(self.entities) do
        Factory.spawnMapEntity(entDef, self.tileSize)
    end
    if Context.editor then Context.editor.hasUnsavedEdits = false end
    print("Loaded map: " .. mapName)
end

function Tilemap:getTileData(gx, gy, layer)
    local l = layer or 1
    local grid = self.layers[l]
    if grid and grid[gy] and grid[gy][gx] then
        return grid[gy][gx]
    end
    return nil
end

function Tilemap:setTile(gx, gy, typeId, customFlags, layer)
    local l = math.max(1, math.min(Tilemap.MAX_LAYERS, layer or 1))
    local grid = self.layers[l]

    if typeId == nil then
        local existing = grid[gy] and grid[gy][gx]
        if existing then
            if existing.subTiles then
                existing.typeId = nil
                existing.flags = nil
            else
                grid[gy][gx] = nil
            end
        end
        local cx = math.floor(gx / CHUNK_SIZE)
        local cy = math.floor(gy / CHUNK_SIZE)
        self.dirtyChunks[cy] = self.dirtyChunks[cy] or {}
        self.dirtyChunks[cy][cx] = true
        Context.mapDirty = true
        return
    end

    if not grid[gy] then grid[gy] = {} end
    
    local currentMinX = -math.floor(self.width / 2)
    local currentMaxX = math.ceil(self.width / 2) - 1
    local currentMinY = -math.floor(self.height / 2)
    local currentMaxY = math.ceil(self.height / 2) - 1

    if gx < currentMinX or gx > currentMaxX then
        local newMinX = math.min(currentMinX, gx)
        local newMaxX = math.max(currentMaxX, gx)
        self.width = math.max(math.abs(newMinX) * 2, (newMaxX + 1) * 2)
    end
    if gy < currentMinY or gy > currentMaxY then
        local newMinY = math.min(currentMinY, gy)
        local newMaxY = math.max(currentMaxY, gy)
        self.height = math.max(math.abs(newMinY) * 2, (newMaxY + 1) * 2)
    end

    local tpl = Factory.getTile(typeId)
    local finalFlags = {}
    for k, v in pairs(tpl.flags or {}) do finalFlags[k] = v end
    if customFlags then
        for k, v in pairs(customFlags) do finalFlags[k] = v end
    end
    
    local existingSub = grid[gy][gx] and grid[gy][gx].subTiles
    grid[gy][gx] = { typeId = typeId, flags = finalFlags, gridX = gx, gridY = gy, layer = l, subTiles = existingSub }
    local cx = math.floor(gx / CHUNK_SIZE)
    local cy = math.floor(gy / CHUNK_SIZE)
    self.dirtyChunks[cy] = self.dirtyChunks[cy] or {}
    self.dirtyChunks[cy][cx] = true
    Context.mapDirty = true
end

function Tilemap:getSubTileData(gx, gy, sx, sy, layer)
    local cell = self:getTileData(gx, gy, layer)
    if cell and cell.subTiles and cell.subTiles[sy] then
        return cell.subTiles[sy][sx]
    end
    return nil
end

function Tilemap:setSubTile(gx, gy, sx, sy, typeId, customFlags, layer)
    local l = math.max(1, math.min(Tilemap.MAX_LAYERS, layer or 1))
    local subDiv = self.subDiv or 1
    if sx < 0 or sx >= subDiv or sy < 0 or sy >= subDiv then
        return false
    end

    local grid = self.layers[l]
    local cell = grid[gy] and grid[gy][gx]

    if typeId == nil then
        if cell and cell.subTiles and cell.subTiles[sy] then
            cell.subTiles[sy][sx] = nil
            if next(cell.subTiles[sy]) == nil then
                cell.subTiles[sy] = nil
            end
            if next(cell.subTiles) == nil then
                cell.subTiles = nil
                if l > 1 and not cell.typeId then
                    grid[gy][gx] = nil
                end
            end
            local cx = math.floor(gx / CHUNK_SIZE)
            local cy = math.floor(gy / CHUNK_SIZE)
            self.dirtyChunks[cy] = self.dirtyChunks[cy] or {}
            self.dirtyChunks[cy][cx] = true
            Context.mapDirty = true
        end
        return true
    end

    if not cell then
        if l == 1 then
            self:setTile(gx, gy, "void", nil, 1)
            cell = grid[gy][gx]
        else
            if not grid[gy] then grid[gy] = {} end
            cell = { typeId = nil, flags = nil, gridX = gx, gridY = gy, layer = l }
            grid[gy][gx] = cell
        end
    end

    local tpl = Factory.getTile(typeId)
    local finalFlags = {}
    for k, v in pairs(tpl.flags or {}) do finalFlags[k] = v end
    if customFlags then
        for k, v in pairs(customFlags) do finalFlags[k] = v end
    end

    cell.subTiles = cell.subTiles or {}
    cell.subTiles[sy] = cell.subTiles[sy] or {}
    cell.subTiles[sy][sx] = { typeId = typeId, flags = finalFlags, sx = sx, sy = sy }

    local cx = math.floor(gx / CHUNK_SIZE)
    local cy = math.floor(gy / CHUNK_SIZE)
    self.dirtyChunks[cy] = self.dirtyChunks[cy] or {}
    self.dirtyChunks[cy][cx] = true
    Context.mapDirty = true
    return true
end

local function isTileSolidForZ(tdata, ez)
    if not tdata or not tdata.flags then return false end
    local tz = tdata.flags.z or 0
    local th = tdata.flags.height
    if tdata.flags.solid then
        if th and th > 0 then
            return ez < (tz + th)
        end
        if tz > 0 then
            return ez < tz
        end
        return ez <= 0
    elseif tz > 0 and ez < tz then
        return true
    end
    return false
end

local function isSubTilesSolidForZ(cell, px, py, w, h, gx, gy, tileSize, subSize, subDiv, ez)
    if not cell or not cell.subTiles then return false end
    local tileLeft = gx * tileSize
    local tileTop  = gy * tileSize
    local minSx = math.max(0, math.floor((px - tileLeft) / subSize))
    local maxSx = math.min(subDiv - 1, math.floor((px + w - 0.01 - tileLeft) / subSize))
    local minSy = math.max(0, math.floor((py - tileTop) / subSize))
    local maxSy = math.min(subDiv - 1, math.floor((py + h - 0.01 - tileTop) / subSize))

    for sy = minSy, maxSy do
        local subRow = cell.subTiles[sy]
        if subRow then
            for sx = minSx, maxSx do
                local sub = subRow[sx]
                if sub and isTileSolidForZ(sub, ez) then
                    return true
                end
            end
        end
    end
    return false
end

function Tilemap:getEffectiveTileAtPixel(px, py, entityZ)
    local gx = math.floor(px / self.tileSize)
    local gy = math.floor(py / self.tileSize)
    local subSize = self.subTileSize or Tilemap.MIN_SUBTILE_SIZE
    local subDiv  = self.subDiv or 1
    local sx = math.max(0, math.min(subDiv - 1, math.floor((px - gx * self.tileSize) / subSize)))
    local sy = math.max(0, math.min(subDiv - 1, math.floor((py - gy * self.tileSize) / subSize)))

    -- Check Layers 3 down to 1 (Layer 4 is Overhead/Canopy, never overrides ground effects)
    for l = 3, 1, -1 do
        local cell = self:getTileData(gx, gy, l)
        if cell then
            if cell.subTiles and cell.subTiles[sy] and cell.subTiles[sy][sx] then
                return cell.subTiles[sy][sx]
            end
            if cell.typeId then
                return cell
            end
        end
    end
    return nil
end

function Tilemap:isSolidPixel(px, py, w, h, entityZ)
    local ez = entityZ or 0
    local minX = math.floor(px / self.tileSize)
    local maxX = math.floor((px + w - 0.01) / self.tileSize)
    local minY = math.floor(py / self.tileSize)
    local maxY = math.floor((py + h - 0.01) / self.tileSize)
    local subSize = self.subTileSize or Tilemap.MIN_SUBTILE_SIZE
    local subDiv  = self.subDiv or 1
    
    for gy = minY, maxY do
        for gx = minX, maxX do
            local base = self:getTileData(gx, gy, 1)
            if not base then return true end
            if isTileSolidForZ(base, ez) then return true end
            if isSubTilesSolidForZ(base, px, py, w, h, gx, gy, self.tileSize, subSize, subDiv, ez) then
                return true
            end
            -- Layers 2 and 3 collide (Layer 4 is Overhead/Canopy, always walkable underneath)
            for l = 2, 3 do
                local upper = self:getTileData(gx, gy, l)
                if upper then
                    if isTileSolidForZ(upper, ez) then return true end
                    if isSubTilesSolidForZ(upper, px, py, w, h, gx, gy, self.tileSize, subSize, subDiv, ez) then
                        return true
                    end
                end
            end
        end
    end
    return false
end

local DEFAULT_UNTEXTURED_COLOR = {1, 0, 1}

local function buildTileQuads(texture, animDef)
    if animDef._cachedQuads and animDef._cachedTex == texture then
        return animDef._cachedQuads
    end

    local fw = animDef.frameW or 32
    local fh = animDef.frameH or 32
    local l  = animDef.left or 0
    local t  = animDef.top or 0
    local b  = animDef.border or 0
    local iw, ih = texture:getDimensions()

    local coords = {}
    if type(animDef.frames) == "string" then
        local nums = {}
        for n in animDef.frames:gmatch("%d+") do
            table.insert(nums, tonumber(n))
        end
        for i = 1, #nums - 1, 2 do
            table.insert(coords, { nums[i], nums[i + 1] })
        end
    elseif type(animDef.frames) == "table" then
        for _, f in ipairs(animDef.frames) do
            if type(f) == "table" and f[1] and f[2] then
                table.insert(coords, { f[1], f[2] })
            end
        end
    end

    local quads = {}
    for _, c in ipairs(coords) do
        local col, row = c[1], c[2]
        local qx = l + (col - 1) * fw + col * b
        local qy = t + (row - 1) * fh + row * b
        table.insert(quads, love.graphics.newQuad(qx, qy, fw, fh, iw, ih))
    end

    if #quads == 0 then
        table.insert(quads, love.graphics.newQuad(0, 0, fw, fh, iw, ih))
    end

    animDef._cachedQuads = quads
    animDef._cachedTex = texture
    return quads
end

local function addTileVisual(self, layerChunk, typeId, px, py, drawSize, gx, gy, maxSprites, isSub)
    local tpl = Factory.getTile(typeId)
    if tpl.texture and tpl.animation then
        local quads = buildTileQuads(tpl.texture, tpl.animation)
        local clock = self.animClocks[typeId]
        if not clock then
            clock = {
                quads    = quads,
                duration = tpl.animation.duration or 0.2,
                mode     = tpl.animation.mode or "loop",
                dir      = 1,
                timer    = 0,
                frame    = 1,
            }
            self.animClocks[typeId] = clock
        end

        local group = layerChunk.animGroups[typeId]
        if not group then
            group = {
                batch   = love.graphics.newSpriteBatch(tpl.texture, maxSprites, "dynamic"),
                clock   = clock,
                entries = {},
            }
            layerChunk.animGroups[typeId] = group
        end
        local offset = 0
        local phase = tpl.animation.phase
        if #quads > 1 then
            if phase == "noise" then
                offset = math.floor(love.math.noise(gx * 0.25, gy * 0.25) * #quads)
            elseif phase == "random" then
                offset = love.math.random(0, #quads - 1)
            end
        end
        local fw = tpl.animation.frameW or tpl.texture:getWidth()
        local fh = tpl.animation.frameH or tpl.texture:getHeight()
        local sx = drawSize / fw
        local sy = drawSize / fh
        local initIdx = ((clock.frame - 1 + offset) % #quads) + 1
        local spriteId = group.batch:add(quads[initIdx], px, py, 0, sx, sy)
        table.insert(group.entries, { id = spriteId, px = px, py = py, sx = sx, sy = sy, offset = offset })
    elseif tpl.texture then
        local targetMap = (isSub and layerChunk.subTileBatches) or layerChunk.tileBatches
        local batch = targetMap[tpl.texture]
        if not batch then
            batch = love.graphics.newSpriteBatch(tpl.texture, maxSprites, "static")
            targetMap[tpl.texture] = batch
        end
        if tpl._quad then
            local qw = tpl._qw or select(3, tpl._quad:getViewport())
            local qh = tpl._qh or select(4, tpl._quad:getViewport())
            batch:add(tpl._quad, px, py, 0, drawSize / qw, drawSize / qh)
        else
            local scaleX = drawSize / tpl.texture:getWidth()
            local scaleY = drawSize / tpl.texture:getHeight()
            batch:add(px, py, 0, scaleX, scaleY)
        end
    else
        table.insert(layerChunk.untextured, { px = px, py = py, size = drawSize, tpl = tpl })
    end
end

local function rebuildChunk(self, cx, cy)
    self.chunks[cy] = self.chunks[cy] or {}
    local chunk = {
        layerData = {},
    }
    self.chunks[cy][cx] = chunk

    local startX = cx * CHUNK_SIZE
    local startY = cy * CHUNK_SIZE
    local endX   = startX + CHUNK_SIZE - 1
    local endY   = startY + CHUNK_SIZE - 1
    local subSize = self.subTileSize or Tilemap.MIN_SUBTILE_SIZE

    for l = 1, Tilemap.MAX_LAYERS do
        local grid = self.layers[l]
        local totalSprites = 0
        for gy = startY, endY do
            local row = grid[gy]
            if row then
                for gx = startX, endX do
                    local tdata = row[gx]
                    if tdata then
                        if tdata.typeId then totalSprites = totalSprites + 1 end
                        if tdata.subTiles then
                            for _, subRow in pairs(tdata.subTiles) do
                                for _ in pairs(subRow) do
                                    totalSprites = totalSprites + 1
                                end
                            end
                        end
                    end
                end
            end
        end

        if totalSprites > 0 then
            local maxSprites = math.max(CHUNK_SIZE * CHUNK_SIZE, totalSprites)
            local layerChunk = { tileBatches = {}, subTileBatches = {}, animGroups = {}, untextured = {} }
            chunk.layerData[l] = layerChunk

            for gy = startY, endY do
                local row = grid[gy]
                if row then
                    for gx = startX, endX do
                        local tdata = row[gx]
                        if tdata then
                            local px = gx * self.tileSize
                            local py = gy * self.tileSize
                            if tdata.typeId then
                                addTileVisual(self, layerChunk, tdata.typeId, px, py, self.tileSize, gx, gy, maxSprites, false)
                            end
                            if tdata.subTiles then
                                for sy, subRow in pairs(tdata.subTiles) do
                                    for sx, sub in pairs(subRow) do
                                        addTileVisual(
                                            self, layerChunk, sub.typeId,
                                            px + sx * subSize, py + sy * subSize,
                                            subSize, gx, gy, maxSprites, true
                                        )
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function Tilemap:update(dt)
    if not self.animClocks then return end
    local advanced = nil
    for typeId, clock in pairs(self.animClocks) do
        local n = #clock.quads
        if n > 1 and clock.duration > 0 then
            clock.timer = clock.timer + dt
            if clock.timer >= clock.duration then
                clock.timer = clock.timer - clock.duration
                if clock.mode == "pingpong" then
                    local nxt = clock.frame + clock.dir
                    if nxt > n then
                        clock.dir = -1
                        nxt = math.max(1, n - 1)
                    elseif nxt < 1 then
                        clock.dir = 1
                        nxt = math.min(n, 2)
                    end
                    clock.frame = nxt
                else
                    clock.frame = (clock.frame % n) + 1
                end
                advanced = advanced or {}
                advanced[typeId] = clock
            end
        end
    end
    if not advanced then return end

    local Camera = getCamera()
    local sw, sh = love.graphics.getDimensions()
    local x0, y0 = Camera:screenToWorld(0, 0)
    local x1, y1 = Camera:screenToWorld(sw, sh)
    local chunkPx = CHUNK_SIZE * self.tileSize
    local minCx = math.floor(x0 / chunkPx)
    local maxCx = math.floor(x1 / chunkPx)
    local minCy = math.floor(y0 / chunkPx)
    local maxCy = math.floor(y1 / chunkPx)

    for cy = minCy, maxCy do
        local row = self.chunks[cy]
        if row then
            for cx = minCx, maxCx do
                local chunk = row[cx]
                if chunk and chunk.layerData then
                    for _, layerChunk in pairs(chunk.layerData) do
                        for typeId, clock in pairs(advanced) do
                            local group = layerChunk.animGroups[typeId]
                            if group then
                                local n = #clock.quads
                                for _, entry in ipairs(group.entries) do
                                    local idx = ((clock.frame - 1 + (entry.offset or 0)) % n) + 1
                                    group.batch:set(entry.id, clock.quads[idx], entry.px, entry.py, 0, entry.sx, entry.sy)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

function Tilemap:draw(minLayer, maxLayer, layerAlphas)
    if Context.mapDirty then
        if self._needsFullRebuild then
            self.chunks = {}
            self.dirtyChunks = {}
            self.animClocks = {}
            for l = 1, Tilemap.MAX_LAYERS do
                for gy, row in pairs(self.layers[l]) do
                    local cy = math.floor(gy / CHUNK_SIZE)
                    for gx in pairs(row) do
                        local cx = math.floor(gx / CHUNK_SIZE)
                        self.dirtyChunks[cy] = self.dirtyChunks[cy] or {}
                        self.dirtyChunks[cy][cx] = true
                    end
                end
            end
            self._needsFullRebuild = false
        end
        for cy, cols in pairs(self.dirtyChunks) do
            for cx in pairs(cols) do
                rebuildChunk(self, cx, cy)
            end
        end
        self.dirtyChunks = {}
        Context.mapDirty = false
    end

    local lMin = math.max(1, minLayer or 1)
    local lMax = math.min(Tilemap.MAX_LAYERS, maxLayer or Tilemap.MAX_LAYERS)

    local colors = getTheme().get()
    local Camera = getCamera()
    local sw, sh = love.graphics.getDimensions()
    local x0, y0 = Camera:screenToWorld(0, 0)
    local x1, y1 = Camera:screenToWorld(sw, sh)
    local chunkPx = CHUNK_SIZE * self.tileSize
    local minCx = math.floor(x0 / chunkPx)
    local maxCx = math.floor(x1 / chunkPx)
    local minCy = math.floor(y0 / chunkPx)
    local maxCy = math.floor(y1 / chunkPx)

    for l = lMin, lMax do
        local alpha = (layerAlphas and layerAlphas[l]) or 1
        if alpha > 0 then
            love.graphics.setColor(1, 1, 1, alpha)
            for cy = minCy, maxCy do
                local row = self.chunks[cy]
                if row then
                    for cx = minCx, maxCx do
                        local chunk = row[cx]
                        local layerChunk = chunk and chunk.layerData and chunk.layerData[l]
                        if layerChunk then
                            love.graphics.setColor(1, 1, 1, alpha)
                            for _, batch in pairs(layerChunk.tileBatches) do
                                love.graphics.draw(batch, 0, 0)
                            end
                            for _, group in pairs(layerChunk.animGroups) do
                                love.graphics.draw(group.batch, 0, 0)
                            end
                            for _, t in ipairs(layerChunk.untextured) do
                                local c = colors[t.tpl.colorKey] or DEFAULT_UNTEXTURED_COLOR
                                local sz = t.size or self.tileSize
                                if t.tpl.draw_style == "line" then
                                    love.graphics.setColor(c[1], c[2], c[3], 0.2 * alpha)
                                    love.graphics.rectangle("line", t.px, t.py, sz, sz)
                                else
                                    love.graphics.setColor(c[1], c[2], c[3], (c[4] or 1) * alpha)
                                    love.graphics.rectangle("fill", t.px, t.py, sz, sz)
                                end
                            end
                            if layerChunk.subTileBatches then
                                love.graphics.setColor(1, 1, 1, alpha)
                                for _, batch in pairs(layerChunk.subTileBatches) do
                                    love.graphics.draw(batch, 0, 0)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    love.graphics.setColor(1, 1, 1, 1)
end

return Tilemap