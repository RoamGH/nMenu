-- nMenu server: Time Options and Weather Options, server-authoritative as vMenu's. The server holds the weather and
-- the clock and replicates them in GlobalState.nMenuWorld; every client applies them. With nmenu_enable_weather_sync
-- or nmenu_enable_time_sync false that part is left alone entirely (no state, no client changes), so another
-- resource such as weathersync can own it.

local Config = nMenu.Config

local world = {
    weather = nMenu.IsWeather(Config.current_weather) and Config.current_weather or 'am_clear',
    dynamic = Config.enable_dynamic_weather,
    snow = Config.enable_snow,
    hour = math.max(0, math.min(23, Config.current_hour)),
    minute = math.max(0, math.min(59, Config.current_minute)),
    frozen = Config.freeze_time,
    -- Bumped on every weather change, so clients blend only when it changes.
    weatherSeq = 0,
}

local function publish()
    GlobalState.nMenuWorld = {
        weatherSync = Config.enable_weather_sync,
        timeSync = Config.enable_time_sync,
        weather = world.weather,
        weatherSeq = world.weatherSeq,
        transition = math.max(0, Config.weather_change_duration),
        dynamic = world.dynamic,
        snow = world.snow,
        hour = world.hour,
        minute = world.minute,
        frozen = world.frozen,
    }
end

local function setWeather(name)
    world.weather = name
    world.weatherSeq = world.weatherSeq + 1
    publish()
end

-- Dynamic weather: every nmenu_dynamic_weather_timer minutes the weather moves to a neighbouring type of the cycle
-- (vMenu's weather cycle keeps to calm types too).
CreateThread(function()
    local last = GetGameTimer()
    while true do
        Wait(10000)
        if Config.enable_weather_sync and world.dynamic
            and GetGameTimer() - last >= math.max(1, Config.dynamic_weather_timer) * 60000 then
            last = GetGameTimer()
            local list = nMenu.DynamicWeathers
            local at = 1
            for i, w in ipairs(list) do if w == world.weather then at = i end end
            local nextAt = math.max(1, math.min(#list, at + math.random(-2, 2)))
            if list[nextAt] ~= world.weather then setWeather(list[nextAt]) end
        end
    end
end)

-- The clock: one in-game minute every nmenu_ingame_minute_duration ms, or the server machine's time.
CreateThread(function()
    while true do
        Wait(math.max(100, Config.ingame_minute_duration))
        if Config.enable_time_sync then
            if Config.sync_to_machine_time then
                local t = os.date('*t')
                world.hour, world.minute = t.hour, t.min
            elseif not world.frozen then
                world.minute = world.minute + 1
                if world.minute >= 60 then
                    world.minute = 0
                    world.hour = (world.hour + 1) % 24
                end
            end
            publish()
        end
    end
end)

-- Requests from the Time and Weather menus (checked against the sender's aces).

RegisterNetEvent('nMenu:setWeather', function(name)
    local src = tonumber(source)
    if not Config.enable_weather_sync or not nMenu.Require(src, 'WeatherOptions.SetWeather') then return end
    if type(name) ~= 'string' or not nMenu.IsWeather(name) then return end
    setWeather(name)
    TriggerClientEvent('nMenu:notify', src, 'Weather will change in a moment.')
end)

RegisterNetEvent('nMenu:setDynamicWeather', function(on)
    local src = tonumber(source)
    if not Config.enable_weather_sync or not nMenu.Require(src, 'WeatherOptions.Dynamic') then return end
    world.dynamic = on == true
    publish()
    TriggerClientEvent('nMenu:notify', src, 'Dynamic weather is now ' .. (world.dynamic and 'on.' or 'off.'))
end)

RegisterNetEvent('nMenu:setSnow', function(on)
    local src = tonumber(source)
    if not Config.enable_weather_sync or not nMenu.Require(src, 'WeatherOptions.SetWeather') then return end
    world.snow = on == true
    publish()
end)

RegisterNetEvent('nMenu:setTime', function(hour, minute)
    local src = tonumber(source)
    if not Config.enable_time_sync or not nMenu.Require(src, 'TimeOptions.SetTime') then return end
    hour, minute = nMenu.Num(hour, 0, 23), nMenu.Num(minute, 0, 59)
    if not hour or not minute then return end
    world.hour, world.minute = math.floor(hour), math.floor(minute)
    publish()
    TriggerClientEvent('nMenu:notify', src, ('Time set to %02d:%02d.'):format(world.hour, world.minute))
end)

RegisterNetEvent('nMenu:freezeTime', function(on)
    local src = tonumber(source)
    if not Config.enable_time_sync or not nMenu.Require(src, 'TimeOptions.FreezeTime') then return end
    world.frozen = on == true
    publish()
    TriggerClientEvent('nMenu:notify', src, 'Time is now ' .. (world.frozen and 'frozen.' or 'running.'))
end)

-- Convar changes (setr in the console) take effect at once.
AddConvarChangeListener('nmenu_*', function() publish() end)

publish()
