-- Saved Vehicles and Personal Vehicle (vMenu's SavedVehicles and PersonalVehicle menus).
--
-- A saved vehicle is its model and its mod items (GTA VI's paint, wheels and parts are all mod items), kept in the
-- player's KVP as vMenu keeps them. Spawning one goes through the server like any spawn, then the mods go back on
-- once the player drives it (the driver owns the vehicle, so the change is the real one and Roam syncs it).

local UI = nMenu.UI
local V = nMenu.Vehicles
local PREFIX = 'veh_'

local function snapshot(veh)
    local entry = V.ModelEntry(veh)
    if not entry then return nil end
    return { model = entry.name, label = entry.label, mods = V.AllMods(veh) }
end

local function spawnSaved(data)
    local inside, replace = true, true
    if nMenu.Allowed('VehicleSpawner.DisableReplacePrevious') then replace = nMenu.GetSetting('spawner.replace', true) end
    local veh = V.Spawn(data.model, 'saved', inside, replace)
    if not veh then return end
    -- Wait to be the driver (the vehicle's owner) before fitting the parts.
    local deadline = GetGameTimer() + 5000
    while GetGameTimer() < deadline and nMenu.DrivenVehicle() ~= veh do Wait(100) end
    if nMenu.DrivenVehicle() == veh then
        Wait(250)
        local n = V.ApplyMods(veh, data.mods)
        nMenu.Notify(('Spawned %s (%d of %d parts fitted).'):format(data.label or data.model, n, #(data.mods or {})))
    else
        nMenu.Notify(('Spawned %s; get in to have its parts fitted.'):format(data.label or data.model))
    end
end

local function savedMenu(menu, entry, parent)
    local data = entry.data
    UI.Disabled(menu, 'Model', '', data.model)
    if nMenu.Allowed('SavedVehicles.Spawn') then
        UI.Button(menu, 'Spawn Vehicle', 'Spawn this saved vehicle.', function() spawnSaved(data) end)
    end
    UI.Button(menu, 'Rename Vehicle', 'Rename your saved vehicle.', function()
        local name = nMenu.AskNewName(PREFIX, 'New name for ' .. entry.name, entry.name)
        if not name then return end
        nMenu.KvpSave(PREFIX, name, data)
        nMenu.KvpDelete(PREFIX, entry.name)
        nMenu.Notify('Vehicle renamed.')
        UI.pool:CloseAllMenus()
    end)
    UI.Confirm(UI.Button(menu, 'Replace Vehicle', 'Replace this saved vehicle with the vehicle you are driving.'),
        'replace ' .. entry.name, function()
            local veh = nMenu.RequireDriver()
            if not veh then return end
            local snap = snapshot(veh)
            if not snap then return nMenu.Notify('~r~This vehicle can\'t be saved (its model isn\'t in the catalogue).') end
            nMenu.KvpSave(PREFIX, entry.name, snap)
            nMenu.Notify('Saved vehicle replaced.')
        end)
    UI.Confirm(UI.Button(menu, '~r~Delete Vehicle', 'Delete this saved vehicle. This can not be undone!'),
        'delete ' .. entry.name, function()
            nMenu.KvpDelete(PREFIX, entry.name)
            nMenu.Notify('Saved vehicle deleted.')
            UI.pool:CloseAllMenus()
        end)
end

nMenu.AddModule('vehicle', 30, function(section)
    if not nMenu.Allowed('SavedVehicles.Menu') then return end
    UI.Sub(section, 'Saved Vehicles', 'Save new vehicles, or spawn or delete already saved vehicles.', function(menu)
        UI.Button(menu, 'Save Current Vehicle', 'Save the vehicle you are currently driving.', function()
            local veh = nMenu.RequireDriver()
            if not veh then return end
            local snap = snapshot(veh)
            if not snap then return nMenu.Notify('~r~This vehicle can\'t be saved (its model isn\'t in the catalogue).') end
            local name = nMenu.AskNewName(PREFIX, 'Name for this vehicle', snap.label)
            if not name then return end
            nMenu.KvpSave(PREFIX, name, snap)
            nMenu.Notify(('Vehicle saved as %s.'):format(name))
            UI.Refresh(menu)
        end)
        for _, entry in ipairs(nMenu.KvpList(PREFIX)) do
            UI.CachedSub(menu, 'saved:' .. entry.name, entry.name, ('%s, %d parts.'):format(entry.data.label or entry.data.model,
                #(entry.data.mods or {})), function(sub) savedMenu(sub, entry, menu) end)
        end
    end)
end)

-- Personal Vehicle -----------------------------------------------------------------------------------------------------
-- vMenu's remote controls for "your" vehicle. Lock and alarm go through the server's entity setters (they run on
-- whoever simulates the car); the rest act on the car in this game, which works while this player simulates it
-- (the driver, or the nearest player to an empty car).

local personal = { veh = 0, blip = nil }

local function pv()
    if personal.veh ~= 0 and DoesEntityExist(personal.veh) then return personal.veh end
    nMenu.Notify('~r~You have no personal vehicle, or it is out of range.')
    return nil
end

local function setBlip(on)
    if personal.blip then RemoveBlip(personal.blip) personal.blip = nil end
    if on and personal.veh ~= 0 and DoesEntityExist(personal.veh) then personal.blip = AddBlipForEntity(personal.veh) end
end

nMenu.AddModule('vehicle', 40, function(section)
    if not nMenu.Allowed('PersonalVehicle.Menu') then return end
    UI.Sub(section, 'Personal Vehicle', 'Set a vehicle as your personal vehicle, and control some things about it.', function(menu)
        UI.Button(menu, 'Set Vehicle', 'Sets your current vehicle as your personal vehicle.', function()
            local veh = nMenu.RequireDriver()
            if not veh then return end
            personal.veh = veh
            setBlip(nMenu.GetSetting('personal.blip', false) and nMenu.Allowed('PersonalVehicle.AddBlip'))
            nMenu.Notify(('%s is now your personal vehicle.'):format(V.Label(veh)))
            UI.Refresh(menu)
        end, personal.veh ~= 0 and DoesEntityExist(personal.veh) and V.Label(personal.veh) or 'None')
        local A = nMenu.Allowed
        if A('PersonalVehicle.ToggleEngine') then
            UI.Button(menu, 'Toggle Engine', 'Turns the engine on or off.', function()
                local veh = pv()
                if veh then SetVehicleEngineOn(veh, not GetIsVehicleEngineRunning(veh), true, true) end
            end)
        end
        if A('PersonalVehicle.ToggleLights') then
            UI.List(menu, 'Set Vehicle Lights', { 'Force On', 'Force Off', 'Reset' }, 1, 'Turn the headlights on or off. Press Enter.',
                nil, function(index)
                    local veh = pv()
                    if veh then SetVehicleLights(veh, ({ 2, 1, 0 })[index]) end
                end)
        end
        if A('PersonalVehicle.KickPassengers') then
            UI.Button(menu, 'Kick Passengers', 'Makes everyone else get out of your personal vehicle.', function()
                local veh = pv()
                if veh then TriggerServerEvent('nMenu:kickPassengers', NetworkGetNetworkIdFromEntity(veh)) end
            end)
        end
        if A('PersonalVehicle.LockDoors') then
            UI.List(menu, 'Vehicle Doors Lock', { 'Lock Doors', 'Unlock Doors' }, 1, 'Lock or unlock the doors. Press Enter.',
                nil, function(index)
                    local veh = pv()
                    if not veh then return end
                    TriggerServerEvent('nMenu:personalLock', NetworkGetNetworkIdFromEntity(veh), index == 1)
                    nMenu.Notify(index == 1 and 'Doors locked.' or 'Doors unlocked.')
                end)
        end
        if A('PersonalVehicle.Doors') then
            UI.List(menu, 'Vehicle Doors', { 'Left Front', 'Right Front', 'Left Rear', 'Right Rear', 'Hood', 'Trunk' }, 1,
                'Open or close a door. Press Enter.', nil, function(index)
                    local veh = pv()
                    if not veh then return end
                    local door = index - 1
                    if GetVehicleDoorAngleRatio(veh, door) > 0.05 then SetVehicleDoorShut(veh, door, false)
                    else SetVehicleDoorOpen(veh, door, false, false) end
                end)
        end
        if A('PersonalVehicle.SoundHorn') then
            UI.Button(menu, 'Sound Horn', 'Sounds the horn of the vehicle.', function()
                local veh = pv()
                if veh then _SetVehicleHornForDuration(veh, 1000) end
            end)
        end
        if A('PersonalVehicle.ToggleAlarm') then
            UI.List(menu, 'Toggle Alarm', { 'Start Alarm', 'Stop Alarm' }, 1, 'Start or stop the alarm. Press Enter.', nil,
                function(index)
                    local veh = pv()
                    if veh then TriggerServerEvent('nMenu:personalAlarm', NetworkGetNetworkIdFromEntity(veh), index == 1) end
                end)
        end
        if A('PersonalVehicle.AddBlip') then
            UI.SettingCheck(menu, 'Add Blip For Personal Vehicle', 'Shows your personal vehicle on the map.', 'personal.blip', false,
                function(on) setBlip(on) end)
        end
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name == nMenu.Resource then setBlip(false) end
end)
