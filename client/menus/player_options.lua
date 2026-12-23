-- Player Options (vMenu's PlayerOptions menu), on GTA VI natives the trainer uses (features.rs: god mode, stamina,
-- health, wanted level; wetness from Roam's synced wetness natives).
--
-- Toggles are kept in the personal settings (Misc Settings > Save Personal Settings) and held every half second, so
-- they survive respawns (a new ped).

local UI = nMenu.UI
local S = function(key, default) return nMenu.GetSetting(key, default) end

local ARMOR = { { 'No Armor', 0 }, { 'Light Armor', 20 }, { 'Medium Armor', 40 }, { 'Heavy Armor', 60 },
    { 'Super Armor', 80 }, { 'Max Armor', 100 } }

-- GTA V's driving style bits (vMenu's list). GTA VI's task takes the same field; these values are untested there.
local STYLES = { { 'Normal', 786603 }, { 'Rushed', 1074528293 }, { 'Avoid Highways', 536871355 } }

local applied = {}

-- Holds the toggles on the current ped. `force`: apply even when unchanged (new ped).
local function keepUp(ped, force)
    local function want(key, perm) return nMenu.Allowed(perm) and S(key, false) end
    local god = want('player.god', 'PlayerOptions.God')
    if force or god ~= applied.god or god then
        if god or applied.god then SetEntityInvincible(ped, god) end
        applied.god = god
    end
    local stamina = want('player.stamina', 'PlayerOptions.UnlimitedStamina')
    if stamina then
        _SetStaminaDepletionMultiplier(ped, 0.0)
        _RestorePedStamina(ped, 100.0)
    elseif applied.stamina then
        _SetStaminaDepletionMultiplier(ped, 1.0)
    end
    applied.stamina = stamina
    local noRagdoll = want('player.noragdoll', 'PlayerOptions.NoRagdoll')
    if force or noRagdoll ~= applied.noRagdoll then
        SetPedCanRagdoll(ped, not noRagdoll)
        applied.noRagdoll = noRagdoll
    end
    local neverWanted = want('player.neverwanted', 'PlayerOptions.NeverWanted')
    if neverWanted then
        SetMaxWantedLevel(0)
        SetPoliceIgnorePlayer(ped, true)
        if GetPlayerWantedLevel(ped) > 0 then ClearPlayerWantedLevel(PlayerId()) end
    elseif applied.neverWanted then
        SetMaxWantedLevel(5)
        SetPoliceIgnorePlayer(ped, false)
    end
    applied.neverWanted = neverWanted
    local ignored = want('player.ignored', 'PlayerOptions.Ignored')
    if force or ignored ~= applied.ignored then
        SetEveryoneIgnorePlayer(ped, ignored)
        applied.ignored = ignored
    end
    local stay = want('player.stayinvehicle', 'PlayerOptions.StayInVehicle')
    if force or stay ~= applied.stay then
        SetPedCanBeDraggedOut(ped, not stay)
        applied.stay = stay
    end
end

nMenu.OnSlowTick(function(ped) keepUp(ped, false) end)
AddEventHandler('nMenu:respawned', function() keepUp(PlayerPedId(), true) end)
AddEventHandler('nMenu:spawned', function() keepUp(PlayerPedId(), true) end)

-- Fast run / fast swim: GTA VI has no sprint or swim multiplier; the ped's move rate override speeds the movement up
-- (the replica copies the owner's position and pose, so others see the same).
local overriding = false
nMenu.OnTick(function(ped)
    local run = nMenu.Allowed('PlayerOptions.FastRun') and S('player.fastrun', false)
    local swim = nMenu.Allowed('PlayerOptions.FastSwim') and S('player.fastswim', false)
    local want = false
    if (run or swim) and not IsPedInAnyVehicle(ped, false, false, false) then
        local swimming = IsPedSwimming(ped)
        want = (swimming and swim) or (not swimming and run and IsPedSprinting(ped))
    end
    if want then
        SetPedMoveRateOverride(ped, 1.45)
        overriding = true
    elseif overriding then
        _ClearPedMoveRateOverride(ped)
        overriding = false
    end
end)

local frozen = false

local function autopilotMenu(menu)
    local style = S('autopilot.style', 1)
    UI.List(menu, 'Driving Style', (function()
        local t = {}
        for i, s in ipairs(STYLES) do t[i] = s[1] end
        return t
    end)(), style, 'How the autopilot drives.', function(i) nMenu.SetSetting('autopilot.style', i) end)
    UI.Button(menu, 'Drive To Waypoint', 'Make your character drive your vehicle to your waypoint.', function()
        local ped = PlayerPedId()
        local veh = nMenu.RequireDriver()
        if not veh then return end
        if not IsWaypointActive() then return nMenu.Notify('~r~You need to set a waypoint first.') end
        local wp = _GetActiveWaypointCoords()
        local s = STYLES[S('autopilot.style', 1)] or STYLES[1]
        TaskVehicleDriveToCoord(ped, veh, wp, 25.0, 0, 0, s[2], 10.0, 0.0)
        nMenu.Notify('Your character is now driving to your waypoint.')
    end)
    UI.Button(menu, 'Drive Around Randomly', 'Make your character drive your vehicle around.', function()
        local veh = nMenu.RequireDriver()
        if not veh then return end
        local s = STYLES[S('autopilot.style', 1)] or STYLES[1]
        TaskVehicleDriveWander(PlayerPedId(), veh, 20.0, s[2], false)
        nMenu.Notify('Your character is now driving around.')
    end)
    UI.Button(menu, 'Stop Driving', 'Your character stops driving (you take over).', function()
        ClearPedTasks(PlayerPedId(), false, false)
        nMenu.Notify('Autopilot stopped.')
    end)
end

nMenu.AddModule('player', 10, function(section)
    if not nMenu.Allowed('PlayerOptions.Menu') then return end
    UI.Sub(section, 'Player Options', 'Common player options can be accessed here.', function(menu)
        if nMenu.Allowed('PlayerOptions.God') then
            UI.SettingCheck(menu, 'Godmode', 'Makes you invincible.', 'player.god', false)
        end
        if nMenu.Allowed('PlayerOptions.UnlimitedStamina') then
            UI.SettingCheck(menu, 'Unlimited Stamina', 'Allows you to run forever without slowing down or taking damage.',
                'player.stamina', false)
        end
        if nMenu.Allowed('PlayerOptions.FastRun') then
            UI.SettingCheck(menu, 'Fast Run', 'Get Snail powers and run very fast!', 'player.fastrun', false)
        end
        if nMenu.Allowed('PlayerOptions.FastSwim') then
            UI.SettingCheck(menu, 'Fast Swim', 'Get Snail 2.0 powers and swim super fast!', 'player.fastswim', false)
        end
        if nMenu.Allowed('PlayerOptions.NoRagdoll') then
            UI.SettingCheck(menu, 'No Ragdoll', 'Disables player ragdoll, makes you not fall off your bike anymore.',
                'player.noragdoll', false)
        end
        if nMenu.Allowed('PlayerOptions.NeverWanted') then
            UI.SettingCheck(menu, 'Never Wanted', 'Disables all wanted levels.', 'player.neverwanted', false)
        end
        if nMenu.Allowed('PlayerOptions.SetWanted') then
            -- GTA VI gives scripts no way to raise the wanted level; clearing it is what's left of vMenu's list.
            UI.Button(menu, 'Clear Wanted Level', 'Clears your wanted level.', function()
                ClearPlayerWantedLevel(PlayerId())
                nMenu.Notify('Wanted level cleared.')
            end)
        end
        if nMenu.Allowed('PlayerOptions.Ignored') then
            UI.SettingCheck(menu, 'Everyone Ignore Player', 'Everyone will leave you alone.', 'player.ignored', false)
        end
        if nMenu.Allowed('PlayerOptions.StayInVehicle') then
            UI.SettingCheck(menu, 'Stay In Vehicle', 'When enabled, NPCs will not be able to drag you out of your vehicle.',
                'player.stayinvehicle', false)
        end
        if nMenu.Allowed('PlayerOptions.MaxHealth') then
            UI.Button(menu, 'Heal Player', 'Give the player max health.', function()
                local ped = PlayerPedId()
                SetEntityHealth(ped, GetEntityMaxHealth(ped, false), 0, false, false)
                nMenu.Notify('Player healed.')
            end)
        end
        if nMenu.Allowed('PlayerOptions.MaxArmor') then
            local labels = {}
            for i, a in ipairs(ARMOR) do labels[i] = a[1] end
            UI.List(menu, 'Set Armor Type', labels, 1, 'Set the armor level/type for your player. Press Enter to apply.',
                nil, function(i) SetPedArmour(PlayerPedId(), ARMOR[i][2]) nMenu.Notify(ARMOR[i][1] .. ' applied.') end)
        end
        if nMenu.Allowed('PlayerOptions.CleanPlayer') then
            UI.Button(menu, 'Clean Player Clothes', 'Clean your player clothes.', function()
                ClearPedBloodDamage(PlayerPedId())
                nMenu.Notify('Player clothes have been cleaned.')
            end)
        end
        if nMenu.Allowed('PlayerOptions.ClearBlood') then
            UI.Button(menu, 'Clear Blood', 'Clear the blood off your player.', function()
                ClearPedBloodDamage(PlayerPedId())
                nMenu.Notify('Blood cleared.')
            end)
        end
        if nMenu.Allowed('PlayerOptions.DryPlayer') then
            UI.Button(menu, 'Dry Player Clothes', 'Make your player clothes dry.', function()
                ClearPedWetness(PlayerPedId())
                nMenu.Notify('Player clothes are now dry.')
            end)
        end
        if nMenu.Allowed('PlayerOptions.WetPlayer') then
            UI.Button(menu, 'Wet Player Clothes', 'Make your player clothes wet.', function()
                local ped = PlayerPedId()
                _SetPedWetnessAmount(ped, 1.0)
                SetPedWetnessHeight(ped, 2.0)
                nMenu.Notify('Player clothes are now wet.')
            end)
        end
        UI.Confirm(UI.Button(menu, '~r~Commit Suicide', 'Kill yourself by taking the lazy way out.'), 'commit suicide',
            function() SetEntityHealth(PlayerPedId(), 0, 0, false, false) end)
        if nMenu.Allowed('PlayerOptions.VehicleAutoPilotMenu') then
            UI.Sub(menu, 'Vehicle Autopilot Menu', 'Manage vehicle autopilot options.', autopilotMenu)
        end
        if nMenu.Allowed('PlayerOptions.Freeze') then
            UI.Check(menu, 'Freeze Player', 'Freezes your current location.', frozen, function(on)
                frozen = on
                FreezeEntityPosition(PlayerPedId(), on)
            end)
        end
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    local ped = PlayerPedId()
    if applied.god then SetEntityInvincible(ped, false) end
    if applied.noRagdoll then SetPedCanRagdoll(ped, true) end
    if applied.stamina then _SetStaminaDepletionMultiplier(ped, 1.0) end
    if applied.neverWanted then SetMaxWantedLevel(5) SetPoliceIgnorePlayer(ped, false) end
    if applied.ignored then SetEveryoneIgnorePlayer(ped, false) end
    if applied.stay then SetPedCanBeDraggedOut(ped, true) end
    if overriding then _ClearPedMoveRateOverride(ped) end
    if frozen then FreezeEntityPosition(ped, false) end
end)
