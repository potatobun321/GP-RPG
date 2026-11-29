-- core/input.lua
-- Responsibility: Abstracting raw Love2D input checks & action bindings.

local Input = {
    bindings = {
        move_left  = { keys = { "a", "left" } },
        move_right = { keys = { "d", "right" } },
        move_up    = { keys = { "w", "up" } },
        move_down  = { keys = { "s", "down" } },
        interact   = { keys = { "e" } },
        free_cam   = { keys = { "f" }, shift = true },
        temp_zoom  = { keys = { "z" }, shift = true },
        cam_fit    = { keys = { "0" } },
        cam_left   = { keys = { "left" } },
        cam_right  = { keys = { "right" } },
        cam_up     = { keys = { "up" } },
        cam_down   = { keys = { "down" } },
    }
}

function Input.isDown(key)
    return love.keyboard.isDown(key)
end

function Input.isShiftDown()
    return love.keyboard.isDown("lshift", "rshift")
end

function Input.bind(action, spec)
    Input.bindings[action] = spec
end

function Input.isActionDown(action)
    local b = Input.bindings[action]
    if not b then return false end
    if b.shift and not Input.isShiftDown() then return false end
    for _, k in ipairs(b.keys or {}) do
        if Input.isDown(k) then return true end
    end
    return false
end

function Input.matchesKey(action, key)
    local b = Input.bindings[action]
    if not b then return false end
    if b.shift and not Input.isShiftDown() then return false end
    for _, k in ipairs(b.keys or {}) do
        if k == key then return true end
    end
    return false
end

function Input.getAxis(negativeKey, positiveKey)
    local val = 0
    if Input.isDown(positiveKey) then val = val + 1 end
    if Input.isDown(negativeKey) then val = val - 1 end
    return val
end

function Input.getActionAxis(negativeAction, positiveAction)
    local val = 0
    if Input.isActionDown(positiveAction) then val = val + 1 end
    if Input.isActionDown(negativeAction) then val = val - 1 end
    return val
end

return Input