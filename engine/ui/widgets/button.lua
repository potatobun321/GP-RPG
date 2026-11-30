local UI    = require('engine.ui.core')
local Theme = require('engine.ui.theme')
local Pack  = require('engine.ui.pack')

return function(id, text, x, y, w, h, opts)
    UI.registerHitbox(id, x, y, w, h)
    
    local clicked = false
    if UI.active == id and UI.hot == id and UI.mouseReleased then
        clicked = true
    end
    
    local skin = (opts and opts.skin)
    if not skin then
        if UI.active == id then skin = "btn_pressed"
        elseif UI.hot == id then skin = "btn_hover"
        else skin = "btn_normal" end
    end

    if not Pack.drawNineSlice(skin, x, y, w, h) then
        UI.drawBox(id, x, y, w, h, Theme)
    end
    
    love.graphics.setColor(Theme.colors.text)
    local font = Theme.font or love.graphics.getFont()
    local tw = font:getWidth(text)
    local th = font:getHeight()
    love.graphics.setFont(font)
    love.graphics.print(text, x + w/2 - tw/2, y + h/2 - th/2)
    
    return clicked
end
