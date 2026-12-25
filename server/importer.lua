--[[
    SAME FILE IN rm_prop_loader AND rm_prop_deleter. Keep them equal.
    (rm_vegetation_remover has nothing to read in such a file.)

    Reads a zone config file: a config.lua with zones and a list of objects
    in each, the format other prop scripts use. A map folder has it beside
    its map file, which names it: "config": "config.lua" (the ready folder
    mymap/ in this script). The file is read as TEXT and never run: running
    someone's file could do anything. What it understands:

      Config.Zones = {
          { name = "Zone", thickness = 20, point = glm.polygon.new({ vec3(x, y, z), ... }),
            deleteAll = true,                                                                 -- all in the zone goes
            objects = {
              { model = `p_barrel02x`, coords = vec3(x, y, z), rotation = vec3(p, r, y) },  -- a prop to place
              { model = `p_barrel02x`, coords = vec3(x, y, z), distance = 1.0 },              -- a prop to remove
          } },
      }

    The objects count in whatever they stand: zones, one zone, or a bare
    `objects = { ... }` block. A zone itself counts only with `deleteAll =
    true`; its name, its `point` (or `points`) and its `thickness` are read.
    Debug and outer zones are not needed. Models may be `name`, "name",
    'name', GetHashKey("name") or a number; vectors vec3(...) or vector3(...).
    Anything computed is skipped, and its line is named.
]]

ZoneImport = {}

-- Deeper than any such file: zones, a zone, its objects, an object.
local MAX_DEPTH = 20

--- The text without its comments, every line still at its own number.
local function stripComments(text)
    text = text:gsub('\r\n?', '\n')
    -- Block comments: --[[ ... ]] and --[==[ ... ]==]
    text = text:gsub('%-%-%[(=*)%[(.-)%]%1%]', function(_, inside) return (inside:gsub('[^\n]+', '')) end)
    -- Line comments
    return (text:gsub('%-%-[^\n]*', ''))
end

--- A function that says on which line a place in the text is. The places
--- must come in their order.
local function lineOf(text)
    local from, line = 1, 1
    return function(place)
        while true do
            local newline = text:find('\n', from, true)
            if not newline or newline >= place then return line end
            from, line = newline + 1, line + 1
        end
    end
end

--- "(1.0, 2.0, 3.0)" -> { 1.0, 2.0, 3.0 }, or nil if it is not 3 plain numbers.
local function parseVec(paren)
    if not paren then return nil end
    local out = {}
    for part in paren:sub(2, -2):gmatch('[^,]+') do
        local value = tonumber((part:gsub('%s', '')))
        if value == nil then return nil end
        out[#out + 1] = value
    end
    if #out ~= 3 then return nil end
    return out
end

local function has(obj, name)
    return obj:find('[^%w_]' .. name .. '%s*=') ~= nil
end

local function fieldVec(obj, name)
    return parseVec(obj:match('[^%w_]' .. name .. '%s*=%s*vec[tor]*3%s*(%b())'))
end

local function fieldModel(obj)
    local raw = obj:match('[^%w_]model%s*=%s*([^,;}\n]+)')
    if not raw then return nil end
    raw = raw:gsub('%s+$', '')
    return raw:match('^`([^`]+)`$')
        or raw:match('^"([^"]+)"$')
        or raw:match("^'([^']+)'$")
        or raw:match('^GetHashKey%s*%(%s*["\']([^"\']+)["\']%s*%)$')
        or raw:match('^(-?%d+)$')
end

--- Every { ... } with a model and coords of its own, however deep it stands.
--- @param found function(text of the object, its place in the whole text)
local function eachObject(text, offset, depth, found)
    for place, block in text:gmatch('()(%b{})') do
        local inside = block:sub(2, -2)
        local own = '{' .. inside:gsub('%b{}', ' ') .. '}'
        local model, coords = has(own, 'model'), has(own, 'coords')
        local nothingInside = not inside:find('{', 1, true)
        if (model and coords) or (nothingInside and (model or coords)) then
            found(own, offset + place)
        elseif not nothingInside and depth < MAX_DEPTH then
            eachObject(inside, offset + place, depth + 1, found)
        end
    end
end

--- Every { ... } that says `deleteAll = true` itself, however deep it stands.
--- @param found function(text of the block, its own part of it, its place)
local function eachDeleteAll(text, offset, depth, found)
    for place, block in text:gmatch('()(%b{})') do
        local inside = block:sub(2, -2)
        local own = '{' .. inside:gsub('%b{}', ' ') .. '}'
        if own:find('[^%w_]deleteAll%s*=%s*true') then
            found(block, own, offset + place)
        elseif depth < MAX_DEPTH and inside:find('{', 1, true) then
            eachDeleteAll(inside, offset + place, depth + 1, found)
        end
    end
end

--- A zone's corners, its `point = glm.polygon.new({ vec3(...), ... })`.
--- @return table|nil { { x, y, z }, ... }
local function zonePoints(block)
    -- Only a name and a bracket may stand between the = and the list: with
    -- anything else the next list of the zone (its objects) would be taken.
    local list = block:match('[^%w_]points?%s*=%s*[%w_%.%s%(]-(%b{})')
    if not list then return nil end
    local points = {}
    for paren in list:gmatch('vec[tor]*%d%s*(%b())') do
        local p = parseVec(paren)
        if not p then return nil end
        points[#points + 1] = p
    end
    return #points > 0 and points or nil
end

--- @param text string the file's text
--- @return table { props, delete, zones }
---   props   { model, pos, rot, line }, ...        to place
---   delete  { model, pos, distance, line }, ...   to remove
---           (one that cannot be read: { why, line })
---   zones   { name, points, height, line }, ...   everything in them to remove
---           (its `points` or `height` nil: not there, or not understood)
function ZoneImport.parse(text)
    local out = { props = {}, delete = {}, zones = {} }
    text = stripComments(text or '')

    local line = lineOf(text)
    eachObject(text, 0, 1, function(obj, place)
        -- One with a rotation is one to place, whatever else it has: as
        -- rm_mapeditor reads the same file.
        local remove = has(obj, 'distance') and not has(obj, 'rotation')
        local entry = { line = line(place), model = fieldModel(obj), pos = fieldVec(obj, 'coords') }
        if not entry.model then
            entry.why = 'model not understood'
        elseif not entry.pos then
            entry.why = 'coords not understood'
        elseif remove then
            entry.distance = tonumber((obj:match('[^%w_]distance%s*=%s*([^,;}\n]+)') or ''):match('^%s*(.-)%s*$'))
            -- Worked out somewhere else in their script. Never taken for one to place.
            if not entry.distance then entry.why = 'distance is not a plain number' end
        else
            entry.rot = fieldVec(obj, 'rotation')
            if not entry.rot and has(obj, 'rotation') then entry.why = 'rotation not understood' end
        end
        local list = remove and out.delete or out.props
        list[#list + 1] = entry
    end)

    local zoneLine = lineOf(text)
    eachDeleteAll(text, 0, 1, function(block, own, place)
        -- Its line is the `deleteAll`'s: the one to look at in the file.
        local at = block:find('[^%w_]deleteAll%s*=%s*true') or 0
        out.zones[#out.zones + 1] = {
            name = own:match('[^%w_]name%s*=%s*"([^"]*)"') or own:match("[^%w_]name%s*=%s*'([^']*)'"),
            points = zonePoints(block),
            height = tonumber((own:match('[^%w_]thickness%s*=%s*([%d%.]+)'))),
            line = zoneLine(place + at),
        }
    end)
    return out
end

--- The zone config file a map file names.
--- @param res string the map folder
--- @param file any what the map file has as "config"
--- @return table|nil as ZoneImport.parse
--- @return string|nil the message (locales) why there is none
function ZoneImport.read(res, file)
    if type(file) ~= 'string' or file == '' or file:find('..', 1, true) then return nil, 'config_bad' end
    local text = LoadResourceFile(res, file)
    if not text then return nil, 'config_missing' end
    local zones = ZoneImport.parse(text)
    if #zones.props == 0 and #zones.delete == 0 and #zones.zones == 0 then return nil, 'config_empty' end
    return zones
end
