-- Time Options and Weather Options (vMenu's TimeOptions and WeatherOptions menus), and applying the server's world
-- state. The server owns the weather and clock (server/world.lua) and replicates them in GlobalState.nMenuWorld;
-- every client sets its game to them with the trainer's calls (world.rs: SET_WEATHER_TYPE with the story scripts'
-- flags, weather freeze, SET_CLOCK_TIME, PAUSE_CLOCK). With nmenu_enable_weather_sync / nmenu_enable_time_sync off
-- nMenu leaves that part of the game alone and the menu says so (weather and time are shared, so there's no local
-- version of them).

local UI = nMenu.UI

local applied = { seq = nil, snow = nil, hour = nil, minute = nil, frozen = nil, weatherOwned = false, timeOwned = false }

local function world() return GlobalState.nMenuWorld end

local function applyWorld(w)
    if type(w) ~= 'table' then return end
    if w.weatherSync then
        if applied.seq ~= w.weatherSeq then
            local first = applied.seq == nil
            local seconds = first and 0.0 or (w.transition + 0.0)
            _SetWeatherTypeFrozen(false)
            SetWeatherType(nMenu.Joaat(w.weather), true, true, seconds > 0, seconds, false, true)
            applied.seq = w.weatherSeq
            applied.freezeAt = GetGameTimer() + math.floor(seconds * 1000) + 500
        end
        -- Once the blend is done the weather is held, so the game's own cycle doesn't move it away from the server's.
        if applied.freezeAt and GetGameTimer() >= applied.freezeAt then
            _SetWeatherTypeFrozen(true)
            applied.freezeAt = nil
        end
        if applied.snow ~= w.snow then
            SetSnow(w.snow and 1.0 or 0.0)
            applied.snow = w.snow
        end
        applied.weatherOwned = true
    elseif applied.weatherOwned then
        -- Sync turned off: give the weather back to the game.
        _SetWeatherTypeFrozen(false)
        ClearOverrideWeather()
        ClearWeatherTypePersist()
        applied.weatherOwned, applied.seq, applied.snow = false, nil, nil
    end
    if w.timeSync then
        if applied.hour ~= w.hour or applied.minute ~= w.minute then
            SetClockTime(w.hour, w.minute, 0, false)
            applied.hour, applied.minute = w.hour, w.minute
        end
        if applied.frozen ~= w.frozen then
            PauseClock(w.frozen, false)
            applied.frozen = w.frozen
        end
        applied.timeOwned = true
    elseif applied.timeOwned then
        PauseClock(false, false)
        applied.timeOwned, applied.hour, applied.minute, applied.frozen = false, nil, nil, nil
    end
end

nMenu.OnSlowTick(function() applyWorld(world()) end)

-- Time Options -------------------------------------------------------------------------------------------------------

local PRESETS = { { 'Early Morning', 6 }, { 'Morning', 9 }, { 'Noon', 12 }, { 'Early Afternoon', 15 }, { 'Afternoon', 18 },
    { 'Evening', 20 }, { 'Midnight', 0 }, { 'Night', 3 } }

nMenu.AddModule('world', 10, function(section)
    if not nMenu.Allowed('TimeOptions.Menu') then return end
    UI.Sub(section, 'Time Options', 'Change the time, and edit other time related options.', function(menu)
        local w = world() or {}
        if not w.timeSync then
            UI.Disabled(menu, 'Time Sync Disabled', 'This server has nMenu\'s time sync turned off (nmenu_enable_time_sync). '
                .. 'Another resource controls the time.')
            return
        end
        UI.Disabled(menu, 'Current Time', '', ('%02d:%02d'):format(w.hour or 0, w.minute or 0))
        if nMenu.Allowed('TimeOptions.FreezeTime') then
            UI.Button(menu, w.frozen and 'Unfreeze Time' or 'Freeze Time', 'Enable or disable time freezing.', function()
                TriggerServerEvent('nMenu:freezeTime', not (world() or {}).frozen)
                Wait(300)
                UI.Refresh(menu)
            end)
        end
        if nMenu.Allowed('TimeOptions.SetTime') then
            for _, p in ipairs(PRESETS) do
                UI.Button(menu, p[1], ('Set the time to %02d:00.'):format(p[2]), function()
                    TriggerServerEvent('nMenu:setTime', p[2], 0)
                end, ('%02d:00'):format(p[2]))
            end
            local hours, minutes = {}, {}
            for h = 0, 23 do hours[#hours + 1] = ('%02d'):format(h) end
            for m = 0, 59 do minutes[#minutes + 1] = ('%02d'):format(m) end
            UI.List(menu, 'Set Custom Hour', hours, (w.hour or 0) + 1, 'Press Enter to set the hour.', nil, function(i)
                TriggerServerEvent('nMenu:setTime', i - 1, (world() or {}).minute or 0)
            end)
            UI.List(menu, 'Set Custom Minute', minutes, (w.minute or 0) + 1, 'Press Enter to set the minute.', nil, function(i)
                TriggerServerEvent('nMenu:setTime', (world() or {}).hour or 0, i - 1)
            end)
        end
    end)
end)

-- Weather Options ----------------------------------------------------------------------------------------------------

nMenu.AddModule('world', 20, function(section)
    if not nMenu.Allowed('WeatherOptions.Menu') then return end
    UI.Sub(section, 'Weather Options', 'Change all weather related options here.', function(menu)
        local w = world() or {}
        if not w.weatherSync then
            UI.Disabled(menu, 'Weather Sync Disabled', 'This server has nMenu\'s weather sync turned off '
                .. '(nmenu_enable_weather_sync). Another resource controls the weather.')
            return
        end
        if nMenu.Allowed('WeatherOptions.Dynamic') then
            UI.Check(menu, 'Toggle Dynamic Weather', 'Enable or disable dynamic weather changes.', w.dynamic, function(on)
                TriggerServerEvent('nMenu:setDynamicWeather', on)
            end)
        end
        if nMenu.Allowed('WeatherOptions.SetWeather') then
            UI.Check(menu, 'Enable Snow Effects', 'Snow on the ground (GTA VI\'s snow level).', w.snow, function(on)
                TriggerServerEvent('nMenu:setSnow', on)
            end)
            for _, weather in ipairs(nMenu.Weathers) do
                UI.Button(menu, weather.label, 'Set the weather to ' .. weather.label:lower() .. '.', function()
                    TriggerServerEvent('nMenu:setWeather', weather.name)
                end, (world() or {}).weather == weather.name and 'Current' or nil)
            end
        end
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    if applied.weatherOwned then
        _SetWeatherTypeFrozen(false)
        ClearOverrideWeather()
        ClearWeatherTypePersist()
    end
    if applied.timeOwned and applied.frozen then PauseClock(false, false) end
end)
