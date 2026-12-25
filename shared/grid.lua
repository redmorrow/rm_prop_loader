--[[
    SAME FILE IN ALL 3 SCRIPTS (rm_prop_loader, rm_prop_deleter,
    rm_vegetation_remover). Keep them equal.

    The world is cut into square cells. A prop belongs to the cell its x, y
    falls in. 128 m is the cell size rm_mapeditor uses too.
]]

Grid = {}

Grid.CELL = 128.0

--- @return integer cx, integer cy
function Grid.cellOf(x, y)
    return math.floor(x / Grid.CELL), math.floor(y / Grid.CELL)
end

--- @return string key such as "-12:7"
function Grid.key(cx, cy)
    return cx .. ':' .. cy
end

function Grid.keyAt(x, y)
    local cx, cy = Grid.cellOf(x, y)
    return Grid.key(cx, cy)
end

--- @return integer|nil cx, integer|nil cy
function Grid.parse(key)
    local a, b = tostring(key):match('^(-?%d+):(-?%d+)$')
    return math.tointeger(tonumber(a)), math.tointeger(tonumber(b))
end

--- How many cells out from the centre cell cover `radius` metres.
function Grid.span(radius)
    return math.ceil(radius / Grid.CELL)
end

--- Every cell key within `span` cells of the cell at x, y.
--- @return table array of keys
function Grid.around(x, y, span)
    local cx, cy = Grid.cellOf(x, y)
    local out = {}
    for dx = -span, span do
        for dy = -span, span do
            out[#out + 1] = Grid.key(cx + dx, cy + dy)
        end
    end
    return out
end

--- How many cells apart two cells are (the larger of the two steps).
function Grid.cellDistance(key, cx, cy)
    local kx, ky = Grid.parse(key)
    -- Either one nil: a number too big to be a cell, from a changed client.
    if not kx or not ky then return math.huge end
    return math.max(math.abs(kx - cx), math.abs(ky - cy))
end
