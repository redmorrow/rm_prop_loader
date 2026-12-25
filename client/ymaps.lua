--[[
    rm_prop_loader · client/ymaps.lua

    The doors and painted plants of a map are .ymap files in its map folder
    (stream/). The game loads them by itself, whether the map is on or not.
    Here they are hidden while it is not: switched off in its file, one of
    rm_mapeditor's own, or an older copy of a map that is here twice. The
    props, removed props and circles go by not being sent; a .ymap cannot.

    The server says which files belong to maps that are on and which do not
    (server/stream.lua); this only follows. The three natives are the ones
    rm_mapeditor switches its live grass with:
      REQUEST_IPL_HASH 0x59767C5A7A9AE6DA, REMOVE_IPL_HASH
      0x5A3E5CF7B4014B96, IS_IPL_ACTIVE_HASH 0xD779B9B910BD3B7C
]]

Ymaps = {}

local ASK_AGAIN_MS = 5000
local LOOK_MS = 500

local hide, show = {}, {}   -- file name -> true, as the server said last
-- What was taken away here: file name -> 'held' (kept away as long as it is
-- in `hide`) or 'left' (its folder was stopped: taken away once, no longer
-- looked at, so another resource may bring a file of that name).
local away = {}
local answer = nil          -- the reload number of the last answer
local askedAt = nil

local function requestYmap(name) Citizen.InvokeNative(0x59767C5A7A9AE6DA, GetHashKey(name)) end
local function removeYmap(name) Citizen.InvokeNative(0x5A3E5CF7B4014B96, GetHashKey(name)) end
local function ymapOn(name)
    return Citizen.InvokeNative(0xD779B9B910BD3B7C, GetHashKey(name), Citizen.ResultAsInteger()) == 1
end

local function setOf(list)
    local set = {}
    for _, name in pairs(type(list) == 'table' and list or {}) do
        if type(name) == 'string' then set[name] = true end
    end
    return set
end

RegisterNetEvent('rm_prop_loader:ymaps', function(toHide, toShow, gen)
    gen = tonumber(gen) or 0
    if answer and gen < answer then return end   -- from before a newer one
    answer = gen
    local before = show
    hide, show = setOf(toHide), setOf(toShow)
    -- Its folder was stopped, or its file deleted: its props go, and these.
    for name in pairs(before) do
        if not hide[name] and not show[name] then
            removeYmap(name)
            away[name] = 'left'
        end
    end
end)

-- The server has (again) loaded its maps: asked for at once.
RegisterNetEvent('rm_prop_loader:ready', function()
    answer, askedAt = nil, nil
end)

CreateThread(function()
    while true do
        local now = GetGameTimer()
        if not answer and (not askedAt or now - askedAt >= ASK_AGAIN_MS) then
            askedAt = now
            TriggerServerEvent('rm_prop_loader:askYmaps')
        end
        for name, how in pairs(away) do
            if show[name] then
                requestYmap(name)
                away[name] = nil
            elseif how == 'held' and not hide[name] then
                away[name] = 'left'
            end
        end
        -- Looked at again and again: a map resource started while players are
        -- online makes their game load every .ymap anew, hidden ones too.
        for name in pairs(hide) do
            if away[name] ~= 'held' or ymapOn(name) then
                removeYmap(name)
                away[name] = 'held'
            end
        end
        Wait(LOOK_MS)
    end
end)

--- For /props_stats: how many are hidden now.
function Ymaps.hidden()
    local n = 0
    for _, how in pairs(away) do if how == 'held' then n = n + 1 end end
    return n
end

-- This script stopped: they are the game's again, as on a server without it.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for name, how in pairs(away) do
        if how == 'held' then requestYmap(name) end
    end
end)
