--[[
    rm_prop_loader · server/commands.lua

    Server console only (txAdmin's console too):
      props_reload           read every map again, no restart
      props_list             every map, its props and its state
      props_check <map>      check one map's file and print its problems
]]

local function consoleOnly(source)
    if source ~= 0 then
        print(L('console_only'))
        return false
    end
    return true
end

RegisterCommand('props_reload', function(source)
    if not consoleOnly(source) then return end
    CreateThread(function()
        Maps.reload(true)
    end)
end, true)

RegisterCommand('props_list', function(source)
    if not consoleOnly(source) then return end
    local data = Maps.current
    if not data then
        print('rm_prop_loader: nothing loaded yet')
        return
    end
    print(('rm_prop_loader: %d maps'):format(#data.list))
    for _, m in ipairs(data.list) do
        print(('  %-32s %-6s %5d props%s%s  (%s)'):format(m.id, m.status, m.props,
            m.ymaps > 0 and (', ' .. m.ymaps .. ' .ymap') or '',
            m.skipped > 0 and (', ' .. m.skipped .. ' skipped') or '',
            m.name))
    end
end, true)

RegisterCommand('props_check', function(source, args)
    if not consoleOnly(source) then return end
    local name = args[1]
    if not name or name == '' then
        print(L('check_usage'))
        return
    end
    local f = Folders.find(name)
    if not f then
        print(L('check_unknown', name))
        return
    end
    local map, problems = Maps.readFile(f)
    for _, p in ipairs(problems) do print(p) end
    if map and #problems == 0 then
        print(L('check_ok', f.id, #map.props))
    elseif map then
        print(L('check_some', f.id, #map.props, #problems))
    end
end, true)
