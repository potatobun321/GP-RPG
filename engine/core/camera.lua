-- core/camera.lua
-- Responsibility: Handles view translation, zooming profiles, and bounds clamping.

local Context = require('engine.core.context')
local Input   = require('engine.core.input')

local Camera = {}

local State = {
    activeProfile = "gameplay",
    customBounds = nil,
    unbounded = false,
    fitSize = nil,    -- optional { w = number, h = number, pad = number }
    tween = nil,      -- optional timed eased camera transition
    tweenHoldScale = nil,
    lockTarget = nil, -- optional { x = number, y = number } set by plugins/cutscenes
    profiles = {
        gameplay = {
            x = 0, y = 0,
            zoomLevel = 1,          -- 1 is standard (2.0x scale)
            targetZoomLevel = 1,
            activeZoomLevel = nil,  -- for temp zoom (Shift+Z)
            scale = 2.0,            -- current lerped scale float
            _isFreeCam = false
        },
        editor = {
            x = 0, y = 0,
            scale = 2.0,            -- continuous float
            targetScale = 2.0,
            isFreeCam = true
        }
    }
}

function Camera.getScaleFromLevel(lvl)
    -- Levels map to exact integers: 0=1x, 1=2x, 2=3x, 3=4x, 4=5x, 5=6x
    return 1.0 + math.max(0, lvl)
end

setmetatable(Camera, {
    __index = function(t, k)
        if State[k] ~= nil then return State[k] end
        
        local p = State.profiles[State.activeProfile]
        if k == "x" then return p.x end
        if k == "y" then return p.y end
        if k == "scale" then return p.scale end
        
        if k == "isFreeCam" then
            if State.activeProfile == "editor" then return p.isFreeCam end
            return p._isFreeCam
        end
        
        return nil
    end,
    __newindex = function(t, k, v)
        if k == "activeProfile" or k == "customBounds" or k == "profiles" or k == "lockTarget" or k == "unbounded" then
            State[k] = v 
            return 
        end
        
        local p = State.profiles[State.activeProfile]
        if k == "x" then p.x = v return end
        if k == "y" then p.y = v return end
        if k == "scale" then p.scale = v return end
        
        if k == "isFreeCam" then
            if State.activeProfile == "editor" then p.isFreeCam = v
            else p._isFreeCam = v end
            return
        end
        
        rawset(t, k, v)
    end
})

function Camera.setTarget(x, y, snap)
    State.lockTarget = { x = x, y = y }
    if snap then
        State.profiles.gameplay.x = x
        State.profiles.gameplay.y = y
    end
end

local function evalEase(kind, u)
    if kind == "linear" then return u
    elseif kind == "in" then return u * u
    elseif kind == "out" then return 1 - (1 - u) * (1 - u)
    end
    -- default: smooth "inOut"
    return u * u * (3 - 2 * u)
end

function Camera.tweenTo(x, y, targetZoomOrScale, duration, ease, isFloatScale)
    local p = State.profiles.gameplay
    local ts = p.scale
    local zoomLvl = nil
    if targetZoomOrScale ~= nil then
        if isFloatScale then
            ts = targetZoomOrScale
        else
            zoomLvl = targetZoomOrScale
            ts = Camera.getScaleFromLevel(targetZoomOrScale)
        end
    end
    duration = math.max(0.01, duration or 1.0)
    State.tweenHoldScale = nil
    State.tween = {
        sx = p.x, sy = p.y, ss = p.scale,
        tx = x or p.x, ty = y or p.y, ts = ts,
        zoomLvl = zoomLvl,
        isFloatScale = isFloatScale,
        duration = duration,
        t = 0,
        ease = ease or "inOut",
    }
end

function Camera.clearTarget()
    State.lockTarget = nil
    State.tween = nil
    State.tweenHoldScale = nil
end

function Camera.setUnbounded(flag)
    State.unbounded = (flag == true)
end

function Camera.fitArea(w, h, pad)
    pad = pad or 48
    State.fitSize = { w = w, h = h, pad = pad }
    local sw, sh = love.graphics.getDimensions()
    State.profiles.gameplay.scale = math.max(0.25, math.min((sw - pad) / w, (sh - pad) / h))
end

function Camera.clearFit()
    State.fitSize = nil
end

function Camera.setTempZoom(active)
    State.profiles.gameplay.tempZoomActive = (active == true)
end

function Camera.setZoom(lvl, snap)
    State.profiles.gameplay.zoomLevel = lvl
    State.profiles.gameplay.targetZoomLevel = lvl
    if snap then
        State.profiles.gameplay.scale = Camera.getScaleFromLevel(lvl)
    end
end

function Camera.getZoom()
    return State.profiles.gameplay.zoomLevel
end

function Camera:update(dt, targetX, targetY, world)
    local Editor = Context.editor
    local isEditorActive = Editor and Editor.isActive

    -- Profile Switching
    if isEditorActive and State.activeProfile == "gameplay" then
        State.activeProfile = "editor"
        -- Inherit position so the camera doesn't teleport
        State.profiles.editor.x = State.profiles.gameplay.x
        State.profiles.editor.y = State.profiles.gameplay.y
        State.profiles.editor.scale = State.profiles.gameplay.scale
        State.profiles.editor.targetScale = State.profiles.gameplay.scale
    elseif not isEditorActive and State.activeProfile == "editor" then
        State.activeProfile = "gameplay"
    end

    local p = State.profiles[State.activeProfile]

    local dtClamped = math.min(dt or 0, 0.1)
    if State.activeProfile == "editor" then
        if Input.isActionDown("cam_fit") and world then
            local sw = love.graphics.getWidth()
            local sh = love.graphics.getHeight()
            local mw = world.width * world.tileSize
            local mh = world.height * world.tileSize
            p.targetScale = math.min(sw / mw, sh / mh)
        end
        
        p.scale = p.scale + (p.targetScale - p.scale) * (1 - math.exp(-10 * dtClamped))

    elseif State.activeProfile == "gameplay" then
        if State.tween then
            local tw = State.tween
            tw.t = math.min(tw.duration, tw.t + dt)
            local e = evalEase(tw.ease, tw.t / tw.duration)
            p.x = tw.sx + (tw.tx - tw.sx) * e
            p.y = tw.sy + (tw.ty - tw.sy) * e
            p.scale = tw.ss + (tw.ts - tw.ss) * e
            if tw.t >= tw.duration then
                State.lockTarget = { x = tw.tx, y = tw.ty }
                if tw.zoomLvl ~= nil then
                    p.zoomLevel = tw.zoomLvl
                    p.targetZoomLevel = tw.zoomLvl
                    State.tweenHoldScale = nil
                elseif tw.isFloatScale then
                    State.tweenHoldScale = tw.ts
                end
                State.tween = nil
            end
            return
        end

        -- Zoom logic (Discrete)
        local finalTargetZoom = p.zoomLevel
        if p.tempZoomActive then
            finalTargetZoom = p.activeZoomLevel or (p.zoomLevel + 1)
        end

        local targetScale = State.tweenHoldScale or self.getScaleFromLevel(finalTargetZoom)
        if State.fitSize then
            local sw, sh = love.graphics.getDimensions()
            targetScale = math.max(0.25, math.min((sw - State.fitSize.pad) / State.fitSize.w, (sh - State.fitSize.pad) / State.fitSize.h))
        end
        p.scale = p.scale + (targetScale - p.scale) * (1 - math.exp(-10 * dtClamped))

        -- Movement Logic
        if p._isFreeCam then
            local camSpeed = 400 / p.scale
            p.x = p.x + Input.getActionAxis("cam_left", "cam_right") * camSpeed * dtClamped
            p.y = p.y + Input.getActionAxis("cam_up", "cam_down") * camSpeed * dtClamped
        elseif State.lockTarget then
            local k = 1 - math.exp(-8 * dtClamped)
            p.x = p.x + (State.lockTarget.x - p.x) * k
            p.y = p.y + (State.lockTarget.y - p.y) * k
        else
            local k = 1 - math.exp(-8 * dtClamped)
            p.x = p.x + (targetX - p.x) * k
            p.y = p.y + (targetY - p.y) * k
        end

        -- Bounds Logic
        if world and not State.unbounded then
            local minX, maxX, minY, maxY
            
            if State.customBounds and not p._isFreeCam then
                minX, maxX, minY, maxY = State.customBounds[1], State.customBounds[2], State.customBounds[3], State.customBounds[4]
            else
                minX = -math.floor(world.width / 2) * world.tileSize
                maxX = math.ceil(world.width / 2) * world.tileSize
                minY = -math.floor(world.height / 2) * world.tileSize
                maxY = math.ceil(world.height / 2) * world.tileSize
            end

            if not p._isFreeCam then
                local hw = (love.graphics.getWidth() / 2) / p.scale
                local hh = (love.graphics.getHeight() / 2) / p.scale
                
                if (maxX - minX) < (hw * 2) then
                    p.x = (minX + maxX) / 2
                else
                    if p.x - hw < minX then p.x = minX + hw end
                    if p.x + hw > maxX then p.x = maxX - hw end
                end

                if (maxY - minY) < (hh * 2) then
                    p.y = (minY + maxY) / 2
                else
                    if p.y - hh < minY then p.y = minY + hh end
                    if p.y + hh > maxY then p.y = maxY - hh end
                end
            end
        end
    end
end

function Camera:attach()
    love.graphics.push()
    local hw = math.floor(love.graphics.getWidth() / 2)
    local hh = math.floor(love.graphics.getHeight() / 2)
    local s  = self.scale > 0 and self.scale or 1
    local sx = math.floor(self.x * s + 0.5) / s
    local sy = math.floor(self.y * s + 0.5) / s
    love.graphics.translate(hw, hh)
    love.graphics.scale(s)
    love.graphics.translate(-sx, -sy)
end

function Camera:detach()
    love.graphics.pop()
end

function Camera:screenToWorld(sx, sy)
    local hw = love.graphics.getWidth() / 2
    local hh = love.graphics.getHeight() / 2
    local wx = (sx - hw) / self.scale + self.x
    local wy = (sy - hh) / self.scale + self.y
    return wx, wy
end

return Camera