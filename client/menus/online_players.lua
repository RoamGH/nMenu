-- Online Players and Banned Players (vMenu's OnlinePlayers and BannedPlayers menus).
--
-- Each player gets vMenu's options: private message, teleport to them (or into their vehicle), waypoint, spectate,
-- summon, kill, kick, temporary and permanent ban, identifiers. The server checks every action again and protects
-- DontKickMe / DontBanMe holders. Teleport and spectate need the target's position, which the server sends.

local UI = nMenu.UI

local BAN_HOURS = { 1, 2, 3, 4, 5, 6, 12, 24, 48, 72, 168, 336, 720 }
local function hoursLabel(h)
    if h < 24 then return h .. (h == 1 and ' hour' or ' hours') end
    local d = h // 24
    return d .. (d == 1 and ' day' or ' days')
end

-- Spectating: a script camera follows the target's ped while it's in range (Roam has no spectator mode; peds out of
-- range aren't in this game, so they can't be watched).
local spectating = { cam = nil, target = nil, name = nil }

local function stopSpectating()
    if not spectating.cam then return end
    RenderScriptCams(false, true, 300, true, false, 0)
    DestroyCam(spectating.cam, false)
    spectating.cam, spectating.target, spectating.name = nil, nil, nil
end

local function spectate(serverId, name)
    if spectating.target == serverId then
        stopSpectating()
        nMenu.Notify('Stopped spectating.')
        return
    end
    stopSpectating()
    local player = GetPlayerFromServerId(serverId)
    if player == -1 or player == PlayerId() then
        nMenu.Notify('~r~That player is too far away to spectate (they are not in range of your game).')
        return
    end
    local cam = CreateCamera(0x019286A9, true) -- DEFAULT_SCRIPTED_CAMERA, as the trainer's mirror camera
    if not cam or cam <= 0 then
        nMenu.Notify('~r~The spectator camera could not be made.')
        return
    end
    spectating.cam, spectating.target, spectating.name = cam, serverId, name
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 300, true, false, 0)
    nMenu.Notify(('Spectating %s. Select Spectate again to stop.'):format(name))
end

nMenu.OnTick(function()
    if not spectating.cam then return end
    local player = GetPlayerFromServerId(spectating.target)
    local ped = player ~= -1 and GetPlayerPed(player) or 0
    if ped == 0 or not DoesEntityExist(ped) then
        stopSpectating()
        nMenu.Notify('~r~The player you were spectating left your range.')
        return
    end
    SetCamCoord(spectating.cam, GetOffsetFromEntityInWorldCoords(ped, vector3(0.0, -4.5, 1.6)), false)
    PointCamAtEntity(spectating.cam, ped, vector3(0.0, 0.0, 0.4), true)
    nMenu.Text('Spectating ' .. spectating.name, 0.5, 0.92, 0.35, true)
end)

local function teleportTo(p)
    local pos, vehNet = nMenu.Request('playerPosition', p.id, 'teleport')
    if not pos then
        nMenu.Notify('~r~Could not find that player.')
        return
    end
    -- vMenu: into their vehicle when there's a free seat, else next to them.
    if vehNet and vehNet ~= 0 then
        local veh = NetworkGetEntityFromNetworkId(vehNet)
        if veh ~= 0 and DoesEntityExist(veh) then
            local seats = GetVehicleMaxNumberOfPassengers(veh)
            for seat = 0, seats - 1 do
                if IsVehicleSeatFree(veh, seat) then
                    SetPedIntoVehicle(PlayerPedId(), veh, seat)
                    nMenu.Notify(('Teleported into %s\'s vehicle.'):format(p.name))
                    return
                end
            end
        end
    end
    if nMenu.Teleport(pos.x + 1.0, pos.y, pos.z, false) then
        nMenu.Notify(('Teleported to %s.'):format(p.name))
    end
end

local function playerMenu(menu, p)
    local me = p.id == nMenu.ServerId()
    if nMenu.Allowed('OnlinePlayers.SendMessage') and not me then
        UI.Button(menu, 'Send Private Message', 'Sends a private message to this player. Staff may be able to see it.', function()
            local text = nMenu.Input('Message to ' .. p.name, '', 200)
            if text then TriggerServerEvent('nMenu:privateMessage', p.id, text) end
        end)
    end
    if nMenu.Allowed('OnlinePlayers.Teleport') and not me then
        UI.Button(menu, 'Teleport To Player', 'Teleport to this player (into their vehicle when a seat is free).',
            function() teleportTo(p) end)
    end
    if nMenu.Allowed('OnlinePlayers.Waypoint') and not me then
        -- GTA VI gives scripts no way to place the map waypoint: a blip marks the player's position instead.
        UI.Button(menu, 'Set Waypoint', 'Marks this player\'s current position on your map.', function()
            local pos = nMenu.Request('playerPosition', p.id, 'waypoint')
            if not pos then return nMenu.Notify('~r~Could not find that player.') end
            if nMenu.PlayerMarker then RemoveBlip(nMenu.PlayerMarker) end
            nMenu.PlayerMarker = AddBlipForCoord(pos.x, pos.y, pos.z)
            nMenu.Notify(('Marked %s\'s position on your map.'):format(p.name))
        end)
    end
    if nMenu.Allowed('OnlinePlayers.Spectate') and not me then
        UI.Button(menu, 'Spectate Player', 'Spectate this player. Select again to stop.', function()
            spectate(p.id, p.name)
        end)
    end
    if nMenu.Allowed('OnlinePlayers.Summon') and not me then
        UI.Button(menu, 'Summon Player', 'Teleport this player to you.', function()
            TriggerServerEvent('nMenu:summon', p.id)
        end)
    end
    if nMenu.Allowed('OnlinePlayers.Kill') then
        UI.Confirm(UI.Button(menu, 'Kill Player', 'Kill this player. You will be notified when it is done.'),
            'kill ' .. p.name, function() TriggerServerEvent('nMenu:kill', p.id) end)
    end
    if nMenu.Allowed('OnlinePlayers.Kick') and not me then
        UI.Button(menu, 'Kick Player', 'Kick this player from the server.', function()
            local reason = nMenu.Input('Kick reason for ' .. p.name, '', 200)
            if reason == nil then return nMenu.Notify('~r~Cancelled.') end
            TriggerServerEvent('nMenu:kick', p.id, reason)
        end)
    end
    if nMenu.Allowed('OnlinePlayers.TempBan') and not me then
        local labels = {}
        for i, h in ipairs(BAN_HOURS) do labels[i] = hoursLabel(h) end
        UI.List(menu, 'Temp Ban Player', labels, 1, 'Ban this player for the chosen time. Press Enter to ban.', nil,
            function(index)
                local reason = nMenu.Input('Ban reason for ' .. p.name, '', 200)
                if reason == nil then return nMenu.Notify('~r~Cancelled.') end
                TriggerServerEvent('nMenu:ban', p.id, BAN_HOURS[index], reason)
            end)
    end
    if nMenu.Allowed('OnlinePlayers.PermBan') and not me then
        UI.Button(menu, 'Ban Player Permanently', 'Ban this player permanently.', function()
            local reason = nMenu.Input('Permanent ban reason for ' .. p.name, '', 200)
            if reason == nil then return nMenu.Notify('~r~Cancelled.') end
            TriggerServerEvent('nMenu:ban', p.id, -1, reason)
        end)
    end
    if nMenu.Allowed('OnlinePlayers.Identifiers') then
        UI.CachedSub(menu, 'ids:' .. p.id, 'Identifiers', 'This player\'s identifiers.', function(sub)
            CreateThread(function()
                local ids = nMenu.Request('identifiers', p.id) or {}
                if #ids == 0 then UI.Disabled(sub, 'No identifiers') end
                for _, id in ipairs(ids) do
                    local kind, value = id:match('^([^:]+):(.+)$')
                    UI.Disabled(sub, kind or id, id, value)
                end
            end)
        end)
    end
    if #menu.Items == 0 then UI.Disabled(menu, 'No options available') end
end

nMenu.AddModule('main', 10, function(main)
    if not nMenu.Allowed('OnlinePlayers.Menu') then return end
    UI.Sub(main, 'Online Players', 'All currently connected players.', function(menu)
        UI.Disabled(menu, 'Loading players...')
        CreateThread(function()
            local list = nMenu.Request('players') or {}
            menu:Clear()
            for _, p in ipairs(list) do
                UI.CachedSub(menu, 'player:' .. p.id, ('%d. %s'):format(p.id, p.name),
                    'Click to view the options for this player.', function(sub) playerMenu(sub, p) end)
            end
            if #list == 0 then UI.Disabled(menu, 'No players online') end
        end)
    end)
end)

-- Banned Players -----------------------------------------------------------------------------------------------------

local function banMenu(menu, ban, parent)
    UI.Disabled(menu, 'Player Name', '', ban.name)
    UI.Disabled(menu, 'Banned By', '', ban.by)
    UI.Disabled(menu, 'Banned Until', ban.permanent and 'This ban never expires.' or 'Time left on this ban.',
        ban.permanent and 'Forever' or ban.duration)
    UI.Disabled(menu, 'Reason', ban.reason or '')
    for _, id in ipairs(ban.identifiers or {}) do
        local kind, value = id:match('^([^:]+):(.+)$')
        UI.Disabled(menu, kind or id, id, value)
    end
    if nMenu.Allowed('OnlinePlayers.Unban') then
        UI.Confirm(UI.Button(menu, '~r~Unban', 'Remove this ban.'), 'unban ' .. ban.name, function()
            if nMenu.Request('unban', ban.id) then
                nMenu.Notify(('%s has been unbanned.'):format(ban.name))
                UI.pool:CloseAllMenus()
            else
                nMenu.Notify('~r~That ban could not be removed.')
            end
        end)
    end
end

nMenu.AddModule('main', 20, function(main)
    if not nMenu.Allowed('OnlinePlayers.ViewBannedPlayers') then return end
    UI.Sub(main, 'Banned Players', 'View and manage all banned players.', function(menu)
        UI.Disabled(menu, 'Loading bans...')
        CreateThread(function()
            local list = nMenu.Request('bans') or {}
            menu:Clear()
            for _, ban in ipairs(list) do
                UI.CachedSub(menu, 'ban:' .. ban.id, ban.name, ('Banned by %s. %s'):format(ban.by, ban.reason or ''),
                    function(sub) banMenu(sub, ban, menu) end)
            end
            if #list == 0 then UI.Disabled(menu, 'No banned players') end
        end)
    end)
end)

-- Events from the server -------------------------------------------------------------------------------------------

RegisterNetEvent('nMenu:notify', function(text) nMenu.Notify(text) end)

RegisterNetEvent('nMenu:privateMessage', function(fromId, fromName, text)
    nMenu.Notify(('PM from %s: %s'):format(tostring(fromName), tostring(text)))
end)

RegisterNetEvent('nMenu:summoned', function(pos, byName)
    CreateThread(function()
        if nMenu.Teleport(pos.x + 1.0, pos.y, pos.z, false) then
            nMenu.Notify(('You have been summoned by %s.'):format(tostring(byName)))
        end
    end)
end)

RegisterNetEvent('nMenu:killed', function(byName)
    local ped = PlayerPedId()
    SetEntityInvincible(ped, false)
    SetEntityHealth(ped, 0, 0, false, false)
    nMenu.Notify(('You have been killed by %s.'):format(tostring(byName)))
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    stopSpectating()
    if nMenu.PlayerMarker then RemoveBlip(nMenu.PlayerMarker) end
end)
