-- A smoke test for nMenu without the game: runs the client (with Roam's real nativeui.lua) and the server scripts on
-- stubbed natives, builds every menu with every permission, opens every submenu and uses every item, and reports Lua
-- errors. It can't tell whether a native does the right thing in GTA VI, only that the Lua runs.
--
--   tools/luaparse/target/release/luaparse --run tools/sim.lua <nMenu dir> <roam-client-scripting/src/nativeui.lua>

local REPO, NATIVEUI, VERBOSE = arg[1], arg[2], arg[3] == 'verbose'
local seen = {}
local errors, notes = {}, {}
local function traceback(a, b)
    if type(a) == 'thread' then return tostring(b) end
    return tostring(a)
end
local function fail(where, err) errors[#errors + 1] = where .. ': ' .. tostring(err) end

local function readFile(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local s = f:read('a')
    f:close()
    return s
end

-- JSON (enough for nMenu's data files and messages) ---------------------------------------------------------------

local json = {}
do
    local function skip(s, i) return s:find('[^ \t\r\n]', i) or #s + 1 end
    local decodeValue
    local function str(s, i)
        local out, j = {}, i + 1
        while true do
            local c = s:sub(j, j)
            if c == '"' then return table.concat(out), j + 1 end
            if c == '\\' then
                local n = s:sub(j + 1, j + 1)
                local map = { b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }
                if n == 'u' then
                    local cp = tonumber(s:sub(j + 2, j + 5), 16)
                    out[#out + 1] = utf8.char(cp)
                    j = j + 6
                else
                    out[#out + 1] = map[n] or n
                    j = j + 2
                end
            else
                out[#out + 1] = c
                j = j + 1
            end
        end
    end
    function decodeValue(s, i)
        i = skip(s, i)
        local c = s:sub(i, i)
        if c == '{' then
            local t = {}
            i = skip(s, i + 1)
            if s:sub(i, i) == '}' then return t, i + 1 end
            while true do
                local k
                k, i = str(s, skip(s, i))
                i = skip(s, i) + 1
                t[k], i = decodeValue(s, i)
                i = skip(s, i)
                local d = s:sub(i, i)
                i = i + 1
                if d == '}' then return t, i end
            end
        elseif c == '[' then
            local t = {}
            i = skip(s, i + 1)
            if s:sub(i, i) == ']' then return t, i + 1 end
            while true do
                t[#t + 1], i = decodeValue(s, i)
                i = skip(s, i)
                local d = s:sub(i, i)
                i = i + 1
                if d == ']' then return t, i end
            end
        elseif c == '"' then
            return str(s, i)
        elseif s:sub(i, i + 3) == 'true' then return true, i + 4
        elseif s:sub(i, i + 4) == 'false' then return false, i + 5
        elseif s:sub(i, i + 3) == 'null' then return nil, i + 4
        else
            local num = s:match('^-?%d+%.?%d*[eE]?[-+]?%d*', i)
            return math.tointeger(tonumber(num)) or tonumber(num), i + #num
        end
    end
    function json.decode(s)
        if type(s) ~= 'string' then return nil end
        local ok, v = pcall(decodeValue, s, 1)
        if ok then return v end
        return nil
    end
    local function enc(v)
        local t = type(v)
        if t == 'table' then
            if #v > 0 or next(v) == nil then
                local parts = {}
                for _, x in ipairs(v) do parts[#parts + 1] = enc(x) end
                return '[' .. table.concat(parts, ',') .. ']'
            end
            local parts = {}
            for k, x in pairs(v) do parts[#parts + 1] = enc(tostring(k)) .. ':' .. enc(x) end
            return '{' .. table.concat(parts, ',') .. '}'
        elseif t == 'string' then return '"' .. v:gsub('[%c"\\]', function(c) return ('\\u%04x'):format(c:byte()) end) .. '"'
        elseif t == 'nil' then return 'null'
        else return tostring(v) end
    end
    json.encode = enc
end

-- vectors --------------------------------------------------------------------------------------------------------------

local vmeta = {}
local function vector3(x, y, z) return setmetatable({ x = x or 0.0, y = y or 0.0, z = z or 0.0 }, vmeta) end
vmeta.__add = function(a, b) return vector3(a.x + b.x, a.y + b.y, a.z + b.z) end
vmeta.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
vmeta.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
vmeta.__index = function(t, k) if k == 1 then return t.x end end

-- The scheduler (threads, Wait, promises) ----------------------------------------------------------------------------

local now = 0
local threads = {}
local function spawn(fn, ...)
    local co = coroutine.create(fn)
    local ok, err = coroutine.resume(co, ...)
    if not ok then fail('thread', traceback(co, err)) return end
    if coroutine.status(co) ~= 'dead' then threads[#threads + 1] = { co = co, at = now + (err or 0) } end
end
local function tick(n)
    for _ = 1, n or 1 do
        now = now + 16
        local list = threads
        threads = {}
        for _, t in ipairs(list) do
            if coroutine.status(t.co) ~= 'dead' then
                if t.at <= now then
                    local ok, err = coroutine.resume(t.co)
                    if not ok then fail('thread', traceback(t.co, err))
                    elseif coroutine.status(t.co) ~= 'dead' then threads[#threads + 1] = { co = t.co, at = now + (err or 0) } end
                else
                    threads[#threads + 1] = t
                end
            end
        end
    end
end

local function newEnv(side)
    local E = { json = json, vector3 = vector3, vec3 = vector3 }
    E.print = function(...)
        local t = table.concat((function(...) local o = {} for i = 1, select('#', ...) do o[i] = tostring((select(i, ...))) end return o end)(...), ' ')
        if VERBOSE and not seen[t] then seen[t] = true io.write(side, ': ', t, '\n') end
        if t:find('%^1') or t:lower():find('error') or t:find('attempt to') or t:find('%.lua:%d+') then fail(side .. ' print', t) end
    end
    for _, k in ipairs({ 'assert', 'error', 'ipairs', 'next', 'pairs', 'pcall', 'rawequal', 'rawget', 'rawlen', 'rawset',
        'select', 'setmetatable', 'getmetatable', 'tonumber', 'tostring', 'type', 'xpcall', 'math', 'string', 'table',
        'utf8', 'coroutine', 'os', 'load' }) do E[k] = _G[k] end
    E._G = E
    local handlers = {}
    E.__handlers = handlers
    E.CreateThread = function(fn) spawn(fn) end
    E.CreateThreadNow = function(fn, ...) spawn(fn, ...) end
    E.SetTimeout = function(ms, fn) spawn(function() coroutine.yield(ms) fn() end) end
    E.Wait = function(ms)
        local _, main = coroutine.running()
        if main then error('Wait outside a thread') end
        coroutine.yield(ms or 0)
    end
    E.Citizen = { CreateThread = E.CreateThread, CreateThreadNow = E.CreateThreadNow, Wait = E.Wait, SetTimeout = E.SetTimeout }
    local P = {}
    P.__index = P
    E.promise = { new = function() return setmetatable({ done = false }, P) end }
    function P:resolve(v) if not self.done then self.done, self.value = true, v end end
    function P:reject(e) if not self.done then self.done, self.err = true, e end end
    E.Citizen.Await = function(p)
        while not p.done do coroutine.yield(0) end
        if p.err then error(p.err) end
        return p.value
    end
    E.AddEventHandler = function(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
    E.RegisterNetEvent = function(name, fn) if fn then E.AddEventHandler(name, fn) end end
    E.RegisterServerEvent = E.RegisterNetEvent
    E.TriggerEvent = function(name, ...)
        for _, fn in ipairs(handlers[name] or {}) do spawn(fn, ...) end
    end
    E.CancelEvent = function() end
    E.GetCurrentResourceName = function() return 'nMenu' end
    E.LoadResourceFile = function(_, path) return readFile(REPO .. '/' .. path) end
    E.SaveResourceFile = function() return true end
    local kvp = {}
    E.GetResourceKvpString = function(k) return kvp[k] end
    E.SetResourceKvp = function(k, v) kvp[k] = tostring(v) end
    E.DeleteResourceKvp = function(k) kvp[k] = nil end
    E.FlushResourceKvp = function() end
    local finds = {}
    E.StartFindKvp = function(prefix)
        local keys = {}
        for k in pairs(kvp) do if k:sub(1, #prefix) == prefix then keys[#keys + 1] = k end end
        finds[#finds + 1] = { keys = keys, i = 0 }
        return #finds
    end
    E.FindKvp = function(h) local f = finds[h] f.i = f.i + 1 return f.keys[f.i] end
    E.EndFindKvp = function() end
    E.GetConvar = function(_, d) return d end
    E.GetConvarInt = function(_, d) return d end
    E.GetConvarFloat = function(_, d) return d end
    E.GetConvarBool = function(_, d) return d end
    E.AddConvarChangeListener = function() end
    E.RegisterCommand = function() end
    E.GetGameTimer = function() return now end
    E.GetHashKey = function(s)
        local h = 0
        for c in tostring(s):lower():gmatch('.') do
            h = (h + c:byte()) & 0xFFFFFFFF
            h = (h + (h << 10)) & 0xFFFFFFFF
            h = h ~ (h >> 6)
        end
        h = (h + (h << 3)) & 0xFFFFFFFF
        h = h ~ (h >> 11)
        h = (h + (h << 15)) & 0xFFFFFFFF
        return h
    end
    E.GetModelKey = function(s) return E.GetHashKey(s) | (0x12345 << 32) end
    E.GlobalState = {}
    E.msgpack = {}
    E.exports = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return function() return 2 end end }) end })
    return E
end

local function load(E, path)
    local src = readFile(REPO .. '/' .. path)
    if not src then fail(path, 'missing') return end
    local fn, err = _G.load(src, '@' .. path, 't', E)
    if not fn then fail(path, err) return end
    local ok, e = pcall(fn)
    if not ok then fail(path, e) end
end

local function listDir(dir)
    local out = {}
    local p = io.popen(('dir /b "%s" 2>nul'):format((REPO .. '/' .. dir):gsub('/', '\\')))
    if p then for line in p:lines() do if line:match('%.lua$') then out[#out + 1] = dir .. '/' .. line end end p:close() end
    table.sort(out)
    return out
end

-- Client ---------------------------------------------------------------------------------------------------------------

local C = newEnv('client')
local server = {} -- events the client sent
local nuiCallbacks = {}
local uiIds, uiCurrent = 0, 0
C.native_ui = function(op, ...)
    if op == 'menu' or op == 'button' or op == 'checkbox' or op == 'list' or op == 'slider' or op == 'submenu' then
        uiIds = uiIds + 1
        return uiIds
    elseif op == 'current' then return uiCurrent
    elseif op == 'open' then uiCurrent = (...)
    elseif op == 'close' then uiCurrent = 0
    elseif op == 'selected' then return 0
    elseif op == 'poll' then return nil end
end
C.RegisterKeyMapping = function() end
C.RegisterNUICallback = function(name, fn) nuiCallbacks[name] = fn end
C.SendNUIMessage = function(msg)
    -- The input box: answer at once with a test value.
    if msg.action == 'input' then
        spawn(function() coroutine.yield(0) nuiCallbacks.input({ value = '12' }, function() end) end)
    end
end
C.SetNuiFocus = function() end
C.TriggerServerEvent = function(name, ...) server[#server + 1] = { name = name, args = table.pack(...) } end
C.OutArray = function() return { __roam_array = 'out' } end
C.KeyArray = function(t) return t end
C.IsRawKeyDown = function() return false end
C.IsRawKeyPressed = function() return false end
C.GetResourceState = function() return 'missing' end
C.GetPlayerName = function() return 'Tester' end

-- Natives: anything capitalised or starting with _ is a stub; a few return what the code needs to go on.
local special = {
    PlayerPedId = 7, PlayerId = 0, GetPlayerServerId = 1, GetPlayerFromServerId = -1, GetIsLoadingScreenActive = false,
    IsEntityDead = false, DoesEntityExist = true, IsPedInAnyVehicle = true, GetVehiclePedIsUsing = 9, GetPedInVehicleSeat = 7,
    GetEntityCoords = vector3(1, 2, 3), GetOffsetFromEntityInWorldCoords = vector3(1, 2, 3), GetFinalRenderedCamRot = vector3(),
    _GetActiveWaypointCoords = vector3(5, 5, 0), IsWaypointActive = true, GetActivePlayers = { 0, 1 }, GetPlayerPed = 7,
    GetEntityModel = 0x34AC974D6DDD663E, _RequestOutfitCollection = 0x10001, _CopyPedOutfitToCollection = true,
    _InsertOutfitCollectionItem = true, _RemoveOutfitCollectionItem = true, _DoesKitExist = true, _GetKitCategory = 0x1234,
    HasPedGotWeapon = true, GetMaxAmmo = true, GetPedAmmoTypeFromWeapon = 5, GetEntityMaxHealth = 200, GetEntityHeading = 1.0,
    GetVehicleMaxNumberOfPassengers = 3, IsVehicleSeatFree = true, NetworkGetEntityFromNetworkId = 9,
    NetworkGetNetworkIdFromEntity = 99, GetGroundZAndNormalFor3dCoord = true, HasCollisionLoadedAroundEntity = true,
    MumbleIsActive = true, GetClockHours = 12, GetClockMinutes = 30, GetEntitySpeed = 10.0, GetFrameTime = 0.016,
    GetVehicleBodyHealth = 1.0, GetVehicleEngineHealth = 1.0, SetVehicleOnGroundProperly = true, HasModelLoaded = true,
    IsModelAPed = true, GetCurrentPedWeaponEntityIndex = 11, _IsWeaponModOnWeaponObject = true, GetVehicleDoorAngleRatio = 0.0,
    _DoesVehicleHaveDoor = true, CreateCamera = 3, NetworkGetPlayerIndexFromPed = -1, GetPedSourceOfDeath = 0,
}
local outArrays = {
    _GetElementsOfOutfit = function() return true, { 0x3263785584 & 0xFFFFFFFF, 0x1234 } end,
    _GetModItemsInSlotOnVehicle = function() return { 111, 222 } end,
    _GetModItemsOnVehicle = function() return { 111 } end,
    _0x5e7295bc62a9c0d7 = function() return { 333 } end,
    GetCurrentPedWeapon = function() return true, -5 end,
    GetGroundZAndNormalFor3dCoord = function() return true, 10.0, vector3() end,
}
setmetatable(C, { __index = function(t, k)
    if type(k) ~= 'string' or not k:match('^[A-Z_]') then return nil end
    if outArrays[k] then return outArrays[k] end
    local v = special[k]
    return function() if v == nil then return 0 end return v end
end })

load(C, 'shared/config.lua')
load(C, 'shared/perms.lua')
C.__nativeui = readFile(NATIVEUI)
do
    local fn, err = _G.load(C.__nativeui, '@nativeui.lua', 't', C)
    if not fn then fail('nativeui.lua', err) else local ok, e = pcall(fn, C.native_ui) if not ok then fail('nativeui.lua', e) end end
end
load(C, 'client/core.lua')
for _, f in ipairs(listDir('client/lib')) do load(C, f) end
for _, f in ipairs(listDir('client/menus')) do load(C, f) end
tick(10)

-- Every permission (as the server sends them with nMenu.Everything).
C.TriggerEvent('nMenu:setPermissions', C.nMenu.AllPerms())
tick(5)
C.TriggerEvent('nMenu:spawned')
C.TriggerEvent('nMenu:died')
tick(3)
C.TriggerEvent('nMenu:respawned')
tick(200)
-- The server's world state, as the client reads it.
C.GlobalState.nMenuWorld = { weatherSync = true, timeSync = true, weather = 'am_rain', weatherSeq = 1, transition = 30,
    dynamic = true, snow = false, hour = 8, minute = 5, frozen = false }
tick(100)

-- Answer requests the way the server would (shape only).
local replies = {
    players = { { { id = 1, name = 'Tester' }, { id = 2, name = 'Other' } } },
    bans = { { { id = 'ab', name = 'Banned', reason = 'r', by = 'b', at = 1, duration = '1d', permanent = false, identifiers = { 'steam:1' } } } },
    identifiers = { { 'steam:110000112345678', 'ip:1.2.3.4' } },
    playerPosition = { vector3(1, 2, 3), 0 },
    spawnVehicle = { 99 },
    deleteVehicle = { true },
    customLocations = { { { label = 'Here', x = 1, y = 2, z = 3, heading = 0 } } },
    saveLocation = { true },
    unban = { true },
}
local function serveRequests()
    for i = #server, 1, -1 do
        local e = server[i]
        if e.name == 'nMenu:rpc' then
            local r = replies[e.args[2]] or {}
            C.TriggerEvent('nMenu:rpcReply', e.args[1], table.unpack(r))
        end
    end
    server = {}
end

-- Walk the menus: open every submenu, use every item.
local visited, menusOpened, itemsUsed = {}, 0, 0
local function walk(menu, depth, path)
    if visited[menu] or depth > 8 then return end
    visited[menu] = true
    if menu._nmOnOpen then
        local ok, err = pcall(C.nMenu.UI.Refresh, menu)
        if not ok then fail(path, err) end
        for _ = 1, 20 do serveRequests() tick(5) end
    end
    menusOpened = menusOpened + 1
    local items = {}
    for _, it in ipairs(menu.Items) do items[#items + 1] = it end
    for _, item in ipairs(items) do
        local name = path .. ' > ' .. tostring(item._Text)
        if item.Child then
            walk(item.Child, depth + 1, name)
        else
            for _, h in ipairs({ { '_nmSelect', item }, { '_nmCheck', true, item }, { '_nmChange', 2, item }, { '_nmListSelect', 2, item } }) do
                local fn = item[h[1]]
                if fn then
                    itemsUsed = itemsUsed + 1
                    spawn(function()
                        local ok, err = xpcall(fn, traceback, table.unpack(h, 2))
                        if not ok then fail(name, err) end
                    end)
                    for _ = 1, 10 do serveRequests() tick(10) end
                end
            end
        end
    end
end
local main
for _, m in ipairs(C.nMenu.UI.pool.Menus) do if m._Subtitle == 'Main Menu' then main = m end end
if main then walk(main, 0, 'Main Menu') else fail('client', 'no main menu') end
-- Opening everything again must not make new menus (each would be a new native menu in Roam). The second walk can
-- still open menus of entries the first one saved (an outfit saved under a test name), so the third is the check.
visited = {}
if main then walk(main, 0, 'Main Menu (again)') end
local before = #C.nMenu.UI.pool.Menus
visited = {}
if main then walk(main, 0, 'Main Menu (third)') end
if #C.nMenu.UI.pool.Menus ~= before then
    fail('client', ('reopening the menus made %d new menus'):format(#C.nMenu.UI.pool.Menus - before))
end
tick(300)
notes[#notes + 1] = ('client: %d menus opened, %d item handlers run'):format(menusOpened, itemsUsed)

-- Server ---------------------------------------------------------------------------------------------------------------

local S = newEnv('server')
local sent = {}
S.TriggerClientEvent = function(name, target, ...) sent[#sent + 1] = name end
S.IsPlayerAceAllowed = function(_, ace) return not ace:find('DontKickMe') and not ace:find('DontBanMe') end
S.GetPlayers = function() return { '1', '2' } end
S.GetPlayerName = function(id) return 'P' .. tostring(id) end
S.DoesPlayerExist = function(id) return id == 1 or id == 2 end
S.GetPlayerIdentifiers = function() return { 'steam:1', 'ip:1.2.3.4' } end
S.GetPlayerPed = function(id) return 100 + id end
S.GetEntityCoords = function() return vector3(1, 2, 3) end
S.GetVehiclePedIsIn = function() return 0 end
S.CreateVehicle = function() return 555 end
S.DoesEntityExist = function() return true end
S.DeleteEntity = function() end
S.NetworkGetNetworkIdFromEntity = function(e) return e end
S.NetworkGetEntityFromNetworkId = function(e) return e end
S.DropPlayer = function() end
S.SetVehicleDoorsLocked = function() end
S.SetVehicleAlarm = function() end
S.TaskLeaveVehicle = function() end
setmetatable(S, { __index = function(t, k) if type(k) == 'string' and k:match('^[A-Z]') then return function() return nil end end end })
load(S, 'shared/config.lua')
load(S, 'shared/perms.lua')
for _, f in ipairs({ 'server/main.lua', 'server/players.lua', 'server/world.lua', 'server/vehicles.lua', 'server/voice.lua' }) do load(S, f) end
local function fire(name, src, ...)
    for _, fn in ipairs(S.__handlers[name] or {}) do
        S.source = src
        spawn(fn, ...)
    end
    tick(2)
end
fire('nMenu:requestPermissions', 1)
for _, r in ipairs({ { 'players' }, { 'playerPosition', 2, 'teleport' }, { 'identifiers', 2 }, { 'bans' }, { 'unban', 'x' },
    { 'spawnVehicle', 'adder', vector3(1, 2, 3), 0.5, 'name', { replace = true } }, { 'deleteVehicle', 555 },
    { 'customLocations' }, { 'saveLocation', 'Spot', vector3(1, 2, 3), 0.0 } }) do
    fire('nMenu:rpc', 1, 1, table.unpack(r))
end
fire('nMenu:summon', 1, 2)
fire('nMenu:privateMessage', 1, 2, 'hi')
fire('nMenu:kill', 1, 2)
fire('nMenu:kick', 1, 2, 'bye')
fire('nMenu:ban', 1, 2, 24, 'test')
fire('nMenu:ban', 1, 2, -1, 'test')
fire('nMenu:setWeather', 1, 'am_rain')
fire('nMenu:setDynamicWeather', 1, false)
fire('nMenu:setTime', 1, 12, 30)
fire('nMenu:freezeTime', 1, true)
fire('nMenu:voiceChannel', 1, 'Channel 1')
fire('nMenu:clearArea', 1, vector3(1, 2, 3))
fire('nMenu:died', 1, 2)
fire('nMenu:personalLock', 1, 555, true)
fire('playerDropped', 2, 'left')
local banned = false
for _, fn in ipairs(S.__handlers['playerConnecting'] or {}) do
    S.source = 2
    spawn(fn, 'P2', function() banned = true end, {})
end
tick(50)
notes[#notes + 1] = ('server: %d client events sent; ban refuses rejoin: %s'):format(#sent, tostring(banned))
if not banned then fail('server', 'a banned player could join again') end

for _, n in ipairs(notes) do print(n) end
for _, e in ipairs(errors) do print('ERROR ' .. e) end
print(('%d error(s)'):format(#errors))
os.exit(#errors == 0 and 0 or 1)
