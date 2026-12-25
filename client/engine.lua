--[[
    SAME FILE IN ALL 3 SCRIPTS (rm_prop_loader, rm_prop_deleter,
    rm_vegetation_remover). Keep them equal.

    A server that has the map editor (rm_mapeditor) uses the map editor's
    engine, not this script's own. This script then only reads the map files
    and hands over what is near the player; the editor stands it up, keeps it
    gone or clears it, together with its own maps and under one limit. Two
    engines side by side would fight over the same props.

    No editor, or one too old to offer its engine: this script does it all
    itself, as if this file were not here.

      Engine.on         true while the editor does the work
      Engine.check()    asks; true when that changed: hand everything over
                        (on), or start this script's own engine (off)
      Engine.x, y, z    where the editor streams the world from: the player,
                        or the mapper's camera while it flies
      Engine.reach      how far it takes each kind (metres): props, delete,
                        vegetation

    The editor's side, and what each row holds: its modules/mapFiles/client.lua.
]]

Engine = { on = false, x = nil, y = nil, z = nil, reach = nil }

local EDITOR = 'rm_mapeditor'
local ME = GetCurrentResourceName()
local BATCH = 500

--- The editor was there and is gone: this long it is waited for, so that a
--- restart of it does not start this script's engine for a moment.
local COME_BACK_MS = 5000

local engineId = nil
local goneSince = nil

--- @return boolean answered, any what
local function call(name, ...)
    if GetResourceState(EDITOR) ~= 'started' then return false end
    local args = table.pack(...)
    -- A missing export throws: an older editor, or one still starting.
    return pcall(function() return exports[EDITOR][name](nil, table.unpack(args, 1, args.n)) end)
end

function Engine.check()
    local ok, e = call('engine')
    if ok and type(e) == 'table' and e.id then
        goneSince = nil
        if e.x and e.y and e.z then Engine.x, Engine.y, Engine.z = e.x, e.y, e.z end
        Engine.reach = type(e.reach) == 'table' and e.reach or nil
        if e.id == engineId then return false end
        -- There for the first time, or started again and empty.
        engineId = e.id
        Engine.on = true
        return true
    end

    if not engineId then return false end
    local now = GetGameTimer()
    goneSince = goneSince or now
    if now - goneSince < COME_BACK_MS then return false end
    engineId, goneSince = nil, nil
    Engine.on = false
    Engine.x, Engine.y, Engine.z, Engine.reach = nil, nil, nil, nil
    return true
end

local function inParts(name, kind, list)
    for from = 1, #list, BATCH do
        call(name, ME, kind, { table.unpack(list, from, math.min(from + BATCH - 1, #list)) })
    end
end

--- @param kind string 'props' | 'delete' | 'vegetation'
--- @param rows table array; each row starts with its id
function Engine.add(kind, rows)
    inParts('engineAdd', kind, rows)
end

--- @param ids table array of the ids they were added with
function Engine.remove(kind, ids)
    inParts('engineRemove', kind, ids)
end

--- The id of the prop this entity is, when the editor stands it for us.
function Engine.prop(entity)
    local ok, id = call('engineProp', ME, entity)
    return ok and id or nil
end

--- Counts, for this script's own stats command; nil when it does not answer.
function Engine.stats()
    local ok, s = call('engineStats', ME)
    return ok and type(s) == 'table' and s or nil
end

--- Each circle's state: id -> 'up' | 'waiting' | 'refused'.
function Engine.circles()
    local ok, s = call('engineCircles', ME)
    return ok and type(s) == 'table' and s or {}
end
