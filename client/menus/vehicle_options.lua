-- Vehicle Options (vMenu's VehicleOptions menu), on the GTA VI natives the trainer uses (world/vehicle.rs: repair,
-- wash, flip, engine, doors, windows, lights, alarm, fuel; garage.rs: mods, presets, liveries).
--
-- GTA VI vehicles have no colour indices: paint is mod items in paint slots, so Vehicle Colors lists the paint parts
-- the game offers for this vehicle, as the Mod Menu lists the other parts. Roam's vehicle sync carries the mod items
-- (and lights) to other players.

local UI = nMenu.UI
local V = nMenu.Vehicles
local S = function(key, default) return nMenu.GetSetting(key, default) end

local DOORS = { 'Left Front Door', 'Right Front Door', 'Left Rear Door', 'Right Rear Door', 'Hood', 'Trunk' }
local WINDOWS = { 'Left Front Window', 'Right Front Window', 'Left Rear Window', 'Right Rear Window' }
local HEADLIGHTS = { 'Automatic', 'Off', 'On' }
-- vMenu's power multiplier list, as the trainer's top speed adjustment (percent) since GTA VI has no power multiplier.
local POWER = { { 'Off', 0.0 }, { '+10%', 10.0 }, { '+25%', 25.0 }, { '+50%', 50.0 }, { '+75%', 75.0 }, { '+100%', 100.0 } }

-- The vehicle the options act on: the one the player drives.
local function car()
    return nMenu.RequireDriver()
end

local function repair(veh)
    SetVehicleFixed(veh)
    -- Story scripts use normalized engine and body health on this build (the trainer's repair).
    SetVehicleEngineHealth(veh, 1.0)
    SetVehicleBodyHealth(veh, 1.0)
end

local function wash(veh)
    _ResetAllVehicleDirt(veh)
    SetVehicleDirtLevel(veh, 0.0)
end

-- Held options -------------------------------------------------------------------------------------------------------

local held = { god = 0, power = 0 }

local function godMode(veh, on)
    SetEntityCanBeDamaged(veh, not on)
    SetVehicleCanBeVisiblyDamaged(veh, not (on and S('vehicle.god.visual', true)))
    SetVehicleEngineCanDegrade(veh, not (on and S('vehicle.god.engine', true)))
    SetVehicleTyresCanBurst(veh, not (on and S('vehicle.god.wheels', true)))
    SetVehicleStrong(veh, on and S('vehicle.god.ramp', true))
    SetVehicleHasStrongAxles(veh, on and S('vehicle.god.wheels', true))
end

nMenu.OnSlowTick(function(ped)
    local veh = nMenu.DrivenVehicle(ped)
    -- God mode follows the vehicle the player drives; the last one gets its damage back.
    local god = nMenu.Allowed('VehicleOptions.God') and S('vehicle.god', false)
    if held.god ~= 0 and held.god ~= veh and DoesEntityExist(held.god) then godMode(held.god, false) end
    if veh ~= 0 and god then
        godMode(veh, true)
        if S('vehicle.god.autorepair', false) and GetVehicleBodyHealth(veh) < 0.999 then repair(veh) end
        held.god = veh
    elseif veh ~= 0 and held.god == veh then
        godMode(veh, false)
        held.god = 0
    end
    if veh == 0 then return end
    if nMenu.Allowed('VehicleOptions.KeepClean') and S('vehicle.keepclean', false) then wash(veh) end
    if nMenu.Allowed('VehicleOptions.InfiniteFuel') and S('vehicle.infinitefuel', false) then
        _SetPetrolLevelFraction(veh, 1.0)
    end
    if nMenu.Allowed('VehicleOptions.NoSiren') and S('vehicle.nosiren', false) then SetVehicleHasMutedSirens(veh, true) end
    if nMenu.Allowed('VehicleOptions.DisableTurbulence') and S('vehicle.noturbulence', false) then
        SetPlaneTurbulenceMultiplier(veh, 0.0, false)
    end
    local belt = nMenu.Allowed('VehicleOptions.BikeSeatbelt') and S('vehicle.seatbelt', false)
    if belt or held.belt then
        SetPedCanBeKnockedOffVehicle(ped, belt and 1 or 0)
        held.belt = belt
    end
    local power = nMenu.Allowed('VehicleOptions.PowerMultiplier') and (POWER[S('vehicle.power', 1)] or POWER[1])[2] or 0.0
    if power ~= 0.0 or held.power == veh then
        ModifyVehicleTopSpeed(veh, power)
        held.power = power ~= 0.0 and veh or 0
    end
end)

-- Per frame: flash highbeams on honk, engine always on, the vehicle health display.
local lastDriven = 0
nMenu.OnTick(function(ped)
    local veh = nMenu.DrivenVehicle(ped)
    if veh ~= 0 then
        if nMenu.Allowed('VehicleOptions.FlashHighbeamsOnHonk') and S('vehicle.highbeams', false) then
            SetVehicleFullbeam(veh, _IsPedPressingHorn(ped))
        end
        if S('vehicle.showhealth', false) then
            nMenu.Text(('Engine %.0f%%   Body %.0f%%'):format(100 * math.max(0, GetVehicleEngineHealth(veh)),
                100 * math.max(0, GetVehicleBodyHealth(veh))), 0.5, 0.95, 0.32, true)
        end
        lastDriven = veh
    elseif lastDriven ~= 0 then
        -- vMenu's "Engine Always On": the engine keeps running after getting out.
        if nMenu.Allowed('VehicleOptions.EngineAlwaysOn') and S('vehicle.engineon', false) and DoesEntityExist(lastDriven) then
            SetVehicleEngineOn(lastDriven, true, true, false)
        end
        lastDriven = 0
    end
end)

-- Submenus -----------------------------------------------------------------------------------------------------------

local function godMenu(menu)
    UI.SettingCheck(menu, 'Engine Damage', 'Disables engine damage.', 'vehicle.god.engine', true)
    UI.SettingCheck(menu, 'Visual Damage', 'Disables visual damage (scratches and dents).', 'vehicle.god.visual', true)
    UI.SettingCheck(menu, 'Strong Wheels', 'Disables tyre bursts and makes the axles strong.', 'vehicle.god.wheels', true)
    UI.SettingCheck(menu, 'Ramp Damage', 'Makes the vehicle strong against crashes.', 'vehicle.god.ramp', true)
    UI.SettingCheck(menu, 'Auto Repair', 'Automatically repairs your vehicle when it gets damaged.',
        'vehicle.god.autorepair', false)
end

-- A list of parts for one slot: None, then the parts; scrolling fits them as you go (vMenu's mod lists).
local function slotList(menu, veh, s)
    local fitted = V.Fitted(veh, s.slot)
    local labels, at = { 'None' }, 1
    for i, p in ipairs(s.parts) do
        labels[#labels + 1] = V.PartName(p, ('%s %d'):format(s.label, i))
        if nMenu.U32(p) == fitted then at = i + 1 end
    end
    UI.List(menu, s.label, labels, at, ('%d choices; fitted as you scroll. None leaves the slot empty.'):format(#s.parts),
        function(index)
            local v = nMenu.DrivenVehicle()
            if v ~= veh then return nMenu.Notify('~r~You are no longer driving that vehicle.') end
            if not V.PutInSlot(v, s.slot, index > 1 and s.parts[index - 1] or nil) then
                nMenu.Notify('~r~The game refused that part.')
            end
        end)
end

local function slotsMenu(group, empty)
    return function(menu)
        local veh = car()
        if not veh then return UI.Disabled(menu, 'You need to be the driver of a vehicle') end
        local slots = V.SlotsOf(veh, group)
        if group == 'mods' then
            local presets = V.Presets(veh)
            if #presets > 0 then
                local labels = { 'Keep Current' }
                for i, p in ipairs(presets) do labels[#labels + 1] = V.PartName(p, 'Preset ' .. i) end
                UI.List(menu, 'Preset', labels, 1, 'The game\'s ready-made setups for this vehicle. Press Enter to apply.',
                    nil, function(index)
                        if index > 1 then
                            _ApplyVehiclePresetByHash(veh, presets[index - 1])
                            nMenu.Notify('Preset applied.')
                        end
                    end)
            end
        end
        for _, s in ipairs(slots) do slotList(menu, veh, s) end
        if #menu.Items == 0 then UI.Disabled(menu, empty) end
    end
end

local function liveryMenu(menu)
    local veh = car()
    if not veh then return UI.Disabled(menu, 'You need to be the driver of a vehicle') end
    for _, s in ipairs(V.SlotsOf(veh, 'livery')) do slotList(menu, veh, s) end
    UI.List(menu, 'Livery Number', UI.Range(0, 15), 1,
        'For vehicles with numbered liveries (police, taxis...); others stay as they are.', function(index)
            local v = nMenu.DrivenVehicle()
            if v ~= 0 then SetVehicleLivery(v, index - 1) end
        end)
end

local function doorsMenu(menu)
    for i, name in ipairs(DOORS) do
        UI.Button(menu, name, 'Open or close the ' .. name:lower() .. '.', function()
            local veh = car()
            if not veh then return end
            local door = i - 1
            if not _DoesVehicleHaveDoor(veh, door) then return nMenu.Notify('~r~This vehicle doesn\'t have that door.') end
            if GetVehicleDoorAngleRatio(veh, door) > 0.05 then
                SetVehicleDoorShut(veh, door, false)
            else
                SetVehicleDoorOpen(veh, door, false, false)
            end
        end)
    end
    UI.Button(menu, 'Open All Doors', 'Open all vehicle doors.', function()
        local veh = car()
        if not veh then return end
        for door = 0, #DOORS - 1 do
            if _DoesVehicleHaveDoor(veh, door) then SetVehicleDoorOpen(veh, door, false, false) end
        end
    end)
    UI.Button(menu, 'Close All Doors', 'Close all vehicle doors.', function()
        local veh = car()
        if veh then SetVehicleDoorsShut(veh, false) end
    end)
    local labels = {}
    for i, d in ipairs(DOORS) do labels[i] = d end
    UI.List(menu, 'Remove Door', labels, 1, 'Remove a door completely (it can\'t be put back, except by repairing). Press Enter.',
        nil, function(index)
            local veh = car()
            if veh and _DoesVehicleHaveDoor(veh, index - 1) then SetVehicleDoorBroken(veh, index - 1, true) end
        end)
end

local function windowsMenu(menu)
    for i, name in ipairs(WINDOWS) do
        UI.List(menu, name, { 'Up', 'Down' }, 1, 'Roll this window up or down. Press Enter.', nil, function(index)
            local veh = car()
            if not veh then return end
            if index == 1 then RollUpWindow(veh, i - 1) else RollDownWindow(veh, i - 1) end
        end)
    end
    UI.Button(menu, 'Roll All Windows Down', '', function() local veh = car() if veh then RollDownWindows(veh) end end)
    UI.Button(menu, 'Roll All Windows Up', '', function()
        local veh = car()
        if veh then for w = 0, #WINDOWS - 1 do RollUpWindow(veh, w) end end
    end)
end

local hazards, interior, indicators = false, false, { false, false }
local function lightsMenu(menu)
    UI.List(menu, 'Headlights', HEADLIGHTS, 1, 'Set the headlights to automatic, off or on.', function(index)
        local veh = car()
        if veh then SetVehicleLights(veh, index - 1) end
    end)
    UI.Check(menu, 'Hazard Lights', 'Turn the hazard lights on or off.', hazards, function(on)
        local veh = car()
        if not veh then return end
        hazards = on
        SetVehicleIndicatorLights(veh, true, on)
        SetVehicleIndicatorLights(veh, false, on)
    end)
    UI.Check(menu, 'Left Indicator', '', indicators[1], function(on)
        local veh = car()
        if veh then indicators[1] = on SetVehicleIndicatorLights(veh, true, on) end
    end)
    UI.Check(menu, 'Right Indicator', '', indicators[2], function(on)
        local veh = car()
        if veh then indicators[2] = on SetVehicleIndicatorLights(veh, false, on) end
    end)
    UI.Check(menu, 'Interior Lights', '', interior, function(on)
        local veh = car()
        if veh then interior = on SetVehicleInteriorlight(veh, on) end
    end)
end

local limiter = false
local function speedLimiter(menu)
    UI.List(menu, 'Speed Limiter', { 'Set To Current Speed', 'Custom Speed (km/h)', 'Remove' }, 1,
        'Limit your vehicle\'s top speed. Press Enter.', nil, function(index)
            local veh = car()
            if not veh then return end
            if index == 1 then
                local speed = GetEntitySpeed(veh)
                if speed < 1.0 then return nMenu.Notify('~r~Drive at the speed you want first.') end
                SetVehicleMaxSpeed(veh, speed)
                nMenu.Notify(('Speed limited to %.0f km/h.'):format(speed * 3.6))
            elseif index == 2 then
                local text = nMenu.Input('Maximum speed in km/h', '', 4)
                local kmh = tonumber(text)
                if not kmh or kmh <= 0 then return nMenu.Notify('~r~Invalid speed.') end
                SetVehicleMaxSpeed(veh, kmh / 3.6)
                nMenu.Notify(('Speed limited to %.0f km/h.'):format(kmh))
            else
                SetVehicleMaxSpeed(veh, 0.0)
                nMenu.Notify('Speed limiter removed.')
            end
        end)
end

-- The menu -----------------------------------------------------------------------------------------------------------

nMenu.AddModule('vehicle', 10, function(section)
    if not nMenu.Allowed('VehicleOptions.Menu') then return end
    UI.Sub(section, 'Vehicle Options', 'Here you can change common vehicle options, as well as tune & style your vehicle.',
        function(menu)
            local A = nMenu.Allowed
            if A('VehicleOptions.God') then
                UI.SettingCheck(menu, 'Vehicle God Mode', 'Makes your vehicle not take any damage.', 'vehicle.god', false)
                UI.Sub(menu, 'God Mode Options', 'Choose what the vehicle god mode protects.', godMenu)
            end
            if A('VehicleOptions.Repair') then
                UI.Button(menu, 'Repair Vehicle', 'Repair any visual and physical damage present on your vehicle.', function()
                    local veh = car()
                    if veh then repair(veh) nMenu.Notify('Vehicle repaired.') end
                end)
            end
            if A('VehicleOptions.KeepClean') then
                UI.SettingCheck(menu, 'Keep Vehicle Clean', 'Keeps your vehicle clean.', 'vehicle.keepclean', false)
            end
            if A('VehicleOptions.Wash') then
                UI.Button(menu, 'Wash Vehicle', 'Clean your vehicle.', function()
                    local veh = car()
                    if veh then wash(veh) nMenu.Notify('Vehicle washed.') end
                end)
            end
            if A('VehicleOptions.Mod') then
                UI.Sub(menu, 'Mod Menu', 'Tune and customize your vehicle here.', slotsMenu('mods', 'No mods for this vehicle'))
            end
            if A('VehicleOptions.Colors') then
                UI.Sub(menu, 'Vehicle Colors', 'Style your vehicle even further by giving it some Snailsome colors!',
                    slotsMenu('paint', 'No paint options for this vehicle'))
            end
            if A('VehicleOptions.Liveries') then
                UI.Sub(menu, 'Vehicle Liveries', 'Style your vehicle with fancy liveries!', liveryMenu)
            end
            if A('VehicleOptions.Engine') then
                UI.Button(menu, 'Toggle Engine On/Off', 'Turn your engine on or off.', function()
                    local veh = car()
                    if veh then SetVehicleEngineOn(veh, not GetIsVehicleEngineRunning(veh), true, false) end
                end)
            end
            if A('VehicleOptions.Doors') then UI.Sub(menu, 'Vehicle Doors', 'Open, close, remove doors here.', doorsMenu) end
            if A('VehicleOptions.Windows') then UI.Sub(menu, 'Vehicle Windows', 'Roll your windows up or down.', windowsMenu) end
            if A('VehicleOptions.Lights') then UI.Sub(menu, 'Vehicle Lights', 'Headlights, hazards, indicators.', lightsMenu) end
            if A('VehicleOptions.FixOrDestroyTires') then
                UI.List(menu, 'Vehicle Tires', { 'Fix All Tires', 'Destroy All Tires' }, 1, 'Fix or destroy the tires. Press Enter.',
                    nil, function(index)
                        local veh = car()
                        if not veh then return end
                        for wheel = 0, 7 do
                            if index == 1 then SetVehicleTyreFixed(veh, wheel) else SetVehicleTyreBurst(veh, wheel, true, 1000.0) end
                        end
                    end)
            end
            if A('VehicleOptions.Freeze') then
                UI.Check(menu, 'Freeze Vehicle', 'Freeze your vehicle\'s position.', false, function(on)
                    local veh = car()
                    if veh then FreezeEntityPosition(veh, on) end
                end)
            end
            if A('VehicleOptions.PowerMultiplier') then
                local labels = {}
                for i, p in ipairs(POWER) do labels[i] = p[1] end
                UI.List(menu, 'Engine Power Multiplier', labels, S('vehicle.power', 1),
                    'Raises your vehicle\'s top speed (GTA VI\'s top speed modifier).', function(index)
                        nMenu.SetSetting('vehicle.power', index)
                    end)
            end
            if A('VehicleOptions.BikeSeatbelt') then
                UI.SettingCheck(menu, 'Bike Seatbelt', 'Prevents you from being knocked off your bike.', 'vehicle.seatbelt', false)
            end
            if A('VehicleOptions.SpeedLimiter') then speedLimiter(menu) end
            if A('VehicleOptions.ChangePlate') then
                UI.Button(menu, 'Set License Plate Text', 'Enter a custom license plate for your vehicle (up to 8 characters).',
                    function()
                        local veh = nMenu.RequireDriver()
                        if not veh then return end
                        if not SetVehicleNumberPlateText then
                            return nMenu.Notify('~r~This needs a newer Roam client (plate text natives).')
                        end
                        local current = tostring(GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
                        local text = nMenu.Input('License plate text', current, 8)
                        if not text then return end
                        SetVehicleNumberPlateText(veh, text)
                        nMenu.Notify('License plate text set.')
                    end)
            end
            if A('VehicleOptions.RemoveTracker') then
                UI.Button(menu, 'Remove Tracker', 'Take the tracker out of your vehicle (a mod shop won\'t service a '
                    .. 'tracked vehicle).', function()
                        local veh = nMenu.RequireDriver()
                        if not veh then return end
                        local V = nMenu.Vehicles
                        if V.Fitted(veh, nMenu.Joaat('tracker')) == 0 then return nMenu.Notify('No tracker on this vehicle.') end
                        if V.RemoveTracker(veh) then nMenu.Notify('Tracker removed.') else nMenu.Notify('~r~The game kept the tracker.') end
                    end)
            end
            if A('VehicleOptions.NoSiren') then
                UI.SettingCheck(menu, 'Disable Siren', 'Mutes your vehicle\'s siren.', 'vehicle.nosiren', false, function(on)
                    local veh = nMenu.DrivenVehicle()
                    if veh ~= 0 then SetVehicleHasMutedSirens(veh, on) end
                end)
            end
            if A('VehicleOptions.FlashHighbeamsOnHonk') then
                UI.SettingCheck(menu, 'Flash Highbeams On Honk', 'Turn on your highbeams when honking.', 'vehicle.highbeams', false)
            end
            if A('VehicleOptions.EngineAlwaysOn') then
                UI.SettingCheck(menu, 'Engine Always On', 'Keeps your engine running when you get out.', 'vehicle.engineon', false)
            end
            if A('VehicleOptions.InfiniteFuel') then
                UI.SettingCheck(menu, 'Infinite Fuel', 'Keeps your fuel tank full.', 'vehicle.infinitefuel', false)
            end
            if A('VehicleOptions.DisableTurbulence') then
                UI.SettingCheck(menu, 'Disable Plane Turbulence', 'Disables turbulence for planes.', 'vehicle.noturbulence', false)
            end
            if A('VehicleOptions.AnchorBoat') then
                UI.Check(menu, 'Anchor Boat', 'Anchor your boat where it is.', false, function(on)
                    local veh = car()
                    if veh then SetBoatAnchor(veh, on) end
                end)
            end
            UI.SettingCheck(menu, 'Show Vehicle Health', 'Shows the engine and body health of your vehicle.', 'vehicle.showhealth', false)
            if A('VehicleOptions.Flip') then
                UI.Button(menu, 'Flip Vehicle', 'Sets your current vehicle on all 4 wheels.', function()
                    local veh = car()
                    if veh and not SetVehicleOnGroundProperly(veh, false, 0, false) then
                        nMenu.Notify('~r~Could not find the ground under this vehicle.')
                    end
                end)
            end
            if A('VehicleOptions.Alarm') then
                UI.List(menu, 'Vehicle Alarm', { 'Start Alarm', 'Stop Alarm' }, 1, 'Start or stop your vehicle\'s alarm. Press Enter.',
                    nil, function(index)
                        local veh = car()
                        if not veh then return end
                        if index == 1 then SetVehicleAlarm(veh, true) StartVehicleAlarm(veh) else _StopVehicleAlarm(veh, true) end
                    end)
            end
            if A('VehicleOptions.CycleSeats') then
                UI.Button(menu, 'Cycle Through Vehicle Seats', 'Move to the next free seat.', function()
                    local ped = PlayerPedId()
                    local veh = nMenu.Vehicle(ped)
                    if veh == 0 then return nMenu.Notify('~r~You need to be in a vehicle.') end
                    local seats = GetVehicleMaxNumberOfPassengers(veh)
                    local current = -2
                    for seat = -1, seats - 1 do if GetPedInVehicleSeat(veh, seat) == ped then current = seat end end
                    for step = 1, seats + 1 do
                        local seat = ((current + 1 + step) % (seats + 1)) - 1
                        if IsVehicleSeatFree(veh, seat) then return SetPedIntoVehicle(ped, veh, seat) end
                    end
                    nMenu.Notify('~r~There are no free seats.')
                end)
            end
            if A('VehicleOptions.DestroyEngine') then
                UI.Confirm(UI.Button(menu, 'Destroy Engine', 'Destroys your vehicle\'s engine.'), 'destroy the engine', function()
                    local veh = car()
                    if veh then SetVehicleEngineHealth(veh, 0.0) end
                end)
            end
            if A('VehicleOptions.Delete') then
                UI.Confirm(UI.Button(menu, '~r~Delete Vehicle', 'Delete your vehicle, this can NOT be undone!'), 'delete this vehicle',
                    function()
                        local veh = nMenu.Vehicle()
                        if veh == 0 then return nMenu.Notify('~r~You need to be in a vehicle.') end
                        if V.Delete(veh) then nMenu.Notify('Vehicle deleted.') else nMenu.Notify('~r~The vehicle could not be deleted.') end
                    end)
            end
        end)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    if held.god ~= 0 and DoesEntityExist(held.god) then godMode(held.god, false) end
    if held.power ~= 0 and DoesEntityExist(held.power) then ModifyVehicleTopSpeed(held.power, 0.0) end
end)
