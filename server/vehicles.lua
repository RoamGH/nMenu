-- nMenu server: vehicles players spawn (Vehicle Spawner, Saved Vehicles, Personal Vehicle), made on the server so
-- every player sees them (client-created entities stay on their client in Roam), and the server-side teleport
-- locations list (Misc Settings > Teleport Locations; staff can add to it, as vMenu's locations.json).

local Config = nMenu.Config

-- The vehicles each player spawned (newest last) and when they last spawned one (vMenu's spawn delay).
local spawned = {}
local lastSpawn = {}

local function isOwnSpawn(src, veh)
    for _, v in ipairs(spawned[src] or {}) do if v == veh then return true end end
    return false
end

local function forget(src, veh)
    local list = spawned[src]
    if not list then return end
    for i = #list, 1, -1 do if list[i] == veh then table.remove(list, i) end end
end

local function deleteVehicle(veh)
    if veh and veh ~= 0 and DoesEntityExist(veh) then DeleteEntity(veh) end
end

-- why: 'spawner' (a class list), 'name' (spawn by name), 'saved' (Saved Vehicles), 'personal' (Personal Vehicle).
-- opts: { replace = bool }. Returns the new vehicle's network id, or nil and a message.
nMenu.Rpc.spawnVehicle = function(src, name, pos, heading, why, opts)
    name = nMenu.Str(name, 64)
    pos = nMenu.Vec(pos)
    heading = nMenu.Num(heading, -100, 100) or 0.0
    opts = type(opts) == 'table' and opts or {}
    if not name or not name:match('^[%w_]+$') or not pos then return nil, 'Invalid vehicle.' end
    name = name:lower()
    local entry = nMenu.Data.vehicleByName[name]
    if why == 'spawner' then
        if not entry or not nMenu.Require(src, 'VehicleSpawner.Menu')
            or not nMenu.Require(src, 'VehicleSpawner.' .. (nMenu.Data.classPerm[entry.class] or '')) then
            return nil, 'You are not allowed to spawn that vehicle.'
        end
    elseif why == 'name' then
        if not nMenu.Require(src, 'VehicleSpawner.SpawnByName') then return nil, 'Not allowed.' end
    elseif why == 'saved' then
        if not nMenu.Require(src, 'SavedVehicles.Spawn') then return nil, 'Not allowed.' end
    else
        return nil, 'Invalid request.'
    end
    -- The player must be near where it goes (no spawning across the map for someone else).
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 and #(GetEntityCoords(ped) - pos) > 50.0 then return nil, 'Too far away.' end
    local now = GetGameTimer()
    local delay = math.max(0, Config.vehicle_spawn_delay) * 1000
    if lastSpawn[src] and now - lastSpawn[src] < delay and not nMenu.Allowed(src, 'VehicleSpawner.BypassRateLimit') then
        return nil, ('Please wait %d second(s) before spawning another vehicle.'):format(
            math.ceil((delay - (now - lastSpawn[src])) / 1000))
    end
    -- Replace previous vehicle: on unless the player may turn it off (VehicleSpawner.DisableReplacePrevious).
    local replace = opts.replace ~= false or not nMenu.Allowed(src, 'VehicleSpawner.DisableReplacePrevious')
    if replace then
        for _, old in ipairs(spawned[src] or {}) do deleteVehicle(old) end
        spawned[src] = {}
    end
    local veh = CreateVehicle(name, pos.x, pos.y, pos.z, heading, true, true)
    if not veh or veh == 0 then return nil, 'The vehicle could not be created.' end
    lastSpawn[src] = now
    spawned[src] = spawned[src] or {}
    table.insert(spawned[src], veh)
    return NetworkGetNetworkIdFromEntity(veh)
end

-- Deletes a vehicle the player spawned, or the one they're in. Returns whether it went.
nMenu.Rpc.deleteVehicle = function(src, netId)
    netId = tonumber(netId)
    if not netId or not nMenu.Allowed(src, 'VehicleOptions.Delete') then return false end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    local ped = GetPlayerPed(src)
    local inIt = ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) == veh
    if not isOwnSpawn(src, veh) and not inIt then return false end
    forget(src, veh)
    deleteVehicle(veh)
    return true
end

-- Personal vehicle: lock doors and the alarm go through the server's entity setters, so they run on the owner.
RegisterNetEvent('nMenu:personalLock', function(netId, locked)
    local src = tonumber(source)
    netId = tonumber(netId)
    if not netId or not nMenu.Require(src, 'PersonalVehicle.LockDoors') or not DoesEntityExist(netId) then return end
    if not isOwnSpawn(src, netId) then
        return TriggerClientEvent('nMenu:notify', src, '~r~Only vehicles you spawned with nMenu can be locked.')
    end
    SetVehicleDoorsLocked(netId, locked and 2 or 1)
end)

RegisterNetEvent('nMenu:personalAlarm', function(netId, on)
    local src = tonumber(source)
    netId = tonumber(netId)
    if not netId or not nMenu.Require(src, 'PersonalVehicle.ToggleAlarm') or not DoesEntityExist(netId) then return end
    if not isOwnSpawn(src, netId) then
        return TriggerClientEvent('nMenu:notify', src, '~r~Only vehicles you spawned with nMenu can be controlled this way.')
    end
    SetVehicleAlarm(netId, on == true)
end)

-- Kick passengers: everyone else in the player's personal vehicle gets out (the ped's owner runs the task).
RegisterNetEvent('nMenu:kickPassengers', function(netId)
    local src = tonumber(source)
    netId = tonumber(netId)
    if not netId or not nMenu.Require(src, 'PersonalVehicle.KickPassengers') or not isOwnSpawn(src, netId) then return end
    local mine = GetPlayerPed(src)
    for _, id in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(id)
        if ped and ped ~= 0 and ped ~= mine and GetVehiclePedIsIn(ped, false) == netId then
            TaskLeaveVehicle(ped, netId, 16)
        end
    end
end)

-- Leaving players take their spawned vehicles with them, unless nmenu_keep_spawned_vehicles_persistent.
AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    if not Config.keep_spawned_vehicles_persistent then
        for _, veh in ipairs(spawned[src] or {}) do deleteVehicle(veh) end
    end
    spawned[src] = nil
    lastSpawn[src] = nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    if Config.keep_spawned_vehicles_persistent then return end
    for _, list in pairs(spawned) do
        for _, veh in ipairs(list) do deleteVehicle(veh) end
    end
end)

-- Teleport locations added by staff (MiscSettings.TeleportSaveLocation), kept in config/locations.json.
local custom = json.decode(LoadResourceFile(nMenu.Resource, 'config/locations.json') or 'null') or {}

nMenu.Rpc.customLocations = function(src)
    if not nMenu.Allowed(src, 'MiscSettings.TeleportLocations') then return {} end
    return custom
end

nMenu.Rpc.saveLocation = function(src, label, pos, heading)
    label = nMenu.Str(label, 40)
    pos = nMenu.Vec(pos)
    heading = nMenu.Num(heading, -100, 100) or 0.0
    if not label or label == '' or not pos or not nMenu.Require(src, 'MiscSettings.TeleportSaveLocation') then
        return false
    end
    for _, l in ipairs(custom) do
        if l.label:lower() == label:lower() then return false, 'A location with that name already exists.' end
    end
    custom[#custom + 1] = { label = label, x = pos.x, y = pos.y, z = pos.z, heading = heading }
    SaveResourceFile(nMenu.Resource, 'config/locations.json', json.encode(custom), -1)
    return true
end
