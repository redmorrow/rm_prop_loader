--[[
    rm_prop_loader · client/models.lua

    Loads models SIDE BY SIDE (up to Config.ModelsAtOnce at the same time),
    and never waits on one: the loop asks "is it ready?" and moves on to the
    next prop if not. So one slow or broken model never holds up the rest.

    A model that does not load in Config.ModelTimeout ms is tried again a few
    seconds later; after 3 tries it is left for a minute, and its hash is
    printed once in F8.
]]

Models = {}

local loading = {}     -- hash -> time it was asked for
local loadingCount = 0
--- A model asked for this long ago does not hold a slot any more; it is still
--- waited for. A good one is there within a moment, and 40 broken ones (a prop
--- pack that was not started) held the slots 5 s for each eight of them.
local SLOT_MS = 1000
--- But never more than this many asked for at once, all together.
local MOST = 48
local bad = {}         -- hash -> { tries, untilTime }
local failed = {}      -- hash -> true: it failed at least once
local warned = {}

--- Models that failed before may use this many of the slots and no more:
--- eight broken models held them all, and every good prop whose model was not
--- loaded yet waited 5 s for each eight of them.
local RETRY_SLOTS = 2

--- @return number slots taken, number of them by models that failed before
local function slots(now)
    local taken, again = 0, 0
    for hash, asked in pairs(loading) do
        if now - asked < SLOT_MS then taken = taken + 1 end
        if failed[hash] then again = again + 1 end
    end
    return taken, again
end

local function stopLoading(hash)
    if loading[hash] then
        loading[hash] = nil
        loadingCount = loadingCount - 1
    end
end

--- A model that did not load in time: free its slot and mark it bad for a while.
local function expire(hash, now)
    stopLoading(hash)
    failed[hash] = true
    SetModelAsNoLongerNeeded(hash)
    local b = bad[hash] or { tries = 0 }
    b.tries = b.tries + 1
    bad[hash] = b
    if b.tries >= 3 then
        b.tries = 0
        b.untilTime = now + 60000
        if not warned[hash] then
            warned[hash] = true
            print(L('model_failed', ('0x%08X'):format(hash & 0xFFFFFFFF)))
            -- The server knows its name and its map, and has the owner's eyes.
            TriggerServerEvent('rm_prop_loader:badModel', hash, false)
        end
    else
        b.untilTime = now + 2000
    end
end

--- Free every slot that is done, whoever asked. Called at the start of each
--- pass: a model asked for by a prop that is no longer wanted (the player
--- rode away, respawned, teleported) would otherwise hold its slot for ever,
--- and after 8 of those no new model would ever load.
function Models.sweep()
    local now = GetGameTimer()
    for hash, asked in pairs(loading) do
        if HasModelLoaded(hash) then
            -- Loaded: the slot is free. Released too; a prop that still wants it
            -- creates it this pass, and the model stays loaded while it stands.
            stopLoading(hash)
            SetModelAsNoLongerNeeded(hash)
        elseif now - asked > Config.ModelTimeout then
            expire(hash, now)
        end
    end
end

--- @return string 'ready' | 'loading' | 'bad'
function Models.state(hash)
    if HasModelLoaded(hash) then
        stopLoading(hash)
        bad[hash] = nil
        failed[hash] = nil
        return 'ready'
    end

    local now = GetGameTimer()
    local b = bad[hash]
    if b and b.untilTime and now < b.untilTime then return 'bad' end

    local asked = loading[hash]
    if asked then
        if now - asked <= Config.ModelTimeout then return 'loading' end
        expire(hash, now)
        return 'bad'
    end

    -- Not asked yet: ask, if a slot is free. Asked for and judged by the
    -- deadline, as rm_mapeditor does: a model streamed by another resource
    -- is not in the game's own lists, so a "does it exist" check would
    -- wrongly refuse it.
    local taken, again = slots(now)
    if taken >= Config.ModelsAtOnce or loadingCount >= MOST then return 'loading' end
    if failed[hash] and again >= RETRY_SLOTS then return 'bad' end
    RequestModel(hash, false)
    loading[hash] = now
    loadingCount = loadingCount + 1
    return 'loading'
end

function Models.release(hash)
    SetModelAsNoLongerNeeded(hash)
end

-- Another resource starting may bring new models: forget the bad list.
AddEventHandler('onResourceStart', function(resource)
    if resource == GetCurrentResourceName() then return end
    bad = {}
    warned = {}
    failed = {}
end)
