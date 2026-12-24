-- The permission tree: vMenu's aces, renamed vMenu.* -> nMenu.*. Each group's `All` grants everything in it, and
-- `nMenu.Everything` grants everything (vMenu's ancestor chain: Everything -> <Group>.All -> <Group>.<Name>).
-- Weapon and vehicle class permissions are GTA VI's (from data/weapons.json and data/vehicles.json).

nMenu.PermGroups = {
    OnlinePlayers = { 'Menu', 'Teleport', 'Waypoint', 'Spectate', 'SendMessage', 'Summon', 'Kill', 'Kick', 'TempBan',
        'PermBan', 'Unban', 'ViewBannedPlayers', 'Identifiers', 'SeePrivateMessages' },
    PlayerOptions = { 'Menu', 'God', 'Invisible', 'UnlimitedStamina', 'FastRun', 'FastSwim', 'Superjump', 'NoRagdoll',
        'NeverWanted', 'SetWanted', 'ClearBlood', 'SetBlood', 'Ignored', 'StayInVehicle', 'MaxHealth', 'MaxArmor',
        'CleanPlayer', 'DryPlayer', 'WetPlayer', 'VehicleAutoPilotMenu', 'Freeze', 'Scenarios' },
    VehicleOptions = { 'Menu', 'God', 'KeepClean', 'Repair', 'Wash', 'Engine', 'DestroyEngine', 'BikeSeatbelt',
        'SpeedLimiter', 'ChangePlate', 'RemoveTracker', 'Mod', 'Colors', 'Liveries', 'Components', 'Doors', 'Windows', 'Freeze',
        'Invisible', 'TorqueMultiplier', 'PowerMultiplier', 'Flip', 'Alarm', 'CycleSeats', 'EngineAlwaysOn',
        'NoSiren', 'NoHelmet', 'Lights', 'FixOrDestroyTires', 'Delete', 'Underglow', 'FlashHighbeamsOnHonk',
        'DisableTurbulence', 'AnchorBoat', 'InfiniteFuel', 'Flares', 'PlaneBombs', 'BypassExtraDamage' },
    VehicleSpawner = { 'Menu', 'BypassRateLimit', 'DisableReplacePrevious', 'SpawnByName', 'Addon' },
    SavedVehicles = { 'Menu', 'Spawn' },
    PersonalVehicle = { 'Menu', 'ToggleEngine', 'ToggleLights', 'ToggleStance', 'KickPassengers', 'LockDoors', 'Doors',
        'SoundHorn', 'ToggleAlarm', 'AddBlip', 'ExclusiveDriver' },
    PlayerAppearance = { 'Menu', 'Customize', 'SpawnSaved', 'SpawnNew', 'AddonPeds' },
    TimeOptions = { 'Menu', 'FreezeTime', 'SetTime' },
    WeatherOptions = { 'Menu', 'Dynamic', 'Blackout', 'VehBlackout', 'SetWeather', 'RemoveClouds', 'RandomizeClouds' },
    WeaponOptions = { 'Menu', 'GetAll', 'RemoveAll', 'UnlimitedAmmo', 'NoReload', 'Spawn', 'SpawnByName', 'SetAllAmmo' },
    WeaponLoadouts = { 'Menu', 'Equip', 'EquipOnRespawn' },
    -- No MiscSettings.Menu on purpose (vMenu: some misc options must always be available).
    MiscSettings = { 'ClearArea', 'TeleportToWp', 'TeleportToCoord', 'ShowCoordinates', 'ShowLocation',
        'JoinQuitNotifs', 'DeathNotifs', 'NightVision', 'ThermalVision', 'LocationBlips', 'OverheadNames',
        'PlayerBlips', 'TeleportLocations', 'TeleportSaveLocation', 'ConnectionMenu', 'RestoreAppearance',
        'RestoreWeapons', 'DriftMode', 'EntitySpawner', 'DevTools' },
    VoiceChat = { 'Menu', 'Enable', 'ShowSpeaker', 'StaffChannel' },
}

-- Permissions with no group: nMenu.Staff, nMenu.NoClip, nMenu.DontKickMe, nMenu.DontBanMe (and nMenu.Everything).
nMenu.PermSingles = { 'Staff', 'NoClip', 'DontKickMe', 'DontBanMe' }

-- GTA VI's weapon and vehicle class permissions join their groups.
for _, w in ipairs(nMenu.Data.weapons.weapons) do
    table.insert(nMenu.PermGroups.WeaponOptions, w.perm)
end
for _, c in ipairs(nMenu.Data.vehicles.classes) do
    table.insert(nMenu.PermGroups.VehicleSpawner, c.perm)
end

-- With nmenu_use_permissions false, everyone gets everything but these (vMenu's default permission set keeps
-- banning, kicking, killing and the other staff actions from everyone).
nMenu.StaffOnlyPerms = {
    ['OnlinePlayers.Summon'] = true, ['OnlinePlayers.Kill'] = true, ['OnlinePlayers.Kick'] = true,
    ['OnlinePlayers.TempBan'] = true, ['OnlinePlayers.PermBan'] = true, ['OnlinePlayers.Unban'] = true,
    ['OnlinePlayers.ViewBannedPlayers'] = true, ['OnlinePlayers.Identifiers'] = true,
    ['OnlinePlayers.SeePrivateMessages'] = true, ['Staff'] = true, ['DontKickMe'] = true, ['DontBanMe'] = true,
    ['VoiceChat.StaffChannel'] = true, ['MiscSettings.DevTools'] = true, ['MiscSettings.EntitySpawner'] = true,
}

-- Every permission name (without the nMenu. prefix).
function nMenu.AllPerms()
    local out = {}
    for group, names in pairs(nMenu.PermGroups) do
        for _, n in ipairs(names) do out[#out + 1] = group .. '.' .. n end
    end
    for _, n in ipairs(nMenu.PermSingles) do out[#out + 1] = n end
    table.sort(out)
    return out
end
