-- Weapon helpers shared by Weapon Options, Weapon Loadouts and Misc Settings (restore weapons), the trainer's way
-- (weapons.rs): give with the game's give-with-options call (Roam's GiveWeaponToPed), then fill that weapon's ammo
-- type to its maximum.

local W = {}
nMenu.Weapons = W

local AMMO_REASON = 0x4EB1D11A -- the reason Roam's SetPedAmmo passes (the scripts' own)

function W.Has(ped, hash) return HasPedGotWeapon(ped, hash, -1, false) end

-- Fills the weapon's ammo type to its max (or `count`); false when it takes no ammo (melee) or the game gives no max.
function W.Refill(ped, hash, count)
    local ammoType = GetPedAmmoTypeFromWeapon(ped, hash)
    if not ammoType or ammoType == 0 then return false end
    if not count then
        local ok, max = GetMaxAmmo(ped, hash)
        if not ok or not max or max <= 0 then return false end
        count = max
    end
    SetPedAmmoByType(ped, ammoType, math.floor(count), AMMO_REASON)
    return true
end

function W.Equip(ped, hash) SetCurrentPedWeapon(ped, hash, true, 0, false, false, 4) end

-- Gives a weapon with full ammo (call from a thread: giving waits for the game). Returns whether the ped has it.
function W.Give(ped, hash, equip)
    if W.Has(ped, hash) then
        if equip then W.Equip(ped, hash) end
        W.Refill(ped, hash)
        return true
    end
    local ok, err = pcall(GiveWeaponToPed, ped, hash, 0, false, equip and true or false)
    if not ok then print('^3nMenu: give weapon ' .. tostring(hash) .. ': ' .. tostring(err) .. '^7') end
    if W.Has(ped, hash) then
        W.Refill(ped, hash)
        return true
    end
    return false
end

-- The catalogue weapons the ped carries, as hashes.
function W.Carried(ped)
    local out = {}
    for _, w in ipairs(nMenu.Data.weapons.weapons) do
        if W.Has(ped, w.hash) then out[#out + 1] = w.hash end
    end
    return out
end

-- Gives a list of weapons (a loadout). Returns how many the ped got.
function W.GiveList(ped, list, clearFirst)
    if clearFirst then RemoveAllPedWeapons(ped) end
    local n = 0
    for _, hash in ipairs(list or {}) do
        if nMenu.Data.weaponByHash[hash] and W.Give(ped, hash, false) then n = n + 1 end
    end
    return n
end

-- Weapon mods (weapon_mods.json, by weapon family): the mods the editor knows for this weapon, by part.
local modData
function W.ModData()
    if not modData then modData = nMenu.LoadJson('data/weapon_mods.json') or { families = {} } end
    return modData
end

function W.ModsByPart(weapon)
    local list = weapon.family and W.ModData().families[weapon.family] or {}
    local parts, order = {}, {}
    for _, m in ipairs(list) do
        if not parts[m.part] then parts[m.part] = {}; order[#order + 1] = m.part end
        table.insert(parts[m.part], m)
    end
    return parts, order
end

-- Whether a mod is on the weapon the ped holds (only answerable for the held weapon: mods live on its object).
function W.ModOn(ped, mod)
    local obj = GetCurrentPedWeaponEntityIndex(ped, 0)
    if not obj or obj == 0 then return false end
    return _IsWeaponModOnWeaponObject(obj, mod)
end

-- Kept mods (the trainer's weapon_mods.rs): the game keeps mods on the gun's object only, so a gun drawn again comes
-- back without them. Each weapon's picks are kept (KVP "weaponmods") and fitted again while it's in your hands.
local kept
local function keptMods()
    if not kept then
        kept = {}
        local ok, t = pcall(json.decode, GetResourceKvpString('weaponmods') or '')
        if ok and type(t) == 'table' then
            for k, v in pairs(t) do if type(v) == 'table' then kept[nMenu.U32(k)] = v end end
        end
    end
    return kept
end
local function saveKept()
    local out = {}
    for k, v in pairs(keptMods()) do if #v > 0 then out[tostring(k)] = v end end
    SetResourceKvp('weaponmods', json.encode(out))
end

-- Keeps `mod` for the weapon in place of the kept ones in `part` (nil: only clears the part).
function W.Keep(weapon, part, mod)
    local list = {}
    for _, m in ipairs(keptMods()[weapon] or {}) do
        local inPart = false
        for _, pm in ipairs(part or {}) do if pm.hash == m then inPart = true end end
        if not inPart then list[#list + 1] = m end
    end
    if mod then list[#list + 1] = mod end
    keptMods()[weapon] = list
    saveKept()
end

-- Twice a second: the gun in your hands gets back any kept mod it lost.
nMenu.OnSlowTick(function(ped)
    local _, held = GetCurrentPedWeapon(ped, 0, false)
    held = nMenu.U32(held)
    local list = keptMods()[held]
    if not list or #list == 0 then return end
    for _, m in ipairs(list) do
        if not W.ModOn(ped, m) then GiveWeaponComponentToPed(ped, held, m) end
    end
end)
