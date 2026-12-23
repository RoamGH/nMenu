-- nMenu server: permissions (vMenu's ace model), requests from clients, and the shared checks the other server
-- files use.
--
-- Permissions work as vMenu's: the server reads the player's aces and sends the names they may use, and the client
-- only builds those items. `nMenu.Everything` grants everything, `nMenu.<Group>.All` a whole group. With
-- `nmenu_use_permissions false` everyone gets everything except the staff actions (nMenu.StaffOnlyPerms), which
-- still need their aces. Anything that affects other players is checked here again before it happens.

local Config = nMenu.Config

-- The player's allowed set, by server id (recomputed when they ask).
local allowed = {}

local function ace(src, name) return IsPlayerAceAllowed(src, 'nMenu.' .. name) end

local function compute(src)
    local set = {}
    local everything = ace(src, 'Everything')
    local usePerms = Config.use_permissions
    local groupAll = {}
    for group in pairs(nMenu.PermGroups) do groupAll[group] = everything or ace(src, group .. '.All') end
    for _, perm in ipairs(nMenu.AllPerms()) do
        local group = perm:match('^([^.]+)%.')
        local ok
        if not usePerms and not nMenu.StaffOnlyPerms[perm] then
            ok = true
        elseif perm == 'DontKickMe' or perm == 'DontBanMe' then
            -- vMenu: Everything doesn't make a player unkickable; these are only given on their own.
            ok = ace(src, perm)
        else
            ok = everything or (group and groupAll[group]) or ace(src, perm)
        end
        if ok then set[perm] = true end
    end
    allowed[src] = set
    return set
end

-- Whether a player may use a permission (server side checks). Uses the set computed when they last asked.
function nMenu.Allowed(src, perm)
    src = tonumber(src)
    local set = allowed[src] or compute(src)
    return set[perm] == true
end

-- Refuses (with a message to the player) when they lack the permission.
function nMenu.Require(src, perm)
    if nMenu.Allowed(src, perm) then return true end
    TriggerClientEvent('nMenu:notify', src, '~r~You are not allowed to do that.')
    print(('^3nMenu: %s (%d) tried %s without the permission^7'):format(GetPlayerName(src) or '?', src, perm))
    return false
end

RegisterNetEvent('nMenu:requestPermissions', function()
    local src = tonumber(source)
    local set = compute(src)
    local list = {}
    for perm in pairs(set) do list[#list + 1] = perm end
    table.sort(list)
    TriggerClientEvent('nMenu:setPermissions', src, list)
end)

AddEventHandler('playerDropped', function()
    allowed[tonumber(source)] = nil
end)

-- Requests: nMenu.Rpc[name] = function(src, ...) return ... end answers client nMenu.Request(name, ...).
nMenu.Rpc = {}

RegisterNetEvent('nMenu:rpc', function(id, name, ...)
    local src = tonumber(source)
    local fn = type(name) == 'string' and nMenu.Rpc[name]
    if not fn or type(id) ~= 'number' then return end
    local r = table.pack(pcall(fn, src, ...))
    if not r[1] then
        print(('^1nMenu: request %s failed: %s^7'):format(name, tostring(r[2])))
        TriggerClientEvent('nMenu:rpcReply', src, id)
        return
    end
    TriggerClientEvent('nMenu:rpcReply', src, id, table.unpack(r, 2, r.n))
end)

-- Helpers for argument checks (never trust what a client sends).
function nMenu.IsPlayer(id)
    id = tonumber(id)
    return id ~= nil and DoesPlayerExist(id) and id or nil
end

function nMenu.Str(v, max)
    if type(v) ~= 'string' then return nil end
    v = v:gsub('[%c]', ''):sub(1, max or 128)
    return v
end

function nMenu.Num(v, lo, hi)
    v = tonumber(v)
    if not v or v ~= v then return nil end
    if lo and v < lo then return nil end
    if hi and v > hi then return nil end
    return v
end

function nMenu.Vec(v)
    if type(v) ~= 'table' and type(v) ~= 'userdata' then return nil end
    local x, y, z = tonumber(v.x), tonumber(v.y), tonumber(v.z)
    if not (x and y and z) or math.abs(x) > 50000 or math.abs(y) > 50000 or math.abs(z) > 10000 then return nil end
    return vector3(x, y, z)
end

print(('nMenu %s started (based on vMenu by Tom Grobbe: https://github.com/TomGrobbe/vMenu)'):format(nMenu.Version))
