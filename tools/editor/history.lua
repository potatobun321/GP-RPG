-- tools/editor/history.lua
-- Undo/redo history stack and tile state helpers for the Map Editor.

local History = {}

function History.getTileInfo(Editor, world, gx, gy, layer)
    local l = layer or Editor.activeLayer or 1
    if not world then return (l == 1 and "void" or nil), nil end
    local tdata = world:getTileData(gx, gy, l)
    if not tdata then return (l == 1 and "void" or nil), nil end
    local flags = nil
    if tdata.flags then
        flags = {}
        for k, v in pairs(tdata.flags) do flags[k] = v end
    end
    return tdata.typeId, flags
end

function History.push(Editor, action)
    if not action or #action == 0 then return end
    Editor.hasUnsavedEdits = true
    while #Editor.history > Editor.historyIdx do
        table.remove(Editor.history)
    end
    table.insert(Editor.history, action)
    Editor.historyIdx = #Editor.history
    if #Editor.history > 50 then
        table.remove(Editor.history, 1)
        Editor.historyIdx = Editor.historyIdx - 1
    end
end

function History.undo(Editor, world)
    if Editor.historyIdx > 0 and world then
        Editor.hasUnsavedEdits = true
        local action = Editor.history[Editor.historyIdx]
        for _, change in ipairs(action) do
            if change.isSub then
                world:setSubTile(change.gx, change.gy, change.sx, change.sy, change.oldId, change.oldFlags, change.layer or 1)
            else
                world:setTile(change.gx, change.gy, change.oldId, change.oldFlags, change.layer or 1)
            end
        end
        Editor.historyIdx = Editor.historyIdx - 1
    end
end

function History.redo(Editor, world)
    if Editor.historyIdx < #Editor.history and world then
        Editor.hasUnsavedEdits = true
        Editor.historyIdx = Editor.historyIdx + 1
        local action = Editor.history[Editor.historyIdx]
        for _, change in ipairs(action) do
            if change.isSub then
                world:setSubTile(change.gx, change.gy, change.sx, change.sy, change.newId, change.newFlags, change.layer or 1)
            else
                world:setTile(change.gx, change.gy, change.newId, change.newFlags, change.layer or 1)
            end
        end
    end
end

return History
