-- nMenu shared configuration: the nmenu_* convars (vMenu's vmenu_* settings, renamed) and the permission tree.
-- Loaded first on both sides. On the client only replicated convars (setr) exist, so permissions.cfg sets them with
-- setr, as vMenu's does.

nMenu = nMenu or {}
nMenu.Resource = GetCurrentResourceName()
nMenu.Version = '1.0.0'

local function bool(name, default) return GetConvarBool(name, default) end
local function int(name, default) return GetConvarInt(name, default) end
local function float(name, default) return GetConvarFloat(name, default) end
local function str(name, default) return GetConvar(name, default) end

-- Read on demand: convars can change while the resource runs (setr in the console).
nMenu.Config = setmetatable({}, {
    __index = function(_, key)
        local spec = nMenu.ConfigSpec[key]
        if not spec then return nil end
        local kind, default = spec[1], spec[2]
        local name = 'nmenu_' .. key
        if kind == 'bool' then return bool(name, default)
        elseif kind == 'int' then return int(name, default)
        elseif kind == 'float' then return float(name, default)
        else return str(name, default) end
    end,
})

-- Every nmenu_* convar nMenu reads, with vMenu's defaults. vMenu convars for things Roam or GTA VI doesn't have are
-- left out (permissions.cfg lists them, commented, with the reason).
nMenu.ConfigSpec = {
    use_permissions = { 'bool', true },
    menu_staff_only = { 'bool', false },
    menu_toggle_key = { 'string', 'M' },
    noclip_toggle_key = { 'string', 'F2' },
    -- vMenu's is a GTA V control number (168, F7); nMenu's is a key name for RegisterKeyMapping.
    teleport_to_wp_keybind_key = { 'string', 'F7' },
    keep_spawned_vehicles_persistent = { 'bool', false },
    log_ban_actions = { 'bool', true },
    log_kick_actions = { 'bool', true },
    server_info_message = { 'string', 'About this server.' },
    server_info_website_url = { 'string', '' },
    disable_spawning_as_default_character = { 'bool', false },
    player_names_distance = { 'float', 500.0 },
    default_ban_message_information = { 'string', 'Please contact the staff team if you want to appeal this ban.' },
    -- Weather.
    enable_weather_sync = { 'bool', true },
    enable_dynamic_weather = { 'bool', true },
    dynamic_weather_timer = { 'int', 15 },
    current_weather = { 'string', 'am_clear' },
    weather_change_duration = { 'int', 30 },
    enable_snow = { 'bool', false },
    -- Time.
    enable_time_sync = { 'bool', true },
    freeze_time = { 'bool', false },
    ingame_minute_duration = { 'int', 2000 },
    current_hour = { 'int', 7 },
    current_minute = { 'int', 0 },
    sync_to_machine_time = { 'bool', false },
    -- Vehicles.
    vehicle_spawn_delay = { 'int', 5 },
    -- Voice.
    override_voicechat_default_range = { 'float', 0.0 },
}

-- The weather types (the trainer's 18 conditions; the game's own weather names, hashed with joaat).
nMenu.Weathers = {
    { label = 'Sunny', name = 'am_sunny' },
    { label = 'Clear', name = 'am_clear' },
    { label = 'High Pressure', name = 'am_highpressure_su' },
    { label = 'Clouds', name = 'am_clouds' },
    { label = 'Mixed', name = 'am_mixed' },
    { label = 'Overcast', name = 'am_overcast' },
    { label = 'Patchy Mist', name = 'am_patchymist' },
    { label = 'Fog', name = 'am_fog' },
    { label = 'Dense Fog', name = 'am_veryfoggy' },
    { label = 'Drizzle', name = 'am_drizzle' },
    { label = 'Showers', name = 'am_shower' },
    { label = 'Rain', name = 'am_rain' },
    { label = 'Heavy Rain', name = 'am_heavyrain' },
    { label = 'Thunder', name = 'am_thunder' },
    { label = 'Lightning', name = 'am_thunder_lightning' },
    { label = 'Thunderstorm', name = 'am_thunder_storm' },
    { label = 'Tropical Storm', name = 'am_tropical_storm' },
    { label = 'Hurricane', name = 'am_hurricane' },
}
-- Dynamic weather picks among these (vMenu leaves its extreme types out of the cycle too).
nMenu.DynamicWeathers = { 'am_sunny', 'am_clear', 'am_highpressure_su', 'am_clouds', 'am_mixed', 'am_overcast',
    'am_patchymist', 'am_drizzle', 'am_shower', 'am_rain' }

function nMenu.IsWeather(name)
    for _, w in ipairs(nMenu.Weathers) do if w.name == name then return true end end
    return false
end

-- Catalogue files (tools/gen_data.py). Small ones are read at start on both sides; vehicle_mods.json only on demand.
local function loadJson(path)
    local text = LoadResourceFile(nMenu.Resource, path)
    if not text then
        print(('^1nMenu: %s is missing; run tools/gen_data.py^7'):format(path))
        return nil
    end
    return json.decode(text)
end
nMenu.LoadJson = loadJson

nMenu.Data = {
    vehicles = loadJson('data/vehicles.json') or { classes = {}, models = {} },
    weapons = loadJson('data/weapons.json') or { groups = {}, weapons = {} },
    locations = loadJson('data/locations.json') or { areas = {}, spots = {} },
}

-- Vehicle models by name, for spawn-by-name and server checks.
nMenu.Data.vehicleByName = {}
for _, v in ipairs(nMenu.Data.vehicles.models) do nMenu.Data.vehicleByName[v.name:lower()] = v end
nMenu.Data.classPerm = {}
for _, c in ipairs(nMenu.Data.vehicles.classes) do nMenu.Data.classPerm[c.name] = c.perm end
nMenu.Data.weaponByHash = {}
for _, w in ipairs(nMenu.Data.weapons.weapons) do nMenu.Data.weaponByHash[w.hash] = w end
