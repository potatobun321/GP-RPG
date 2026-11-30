local UI = require('engine.ui.core')
UI.Theme  = require('engine.ui.theme')
UI.Pack   = require('engine.ui.pack')
UI.Button = require('engine.ui.widgets.button')
UI.Input  = require('engine.ui.widgets.input')

function UI.NineSlice(id, x, y, w, h, color)
    return UI.Pack.drawNineSlice(id, x, y, w, h, color)
end

function UI.Icon(id, x, y, scale, color)
    return UI.Pack.drawIcon(id, x, y, scale, color)
end

return UI
