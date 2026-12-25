--[[
    rm_prop_loader · server/stream.lua

    Players ask for the cells around them; the server answers with those
    cells only. Nothing is kept per player, so reconnects need nothing.

      client -> server  rm_prop_loader:need     { "cx:cy", ... }, run  at most 64 keys; run is sent back
      server -> client  rm_prop_loader:cells    { { key, fingerprint, { record, ... }, gen }, ... }, run
      server -> client  rm_prop_loader:later    { key, ... }            not now: ask again in a second
      client -> server  rm_prop_loader:badModel  hash, living           its game could not show it
      server -> all     rm_prop_loader:changed  { key, ... }, gen       after a reload
      server -> all     rm_prop_loader:ready                            first load finished
      client -> server  rm_prop_loader:askYmaps                         once, when it starts
      server -> client  rm_prop_loader:ymaps    { name, ... }, { name, ... }, gen   the .ymap files to hide, and
                                                those of the maps that are on (client/ymaps.lua); to all after a change
]]

local MAX_KEYS = 64
local RATE_WINDOW_MS = 1000
local RATE_MAX = 4

-- A player may only ask for cells this many cells from where they stand
-- (what the client keeps, plus a margin): never the whole map.
-- With rm_mapeditor: as far as its engine reaches, if that is further.
local OWN_SPAN = Grid.span(Config.SpawnDistance + Config.DespawnBuffer)
local function allowedSpan()
    return math.max(OWN_SPAN, Grid.span(Editor.reach('props'))) + 3
end

-- Most that may wait to be sent to one player, in milliseconds at
-- Config.SendRate. More is asked again later: without this, a changed client
-- asking for one full cell again and again filled the server's memory.
local MAX_BACKLOG_MS = 5000

local rate = {}
local busyUntil = {}   -- player -> when what it was sent should have arrived
local noPedSince = {}  -- player -> when it first asked without a ped
local toldOneSync = false

RegisterNetEvent('rm_prop_loader:need', function(keys, run)
    local src = source
    if type(keys) ~= 'table' then return end
    run = tonumber(run)   -- sent back as it came: a number, and nothing long

    -- At most RATE_MAX requests a second per player; the rest are dropped
    -- (the player asks again a few seconds later).
    local now = GetGameTimer()
    local r = rate[src]
    if not r or now - r.since > RATE_WINDOW_MS then
        r = { since = now, count = 0 }
        rate[src] = r
    end
    r.count = r.count + 1
    if r.count > RATE_MAX then return end

    local data = Maps.current
    if not data then return end -- not loaded yet; "ready" tells players to ask again

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then   -- no ped yet: the player asks again in 5 s
        noPedSince[src] = noPedSince[src] or now
        -- Still none after a minute: the server does not know its players'
        -- places at all, so nobody is ever sent anything.
        if not toldOneSync and now - noPedSince[src] > 60000 then
            toldOneSync = true
            print(L('needs_onesync'))
        end
        return
    end
    noPedSince[src] = nil
    local at = GetEntityCoords(ped)
    local pcx, pcy = Grid.cellOf(at.x, at.y)

    local out, later, seen = {}, {}, {}
    local allowed = allowedSpan()
    local mapping = nil
    local wait = math.max(0, (busyUntil[src] or 0) - now)
    for i = 1, math.min(#keys, MAX_KEYS) do
        local key = keys[i]
        if type(key) == 'string' and #key <= 24 and not seen[key] then
            seen[key] = true
            local far = Grid.cellDistance(key, pcx, pcy)
            if far > allowed and far < math.huge then
                if mapping == nil then mapping = Editor.isMapping(src) end
            end
            if far == math.huge then
                -- not a cell
            elseif (far > allowed and not mapping) or wait > MAX_BACKLOG_MS then
                later[#later + 1] = key
            else
                out[#out + 1] = { key, data.hashes[key] or 0, data.cells[key] or {}, data.gen }
                wait = wait + (data.sizes[key] or 50) / Config.SendRate * 1000
            end
        end
    end

    -- Not now: the server may not know yet that the player teleported, or
    -- much is still on its way. Said, so the player asks again in a second
    -- and not only when no answer came for 5.
    if #later > 0 then TriggerClientEvent('rm_prop_loader:later', src, later) end

    if #out > 0 then
        busyUntil[src] = now + wait
        -- Latent: sent in the background, so a big answer never blocks the network.
        TriggerLatentClientEvent('rm_prop_loader:cells', src, Config.SendRate, out, run)
    end
end)

local ymapsAskedAt = {}
RegisterNetEvent('rm_prop_loader:askYmaps', function()
    local src = source
    local now = GetGameTimer()
    if ymapsAskedAt[src] and now - ymapsAskedAt[src] < RATE_WINDOW_MS then return end
    ymapsAskedAt[src] = now
    local data = Maps.current
    if not data then return end -- not loaded yet: "ready" tells players to ask again
    TriggerClientEvent('rm_prop_loader:ymaps', src, data.hide, data.show, data.gen)
end)

AddEventHandler('playerDropped', function()
    ymapsAskedAt[source] = nil
    rate[source] = nil
    busyUntil[source] = nil
    noPedSince[source] = nil
end)

-- A player's game could not show a model: its name and its map, for the
-- owner, once. Only a model of the maps that are on is taken from a player.
local toldModels = {}
RegisterNetEvent('rm_prop_loader:badModel', function(hash, living)
    hash = math.tointeger(tonumber(hash))
    local known = hash and Maps.current and Maps.current.names[hash]
    if not known or toldModels[hash] then return end
    toldModels[hash] = true
    print(L(living == true and 'model_living' or 'model_unknown', known[2], known[1]))
end)

-- First load, then tell everyone already in the server to ask.
CreateThread(function()
    Maps.reload(false)
    if Maps.current then
        TriggerClientEvent('rm_prop_loader:ready', -1)
    end
end)
