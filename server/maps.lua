--[[
    rm_prop_loader · server/maps.lua

    Reads every map (the map folders, server/folders.lua), checks it, and
    builds the grid the players are sent from.

    A prop on the wire is a small array, always in this order:
      { hash, x, y, z, pitch, roll, yaw, flags, lod, alpha }
    flags: collision 1, visible 2, frozen 4, dynamic 8.

    A broken prop is skipped, not its whole map. A broken file is skipped,
    not the whole script.

    "ymaps": the names of the map's .ymap files, its doors and painted plants
    (in its map folder's stream/). The game loads them by itself; the players
    are told which to hide, those of a map that is not on (client/ymaps.lua).

    "config": a zone config file beside the map file, made for another prop
    script; its props count as the map's own (server/importer.lua).
]]

Maps = {
    -- The loaded data: { cells = { key = { record, ... } }, hashes = { key = number },
    --                    list = { map summary, ... }, editorKey = string }
    current = nil,
    -- Raised on every reload; sent with cells so players can tell old answers
    -- from new. From the clock, so it is higher than any before a restart of
    -- this script: an answer sent before it can still be on its way.
    gen = os.time() * 1000,
}

local RES = GetCurrentResourceName()

local FLAG_COLLISION, FLAG_VISIBLE, FLAG_FROZEN, FLAG_DYNAMIC = 1, 2, 4, 8

-- The only alpha levels the game shows (rm_mapeditor client/natives.lua).
local ALPHA_STEPS = { 0, 51, 102, 153, 204, 255 }

-- ---------------------------------------------------------------------------
--  Small helpers
-- ---------------------------------------------------------------------------

local function round4(value)
    return math.floor(value * 10000 + 0.5) / 10000
end

--- A list, or an empty table. { ... } in the file where [ ... ] is meant has
--- names for keys: said, or the whole part would be missing silently.
local function isList(v)
    if type(v) ~= 'table' then return false end
    for k in pairs(v) do
        if math.type(k) ~= 'integer' then return false end
    end
    return true
end

--- A number that can be a place in the world. A huge one (a slip of the hand
--- in a file) kept a loop over squares of the map going for ever.
local function inWorld(n)
    return type(n) == 'number' and n == n and math.abs(n) < 1000000
end

local function isVec3(v)
    return type(v) == 'table' and inWorld(v[1]) and inWorld(v[2]) and inWorld(v[3])
end

--- The last place in a list. A null in the file leaves a hole, and ipairs stops
--- there: what came after it was lost without a word.
local function lastIndex(list)
    local last = 0
    for k in pairs(list) do
        if math.type(k) == 'integer' and k > last then last = k end
    end
    return last
end

local function snapAlpha(alpha)
    local best, bestDiff = 255, math.huge
    for i = 1, #ALPHA_STEPS do
        local diff = math.abs(ALPHA_STEPS[i] - alpha)
        if diff < bestDiff then best, bestDiff = ALPHA_STEPS[i], diff end
    end
    return best
end

--- Every hash as a signed 32-bit number, as the game hands them back,
--- whatever way the map file wrote it (rm_mapeditor may write it unsigned).
local function toSigned(hash)
    hash = math.tointeger(hash)
    if not hash then return nil end
    hash = hash & 0xFFFFFFFF
    if hash >= 0x80000000 then hash = hash - 0x100000000 end
    return hash
end

--- A model name, or a hash written as a number (rm_mapeditor's rule).
local function modelHash(model)
    if type(model) == 'number' then return toSigned(model) end
    if type(model) ~= 'string' or model == '' then return nil end
    local number = tonumber(model)
    if number then return toSigned(number) end
    return toSigned(GetHashKey(model))
end

-- ---------------------------------------------------------------------------
--  Checking one prop and one map
-- ---------------------------------------------------------------------------

--- @return table|nil record, string|nil why it was skipped
local function readProp(p)
    if type(p) ~= 'table' then return nil, 'not an object' end

    local hash = modelHash(p.model)
    if not hash or hash == 0 then return nil, 'model missing' end
    if not isVec3(p.pos) then return nil, 'pos must be [x, y, z]' end

    local rot = p.rot
    if rot ~= nil and not isVec3(rot) then return nil, 'rot must be [pitch, roll, yaw]' end
    rot = rot or { 0.0, 0.0, 0.0 }

    local flags = 0
    if p.collision ~= false then flags = flags | FLAG_COLLISION end
    if p.visible ~= false then flags = flags | FLAG_VISIBLE end
    if p.frozen ~= false then flags = flags | FLAG_FROZEN end
    if p.dynamic == true then flags = flags | FLAG_DYNAMIC end

    local lod = tonumber(p.lod) or Config.DefaultLod
    lod = math.floor(math.max(0, math.min(65535, lod)))

    local alpha = snapAlpha(math.max(0, math.min(255, tonumber(p.alpha) or 255)))

    return {
        hash,
        round4(p.pos[1]), round4(p.pos[2]), round4(p.pos[3]),
        round4(rot[1]), round4(rot[2]), round4(rot[3]),
        flags, lod, alpha,
    }
end

-- More than a map has (two), and far fewer than would be worth a message each.
local MAX_YMAPS = 50

--- The names of a map's .ymap files, in small letters.
local function readYmaps(id, list, problems)
    local out = {}
    if list == nil then return out end
    if not isList(list) then
        problems[#problems + 1] = L('ymaps_bad', id)
        return out
    end
    for i = 1, math.min(lastIndex(list), MAX_YMAPS) do
        local name = list[i]
        if type(name) == 'string' and #name <= 100 and name:match('^[%w_%-]+$') then
            out[#out + 1] = name:lower()
        else
            problems[#problems + 1] = L('ymaps_bad', id)
        end
    end
    return out
end

--- @param problems table messages are added here
--- @return table|nil map, string|nil why the whole map was skipped
local function readMap(id, data, problems)
    if type(data) ~= 'table' then return nil, 'not a JSON object' end
    if data.format ~= 1 then return nil, '"format" must be 1' end
    if type(data.name) ~= 'string' or data.name == '' then return nil, '"name" is missing' end
    if data.props ~= nil and not isList(data.props) then return nil, '"props" must be a list: [ ... ]' end

    local source = type(data.source) == 'table' and data.source or {}
    local map = {
        id = id,
        name = data.name,
        enabled = data.enabled ~= false,
        uuid = type(source.uuid) == 'string' and source.uuid or nil,
        props = {},
        names = {},   -- model hash -> as the file names it, for a message
        skipped = 0,
        ymaps = readYmaps(id, data.ymaps, problems),
    }

    local list = data.props or {}
    for i = 1, lastIndex(list) do
        local p = list[i]
        local record, why = readProp(p)
        if record then
            map.props[#map.props + 1] = record
            map.names[record[1]] = tostring(p.model)
        else
            map.skipped = map.skipped + 1
            problems[#problems + 1] = L('entry_skipped', id, i, why)
        end
    end

    return map
end

--- "config": the props of the zone config file beside the map file.
local function addConfig(map, res, file, problems)
    local zones, why = ZoneImport.read(res, file)
    if not zones then
        problems[#problems + 1] = L(why, map.id, tostring(file))
        return
    end
    for _, p in ipairs(zones.props) do
        local record, bad = nil, p.why
        if not bad then record, bad = readProp(p) end
        if record then
            map.props[#map.props + 1] = record
            map.names[record[1]] = tostring(p.model)
        else
            map.skipped = map.skipped + 1
            problems[#problems + 1] = L('config_line', map.id, file, p.line, bad)
        end
    end
end

-- ---------------------------------------------------------------------------
--  When each map file was written (server/files.js answers; waits up to 5 s)
-- ---------------------------------------------------------------------------

local waiting = {}
local nextRequest = 0

AddEventHandler(RES .. ':files:dated', function(requestId, times)
    local done = waiting[requestId]
    if done then
        waiting[requestId] = nil
        done(times)
    end
end)

--- "folder/file" -> its date, as last told. Kept, so that of a map that is
--- here twice the same one counts when the dates cannot be had for once.
local dates = {}

--- Must be called from a thread (it waits).
local function readDates(files)
    nextRequest = nextRequest + 1
    local id = nextRequest
    local times = nil
    waiting[id] = function(out) times = out end
    TriggerEvent(RES .. ':files:dates', id, files)
    local deadline = GetGameTimer() + 5000
    while times == nil and GetGameTimer() < deadline do Wait(0) end
    waiting[id] = nil
    if type(times) ~= 'table' then
        print(L('no_dates'))
        return
    end
    for i, f in ipairs(files) do dates[f.res .. '/' .. f.file] = times[i] end
end

-- ---------------------------------------------------------------------------
--  Building everything
-- ---------------------------------------------------------------------------

--- A short number that changes when a cell's contents change, and about how
--- many bytes the cell is (server/stream.lua).
local function fingerprint(cell)
    local text = json.encode(cell)
    return GetHashKey(text), #text
end

--- Two files of one map (the same source.uuid: renamed in the editor and
--- exported again): only the newer one counts, or everything in it would be
--- there twice. Also when the newer one is switched off: then the map is off,
--- and its older version does not come up instead. `when[map]` is its file's
--- date.
--- @return table map -> the map that stands in its place
local function twice(maps, when)
    local best, loser = {}, {}
    for _, map in ipairs(maps) do
        if map.uuid then
            local other = best[map.uuid]
            if not other then
                best[map.uuid] = map
            elseif (when[map] or 0) > (when[other] or 0) then
                best[map.uuid] = map
                loser[other] = true
            else
                loser[map] = true
            end
        end
    end
    for map in pairs(loser) do loser[map] = best[map.uuid] end
    return loser
end

--- Read one map's file. Used by the build and by props_check.
--- @param f table { res, file, id } (Folders.list)
--- @return table|nil map, table problems
function Maps.readFile(f)
    local problems = {}
    local id, shown = f.id, f.res .. '/' .. f.file
    local text = LoadResourceFile(f.res, f.file)
    if not text then
        problems[#problems + 1] = L('file_unreadable', shown)
        return nil, problems
    end
    -- CFX's json.decode returns nil, position, message on bad JSON (it does not throw).
    local ok, data, pos, msg = pcall(json.decode, text)
    if not ok or type(data) ~= 'table' then
        local why = not ok and tostring(data)
            or (msg and ('%s (at %s)'):format(tostring(msg), tostring(pos)))
            or 'not a JSON object'
        problems[#problems + 1] = L('file_bad_json', shown, why)
        return nil, problems
    end
    local map, why = readMap(id, data, problems)
    if not map then
        problems[#problems + 1] = L('map_skipped', id, why)
        return nil, problems
    end
    if data.config ~= nil then addConfig(map, f.res, data.config, problems) end
    return map, problems
end

--- The .ymap files each map had when it was last read: map id -> list. For a
--- file with a fault since: its props are gone, so these go too.
local lastYmaps = {}

--- Map folders with .ymap files, of now or before: folder -> true.
local hasYmaps = {}

--- The .ymap files of the maps that are on, and those of the others: hidden.
--- One that a map that is on has too (the same map twice) is shown.
--- @return table hide, table show — two lists, each in a fixed order
local function ymapLists(maps, skipped)
    local shown, hidden = {}, {}
    for _, map in ipairs(maps) do
        lastYmaps[map.id] = map.ymaps
        if map.res and #map.ymaps > 0 then hasYmaps[map.res] = true end
        for _, name in ipairs(map.ymaps or {}) do
            (map.status == 'on' and shown or hidden)[name] = true
        end
    end
    for id in pairs(skipped) do
        for _, name in ipairs(lastYmaps[id] or {}) do hidden[name] = true end
    end
    local hide, show = {}, {}
    for name in pairs(hidden) do if not shown[name] then hide[#hide + 1] = name end end
    for name in pairs(shown) do show[#show + 1] = name end
    table.sort(hide)
    table.sort(show)
    return hide, show
end

--- Read every map and build the grid. Must be called from a thread.
--- @return table|nil the new data, or nil if nothing could be read
local function build()
    local folders = Folders.list()
    readDates(folders)

    local problems = {}
    local maps = {}
    local broken = 0

    local when = {}
    local skipped = {}   -- map id -> true: its file has a fault now
    for i, f in ipairs(folders) do
        local map, fileProblems = Maps.readFile(f)
        for _, p in ipairs(fileProblems) do problems[#problems + 1] = p end
        if map then
            maps[#maps + 1] = map
            when[map] = dates[f.res .. '/' .. f.file]
            map.res = f.res
        else
            broken = broken + 1
            skipped[f.id] = true
        end
        -- Hundreds of big maps in one go held the whole server for a moment.
        if i % 5 == 0 then Wait(0) end
    end

    -- Which maps are on: not switched off, not one of rm_mapeditor's
    -- own, and not an older file of a map that is here twice.
    local inEditor, editorKey = Editor.maps()
    local newer = twice(maps, when)
    for _, map in ipairs(maps) do
        if map.uuid and inEditor[map.uuid] then
            map.status = 'editor'
        elseif newer[map] then
            map.status = 'twice'
        elseif not map.enabled then
            map.status = 'off'
        else
            map.status = 'on'
        end
    end
    local hide, show = ymapLists(maps, skipped)

    -- Into the grid, only maps that are on.
    local cells, list = {}, {}
    local names = {}   -- model hash -> { name, map id }, of the maps that are on
    local mapsOn, propsOn, skippedMaps = 0, 0, broken

    for _, map in ipairs(maps) do
        -- A map with nothing for this script is not ours to list (it may have
        -- only deletes or vegetation).
        local ymaps = #(map.ymaps or {})
        if #map.props > 0 or map.skipped > 0 or ymaps > 0 then
            local status = map.status
            if status == 'off' then
                problems[#problems + 1] = L('map_disabled', map.id)
            elseif status == 'editor' then
                problems[#problems + 1] = L('map_in_editor', map.id)
            elseif status == 'twice' then
                problems[#problems + 1] = L('map_twice', map.id, newer[map].id)
            end

            if status == 'on' then
                mapsOn = mapsOn + 1
                for hash, name in pairs(map.names) do names[hash] = names[hash] or { name, map.id } end
                for _, record in ipairs(map.props) do
                    local key = Grid.keyAt(record[2], record[3])
                    local cell = cells[key]
                    if not cell then
                        cell = {}
                        cells[key] = cell
                    end
                    cell[#cell + 1] = record
                    propsOn = propsOn + 1
                end
            else
                skippedMaps = skippedMaps + 1
            end

            list[#list + 1] = {
                id = map.id, name = map.name, props = #map.props, ymaps = ymaps,
                skipped = map.skipped, status = status,
            }
        end
    end

    local hashes, sizes, cellCount = {}, {}, 0
    for key, cell in pairs(cells) do
        hashes[key], sizes[key] = fingerprint(cell)
        cellCount = cellCount + 1
    end

    for _, p in ipairs(problems) do print(p) end
    print(L('loaded', mapsOn, propsOn, cellCount, skippedMaps))

    return { cells = cells, hashes = hashes, sizes = sizes, list = list, editorKey = editorKey,
        names = names, hide = hide, show = show }
end

local function doReload(tellPlayers)
    local new = build()
    if not new then return end
    Maps.tellLive()

    local old = Maps.current
    Maps.gen = Maps.gen + 1
    new.gen = Maps.gen
    Maps.current = new

    if not tellPlayers or not old then return end

    if table.concat(new.hide, ' ') ~= table.concat(old.hide, ' ') or table.concat(new.show, ' ') ~= table.concat(old.show, ' ') then
        TriggerClientEvent('rm_prop_loader:ymaps', -1, new.hide, new.show, new.gen)
    end

    -- Only the cells whose contents changed (or appeared, or went).
    local changed, seen = {}, {}
    for key, hash in pairs(new.hashes) do
        seen[key] = true
        if old.hashes[key] ~= hash then changed[#changed + 1] = key end
    end
    for key in pairs(old.hashes) do
        if not seen[key] then changed[#changed + 1] = key end
    end

    if #changed > 0 then
        -- In slices, so a reload that touches thousands of cells never makes one huge event.
        for i = 1, #changed, 500 do
            TriggerClientEvent('rm_prop_loader:changed', -1, { table.unpack(changed, i, math.min(i + 499, #changed)) }, new.gen)
        end
    end
    print(L('reloaded', #changed))
end

local reloading, again, againTell = false, false, false

--- Load (or reload) everything. Must be called from a thread. Reloads asked
--- for while one runs are done once more after it, never two at a time.
--- @param tellPlayers boolean send changed cells to players (a reload)
function Maps.reload(tellPlayers)
    if reloading then
        again = true
        againTell = againTell or tellPlayers
        return
    end
    reloading = true
    -- pcall: one error must never leave `reloading` stuck (every later reload would be ignored).
    local ok, err = pcall(doReload, tellPlayers)
    if not ok then print(GetCurrentResourceName() .. ': reload failed: ' .. tostring(err)) end
    while again do
        again = false
        local tell = againTell
        againTell = false
        ok, err = pcall(doReload, tell)
        if not ok then print(GetCurrentResourceName() .. ': reload failed: ' .. tostring(err)) end
    end
    reloading = false
end

-- ---------------------------------------------------------------------------
--  A map with .ymap files started or stopped while players are on
-- ---------------------------------------------------------------------------

-- RedM takes new stream files in and out of a running game badly: players
-- crashed when they came back to the place later (seen in our tests). It
-- cannot be prevented from here, so the console says what to do.
local live = {}   -- folder -> true: since the last reload
local function onFolder(resource)
    if Folders.is(resource) and GetNumPlayerIndices() > 0 then live[resource] = true end
end
AddEventHandler('onResourceStart', onFolder)
AddEventHandler('onResourceStop', onFolder)

--- After a reload: told once for each such folder.
function Maps.tellLive()
    for res in pairs(live) do
        live[res] = nil
        if hasYmaps[res] then print(L('ymaps_live', res)) end
    end
end
