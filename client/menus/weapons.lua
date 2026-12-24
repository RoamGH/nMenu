-- Weapon Options and Weapon Loadouts (vMenu's WeaponOptions and WeaponLoadouts menus), with GTA VI's weapons (the
-- save editor's 97 weapons in 12 groups, as the trainer lists them) and the trainer's give, refill, infinite ammo and
-- weapon mod calls.

local UI = nMenu.UI
local W = nMenu.Weapons
local S = function(key, default) return nMenu.GetSetting(key, default) end

-- Unlimited ammo and no reload, held twice a second (a new ped after respawning loses them).
local held = { unlimited = false, noReload = false }
nMenu.OnSlowTick(function(ped)
    local unlimited = nMenu.Allowed('WeaponOptions.UnlimitedAmmo') and S('weapons.unlimited', false)
    local noReload = nMenu.Allowed('WeaponOptions.NoReload') and S('weapons.noreload', false)
    if unlimited or held.unlimited then _SetPedInfiniteAmmoAllWeapons(ped, unlimited) end
    if noReload or held.noReload then SetPedInfiniteAmmoClip(ped, noReload) end
    held.unlimited, held.noReload = unlimited, noReload
end)

local function weaponMenu(menu, w)
    local ped = PlayerPedId()
    local has = W.Has(ped, w.hash)
    UI.Button(menu, has and 'Equip Weapon' or 'Get Weapon', 'Get this weapon (with full ammo) and hold it.', function()
        if W.Give(PlayerPedId(), w.hash, true) then
            nMenu.Notify(w.label .. ' equipped.')
        else
            nMenu.Notify('~r~The game did not give you ' .. w.label .. '.')
        end
        UI.Refresh(menu)
    end)
    UI.Button(menu, 'Remove Weapon', 'Remove this weapon from your inventory.', function()
        local p = PlayerPedId()
        if not W.Has(p, w.hash) then return nMenu.Notify('~r~You don\'t have this weapon.') end
        RemoveWeaponFromPed(p, w.hash)
        nMenu.Notify(w.label .. ' removed.')
        UI.Refresh(menu)
    end)
    UI.Button(menu, 'Re-fill Ammo', 'Get the maximum amount of ammo for this weapon.', function()
        local p = PlayerPedId()
        if not W.Has(p, w.hash) then return nMenu.Notify('~r~You don\'t have this weapon.') end
        if W.Refill(p, w.hash) then nMenu.Notify('Ammo refilled.') else nMenu.Notify('~r~This weapon takes no ammo.') end
    end)
    -- Components (GTA VI's weapon mods): one list per part; fitting replaces what's in that part.
    local parts, order = W.ModsByPart(w)
    for _, part in ipairs(order) do
        local mods = parts[part]
        local labels = { 'Default' }
        local at = 1
        local holding = has and nMenu.U32(select(2, GetCurrentPedWeapon(ped, 0, false))) == w.hash
        for i, m in ipairs(mods) do
            labels[#labels + 1] = m.label
            if holding and W.ModOn(ped, m.hash) then at = i + 1 end
        end
        UI.List(menu, part, labels, at, 'Weapon mods for this part (only those that fit this weapon go on). Press Enter to fit.',
            nil, function(index)
                local p = PlayerPedId()
                if not W.Has(p, w.hash) then return nMenu.Notify('~r~You don\'t have this weapon.') end
                if index == 1 then
                    if not W.Unfit(p, w.hash, mods) then return nMenu.Notify('~r~Hold the weapon to change its mods.') end
                    W.Keep(w.hash, mods, nil)
                    nMenu.Notify(part .. ': default.')
                else
                    local m = mods[index - 1]
                    local fitted, why = W.Fit(p, w.hash, m.hash)
                    if fitted then
                        W.Keep(w.hash, mods, m.hash)
                        nMenu.Notify(m.label .. ' fitted.')
                    else
                        nMenu.Notify('~r~' .. m.label .. ': ' .. why)
                    end
                end
            end)
    end
end

local function giveAll()
    local ped = PlayerPedId()
    local given, failed = 0, 0
    for _, w in ipairs(nMenu.Data.weapons.weapons) do
        if nMenu.Allowed('WeaponOptions.' .. w.perm) then
            if W.Give(ped, w.hash, false) then given = given + 1 else failed = failed + 1 end
        end
    end
    nMenu.Notify(failed == 0 and ('Gave %d weapons.'):format(given) or ('Gave %d weapons, %d refused.'):format(given, failed))
end

nMenu.AddModule('player', 50, function(section)
    if not nMenu.Allowed('WeaponOptions.Menu') then return end
    UI.Sub(section, 'Weapon Options', 'Add/remove weapons, modify weapons and set ammo options.', function(menu)
        local A = nMenu.Allowed
        if A('WeaponOptions.GetAll') then
            UI.Button(menu, 'Get All Weapons', 'Get all weapons (with full ammo). It takes a moment.', giveAll)
        end
        if A('WeaponOptions.RemoveAll') then
            UI.Confirm(UI.Button(menu, 'Remove All Weapons', 'Removes all weapons in your inventory.'), 'remove all weapons',
                function() RemoveAllPedWeapons(PlayerPedId()) nMenu.Notify('All weapons removed.') end)
        end
        if A('WeaponOptions.UnlimitedAmmo') then
            UI.SettingCheck(menu, 'Unlimited Ammo', 'Unlimited ammonition supply.', 'weapons.unlimited', false)
        end
        if A('WeaponOptions.NoReload') then
            UI.SettingCheck(menu, 'No Reload', 'Never reload again.', 'weapons.noreload', false)
        end
        if A('WeaponOptions.SetAllAmmo') then
            UI.Button(menu, 'Set All Ammo Count', 'Set the amount of ammo in all your weapons.', function()
                local n = tonumber(nMenu.Input('Ammo amount', '', 5))
                if not n or n < 0 then return nMenu.Notify('~r~Invalid amount.') end
                local ped = PlayerPedId()
                for _, hash in ipairs(W.Carried(ped)) do W.Refill(ped, hash, n) end
                nMenu.Notify(('Ammo set to %d.'):format(n))
            end)
            UI.Button(menu, 'Refill All Ammo', 'Give all your weapons max ammo.', function()
                local ped = PlayerPedId()
                local n = 0
                for _, hash in ipairs(W.Carried(ped)) do if W.Refill(ped, hash) then n = n + 1 end end
                nMenu.Notify(('Ammo refilled (%d weapons).'):format(n))
            end)
        end
        if A('WeaponOptions.SpawnByName') then
            UI.Button(menu, 'Spawn Weapon By Name', 'Enter a weapon name (its label, or its weaponspec_ name).', function()
                local text = nMenu.Input('Weapon name', '', 60)
                if not text then return nMenu.Notify('~r~Cancelled.') end
                local key = text:lower():gsub('%s', '')
                local found
                for _, w in ipairs(nMenu.Data.weapons.weapons) do
                    if w.spec == key or w.label:lower():gsub('%s', '') == key or w.perm:lower() == key then found = w break end
                end
                local hash = found and found.hash or nMenu.Joaat(key)
                if W.Give(PlayerPedId(), hash, true) then
                    nMenu.Notify((found and found.label or key) .. ' equipped.')
                else
                    nMenu.Notify('~r~No weapon by that name.')
                end
            end)
        end
        if A('WeaponOptions.Spawn') then
            for gi, group in ipairs(nMenu.Data.weapons.groups) do
                local any = false
                for _, w in ipairs(nMenu.Data.weapons.weapons) do
                    if w.group == gi - 1 and A('WeaponOptions.' .. w.perm) then any = true break end
                end
                if any then
                    UI.Sub(menu, group, 'Weapons in the ' .. group .. ' group.', function(list)
                        local ped = PlayerPedId()
                        for _, w in ipairs(nMenu.Data.weapons.weapons) do
                            if w.group == gi - 1 and A('WeaponOptions.' .. w.perm) then
                                UI.CachedSub(list, 'weapon:' .. w.hash, w.label, 'Weapon options for ' .. w.label .. '.',
                                    function(sub) weaponMenu(sub, w) end)
                                if W.Has(ped, w.hash) then list.Items[#list.Items]:RightLabel('Carried') end
                            end
                        end
                    end)
                end
            end
        end
    end)
end)

-- Weapon Loadouts ------------------------------------------------------------------------------------------------------

local PREFIX = 'loadout_'

local function equipLoadout(name, data)
    local n = W.GiveList(PlayerPedId(), data.weapons, true)
    nMenu.Notify(('Loadout %s equipped (%d weapons).'):format(name, n))
end

local function loadoutMenu(menu, entry)
    if nMenu.Allowed('WeaponLoadouts.Equip') then
        UI.Button(menu, 'Equip Loadout', 'Replace your weapons with this loadout.', function() equipLoadout(entry.name, entry.data) end)
    end
    if nMenu.Allowed('WeaponLoadouts.EquipOnRespawn') then
        UI.Check(menu, 'Equip On Respawn', 'Equip this loadout every time you respawn.', S('loadouts.respawn') == entry.name,
            function(on)
                nMenu.SetSetting('loadouts.respawn', on and entry.name or nil)
                nMenu.SaveSettings()
            end)
    end
    UI.Button(menu, 'Rename Loadout', '', function()
        local name = nMenu.AskNewName(PREFIX, 'New name for ' .. entry.name, entry.name)
        if not name then return end
        nMenu.KvpSave(PREFIX, name, entry.data)
        nMenu.KvpDelete(PREFIX, entry.name)
        if S('loadouts.respawn') == entry.name then nMenu.SetSetting('loadouts.respawn', name) nMenu.SaveSettings() end
        UI.pool:CloseAllMenus()
    end)
    UI.Confirm(UI.Button(menu, 'Replace Loadout', 'Replace this loadout with the weapons you carry now.'), 'replace ' .. entry.name,
        function()
            nMenu.KvpSave(PREFIX, entry.name, { weapons = W.Carried(PlayerPedId()) })
            nMenu.Notify('Loadout replaced.')
        end)
    UI.Confirm(UI.Button(menu, '~r~Delete Loadout', ''), 'delete ' .. entry.name, function()
        nMenu.KvpDelete(PREFIX, entry.name)
        UI.pool:CloseAllMenus()
    end)
end

nMenu.AddModule('player', 60, function(section)
    if not nMenu.Allowed('WeaponLoadouts.Menu') then return end
    UI.Sub(section, 'Weapon Loadouts', 'Save and equip weapon loadouts.', function(menu)
        UI.Button(menu, 'Save Loadout', 'Save the weapons you carry as a new loadout.', function()
            local weapons = W.Carried(PlayerPedId())
            if #weapons == 0 then return nMenu.Notify('~r~You carry no weapons.') end
            local name = nMenu.AskNewName(PREFIX, 'Loadout name', '')
            if not name then return end
            nMenu.KvpSave(PREFIX, name, { weapons = weapons })
            nMenu.Notify(('Loadout %s saved (%d weapons).'):format(name, #weapons))
            UI.Refresh(menu)
        end)
        for _, entry in ipairs(nMenu.KvpList(PREFIX)) do
            UI.CachedSub(menu, 'loadout:' .. entry.name, entry.name, ('%d weapons.'):format(#(entry.data.weapons or {})),
                function(sub) loadoutMenu(sub, entry) end)
        end
    end)
end)

AddEventHandler('nMenu:respawned', function()
    local name = S('loadouts.respawn')
    if not name or not nMenu.Allowed('WeaponLoadouts.EquipOnRespawn') then return end
    local data = nMenu.KvpGet(PREFIX, name)
    if data then
        Wait(1000)
        equipLoadout(name, data)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    local ped = PlayerPedId()
    if held.unlimited then _SetPedInfiniteAmmoAllWeapons(ped, false) end
    if held.noReload then SetPedInfiniteAmmoClip(ped, false) end
end)
