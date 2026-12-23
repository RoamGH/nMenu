-- Misc Settings (vMenu's MiscSettings menu): teleport options (waypoint, coordinates, locations, saving locations),
-- on-screen displays (speedometer, coordinates, location, time), notifications, night/thermal vision, location and
-- player blips, overhead names, restore weapons on respawn, drift mode, clear area, and saving personal settings.
-- There is no MiscSettings.Menu permission, on purpose (vMenu: some options here must always be available).

local UI = nMenu.UI
local S = function(key, default) return nMenu.GetSetting(key, default) end
local A = function(perm) return nMenu.Allowed(perm) end

-- Teleport locations: the editor's 114 spots by area (data/locations.json) and the server's own list.
local function locationsMenu(menu)
    UI.Disabled(menu, 'Loading locations...')
    CreateThread(function()
        local custom = nMenu.Request('customLocations') or {}
        menu:Clear()
        if #custom > 0 then
            UI.Sub(menu, 'Server Locations', 'Locations added by this server\'s staff.', function(sub)
                for _, l in ipairs(custom) do
                    UI.Button(sub, l.label, 'Teleport to this location.', function()
                        if nMenu.Teleport(l.x, l.y, l.z, false, l.heading) then nMenu.Notify('Teleported to ' .. l.label .. '.') end
                    end)
                end
            end)
        end
        local data = nMenu.Data.locations
        for _, area in ipairs(data.areas) do
            UI.Sub(menu, area, 'Locations in ' .. area .. '.', function(sub)
                for _, spot in ipairs(data.spots) do
                    if spot.area == area then
                        UI.Button(sub, spot.label, 'Teleport to this location.', function()
                            if nMenu.Teleport(spot.x, spot.y, spot.z, false) then nMenu.Notify('Teleported to ' .. spot.label .. '.') end
                        end)
                    end
                end
            end)
        end
    end)
end

local function teleportMenu(menu)
    if A('MiscSettings.TeleportToWp') then
        UI.Button(menu, 'Teleport To Waypoint', 'Teleport to the waypoint on your map.', nMenu.TeleportToWaypoint)
        UI.SettingCheck(menu, 'Enable Teleport To Waypoint Keybind', ('Teleport to your waypoint with a key (%s by default, '
            .. 'changeable in Settings, Controls).'):format(nMenu.Config.teleport_to_wp_keybind_key), 'misc.tpwpkey', false)
    end
    if A('MiscSettings.TeleportToCoord') then
        UI.Button(menu, 'Teleport To Coords', 'Enter x, y, z coordinates and you will be teleported there.', function()
            local text = nMenu.Input('Coordinates (x, y, z)', '', 60)
            if not text then return nMenu.Notify('~r~Cancelled.') end
            local nums = {}
            for n in text:gmatch('-?%d+%.?%d*') do nums[#nums + 1] = tonumber(n) end
            if #nums < 2 then return nMenu.Notify('~r~Invalid coordinates.') end
            if nMenu.Teleport(nums[1], nums[2], nums[3], nums[3] == nil) then nMenu.Notify('Teleported.') end
        end)
    end
    if A('MiscSettings.TeleportLocations') then
        UI.Sub(menu, 'Teleport Locations', 'Teleport to pre-configured locations.', locationsMenu)
    end
    if A('MiscSettings.TeleportSaveLocation') then
        UI.Button(menu, 'Save Teleport Location', 'Adds your current location to the server\'s teleport locations.', function()
            local label = nMenu.Input('Location name', '', 40)
            if not label then return nMenu.Notify('~r~Cancelled.') end
            local ped = PlayerPedId()
            local ok, err = nMenu.Request('saveLocation', label, GetEntityCoords(ped, false), GetEntityHeading(ped))
            nMenu.Notify(ok and ('Location %s saved.'):format(label) or ('~r~' .. (err or 'The location could not be saved.')))
        end)
    end
end

-- vMenu's teleport to waypoint keybind: only when the player turned it on and may use the button.
RegisterCommand('nmenu_tpwp', function()
    if A('MiscSettings.TeleportToWp') and S('misc.tpwpkey', false) then nMenu.TeleportToWaypoint() end
end, false)
RegisterKeyMapping('nmenu_tpwp', 'nMenu: teleport to waypoint', 'keyboard', nMenu.Config.teleport_to_wp_keybind_key)

-- Displays -----------------------------------------------------------------------------------------------------------

local COMPASS = { 'N', 'NW', 'W', 'SW', 'S', 'SE', 'E', 'NE' }

local function nearestSpot(pos)
    local best, bestD
    for _, s in ipairs(nMenu.Data.locations.spots) do
        local d = (s.x - pos.x) ^ 2 + (s.y - pos.y) ^ 2
        if not bestD or d < bestD then best, bestD = s, d end
    end
    return best, bestD and math.sqrt(bestD)
end

local nearest = { at = 0 }
nMenu.OnTick(function(ped)
    local y = 0.01
    if S('misc.speedkmh', false) or S('misc.speedmph', false) then
        local veh = nMenu.Vehicle(ped)
        local speed = GetEntitySpeed(veh ~= 0 and veh or ped)
        local parts = {}
        if S('misc.speedkmh', false) then parts[#parts + 1] = ('%.0f KM/H'):format(speed * 3.6) end
        if S('misc.speedmph', false) then parts[#parts + 1] = ('%.0f MPH'):format(speed * 2.236936) end
        nMenu.Text(table.concat(parts, '   '), 0.985, 0.90, 0.45, false, true)
    end
    if A('MiscSettings.ShowCoordinates') and S('misc.coords', false) then
        local p = GetEntityCoords(ped, false)
        nMenu.Text(('X: %.2f  Y: %.2f  Z: %.2f  Heading: %.1f'):format(p.x, p.y, p.z, nMenu.Deg(GetEntityHeading(ped))),
            0.5, y, 0.32, true)
        y = y + 0.025
    end
    if A('MiscSettings.ShowLocation') and S('misc.location', false) then
        -- GTA VI gives scripts no street or zone names; the nearest known location and the compass direction stand in.
        if GetGameTimer() - nearest.at > 1000 then
            nearest.at = GetGameTimer()
            nearest.spot, nearest.dist = nearestSpot(GetEntityCoords(ped, false))
        end
        local dir = COMPASS[(math.floor((nMenu.Deg(GetEntityHeading(ped)) + 22.5) / 45) % 8) + 1]
        local where = nearest.spot and ('%s, %s (%.0f m)'):format(nearest.spot.label, nearest.spot.area, nearest.dist) or ''
        nMenu.Text(('%s | %s'):format(dir, where), 0.16, 0.90, 0.36)
    end
    if S('misc.time', false) then
        nMenu.Text(('%02d:%02d'):format(GetClockHours(), GetClockMinutes()), 0.5, y, 0.32, true)
    end
end)

-- Overhead names and player blips ----------------------------------------------------------------------------------

nMenu.OnTick(function(ped)
    if not (A('MiscSettings.OverheadNames') and S('misc.names', false)) then return end
    local me = GetEntityCoords(ped, false)
    local range = nMenu.Config.player_names_distance
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= PlayerId() then
            local other = GetPlayerPed(player)
            if other ~= 0 and DoesEntityExist(other) then
                local pos = GetEntityCoords(other, false)
                if #(pos - me) < range then
                    SetDrawOrigin(pos.x, pos.y, pos.z + 1.05)
                    SetTextFont(0)
                    SetTextScale(0.0, 0.32)
                    SetTextColour(255, 255, 255, 230)
                    SetTextOutline()
                    SetTextCentre(true)
                    BeginTextCommandDisplayText('STRING')
                    AddTextComponentSubstringPlayerName(('%d | %s'):format(GetPlayerServerId(player), GetPlayerName(player)))
                    EndTextCommandDisplayText(0.0, 0.0)
                    ClearDrawOrigin()
                end
            end
        end
    end
end)

local playerBlips = {}
local function clearPlayerBlips()
    for id, b in pairs(playerBlips) do RemoveBlip(b.blip) playerBlips[id] = nil end
end

nMenu.OnSlowTick(function()
    if not (A('MiscSettings.PlayerBlips') and S('misc.playerblips', false)) then
        if next(playerBlips) then clearPlayerBlips() end
        return
    end
    local seen = {}
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= PlayerId() then
            local id = GetPlayerServerId(player)
            local ped = GetPlayerPed(player)
            seen[id] = true
            local b = playerBlips[id]
            if b and b.ped ~= ped then RemoveBlip(b.blip) b = nil end
            if not b and ped ~= 0 then playerBlips[id] = { ped = ped, blip = AddBlipForEntity(ped) } end
        end
    end
    for id, b in pairs(playerBlips) do
        if not seen[id] then RemoveBlip(b.blip) playerBlips[id] = nil end
    end
end)

-- Location blips: a blip at each known location (the teleport list).
local locationBlips = {}
local function setLocationBlips(on)
    for _, b in ipairs(locationBlips) do RemoveBlip(b) end
    locationBlips = {}
    if not on then return end
    for _, s in ipairs(nMenu.Data.locations.spots) do locationBlips[#locationBlips + 1] = AddBlipForCoord(s.x, s.y, s.z) end
end

-- Notifications ------------------------------------------------------------------------------------------------------

RegisterNetEvent('nMenu:joinQuit', function(name, joined, reason)
    if not (A('MiscSettings.JoinQuitNotifs') and S('misc.joinquit', false)) then return end
    if joined then nMenu.Notify(('%s joined the server.'):format(name))
    else nMenu.Notify(('%s left the server%s.'):format(name, reason and (' (' .. reason .. ')') or '')) end
end)

RegisterNetEvent('nMenu:death', function(name, killer)
    if not (A('MiscSettings.DeathNotifs') and S('misc.deaths', false)) then return end
    if killer then nMenu.Notify(('%s was killed by %s.'):format(name, killer)) else nMenu.Notify(('%s died.'):format(name)) end
end)

AddEventHandler('nMenu:died', function()
    local killerPed = GetPedSourceOfDeath(PlayerPedId())
    local killer
    if killerPed and killerPed ~= 0 then
        local player = NetworkGetPlayerIndexFromPed(killerPed)
        if player and player ~= -1 then killer = GetPlayerServerId(player) end
    end
    TriggerServerEvent('nMenu:died', killer)
end)

-- Restore weapons on respawn (vMenu's "Restore Player Weapons"): the weapons carried before dying come back.
local carried, snapped = {}, 0
nMenu.OnSlowTick(function(ped)
    if A('MiscSettings.RestoreWeapons') and S('misc.restoreweapons', true) and not IsEntityDead(ped)
        and GetGameTimer() - snapped > 5000 then
        snapped = GetGameTimer()
        carried = nMenu.Weapons.Carried(ped)
    end
end)

AddEventHandler('nMenu:respawned', function()
    if A('MiscSettings.RestoreWeapons') and S('misc.restoreweapons', true) and #carried > 0 then
        Wait(1000)
        local n = nMenu.Weapons.GiveList(PlayerPedId(), carried, false)
        nMenu.Notify(('Weapons restored (%d).'):format(n))
    end
end)

-- Drift mode (vMenu's: hold Left Shift while driving to lose grip).
local drifting = 0
nMenu.OnTick(function(ped)
    if not (A('MiscSettings.DriftMode') and S('misc.drift', false)) then
        if drifting ~= 0 then SetVehicleReduceGrip(drifting, false) drifting = 0 end
        return
    end
    local veh = nMenu.DrivenVehicle(ped)
    local want = veh ~= 0 and IsRawKeyDown(0xA0) -- VK_LSHIFT
    if want and drifting ~= veh then
        SetVehicleReduceGrip(veh, true)
        drifting = veh
    elseif not want and drifting ~= 0 then
        if DoesEntityExist(drifting) then SetVehicleReduceGrip(drifting, false) end
        drifting = 0
    end
end)

-- Clear area: everyone clears the area around the player (vMenu sends it to all players).
RegisterNetEvent('nMenu:clearArea', function(pos)
    ClearArea(vector3(pos.x, pos.y, pos.z), 100.0, 0)
end)

-- The menu -----------------------------------------------------------------------------------------------------------

nMenu.AddModule('main', 110, function(main)
    UI.Sub(main, 'Misc Settings', 'Miscellaneous nMenu options/settings can be configured here. You can also save your settings in this menu.',
        function(menu)
            if A('MiscSettings.TeleportToWp') or A('MiscSettings.TeleportToCoord') or A('MiscSettings.TeleportLocations')
                or A('MiscSettings.TeleportSaveLocation') then
                UI.Sub(menu, 'Teleport Options', 'Various teleport options.', teleportMenu)
            end
            if A('NoClip') then
                UI.Button(menu, 'Toggle NoClip', ('Toggle NoClip on or off (key: %s, changeable in Settings, Controls).')
                    :format(nMenu.Config.noclip_toggle_key), function() nMenu.ToggleNoclip() end)
            end
            UI.SettingCheck(menu, 'Show Speedometer KM/H', 'Show a speedometer on screen in KM/H.', 'misc.speedkmh', false)
            UI.SettingCheck(menu, 'Show Speedometer MPH', 'Show a speedometer on screen in MPH.', 'misc.speedmph', false)
            if A('MiscSettings.ShowCoordinates') then
                UI.SettingCheck(menu, 'Show Coordinates', 'Show your current coordinates at the top of your screen.', 'misc.coords', false)
            end
            if A('MiscSettings.ShowLocation') then
                UI.SettingCheck(menu, 'Show Location', 'Shows the direction you face and the nearest known location.', 'misc.location', false)
            end
            UI.SettingCheck(menu, 'Show Time On Screen', 'Shows the in-game time on screen.', 'misc.time', false)
            if A('MiscSettings.JoinQuitNotifs') then
                UI.SettingCheck(menu, 'Join / Quit Notifications', 'Receive notifications when someone joins or leaves the server.',
                    'misc.joinquit', false)
            end
            if A('MiscSettings.DeathNotifs') then
                UI.SettingCheck(menu, 'Death Notifications', 'Receive notifications when someone dies or gets killed.', 'misc.deaths', false)
            end
            if A('MiscSettings.NightVision') then
                UI.Check(menu, 'Toggle Night Vision', 'Enable or disable night vision.', GetUsingnightvision(), function(on) SetNightvision(on) end)
            end
            if A('MiscSettings.ThermalVision') then
                UI.Check(menu, 'Toggle Thermal Vision', 'Enable or disable thermal vision.', GetUsingseethrough(), function(on) _SetSeethrough(on) end)
            end
            if A('MiscSettings.LocationBlips') then
                UI.SettingCheck(menu, 'Location Blips', 'Shows blips on the map for the known teleport locations.', 'misc.locationblips',
                    false, setLocationBlips)
            end
            if A('MiscSettings.OverheadNames') then
                UI.SettingCheck(menu, 'Show Player Names', 'Shows the names of nearby players above their heads.', 'misc.names', false)
            end
            if A('MiscSettings.PlayerBlips') then
                UI.SettingCheck(menu, 'Show Player Blips', 'Shows blips on the map for players in range.', 'misc.playerblips', false)
            end
            if A('MiscSettings.RestoreAppearance') then
                UI.SettingCheck(menu, 'Restore Player Appearance', 'Restore your character\'s look when you respawn (your default '
                    .. 'MP character, else your look before dying).', 'misc.restoreappearance', true)
            end
            if A('MiscSettings.RestoreWeapons') then
                UI.SettingCheck(menu, 'Restore Player Weapons', 'Restore your weapons when you respawn.', 'misc.restoreweapons', true)
            end
            if A('MiscSettings.DriftMode') then
                UI.SettingCheck(menu, 'Drift Mode', 'Makes your vehicle have almost no traction while holding Left Shift.', 'misc.drift', false)
            end
            if A('MiscSettings.ClearArea') then
                UI.Button(menu, 'Clear Area', 'Clears the area around your player (100 meters) of damage, dirt, peds, props and vehicles.',
                    function() TriggerServerEvent('nMenu:clearArea', GetEntityCoords(PlayerPedId(), false)) end)
            end
            UI.Button(menu, 'Save Personal Settings', 'Save your current settings. They are saved on your computer, for this server.',
                function() nMenu.SaveSettings() end)
        end)
end)

AddEventHandler('nMenu:spawned', function()
    if A('MiscSettings.LocationBlips') and S('misc.locationblips', false) then setLocationBlips(true) end
end)

AddEventHandler('nMenu:permissionsChanged', function()
    if S('misc.locationblips', false) then setLocationBlips(A('MiscSettings.LocationBlips')) end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    clearPlayerBlips()
    setLocationBlips(false)
    if drifting ~= 0 and DoesEntityExist(drifting) then SetVehicleReduceGrip(drifting, false) end
end)
