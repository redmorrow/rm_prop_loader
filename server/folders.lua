--[[
    SAME FILE IN ALL 3 SCRIPTS (rm_prop_loader, rm_prop_deleter,
    rm_vegetation_remover). Keep them equal.

    Finds the maps. Each map is a folder of its own, a resource, with
    everything of it inside (rm_mapeditor's "RedMorrow Scripts" export makes
    one). They are kept together in one folder with brackets in its name, or
    the server does not look inside:

      [rm_maps]/
        camp/
          fxmanifest.lua     has the line  rm_map 'camp.json'
          camp.json          the map file: props, removed props, removed grass
          stream/            its doors and painted plants (.ymap files): the
                             game loads them, rm_prop_loader hides them while
                             the map is not on

    A map folder is found by its rm_map line, whatever it is called and
    wherever it is in the resources, and only while it is started. The map is
    listed by its folder's name.
]]

Folders = {}

local KEY = 'rm_map'
local SETTLE_MS = 500
local NONE_MS = 30000

local function count(res)
    return tonumber(GetNumResourceMetadata(res, KEY)) or 0
end

local function withoutExt(file)
    return (file:gsub('%.[jJ][sS][oO][nN]$', ''))
end

--- Does this resource have a map in it?
function Folders.is(res)
    return count(res) > 0
end

--- The map files of every map folder that is started, in a fixed order.
--- @return table array of { res, file, id } — id: how the map is called in
---   messages and commands: its folder, and the file too when a folder has
---   more than one
function Folders.list()
    local out = {}
    for i = 0, GetNumResources() - 1 do
        local res = GetResourceByFindIndex(i)
        if res and GetResourceState(res) == 'started' then
            local files = {}
            for n = 0, count(res) - 1 do
                local file = GetResourceMetadata(res, KEY, n)
                if type(file) == 'string' and file ~= '' and not file:find('..', 1, true) then
                    files[#files + 1] = file
                end
            end
            for _, file in ipairs(files) do
                out[#out + 1] = { res = res, file = file, id = #files == 1 and res or (res .. '/' .. withoutExt(file)) }
            end
        end
    end
    table.sort(out, function(a, b)
        if a.res ~= b.res then return a.res < b.res end
        return a.file < b.file
    end)
    return out
end

--- The map a name typed in the console stands for: the folder's, or the
--- file's, with or without .json.
--- @return table|nil { res, file, id }
function Folders.find(name)
    local wanted = withoutExt(tostring(name)):lower()
    for _, f in ipairs(Folders.list()) do
        local res, file = f.res:lower(), withoutExt(f.file):lower()
        if wanted == res or wanted == file or wanted == res .. '/' .. file then return f end
    end
    return nil
end

-- ---------------------------------------------------------------------------
--  A map folder is started or stopped: every map is read again
-- ---------------------------------------------------------------------------

-- Once, after the last of them: a server starts all its map folders in a row.
local dueAt = nil
local function readSoon()
    local waiting = dueAt ~= nil
    dueAt = GetGameTimer() + SETTLE_MS
    if waiting then return end
    CreateThread(function()
        while GetGameTimer() < dueAt do Wait(100) end
        dueAt = nil
        Maps.reload(true)
    end)
end

local function onFolder(resource)
    if count(resource) > 0 then readSoon() end
end

AddEventHandler('onResourceStart', onFolder)
AddEventHandler('onResourceStop', onFolder)

-- Nothing to show a while after the start: most likely the maps are in a
-- folder without brackets, and the server never looked inside.
CreateThread(function()
    Wait(NONE_MS)
    if #Folders.list() == 0 and not (Maps.current and #Maps.current.list > 0) then print(L('no_maps')) end
end)
