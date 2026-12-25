--[[
    SAME FILE IN ALL 3 SCRIPTS (rm_prop_loader, rm_prop_deleter,
    rm_vegetation_remover). Keep them equal.

    rm_mapeditor on the same server: which maps it has, and who has it open.

    A map file made by the editor carries the map's own id (source.uuid). If
    this server's editor has that map, the file is left alone, whether the map
    is switched on there or off: the editor shows it, and its switch decides.
    Every other file is this script's: with the editor running, its engine
    does the work (client/engine.lua); without it, this script does.
]]

Editor = {}

local EDITOR = 'rm_mapeditor'

--- @return table set of uuid -> true, string a key that changes when the set does
function Editor.maps()
    local set, list = {}, {}
    if GetResourceState(EDITOR) ~= 'started' then return set, '' end
    local ok, maps = pcall(function() return exports[EDITOR]:getMaps() end)
    if ok and type(maps) == 'table' then
        for _, m in pairs(maps) do
            if type(m) == 'table' and type(m.uuid) == 'string' and not set[m.uuid] then
                set[m.uuid] = true
                list[#list + 1] = m.uuid
            end
        end
    end
    table.sort(list)
    return set, table.concat(list, ',')
end

--- A mapper with the editor open flies a camera away from their body, and
--- sees there what everyone will: they may ask for map data anywhere.
function Editor.isMapping(player)
    if GetResourceState(EDITOR) ~= 'started' then return false end
    local ok, yes = pcall(function() return exports[EDITOR]:isEditing(player) end)
    return ok and yes == true
end

--- How far (metres) the editor's engine takes what this script hands it; 0
--- without one. Its own settings, which a server's owner may have changed.
local reach, reachAt = {}, nil
function Editor.reach(kind)
    local now = GetGameTimer()
    if not reachAt or now - reachAt > 10000 then
        reachAt = now
        reach = {}
        if GetResourceState(EDITOR) == 'started' then
            local ok, r = pcall(function() return exports[EDITOR]:engineReach() end)
            if ok and type(r) == 'table' then reach = r end
        end
    end
    return tonumber(reach[kind]) or 0
end

--- @param certain boolean the editor itself said its maps changed
local function look(certain)
    local current = Maps.current
    if not current then return end
    local _, key = Editor.maps()
    if key == current.editorKey then return end
    -- Running, and no map where there were some: it is most likely still
    -- reading its database. Its event follows when it has.
    if key == '' and not certain and GetResourceState(EDITOR) == 'started' then return end
    Maps.reload(true)
end

local waiting = {}
local function lookIn(ms, certain)
    if waiting[ms] then return end
    waiting[ms] = true
    CreateThread(function()
        Wait(ms)
        waiting[ms] = nil
        look(certain)
    end)
end

-- The editor says so when a map is made, deleted or imported, and once it
-- has read its maps after a start. A server event only: no player can send it.
AddEventHandler('rm_mapeditor:mapsChanged', function() lookIn(250, true) end)

-- Stopped: not at once, it may be a restart (the players wait 5 s too).
AddEventHandler('onResourceStop', function(resource)
    if resource == EDITOR then lookIn(6000, false) end
end)

-- An older editor says nothing: looked at every 30 s as well.
CreateThread(function()
    while true do
        Wait(30000)
        look(false)
    end
end)
