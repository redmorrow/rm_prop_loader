--[[
    rm_prop_loader · client/commands.lua

      /props_stats   what the loader holds and shows right now (F8 and chat)
      /props_debug   on/off: a marker above each of our props, and the
                     stats in F8 every 5 seconds
]]

local MARKER_CYLINDER = 0x94FDAE17

local function statsLine()
    local cells, known = Stream.count()
    local s = Main.stats()
    local line = ('rm_prop_loader: %d cells, %d props known, %d standing, %d waiting, limit %d'):format(
        cells, known, s.standing, s.waiting, s.limit)
    if s.engine then line = line .. (' (run by rm_mapeditor, which has %d more of its own)'):format(s.others) end
    local hidden = Ymaps.hidden()
    if hidden > 0 then line = line .. (', %d .ymap hidden'):format(hidden) end
    return line
end

local function say(text)
    print(text)
    TriggerEvent('chat:addMessage', { args = { 'props', text } })
end

RegisterCommand('props_stats', function()
    say(statsLine())
end, false)

local debugOn, run = false, 0

RegisterCommand('props_debug', function()
    debugOn = not debugOn
    run = run + 1
    local mine = run   -- off and on again within 5 s: the older loops end
    say('rm_prop_loader debug ' .. (debugOn and 'ON' or 'OFF'))
    if not debugOn then return end

    CreateThread(function()
        while debugOn and run == mine do
            Main.eachSpot(function(x, y, z)
                DrawMarker(MARKER_CYLINDER, x, y, z + 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    0.2, 0.2, 0.4, 40, 220, 60, 160, false, false, 2, false, nil, nil, false)
            end)
            Wait(0)
        end
    end)

    CreateThread(function()
        while debugOn and run == mine do
            print(statsLine())
            Wait(5000)
        end
    end)
end, false)
