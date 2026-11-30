-- engine/ui/pack.lua
-- Loads PNG UI packs (9-slice panels, buttons, icons) with automatic fallback.

local Assets = require('engine.core.assets')

local Pack = {
    loaded   = false,
    texture  = nil,
    elements = {},
}

local function buildNineQuads(el, imgW, imgH)
    local l, t, r, b = el.nineSlice[1], el.nineSlice[2], el.nineSlice[3], el.nineSlice[4]
    local cw = math.max(1, el.w - l - r)
    local ch = math.max(1, el.h - t - b)
    local x, y = el.x, el.y
    local xs = { x, x + l, x + l + cw }
    local ys = { y, y + t, y + t + ch }
    local ws = { l, cw, r }
    local hs = { t, ch, b }
    local quads = {}
    for row = 1, 3 do
        quads[row] = {}
        for col = 1, 3 do
            quads[row][col] = love.graphics.newQuad(xs[col], ys[row], ws[col], hs[row], imgW, imgH)
        end
    end
    el._quads = quads
    el._l, el._t, el._r, el._b = l, t, r, b
    el._cw, el._ch = cw, ch
end

function Pack.load(manifestOrPath)
    local path = type(manifestOrPath) == "string" and manifestOrPath or "content/ui/pack.lua"
    local manifest = type(manifestOrPath) == "table" and manifestOrPath or nil

    if not manifest then
        if love and love.filesystem and love.filesystem.load and love.filesystem.getInfo and love.filesystem.getInfo(path) then
            local chunk = love.filesystem.load(path)
            if type(chunk) == "function" then
                local ok, res = pcall(chunk)
                if ok and type(res) == "table" then manifest = res end
            end
        end
        if not manifest then
            local ok, res = pcall(dofile, path)
            if ok and type(res) == "table" then manifest = res end
        end
    end
    if not manifest or type(manifest.elements) ~= "table" then return false end

    local tex = manifest.texturePath and Assets.getImage and Assets.getImage(manifest.texturePath) or nil
    Pack.texture = tex
    Pack.elements = {}

    local imgW, imgH = 128, 64
    if tex and tex.getDimensions then
        imgW, imgH = tex:getDimensions()
    end

    for id, def in pairs(manifest.elements) do
        local el = {
            id = id, x = def.x or 0, y = def.y or 0,
            w = def.w or 16, h = def.h or 16,
            nineSlice = def.nineSlice,
        }
        if love and love.graphics and love.graphics.newQuad then
            if el.nineSlice then
                buildNineQuads(el, imgW, imgH)
            else
                el._quad = love.graphics.newQuad(el.x, el.y, el.w, el.h, imgW, imgH)
            end
        end
        Pack.elements[id] = el
    end
    Pack.loaded = true
    return true
end

function Pack.ensureLoaded()
    if not Pack.loaded then
        Pack.load("content/ui/pack.lua")
    end
end

function Pack.has(id)
    Pack.ensureLoaded()
    return Pack.elements[id] ~= nil
end

function Pack.drawNineSlice(id, x, y, w, h, color)
    Pack.ensureLoaded()
    local el = Pack.elements[id]
    if not el or not Pack.texture or not el._quads then
        love.graphics.setColor(color or { 0.12, 0.14, 0.18, 0.92 })
        love.graphics.rectangle("fill", x, y, w, h)
        love.graphics.setColor(0.35, 0.4, 0.5, 1)
        love.graphics.rectangle("line", x, y, w, h)
        return false
    end

    local l, t, r, b = el._l, el._t, el._r, el._b
    local midW = math.max(0, w - l - r)
    local midH = math.max(0, h - t - b)
    local sxMid = midW / el._cw
    local syMid = midH / el._ch
    local xs = { x, x + l, x + l + midW }
    local ys = { y, y + t, y + t + midH }
    local sxs = { 1, sxMid, 1 }
    local sys = { 1, syMid, 1 }

    love.graphics.setColor(color or { 1, 1, 1, 1 })
    for row = 1, 3 do
        for col = 1, 3 do
            if sxs[col] > 0 and sys[row] > 0 then
                love.graphics.draw(Pack.texture, el._quads[row][col], xs[col], ys[row], 0, sxs[col], sys[row])
            end
        end
    end
    return true
end

function Pack.drawIcon(id, x, y, scale, color)
    Pack.ensureLoaded()
    local el = Pack.elements[id]
    if not el or not Pack.texture or not el._quad then return false end
    local s = scale or 1
    love.graphics.setColor(color or { 1, 1, 1, 1 })
    love.graphics.draw(Pack.texture, el._quad, x, y, 0, s, s)
    return true
end

return Pack
