-- nMenu server: Online Players (teleport, summon, spectate, messages, kill, kick, bans), the banned players list,
-- and join/quit and death notifications. Every staff action is checked against the sender's aces here, and
-- DontKickMe / DontBanMe protect their holders, as in vMenu.

local Config = nMenu.Config

-- Bans: persisted in the server's KVP store (kvp/nMenu.json) under "bans", as vMenu keeps its bans.json.
-- A ban: { id, name, identifiers = {...}, reason, by, at (os.time), expires (os.time, or -1 for permanent) }.
local bans = json.decode(GetResourceKvpString('bans') or 'null') or {}

local function saveBans()
    SetResourceKvp('bans', json.encode(bans))
    FlushResourceKvp()
end

local function expired(ban) return ban.expires ~= -1 and ban.expires <= os.time() end

local function pruneBans()
    local changed = false
    for i = #bans, 1, -1 do
        if expired(bans[i]) then table.remove(bans, i); changed = true end
    end
    if changed then saveBans() end
end

local function newBanId()
    local id
    repeat id = ('%08x'):format(math.random(0, 0x7FFFFFFF)) until not (function()
        for _, b in ipairs(bans) do if b.id == id then return true end end
    end)()
    return id
end

local function durationText(ban)
    if ban.expires == -1 then return 'Permanent' end
    local left = math.max(0, ban.expires - os.time())
    local d, h, m = left // 86400, (left % 86400) // 3600, (left % 3600) // 60
    return ('%dd %dh %dm'):format(d, h, m)
end

local function banMessage(ban)
    return ('You are banned from this server. Ban duration: %s. Banned by: %s. Reason: %s. %s'):format(
        durationText(ban), ban.by or 'staff', ban.reason or 'none', Config.default_ban_message_information)
end

local function findBan(identifiers)
    pruneBans()
    for _, ban in ipairs(bans) do
        for _, id in ipairs(ban.identifiers or {}) do
            for _, mine in ipairs(identifiers) do
                if id == mine then return ban end
            end
        end
    end
end

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
    local src = source
    local ban = findBan(GetPlayerIdentifiers(src) or {})
    if ban then
        setKickReason(banMessage(ban))
        CancelEvent()
    end
end)

local function log(enabled, text)
    if enabled then print('^3[nMenu] ' .. text .. '^7') end
end

local function nameOf(id) return GetPlayerName(id) or ('#' .. tostring(id)) end

-- The online players list ------------------------------------------------------------------------------------------

nMenu.Rpc.players = function(src)
    if not nMenu.Allowed(src, 'OnlinePlayers.Menu') then return {} end
    local out = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        out[#out + 1] = { id = id, name = nameOf(id) }
    end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out
end

-- Where a player is (their ped's position) and the vehicle they're in, for teleports, waypoints and spectating.
local function whereIs(target)
    local ped = GetPlayerPed(target)
    if not ped or ped == 0 then return nil end
    local pos = GetEntityCoords(ped)
    local veh = GetVehiclePedIsIn(ped, false) or 0
    return pos, veh
end

nMenu.Rpc.playerPosition = function(src, target, why)
    target = nMenu.IsPlayer(target)
    local perm = ({ teleport = 'OnlinePlayers.Teleport', waypoint = 'OnlinePlayers.Waypoint',
        spectate = 'OnlinePlayers.Spectate' })[why]
    if not target or not perm or not nMenu.Require(src, perm) then return nil end
    local pos, veh = whereIs(target)
    if not pos then return nil end
    return pos, veh
end

-- Summon: the target is moved to the staff member (their client does the teleport, as with vMenu).
RegisterNetEvent('nMenu:summon', function(target)
    local src = tonumber(source)
    target = nMenu.IsPlayer(target)
    if not target or target == src or not nMenu.Require(src, 'OnlinePlayers.Summon') then return end
    local pos = whereIs(src)
    if not pos then return end
    TriggerClientEvent('nMenu:summoned', target, pos, nameOf(src))
    TriggerClientEvent('nMenu:notify', src, ('Summoned %s.'):format(nameOf(target)))
end)

-- Private messages -------------------------------------------------------------------------------------------------

RegisterNetEvent('nMenu:privateMessage', function(target, text)
    local src = tonumber(source)
    target = nMenu.IsPlayer(target)
    text = nMenu.Str(text, 200)
    if not target or not text or text == '' or not nMenu.Require(src, 'OnlinePlayers.SendMessage') then return end
    TriggerClientEvent('nMenu:privateMessage', target, src, nameOf(src), text)
    TriggerClientEvent('nMenu:notify', src, ('Message sent to %s.'):format(nameOf(target)))
    -- Staff with SeePrivateMessages get a copy (vMenu's PM watch).
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src and id ~= target and nMenu.Allowed(id, 'OnlinePlayers.SeePrivateMessages') then
            TriggerClientEvent('nMenu:notify', id, ('[PM] %s -> %s: %s'):format(nameOf(src), nameOf(target), text))
        end
    end
end)

-- Staff actions ----------------------------------------------------------------------------------------------------

RegisterNetEvent('nMenu:kill', function(target)
    local src = tonumber(source)
    target = nMenu.IsPlayer(target)
    if not target or not nMenu.Require(src, 'OnlinePlayers.Kill') then return end
    TriggerClientEvent('nMenu:killed', target, nameOf(src))
    TriggerClientEvent('nMenu:notify', src, ('Killed %s.'):format(nameOf(target)))
end)

RegisterNetEvent('nMenu:kick', function(target, reason)
    local src = tonumber(source)
    target = nMenu.IsPlayer(target)
    reason = nMenu.Str(reason, 200)
    if not target or not nMenu.Require(src, 'OnlinePlayers.Kick') then return end
    if nMenu.Allowed(target, 'DontKickMe') then
        TriggerClientEvent('nMenu:notify', src, '~r~That player can not be kicked.')
        return
    end
    reason = (reason and reason ~= '') and reason or 'You have been kicked from the server.'
    log(Config.log_kick_actions, ('%s kicked %s: %s'):format(nameOf(src), nameOf(target), reason))
    TriggerClientEvent('nMenu:notify', src, ('Kicked %s.'):format(nameOf(target)))
    DropPlayer(target, ('Kicked by %s. Reason: %s'):format(nameOf(src), reason))
end)

-- hours: a number of hours for a temporary ban (TempBan, at most 30 days as vMenu), or -1 for permanent (PermBan).
RegisterNetEvent('nMenu:ban', function(target, hours, reason)
    local src = tonumber(source)
    target = nMenu.IsPlayer(target)
    hours = tonumber(hours)
    reason = nMenu.Str(reason, 200)
    if not target or not hours then return end
    local permanent = hours == -1
    if not nMenu.Require(src, permanent and 'OnlinePlayers.PermBan' or 'OnlinePlayers.TempBan') then return end
    if not permanent and (hours <= 0 or hours > 720) then return end
    if nMenu.Allowed(target, 'DontBanMe') then
        TriggerClientEvent('nMenu:notify', src, '~r~That player can not be banned.')
        return
    end
    reason = (reason and reason ~= '') and reason or 'No reason given.'
    local ban = {
        id = newBanId(),
        name = nameOf(target),
        identifiers = GetPlayerIdentifiers(target) or {},
        reason = reason,
        by = nameOf(src),
        at = os.time(),
        expires = permanent and -1 or (os.time() + math.floor(hours * 3600)),
    }
    bans[#bans + 1] = ban
    saveBans()
    log(Config.log_ban_actions, ('%s banned %s (%s): %s'):format(ban.by, ban.name, durationText(ban), reason))
    TriggerClientEvent('nMenu:notify', src, ('Banned %s (%s).'):format(ban.name, durationText(ban)))
    DropPlayer(target, banMessage(ban))
end)

nMenu.Rpc.identifiers = function(src, target)
    target = nMenu.IsPlayer(target)
    if not target or not nMenu.Require(src, 'OnlinePlayers.Identifiers') then return nil end
    return GetPlayerIdentifiers(target) or {}
end

-- Banned players manager -------------------------------------------------------------------------------------------

nMenu.Rpc.bans = function(src)
    if not nMenu.Require(src, 'OnlinePlayers.ViewBannedPlayers') then return {} end
    pruneBans()
    local out = {}
    for _, b in ipairs(bans) do
        out[#out + 1] = { id = b.id, name = b.name, reason = b.reason, by = b.by, at = b.at,
            duration = durationText(b), permanent = b.expires == -1, identifiers = b.identifiers }
    end
    table.sort(out, function(a, b) return (a.at or 0) > (b.at or 0) end)
    return out
end

nMenu.Rpc.unban = function(src, id)
    if type(id) ~= 'string' or not nMenu.Require(src, 'OnlinePlayers.Unban') then return false end
    for i, b in ipairs(bans) do
        if b.id == id then
            table.remove(bans, i)
            saveBans()
            log(Config.log_ban_actions, ('%s unbanned %s'):format(nameOf(src), b.name))
            return true
        end
    end
    return false
end

-- Join, quit and death notifications (shown by clients that turned them on in Misc Settings) ------------------------

AddEventHandler('playerJoining', function()
    TriggerClientEvent('nMenu:joinQuit', -1, nameOf(tonumber(source)), true)
end)

AddEventHandler('playerDropped', function(reason)
    TriggerClientEvent('nMenu:joinQuit', -1, nameOf(tonumber(source)), false, nMenu.Str(reason, 100))
end)

-- A client reports its own death (vMenu does the same); killer: a server id or nil.
local lastDeath = {}
RegisterNetEvent('nMenu:died', function(killer)
    local src = tonumber(source)
    local now = GetGameTimer()
    if lastDeath[src] and now - lastDeath[src] < 2000 then return end
    lastDeath[src] = now
    killer = nMenu.IsPlayer(killer)
    TriggerClientEvent('nMenu:death', -1, nameOf(src), killer and killer ~= src and nameOf(killer) or nil)
end)

-- Clear area (Misc Settings): every client clears the area around the player.
RegisterNetEvent('nMenu:clearArea', function(pos)
    local src = tonumber(source)
    pos = nMenu.Vec(pos)
    if not pos or not nMenu.Require(src, 'MiscSettings.ClearArea') then return end
    TriggerClientEvent('nMenu:clearArea', -1, pos)
end)
