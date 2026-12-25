--[[
    rm_prop_loader · client/stream.lua

    Keeps the cells around the player, and only those:
      - asks the server for the cells within spawn distance + buffer that it
        does not have yet (64 at a time; again after 5 s if no answer)
      - forgets cells that are 2 cells further than that, and their props
      - after a reload, asks again for the changed cells it holds; what is
        standing stays standing until the new data arrives (no blinking)

    A cell's props are keyed by an id made of the cell and the prop's own
    values, so a prop that did not change keeps its id across a reload and
    is not despawned and spawned again.
]]

Stream = {
    cells = {},    -- key -> { hash = fingerprint, props = { id -> prop } }
    pending = {},  -- key -> time asked
    want = {},     -- key -> the reload number this player must have (after a reload)
}

local OWN_SPAN = Grid.span(Config.SpawnDistance + Config.DespawnBuffer)

--- How many cells round the player are wanted: as far as this script reaches,
--- or as rm_mapeditor's engine does while it does the work.
local function needSpan()
    local reach = Engine.on and Engine.reach and tonumber(Engine.reach['props'])
    return reach and Grid.span(reach) or OWN_SPAN
end
local RETRY_MS = 5000
--- This run of the script, sent with each request and back with its answer: an
--- answer to the run before a restart can still be on its way, with the maps
--- as they were then.
local RUN = GetGameTimer()
local BATCH = 64

local function send(keys)
    local batch = {}
    for i = 1, #keys do
        batch[#batch + 1] = keys[i]
        if #batch == BATCH then
            TriggerServerEvent('rm_prop_loader:need', batch, RUN)
            batch = {}
        end
    end
    if #batch > 0 then TriggerServerEvent('rm_prop_loader:need', batch, RUN) end
end

local function makeProps(key, records)
    local props, seen = {}, {}
    for i = 1, #records do
        local r = records[i]
        local base = table.concat(r, ',')
        local n = (seen[base] or 0) + 1
        seen[base] = n
        local id = key .. '|' .. base .. '#' .. n
        props[id] = {
            id = id, cell = key,
            hash = r[1], x = r[2], y = r[3], z = r[4],
            rx = r[5], ry = r[6], rz = r[7],
            flags = r[8], lod = r[9], alpha = r[10],
        }
    end
    return props
end

--- Ask for missing cells near x, y and forget far ones. Cheap; called every pass.
function Stream.update(x, y)
    local now = GetGameTimer()
    local ask = {}
    local span = needSpan()
    local keys = Grid.around(x, y, span)
    for i = 1, #keys do
        local key = keys[i]
        if not Stream.cells[key] then
            local asked = Stream.pending[key]
            if not asked or now - asked > RETRY_MS then
                Stream.pending[key] = now
                ask[#ask + 1] = key
            end
        end
    end
    -- Cells a reload changed: asked again until an answer at least that new
    -- arrives (an older answer may still have been on its way, or the
    -- server's rate limit may have dropped the request).
    for key, gen in pairs(Stream.want) do
        local cell = Stream.cells[key]
        if cell and (cell.gen or 0) < gen then
            local asked = Stream.pending[key]
            if not asked or now - asked > RETRY_MS then
                Stream.pending[key] = now
                ask[#ask + 1] = key
            end
        elseif not cell and not Stream.pending[key] then
            Stream.want[key] = nil
        end
    end

    if #ask > 0 then send(ask) end

    local cx, cy = Grid.cellOf(x, y)
    for key in pairs(Stream.cells) do
        if Grid.cellDistance(key, cx, cy) > span + 2 then
            Stream.want[key] = nil
            Main.dropCell(key)
            Stream.cells[key] = nil
        end
    end
end

function Stream.count()
    local cells, props = 0, 0
    for _, cell in pairs(Stream.cells) do
        cells = cells + 1
        for _ in pairs(cell.props) do props = props + 1 end
    end
    return cells, props
end

RegisterNetEvent('rm_prop_loader:cells', function(list, run)
    if type(list) ~= 'table' or run ~= RUN then return end
    for i = 1, #list do
        local item = list[i]
        local key, hash, records, gen = item[1], item[2], item[3], tonumber(item[4]) or 0
        if type(key) == 'string' then
            local old = Stream.cells[key]
            -- A small answer sent after a reload can be here before a big one
            -- sent earlier: the older one is not taken, or it stayed for good.
            local stale = old and (old.gen or 0) > gen
            Stream.pending[key] = nil
            if not stale and (not old or old.hash ~= hash) then
                local props = makeProps(key, type(records) == 'table' and records or {})
                Main.cellChanged(old and old.props or nil, props)
                Stream.cells[key] = { hash = hash, props = props }
            end
            if not stale then Stream.cells[key].gen = gen end
            if Stream.want[key] and gen >= Stream.want[key] then Stream.want[key] = nil end
        end
    end
    Main.invalidate()
end)

-- A reload changed these cells: ask again for the ones we hold.
RegisterNetEvent('rm_prop_loader:changed', function(keys, gen)
    if type(keys) ~= 'table' then return end
    gen = tonumber(gen) or 0
    local ask = {}
    for i = 1, #keys do
        local key = keys[i]
        -- Held, or asked for and still on its way: it must be at least this new.
        if Stream.cells[key] or Stream.pending[key] then
            Stream.want[key] = math.max(Stream.want[key] or 0, gen)
            Stream.pending[key] = GetGameTimer()
            ask[#ask + 1] = key
        end
    end
    if #ask > 0 then send(ask) end
end)

-- The server cannot send these yet (it does not know that the player
-- teleported, or much is still on its way): asked again in a second.
RegisterNetEvent('rm_prop_loader:later', function(keys)
    if type(keys) ~= 'table' then return end
    local askAgain = GetGameTimer() - RETRY_MS + 1000
    for i = 1, #keys do
        if Stream.pending[keys[i]] then Stream.pending[keys[i]] = askAgain end
    end
end)

-- The server finished loading: ask again for everything still missing.
RegisterNetEvent('rm_prop_loader:ready', function()
    Stream.pending = {}
    Main.invalidate()
end)
