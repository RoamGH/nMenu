-- Vehicle Spawner (vMenu's VehicleSpawner menu): spawn by name, spawn inside, replace previous, and a submenu per
-- vehicle class (GTA VI's classes from the save editor's catalogue, as the trainer's spawner lists them). Vehicles are
-- created on the server, so every player sees them; the server checks the class permission and the spawn delay.

local UI = nMenu.UI
local V = nMenu.Vehicles

local function options()
    local inside = nMenu.GetSetting('spawner.inside', true)
    local replace = true
    if nMenu.Allowed('VehicleSpawner.DisableReplacePrevious') then replace = nMenu.GetSetting('spawner.replace', true) end
    return inside, replace
end

local function spawn(name, why, label)
    local inside, replace = options()
    local veh = V.Spawn(name, why, inside, replace)
    if veh then nMenu.Notify(('Spawned %s.'):format(label or name)) end
    return veh
end
nMenu.SpawnFromMenu = spawn

nMenu.AddModule('vehicle', 20, function(section)
    if not nMenu.Allowed('VehicleSpawner.Menu') then return end
    UI.Sub(section, 'Vehicle Spawner', 'Spawn a vehicle by name or choose one from a specific category.', function(menu)
        if nMenu.Allowed('VehicleSpawner.SpawnByName') then
            UI.Button(menu, 'Spawn Vehicle By Model Name', 'Enter the name of a vehicle to spawn.', function()
                local name = nMenu.Input('Vehicle model name', '', 60)
                if not name then return nMenu.Notify('~r~Cancelled.') end
                name = name:lower():gsub('%s', '')
                local entry = nMenu.Data.vehicleByName[name]
                spawn(name, 'name', entry and entry.label or name)
            end)
        end
        UI.SettingCheck(menu, 'Spawn Inside Vehicle', 'This will teleport you into the vehicle when you spawn it.',
            'spawner.inside', true)
        if nMenu.Allowed('VehicleSpawner.DisableReplacePrevious') then
            UI.SettingCheck(menu, 'Replace Previous Vehicle',
                'This will automatically delete your previously spawned vehicle when you spawn a new vehicle.',
                'spawner.replace', true)
        end
        for _, class in ipairs(nMenu.Data.vehicles.classes) do
            local perm = 'VehicleSpawner.' .. class.perm
            if nMenu.Allowed(perm) then
                UI.Sub(menu, class.name, ('Spawn a vehicle from the %s class.'):format(class.name), function(list)
                    for _, v in ipairs(nMenu.Data.vehicles.models) do
                        if v.class == class.name then
                            UI.Button(list, v.label, ('Click to spawn %s (%s).'):format(v.label, v.name), function()
                                spawn(v.name, 'spawner', v.label)
                            end)
                        end
                    end
                    if #list.Items == 0 then UI.Disabled(list, 'No vehicles in this class') end
                end)
            else
                UI.Disabled(menu, class.name, 'You are not allowed to spawn vehicles from this class.')
            end
        end
    end)
end)
