-- nMenu client core: permissions from the server, the menu helpers over Roam's NativeUI, notifications, text input
-- (NUI), saved settings (KVP), server requests and the shared game helpers the menus use.

local Config = nMenu.Config

-- Permissions -------------------------------------------------------------------------------------------------------
-- The server reads this player's aces and sends the names they may use; the client only builds what's allowed.
-- Every action that matters to other players is checked again on the server.

nMenu.Perms = {}
nMenu.PermsReady = false

function nMenu.Allowed(perm)
    return nMenu.Perms[perm] == true
end

-- Any of the permissions.
function nMenu.AllowedAny(...)
    for i = 1, select('#', ...) do
        if nMenu.Allowed((select(i, ...))) then return true end
    end
    return false
end

-- Small helpers ------------------------------------------------------------------------------------------------------

function nMenu.U32(v) return math.floor(tonumber(v) or 0) & 0xFFFFFFFF end
function nMenu.Joaat(s) return nMenu.U32(GetHashKey(s)) end
function nMenu.ServerId() return GetPlayerServerId(PlayerId()) end

-- A number from a native's Vector3* out (some natives give a scalar there), or nil.
function nMenu.Scalar(v)
    if type(v) == 'number' then return v end
    if type(v) == 'table' or type(v) == 'userdata' then return v.x end
    return nil
end

-- The vehicle the player is in (any seat), or 0.
function nMenu.Vehicle(ped)
    ped = ped or PlayerPedId()
    if not IsPedInAnyVehicle(ped, false, false, false) then return 0 end
    local veh = GetVehiclePedIsUsing(ped, false)
    if veh ~= 0 and DoesEntityExist(veh) then return veh end
    return 0
end

-- The vehicle the player drives, or 0.
function nMenu.DrivenVehicle(ped)
    ped = ped or PlayerPedId()
    local veh = nMenu.Vehicle(ped)
    if veh == 0 then return 0 end
    -- Seat -1 is the driver's in cars; GTA VI's bikes (and some others) number their driver seat differently, so the
    -- vehicle's own driver seat (_GET_DRIVER_SEAT_INDEX) counts too.
    if GetPedInVehicleSeat(veh, -1) == ped then return veh end
    local ok, seat = pcall(_GetDriverSeatIndex, veh)
    if ok and type(seat) == 'number' and seat ~= -1 and GetPedInVehicleSeat(veh, seat) == ped then return veh end
    return 0
end

-- The last vehicle the player drove, kept up by the tick below (vMenu's "last vehicle").
nMenu.LastVehicle = 0

-- The vehicle the vehicle menus act on: the one the player drives. Notifies when there's none.
function nMenu.RequireDriver()
    local veh = nMenu.DrivenVehicle()
    if veh == 0 then
        nMenu.Notify('~r~You need to be the driver of a vehicle.')
        return nil
    end
    return veh
end

-- Headings are radians in GTA VI; vMenu shows degrees.
function nMenu.Deg(rad) return (math.deg(rad or 0.0) % 360.0) end

-- Notifications ------------------------------------------------------------------------------------------------------
-- GTA VI has no feed notifications for scripts; nMenu draws its own, bottom left, where vMenu's appear.

local notes = {}
local NOTE_MS = 6000
local MAX_NOTES = 5

local function plain(text) return (tostring(text or ''):gsub('~[^~]*~', '')) end

local NOTE_LEFT, NOTE_WIDTH, NOTE_TEXT = 0.015, 0.21, 0.30
local NOTE_PAD_X, NOTE_PAD_Y, NOTE_LINE, NOTE_GAP = 0.006, 0.006, 0.024, 0.004
local NOTE_BOTTOM = 0.82

local function textWidth(s)
    SetTextFont(0)
    SetTextScale(0.0, NOTE_TEXT)
    BeginTextCommandGetWidth('STRING')
    AddTextComponentSubstringPlayerName(s)
    return EndTextCommandGetWidth(true) or 0.0
end

-- The note's lines, wrapped to the box (each box is as tall as its text).
local function wrap(text)
    local lines, line = {}, nil
    local max = NOTE_WIDTH - 2 * NOTE_PAD_X
    for word in text:gmatch('%S+') do
        local try = line and (line .. ' ' .. word) or word
        if line and textWidth(try) > max then
            lines[#lines + 1] = line
            line = word
        else
            line = try
        end
    end
    lines[#lines + 1] = line or ''
    return lines
end

function nMenu.Notify(text)
    text = plain(text)
    print('[nMenu] ' .. text)
    -- The same message again (scrolling a list that keeps failing) shows once, for longer.
    if notes[1] and notes[1].text == text then
        notes[1].at = GetGameTimer()
        return
    end
    table.insert(notes, 1, { text = text, at = GetGameTimer() })
    while #notes > MAX_NOTES do table.remove(notes) end
end

local function drawNotes()
    local now = GetGameTimer()
    for i = #notes, 1, -1 do
        if now - notes[i].at > NOTE_MS then table.remove(notes, i) end
    end
    local bottom = NOTE_BOTTOM
    for _, n in ipairs(notes) do
        n.lines = n.lines or wrap(n.text)
        local h = #n.lines * NOTE_LINE + 2 * NOTE_PAD_Y
        local top = bottom - h
        DrawRect(NOTE_LEFT + NOTE_WIDTH / 2, top + h / 2, NOTE_WIDTH, h, 10, 12, 16, 200)
        for i, line in ipairs(n.lines) do
            SetTextFont(0)
            SetTextScale(0.0, NOTE_TEXT)
            SetTextColour(240, 240, 240, 255)
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(line)
            EndTextCommandDisplayText(NOTE_LEFT + NOTE_PAD_X, top + NOTE_PAD_Y + (i - 1) * NOTE_LINE)
        end
        bottom = top - NOTE_GAP
    end
end

-- Screen text for the HUD options (coordinates, location, time, speedometer, noclip help).
function nMenu.Text(text, x, y, scale, centre, right)
    SetTextFont(0)
    SetTextScale(0.0, scale or 0.32)
    SetTextColour(255, 255, 255, 235)
    SetTextOutline()
    if centre then SetTextCentre(true) end
    if right then
        SetTextRightJustify(true)
        SetTextWrap(0.0, x)
    end
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

-- Text input (NUI) ---------------------------------------------------------------------------------------------------
-- vMenu types names, plates and messages in GTA V's on-screen keyboard; GTA VI has none for scripts, so nMenu shows a
-- small NUI text box (html/input.html). Call from a thread: it waits for the player. Returns the text, or nil.

local pendingInput

function nMenu.Input(title, default, maxLength)
    if pendingInput then return nil end
    local p = promise.new()
    pendingInput = p
    SendNUIMessage({ action = 'input', title = tostring(title or ''), value = tostring(default or ''),
        max = tonumber(maxLength) or 64 })
    SetNuiFocus(true, true)
    local value = Citizen.Await(p)
    pendingInput = nil
    SetNuiFocus(false, false)
    if value == nil or value == '' then return nil end
    return value
end

RegisterNUICallback('input', function(data, cb)
    if pendingInput then pendingInput:resolve(type(data.value) == 'string' and data.value or nil) end
    cb({ ok = true })
end)

RegisterNUICallback('cancel', function(_, cb)
    if pendingInput then pendingInput:resolve(nil) end
    cb({ ok = true })
end)

-- Server requests ----------------------------------------------------------------------------------------------------
-- nMenu.Request(name, ...) asks the server (server/main.lua nMenu.Rpc[name]) and waits for its answer (from a
-- thread). Returns the answer's values, or nil after 10 s.

local requests, nextRequest = {}, 0

function nMenu.Request(name, ...)
    nextRequest = nextRequest + 1
    local id = nextRequest
    local p = promise.new()
    requests[id] = p
    TriggerServerEvent('nMenu:rpc', id, name, ...)
    SetTimeout(10000, function()
        if requests[id] then
            requests[id] = nil
            p:resolve({ n = 0 })
        end
    end)
    local r = Citizen.Await(p)
    return table.unpack(r, 1, r.n)
end

RegisterNetEvent('nMenu:rpcReply', function(id, ...)
    local p = requests[id]
    if not p then return end
    requests[id] = nil
    p:resolve(table.pack(...))
end)

-- Saved settings (KVP, on the player's machine, as vMenu's) --------------------------------------------------------

local settings = json.decode(GetResourceKvpString('settings') or 'null') or {}

function nMenu.GetSetting(key, default)
    local v = settings[key]
    if v == nil then return default end
    return v
end

function nMenu.SetSetting(key, value) settings[key] = value end

function nMenu.SaveSettings()
    SetResourceKvp('settings', json.encode(settings))
    nMenu.Notify('Personal settings saved.')
end

-- KVP collections (saved vehicles, loadouts, characters, outfits): `prefix:name` keys holding JSON.
function nMenu.KvpList(prefix)
    local out = {}
    local handle = StartFindKvp(prefix)
    while true do
        local key = FindKvp(handle)
        if not key then break end
        local data = json.decode(GetResourceKvpString(key) or 'null')
        if data ~= nil then out[#out + 1] = { key = key, name = key:sub(#prefix + 1), data = data } end
    end
    EndFindKvp(handle)
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end

function nMenu.KvpSave(prefix, name, data) SetResourceKvp(prefix .. name, json.encode(data)) end
function nMenu.KvpDelete(prefix, name) DeleteResourceKvp(prefix .. name) end
function nMenu.KvpGet(prefix, name) return json.decode(GetResourceKvpString(prefix .. name) or 'null') end

-- Asks for a name for a new KVP entry: non-empty and not taken. Returns it, or nil.
function nMenu.AskNewName(prefix, title, default)
    local name = nMenu.Input(title, default, 30)
    if not name then
        nMenu.Notify('~r~Cancelled.')
        return nil
    end
    name = name:gsub('^%s+', ''):gsub('%s+$', '')
    if name == '' then return nil end
    if GetResourceKvpString(prefix .. name) then
        nMenu.Notify('~r~That name is already in use.')
        return nil
    end
    return name
end

-- Menus --------------------------------------------------------------------------------------------------------------
-- Thin helpers over NativeUILua: each item carries its own handler; handlers run as threads (they may Wait).

local UI = {}
nMenu.UI = UI
UI.pool = NativeUI.CreatePool()

local function run(fn, ...)
    if fn then CreateThreadNow(fn, ...) end
end

local function hook(menu)
    menu.OnItemSelect = function(_, item) run(item._nmSelect, item) end
    menu.OnCheckboxChange = function(_, item, checked) run(item._nmCheck, checked, item) end
    menu.OnListChange = function(_, item, index) run(item._nmChange, index, item) end
    menu.OnListSelect = function(_, item, index) run(item._nmListSelect, index, item) end
    menu.OnSliderChange = function(_, item, index) run(item._nmChange, index, item) end
    menu.OnSliderSelect = function(_, item, index) run(item._nmListSelect, index, item) end
    menu.OnMenuChanged = function(_, newMenu, forward)
        -- _nmEntered: the builder runs because the player went into the menu (not a refresh from inside it).
        if forward and newMenu._nmOnOpen then
            newMenu._nmEntered = true
            UI.Refresh(newMenu)
            newMenu._nmEntered = nil
        end
    end
    menu.OnMenuClosed = function(m) if m._nmOnClose then run(m._nmOnClose, m) end end
    return menu
end

-- Fills a menu again from its builder (dynamic menus: online players, saved vehicles...).
function UI.Refresh(menu)
    if not menu._nmOnOpen then return end
    local keep = menu:CurrentSelection()
    menu:Clear()
    local ok, err = pcall(menu._nmOnOpen, menu)
    if not ok then print('^1nMenu: menu error: ' .. tostring(err) .. '^7') end
    if keep and keep > 1 and keep <= #menu.Items then menu:CurrentSelection(keep) end
end

function UI.Menu(title, subtitle)
    local m = NativeUI.CreateMenu(title, subtitle or '')
    UI.pool:Add(m)
    return hook(m)
end

-- A submenu under `parent`. `onOpen(menu)` (optional) fills it each time it opens (it starts empty then).
-- Submenus are made once per parent and name, then bound again whenever the parent is filled, so menus that rebuild
-- each time they open (most of nMenu's) don't make new menus every time (each would be a new native menu).
local cached = {}
function UI.CachedSub(parent, key, text, description, onOpen)
    local sub = cached[key]
    if not sub then
        sub = NativeUI.CreateMenu(parent._Title, tostring(text):upper())
        UI.pool:Add(sub)
        hook(sub)
        cached[key] = sub
    end
    sub._nmOnOpen = onOpen
    local item = NativeUI.CreateItem(text, description or '')
    parent:AddItem(item)
    parent:BindMenuToItem(sub, item)
    return sub, item
end

function UI.Sub(parent, text, description, onOpen)
    return UI.CachedSub(parent, tostring(parent) .. '|' .. tostring(text), text, description, onOpen)
end

function UI.Button(menu, text, description, fn, right)
    local item = NativeUI.CreateItem(text, description or '')
    if right then item:RightLabel(right) end
    item._nmSelect = fn
    menu:AddItem(item)
    return item
end

-- A row the player can't use (a feature the server or GTA VI doesn't allow), or a line of information.
function UI.Disabled(menu, text, description, right)
    local item = NativeUI.CreateItem(text, description or '')
    if right then item:RightLabel(right) end
    item:Enabled(false)
    menu:AddItem(item)
    return item
end

function UI.Check(menu, text, description, checked, fn)
    local item = NativeUI.CreateCheckboxItem(text, checked and true or false, description or '')
    item._nmCheck = fn
    menu:AddItem(item)
    return item
end

-- A checkbox kept in the saved settings under `key` (vMenu saves these with "Save Personal Settings").
function UI.SettingCheck(menu, text, description, key, default, fn)
    local value = nMenu.GetSetting(key, default or false)
    return UI.Check(menu, text, description, value, function(checked)
        nMenu.SetSetting(key, checked)
        if fn then fn(checked) end
    end)
end

-- A list: `onChange(index, item)` as it scrolls, `onSelect(index, item)` on Enter.
function UI.List(menu, text, items, index, description, onChange, onSelect)
    local item = NativeUI.CreateListItem(text, items, index or 1, description or '')
    item._nmChange = onChange
    item._nmListSelect = onSelect
    menu:AddItem(item)
    return item
end

function UI.Slider(menu, text, items, index, description, onChange)
    local item = NativeUI.CreateSliderItem(text, items, index or 1, description or '')
    item._nmChange = onChange
    menu:AddItem(item)
    return item
end

-- Numbers from a to b (step s) as list items.
function UI.Range(a, b, s)
    local t = {}
    for v = a, b, s or 1 do t[#t + 1] = v end
    return t
end

-- A confirm step for destructive actions (vMenu asks before deleting): the second press within 3 s does it.
function UI.Confirm(item, label, fn)
    local armed = 0
    item._nmSelect = function()
        if GetGameTimer() - armed < 3000 then
            armed = 0
            fn()
        else
            armed = GetGameTimer()
            nMenu.Notify(('Press again to confirm: %s'):format(label))
        end
    end
    return item
end

-- The main menu: built once permissions arrive; modules add their parts (nMenu.AddModule).
local modules = {}

-- section: 'main' (the main menu), 'player' (Player Related Options), 'vehicle' (Vehicle Related Options) or
-- 'world' (World Related Options). Lower `order` comes first.
function nMenu.AddModule(section, order, build)
    modules[#modules + 1] = { section = section, order = order, build = build }
end

local mainMenu

local function buildInto(menu, section, from, to)
    for _, m in ipairs(modules) do
        if m.section == section and m.order >= from and m.order < to then
            local ok, err = pcall(m.build, menu)
            if not ok then print('^1nMenu: menu build error: ' .. tostring(err) .. '^7') end
        end
    end
end

-- A category submenu, only when it would hold something (vMenu leaves empty categories out).
local function category(section, text, description)
    local sub = UI.Sub(mainMenu, text, description)
    sub:Clear()
    buildInto(sub, section, -math.huge, math.huge)
    if #sub.Items == 0 then
        mainMenu:RemoveItemAt(#mainMenu.Items)
        return nil
    end
    return sub
end

local function buildMain()
    if mainMenu then
        mainMenu:Clear()
    else
        mainMenu = UI.Menu('nMenu', 'Main Menu')
    end
    table.sort(modules, function(a, b) return a.order < b.order end)
    nMenu.Sections = {}
    -- vMenu's layout: online players and bans first, then the categories, then voice, misc and about.
    buildInto(mainMenu, 'main', -math.huge, 100)
    nMenu.Sections.player = category('player', 'Player Related Options',
        'Open this submenu for player related subcategories.')
    nMenu.Sections.vehicle = category('vehicle', 'Vehicle Related Options',
        'Open this submenu for vehicle related subcategories.')
    nMenu.Sections.world = category('world', 'World Related Options', 'Open this submenu for world related options.')
    buildInto(mainMenu, 'main', 100, math.huge)
end

function nMenu.ToggleMenu()
    if not nMenu.PermsReady or not mainMenu then
        nMenu.Notify('nMenu is still loading its permissions.')
        TriggerServerEvent('nMenu:requestPermissions')
        return
    end
    if Config.menu_staff_only and not nMenu.Allowed('Staff') then
        nMenu.Notify('~r~nMenu is staff only on this server.')
        return
    end
    if UI.pool:IsAnyMenuOpen() then
        UI.pool:CloseAllMenus()
    else
        mainMenu:Visible(true)
    end
end

RegisterNetEvent('nMenu:setPermissions', function(list)
    if type(list) ~= 'table' then return end
    local set = {}
    for _, name in ipairs(list) do set[name] = true end
    local wasOpen = UI.pool:IsAnyMenuOpen()
    nMenu.Perms = set
    nMenu.PermsReady = true
    if wasOpen then UI.pool:CloseAllMenus() end
    buildMain()
    TriggerEvent('nMenu:permissionsChanged')
end)

RegisterCommand('nmenu', function() nMenu.ToggleMenu() end, false)
RegisterKeyMapping('nmenu', 'Open or close nMenu', 'keyboard', Config.menu_toggle_key)

-- Teleporting (the trainer's travel: hold still, load collision, place, find the ground for waypoints) -------------

local teleporting = false

-- The entity a teleport moves: the vehicle the player drives, else the ped.
local function mover(ped)
    local veh = nMenu.DrivenVehicle(ped)
    if veh ~= 0 then return veh, true end
    return ped, false
end

local function groundZ(x, y)
    local ok, z = GetGroundZAndNormalFor3dCoord(vector3(x + 0.0, y + 0.0, 800.0))
    z = nMenu.Scalar(z)
    if ok and z and z > -200.0 and z < 800.0 then return z end
    return nil
end

-- Moves the player (or the vehicle they drive) to x, y, z. findGround: z is unknown (a waypoint), use the ground
-- there. heading in radians. Call from a thread. Returns true when they arrived.
function nMenu.Teleport(x, y, z, findGround, heading)
    if teleporting then
        nMenu.Notify('~r~Already teleporting.')
        return false
    end
    teleporting = true
    local ped = PlayerPedId()
    local e, inVehicle = mover(ped)
    local clearance = inVehicle and 1.5 or 1.05
    local origin = GetEntityCoords(e, false)
    local target = vector3(x + 0.0, y + 0.0, (z or 70.0) + 0.0)
    SetEntityVelocity(e, vector3(0.0, 0.0, 0.0))
    FreezeEntityPosition(e, true)
    RequestCollisionAtCoord(target)
    SetEntityCoordsNoOffset(e, target, false, true, true, -1.0)
    local deadline = GetGameTimer() + 8000
    while GetGameTimer() < deadline do
        RequestCollisionAtCoord(target)
        if findGround then
            RequestCollisionAtCoord(vector3(target.x, target.y, 0.0))
            local gz = groundZ(target.x, target.y)
            if gz then
                target = vector3(target.x, target.y, gz + clearance)
                findGround = false
                SetEntityCoordsNoOffset(e, target, false, true, true, -1.0)
            end
        elseif HasCollisionLoadedAroundEntity(e) then
            break
        end
        Wait(0)
    end
    local arrived = true
    if findGround then
        -- No ground found under the waypoint: go back.
        SetEntityCoordsNoOffset(e, origin, false, true, true, -1.0)
        nMenu.Notify('~r~Could not find the ground there. Returned to the start.')
        arrived = false
    elseif heading then
        SetEntityHeading(e, heading + 0.0)
    end
    SetEntityVelocity(e, vector3(0.0, 0.0, 0.0))
    FreezeEntityPosition(e, false)
    teleporting = false
    return arrived
end

function nMenu.IsTeleporting() return teleporting end

function nMenu.TeleportToWaypoint()
    if not IsWaypointActive() then
        nMenu.Notify('~r~You need to set a waypoint first.')
        return
    end
    local wp = _GetActiveWaypointCoords()
    if not wp then return end
    if nMenu.Teleport(wp.x, wp.y, nil, true) then nMenu.Notify('Teleported to your waypoint.') end
end

-- Frame loop ---------------------------------------------------------------------------------------------------------

nMenu.Ticks = {}      -- every frame
nMenu.SlowTicks = {}  -- about twice a second

function nMenu.OnTick(fn) nMenu.Ticks[#nMenu.Ticks + 1] = fn end
function nMenu.OnSlowTick(fn) nMenu.SlowTicks[#nMenu.SlowTicks + 1] = fn end

-- Respawns: GTA VI respawns the player itself. 'nMenu:respawned' fires (locally) when the player is alive again after
-- dying, or has a new ped; vMenu restores appearance and weapons then.
local lastPed, wasDead = 0, false

CreateThread(function()
    local slow = 0
    while true do
        Wait(0)
        UI.pool:ProcessMenus()
        local ped = PlayerPedId()
        local driven = nMenu.DrivenVehicle(ped)
        if driven ~= 0 then nMenu.LastVehicle = driven end
        for _, fn in ipairs(nMenu.Ticks) do
            local ok, err = pcall(fn, ped)
            if not ok then print('^1nMenu tick: ' .. tostring(err) .. '^7') end
        end
        if GetGameTimer() - slow >= 500 then
            slow = GetGameTimer()
            for _, fn in ipairs(nMenu.SlowTicks) do
                local ok, err = pcall(fn, ped)
                if not ok then print('^1nMenu tick: ' .. tostring(err) .. '^7') end
            end
            local dead = IsEntityDead(ped)
            if dead and not wasDead then TriggerEvent('nMenu:died') end
            if (wasDead and not dead) or (lastPed ~= 0 and ped ~= lastPed and not dead) then
                TriggerEvent('nMenu:respawned')
            end
            wasDead, lastPed = dead, ped
        end
        if #notes > 0 then drawNotes() end
    end
end)

-- Ask for permissions once the game has placed the player (client scripts start before the engine's own spawn).
CreateThread(function()
    while GetIsLoadingScreenActive() do Wait(100) end
    lastPed = PlayerPedId()
    TriggerServerEvent('nMenu:requestPermissions')
    TriggerEvent('nMenu:spawned')
end)

-- Leave nothing behind when the resource stops: NUI focus and anything a module holds (modules add handlers).
AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    if pendingInput then SetNuiFocus(false, false) end
end)
