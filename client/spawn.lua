--[[
    rm_prop_loader · client/spawn.lua

    Creating, setting up and deleting one prop. The steps and their order
    follow rm_mapeditor's N.CreateObject / N.ApplyRecord, which are proven
    in game:
      - peds and wagons are refused (CREATE_OBJECT_NO_OFFSET throws on them)
      - RDR3's CREATE_OBJECT_NO_OFFSET takes 8 arguments
      - a model refused as static is asked again as dynamic (doors)
      - freeze LAST: collision or dynamics set on a frozen prop can wake it

    Props carry NO decorator. RDR3 has room for only 150 entities with a
    decorator in the whole game; one per prop filled it and crashed the
    game ("DecoratorExtension Pool Full, Size == 150"). Other scripts ask
    this resource instead, through its export ownsEntity(entity).
]]

Spawn = {}

local FLAG_COLLISION, FLAG_VISIBLE, FLAG_FROZEN, FLAG_DYNAMIC = 1, 2, 4, 8

--- @param p table a prop: hash, x, y, z, rx, ry, rz, flags, lod, alpha
--- @return number entity, or 0
local toldLiving = {}
function Spawn.create(p)
    if IsModelAPed(p.hash) or IsModelAVehicle(p.hash) then
        if not toldLiving[p.hash] then
            toldLiving[p.hash] = true
            TriggerServerEvent('rm_prop_loader:badModel', p.hash, true)
        end
        return 0
    end

    local dynamic = (p.flags & FLAG_DYNAMIC) ~= 0
    local x, y, z = p.x + 0.0, p.y + 0.0, p.z + 0.0

    local entity = CreateObjectNoOffset(p.hash, x, y, z, false, false, dynamic, false)
    local forcedDynamic = false
    if (not entity or entity == 0) and not dynamic then
        entity = CreateObjectNoOffset(p.hash, x, y, z, false, false, true, false)
        forcedDynamic = entity ~= nil and entity ~= 0
    end
    if not entity or entity == 0 then return 0 end

    SetEntityRotation(entity, p.rx + 0.0, p.ry + 0.0, p.rz + 0.0, 2, false)
    SetEntityLodDist(entity, p.lod)
    SetEntityCollision(entity, (p.flags & FLAG_COLLISION) ~= 0, true)
    SetEntityVisible(entity, (p.flags & FLAG_VISIBLE) ~= 0)
    -- 255 is left alone: setting it would put the prop on the see-through list.
    if p.alpha < 255 then SetEntityAlpha(entity, p.alpha, false) end
    if not forcedDynamic then SetEntityDynamic(entity, dynamic) end
    FreezeEntityPosition(entity, (p.flags & FLAG_FROZEN) ~= 0)
    return entity
end

function Spawn.delete(entity)
    if entity and entity ~= 0 and DoesEntityExist(entity) then
        SetEntityAsMissionEntity(entity, true, true)
        DeleteObject(entity)
    end
end

--- Signed 32-bit, the way the map data has its model hashes.
function Spawn.signed(hash)
    hash = math.tointeger(hash) or 0
    hash = hash & 0xFFFFFFFF
    if hash >= 0x80000000 then hash = hash - 0x100000000 end
    return hash
end
