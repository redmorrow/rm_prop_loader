--[[
    rm_prop_loader · client/main.lua

    The loop that decides which props stand:
      - every Config.Interval ms while moving, Config.IdleInterval ms while
        still; it looks again after a Config.MoveThreshold m move
      - props within Config.SpawnDistance spawn; a standing prop stays until
        Config.DespawnBuffer m further (no flicker at the edge)
      - nearest first, at most Config.SpawnPerTick per pass
      - at most Config.MaxProps props near you; when full, a waiting prop
        10 m+ nearer takes the place of the farthest one, so the nearest
        always win
      - a prop that disappears is put back on the next pass
    The numbers are rm_mapeditor's proven ones.

    With rm_mapeditor on the server none of that runs: its engine stands our
    props up, and this file only hands it what is near (client/engine.lua).

    Other resources ask whether an entity is ours with the export
    ownsEntity(entity) (bottom of this file). There is no tag on the props:
    see client/spawn.lua for why.
]]

Main = {}

local all = {}            -- id -> prop, for every prop in the cells we hold
local spawned = {}        -- id -> entity
local byEntity = {}       -- entity -> id
local modelOf = {}        -- entity -> model hash (signed) it was made with
local spawnedCount = 0

local wanted = {}         -- id -> squared distance, the props that should stand
local queue, queueIndex = {}, 1
local settled = false     -- full of the nearest, and nothing changed since
local badSeen = false     -- a model that failed was passed over in this queue
local dirty = true
local lastX, lastY, lastZ = math.huge, math.huge, math.huge

local SPAWN2 = Config.SpawnDistance * Config.SpawnDistance
local KEEP = Config.SpawnDistance + Config.DespawnBuffer
local KEEP2 = KEEP * KEEP
local SPAN = Grid.span(KEEP)
local SWAP_MARGIN = 10.0
local TRIM_PER_PASS = 50
local FAIL_RETRY_MS = 60000
local WARN_EVERY_MS = 300000
local lastWarn = nil
local nextRetryAt = nil   -- the soonest a prop whose create failed may be tried again

function Main.invalidate()
    dirty = true
end

--- A prop as rm_mapeditor's engine takes it (its modules/mapFiles/client.lua).
local function engineRow(p)
    return { p.id, p.hash, p.x, p.y, p.z, p.rx, p.ry, p.rz, p.flags, p.lod, p.alpha }
end

--- Is this handle still OUR prop? A handle is a slot the game reuses: once
--- our prop is gone, the same number can be another script's entity. So it
--- must still exist AND still be the model we made it with.
local function stillOurs(entity)
    local model = modelOf[entity]
    return model ~= nil and DoesEntityExist(entity) and Spawn.signed(GetEntityModel(entity)) == model
end

local function forget(id, entity)
    spawned[id] = nil
    byEntity[entity] = nil
    modelOf[entity] = nil
    spawnedCount = spawnedCount - 1
end

local function despawn(id)
    local entity = spawned[id]
    if not entity then return end
    local ours = stillOurs(entity)
    forget(id, entity)
    if ours then Spawn.delete(entity) end
end

--- A cell arrived or changed: props that are gone are taken down, new ones
--- become known. A prop that is the same keeps its id, so it stays standing.
function Main.cellChanged(oldProps, newProps)
    local gone, new = {}, {}
    if oldProps then
        for id in pairs(oldProps) do
            if not newProps[id] then
                despawn(id)
                all[id] = nil
                wanted[id] = nil
                gone[#gone + 1] = id
            end
        end
    end
    for id, p in pairs(newProps) do
        if not all[id] then
            all[id] = p
            new[#new + 1] = engineRow(p)
        end
    end
    settled = false
    if Engine.on then
        -- What is new first, so ground a map keeps is never bare for a frame.
        Engine.add('props', new)
        Engine.remove('props', gone)
    end
end

--- A cell is forgotten (the player went far away).
function Main.dropCell(key)
    local cell = Stream.cells[key]
    if not cell then return end
    local gone = {}
    for id in pairs(cell.props) do
        despawn(id)
        all[id] = nil
        wanted[id] = nil
        gone[#gone + 1] = id
    end
    if Engine.on then Engine.remove('props', gone) end
end

local function evaluate(px, py, pz)
    for id in pairs(wanted) do wanted[id] = nil end
    queue, queueIndex = {}, 1
    settled = false

    local cx, cy = Grid.cellOf(px, py)
    for dx = -SPAN, SPAN do
        for dy = -SPAN, SPAN do
            local cell = Stream.cells[Grid.key(cx + dx, cy + dy)]
            if cell then
                for id, p in pairs(cell.props) do
                    local ddx, ddy, ddz = p.x - px, p.y - py, p.z - pz
                    local d2 = ddx * ddx + ddy * ddy + ddz * ddz
                    if d2 <= (spawned[id] and KEEP2 or SPAWN2) then
                        wanted[id] = d2
                    end
                end
            end
        end
    end
end

--- The cap is full: the farthest standing prop, if it is clearly farther
--- than the one waiting (`d2`, squared). The caller takes it down once the
--- near one stands: taken down first, a near prop the game never creates
--- made the far one go and come back once a minute.
--- @return string|nil its id
local function farthestFor(d2)
    local farId, farD2 = nil, -1.0
    for id in pairs(spawned) do
        local d = wanted[id]
        if d and d > farD2 then farId, farD2 = id, d end
    end
    if not farId or math.sqrt(farD2) < math.sqrt(d2) + SWAP_MARGIN then return nil end
    return farId
end

local function warnFull(limit, waiting)
    local now = GetGameTimer()
    if lastWarn and now - lastWarn < WARN_EVERY_MS then return end
    lastWarn = now
    print(L('limit_full', limit, waiting))
end

--- @return string 'done' | 'more' (spawn budget ran out) | 'waiting' (models loading)
local function reconcile()
    -- Free model slots whoever asked for them (see Models.sweep).
    Models.sweep()

    -- Props the game took away (or whose handle now belongs to something
    -- else): forget them, so they are put back. Never deleted here.
    for id, entity in pairs(spawned) do
        if not stillOurs(entity) then
            forget(id, entity)
            settled = false
        end
    end

    -- Props no longer wanted come down first, to free room.
    local drop
    for id in pairs(spawned) do
        if not wanted[id] then
            drop = drop or {}
            drop[#drop + 1] = id
        end
    end
    if drop then
        settled = false
        for i = 1, #drop do despawn(drop[i]) end
    end

    local now = GetGameTimer()

    -- A prop whose create failed is tried again once its wait is over, even
    -- if the player stands still.
    if nextRetryAt and now >= nextRetryAt then
        nextRetryAt = nil
        settled = false
    end

    if queueIndex > #queue then
        if settled then return 'done' end
        queue, queueIndex = {}, 1
        for id in pairs(wanted) do
            local p = all[id]
            if p and not spawned[id] then
                if not (p.failUntil and now < p.failUntil) then
                    queue[#queue + 1] = id
                elseif not nextRetryAt or p.failUntil < nextRetryAt then
                    -- Its wait is not over yet: the next one to come back for.
                    nextRetryAt = p.failUntil
                end
            end
        end
        if #queue == 0 then
            settled = true
            return 'done'
        end
        table.sort(queue, function(a, b) return (wanted[a] or 0) < (wanted[b] or 0) end)
    end

    local cap = Config.MaxProps
    local budget = Config.SpawnPerTick
    local looked = 0
    local i = queueIndex
    local loadingSeen = {}   -- model -> true: not there yet, seen this pass
    if queueIndex == 1 then badSeen = false end

    while i <= #queue and budget > 0 and looked < Config.SpawnPerTick * 8 do
        local id = queue[i]
        local p = all[id]
        local done = true

        if p and wanted[id] and not spawned[id] then
            local state = loadingSeen[p.hash] and 'loading' or Models.state(p.hash)
            -- Every prop of one missing model is one look: a fence of 100
            -- props with a broken model hid everything behind it.
            if not loadingSeen[p.hash] then looked = looked + 1 end
            if state == 'ready' then
                local farId = nil
                if spawnedCount >= cap then
                    farId = farthestFor(wanted[id])
                    if not farId then
                        -- Full of the nearest. But one nearer than this still
                        -- waits for its model: come back for it. Called
                        -- settled here, a house of props with models of their
                        -- own stayed half empty while you stood in it.
                        if next(loadingSeen) ~= nil then return 'waiting' end
                        -- And one whose model failed is asked for again.
                        settled = not badSeen
                        warnFull(cap, #queue - i + 1)
                        queueIndex = #queue + 1
                        return 'done'
                    end
                end
                local entity = Spawn.create(p)
                Models.release(p.hash)
                if entity ~= 0 then
                    spawned[id] = entity
                    byEntity[entity] = id
                    modelOf[entity] = Spawn.signed(p.hash)
                    spawnedCount = spawnedCount + 1
                    budget = budget - 1
                    if farId then despawn(farId) end
                else
                    p.failUntil = now + FAIL_RETRY_MS
                    if not nextRetryAt or p.failUntil < nextRetryAt then nextRetryAt = p.failUntil end
                end
            elseif state == 'loading' then
                done = false
                loadingSeen[p.hash] = true
            else
                badSeen = true
            end
            -- 'bad': skipped this time; asked again when the queue is rebuilt
        end

        if done and i == queueIndex then queueIndex = queueIndex + 1 end
        i = i + 1
    end

    if queueIndex > #queue then return 'done' end
    if budget <= 0 then return 'more' end
    if next(loadingSeen) ~= nil then return 'waiting' end
    -- Looked at the most it may in one pass: carry on next frame.
    return 'more'
end

-- ---------------------------------------------------------------------------
--  With rm_mapeditor: its engine does the work
-- ---------------------------------------------------------------------------

--- rm_mapeditor's engine is there (or started again), or it is gone.
local function engineChanged()
    if not Engine.on then
        print(L('engine_own'))
        dirty = true
        settled = false
        return
    end
    print(L('engine_editor'))
    -- Ours come down first: both at once could be too many for the game.
    local n = 0
    for id in pairs(spawned) do
        despawn(id)
        n = n + 1
        if n % TRIM_PER_PASS == 0 then Wait(0) end
    end
    queue, queueIndex = {}, 1
    local rows = {}
    for _, p in pairs(all) do rows[#rows + 1] = engineRow(p) end
    Engine.add('props', rows)
end

local STATS_EVERY_MS = 5000
local statsAt = 0

local function enginePass(px, py)
    Stream.update(Engine.x or px, Engine.y or py)
    local now = GetGameTimer()
    if now - statsAt >= STATS_EVERY_MS then
        statsAt = now
        local s = Engine.stats()
        if s and s.waiting > 0 and s.standing + s.others >= s.limit then warnFull(s.limit, s.waiting) end
    end
    Wait(Config.Interval)
end

-- ---------------------------------------------------------------------------
--  The loop
-- ---------------------------------------------------------------------------

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end
    Wait(1000)

    local moveSq = Config.MoveThreshold * Config.MoveThreshold
    local wasMoving = false

    local function pass()
        local pos = GetEntityCoords(PlayerPedId())
        if Engine.check() then engineChanged() end
        if Engine.on then return enginePass(pos.x, pos.y) end
        local dx, dy, dz = pos.x - lastX, pos.y - lastY, pos.z - lastZ
        local moved = dx * dx + dy * dy + dz * dz > moveSq

        Stream.update(pos.x, pos.y)

        if moved or dirty then
            lastX, lastY, lastZ = pos.x, pos.y, pos.z
            dirty = false
            evaluate(pos.x, pos.y, pos.z)
        end
        wasMoving = moved

        local state = reconcile()
        if state == 'more' then
            Wait(0)
        elseif state == 'waiting' then
            Wait(100)
        else
            local from = GetGameTimer()
            local latest = from + (wasMoving and Config.Interval or Config.IdleInterval)
            local soonest = from + Config.Interval
            repeat
                Wait(100)
                local t = GetGameTimer()
            until t >= latest or (dirty and t >= soonest)
        end
    end

    -- One error must never stop the loader for good: it is printed, and the
    -- loop carries on a second later.
    while true do
        local ok, err = pcall(pass)
        if not ok then
            print('rm_prop_loader: error in the loop: ' .. tostring(err))
            dirty = true
            Wait(1000)
        end
    end
end)

-- ---------------------------------------------------------------------------
--  For the commands
-- ---------------------------------------------------------------------------

function Main.stats()
    local s = Engine.on and Engine.stats()
    if s then
        return { standing = s.standing, waiting = s.waiting, limit = s.limit, others = s.others, engine = true }
    end
    local waiting = 0
    for id in pairs(wanted) do
        if not spawned[id] then waiting = waiting + 1 end
    end
    return { standing = spawnedCount, waiting = waiting, limit = Config.MaxProps, others = 0, engine = false }
end

--- fn(x, y, z) for each of our props that stands; with rm_mapeditor's engine
--- for each within DEBUG_DISTANCE, standing or not.
local DEBUG_DISTANCE = 100.0
function Main.eachSpot(fn)
    if not Engine.on then
        for id in pairs(spawned) do
            local p = all[id]
            if p then fn(p.x, p.y, p.z) end
        end
        return
    end
    local at = GetEntityCoords(PlayerPedId())
    for _, p in pairs(all) do
        local dx, dy = p.x - at.x, p.y - at.y
        if dx * dx + dy * dy <= DEBUG_DISTANCE * DEBUG_DISTANCE then fn(p.x, p.y, p.z) end
    end
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, entity in pairs(spawned) do
        if stillOurs(entity) then Spawn.delete(entity) end
    end
end)

-- ---------------------------------------------------------------------------
--  For other resources (rm_prop_deleter, rm_mapeditor)
-- ---------------------------------------------------------------------------

--- Is this entity a prop this loader placed? Other resources use this to
--- leave our props alone:
---   exports.rm_prop_loader:ownsEntity(entity)
exports('ownsEntity', function(entity)
    if Engine.on then return Engine.prop(entity) ~= nil end
    return byEntity[entity] ~= nil and stillOurs(entity)
end)
