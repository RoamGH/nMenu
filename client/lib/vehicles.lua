-- Vehicle helpers shared by the vehicle menus: spawning through the server (so everyone sees the vehicle), model
-- names, and GTA VI's item-based mods (the trainer's garage.rs: slots, parts, presets, the scripts' swap).

local Vehicles = {}
nMenu.Vehicles = Vehicles

-- Model names by 64-bit model key (GetEntityModel gives the key), from the spawner catalogue.
local byKey
function Vehicles.ModelEntry(veh)
    if not byKey then
        byKey = {}
        for _, v in ipairs(nMenu.Data.vehicles.models) do byKey[GetModelKey(v.name)] = v end
    end
    return byKey[GetEntityModel(veh)]
end

function Vehicles.Label(veh)
    local e = Vehicles.ModelEntry(veh)
    return e and e.label or 'Vehicle'
end

-- Spawns `name` through the server and returns the vehicle (or nil). why: 'spawner', 'name' or 'saved' (the server
-- checks the matching permission). inside: put the player in the driver's seat; replace: delete the previous
-- vehicle this player spawned (vMenu's "Replace Previous Vehicle").
function Vehicles.Spawn(name, why, inside, replace)
    local ped = PlayerPedId()
    local heading = GetEntityHeading(ped)
    local pos
    local current = nMenu.Vehicle(ped)
    if inside then
        pos = GetEntityCoords(current ~= 0 and current or ped, false)
    else
        pos = GetOffsetFromEntityInWorldCoords(ped, vector3(0.0, 5.0, 0.0))
    end
    local netId, err = nMenu.Request('spawnVehicle', name, pos, heading, why, { replace = replace })
    if not netId then
        nMenu.Notify('~r~' .. (err or 'The vehicle could not be spawned.'))
        return nil
    end
    local veh = 0
    local deadline = GetGameTimer() + 8000
    while GetGameTimer() < deadline do
        veh = NetworkGetEntityFromNetworkId(netId)
        if veh ~= 0 and DoesEntityExist(veh) then break end
        Wait(50)
    end
    if veh == 0 then
        nMenu.Notify('~r~The vehicle was created but has not reached your game yet.')
        return nil
    end
    Vehicles.RemoveTracker(veh)
    if inside then
        SetPedIntoVehicle(PlayerPedId(), veh, -1)
    end
    Vehicles.LastSpawned = veh
    return veh
end

-- Deletes a vehicle: through the server for vehicles it made (everyone's copy goes); a vehicle the server doesn't
-- know (the player's own traffic car) is removed in this game, and with it the player's car others see.
function Vehicles.Delete(veh)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    if netId ~= 0 and nMenu.Request('deleteVehicle', netId) then return true end
    if not DoesEntityExist(veh) then return true end
    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    return not DoesEntityExist(veh)
end

-- Mods ---------------------------------------------------------------------------------------------------------------
-- A GTA VI vehicle's look is a list of mod items, each in a slot (paint, rims, bumpers...). The catalogue
-- (data/vehicle_mods.json) has the slots and the game's part names; it's large, so it loads on first use.

local modData
function Vehicles.ModData()
    if not modData then
        modData = nMenu.LoadJson('data/vehicle_mods.json') or { slots = {}, names = {} }
    end
    return modData
end

function Vehicles.PartName(hash, fallback)
    local n = Vehicles.ModData().names[tostring(nMenu.U32(hash))]
    return n or fallback or ('Part %08X'):format(nMenu.U32(hash))
end

-- The part fitted in a slot (0: none).
function Vehicles.Fitted(veh, slot)
    return nMenu.U32(_0x5f92584040affa8b(veh, slot))
end

-- The parts the game lists for this vehicle in a slot.
function Vehicles.PartsInSlot(veh, slot)
    local t = _GetModItemsInSlotOnVehicle(veh, slot, OutArray())
    return type(t) == 'table' and t or {}
end

-- Every mod item on the vehicle.
function Vehicles.AllMods(veh)
    local t = _GetModItemsOnVehicle(veh, OutArray())
    return type(t) == 'table' and t or {}
end

-- The game's ready-made presets for the vehicle's spec.
function Vehicles.Presets(veh)
    local t = _0x5e7295bc62a9c0d7(_GetCurrentVehicleItem(veh), 0, OutArray())
    return type(t) == 'table' and t or {}
end

-- The scripts' swap: what's in the slot comes off, then the part goes on (nil: the slot is left empty). A part the
-- game refuses leaves the old one on.
function Vehicles.PutInSlot(veh, slot, part)
    local fitted = Vehicles.Fitted(veh, slot)
    if part and fitted == nMenu.U32(part) then return true end
    if fitted ~= 0 then _RemoveModItemFromVehicle(veh, fitted) end
    if part then
        _0xf8d9720ab9633c40(veh, part)
        if Vehicles.Fitted(veh, slot) == 0 then
            if fitted ~= 0 then _0xf8d9720ab9633c40(veh, fitted) end
            return false
        end
    end
    return true
end

-- Trackers (the trainer's garage.rs remove_tracker, the scripts' own removal): a vehicle the game builds can come
-- with one in its `tracker` slot (advanced_tracker or integrated_tracker), and a mod shop won't take a tracked car.
local TRACKER_SLOT = nMenu.Joaat('tracker')
local TRACKERS = { [TRACKER_SLOT] = true, [nMenu.Joaat('advanced_tracker')] = true, [nMenu.Joaat('integrated_tracker')] = true }

-- Takes the vehicle's tracker out: what's in the tracker slot comes off, then both tracker items by name if it
-- stayed. Returns whether the slot is empty afterwards.
function Vehicles.RemoveTracker(veh)
    local fitted = Vehicles.Fitted(veh, TRACKER_SLOT)
    if fitted == 0 then return true end
    _RemoveModItemFromVehicle(veh, fitted)
    if Vehicles.Fitted(veh, TRACKER_SLOT) ~= 0 then
        for item in pairs(TRACKERS) do _RemoveModItemFromVehicle(veh, item) end
    end
    return Vehicles.Fitted(veh, TRACKER_SLOT) == 0
end

-- Puts a saved list of mod items back on (Saved Vehicles): each into its own slot. Trackers stay off.
function Vehicles.ApplyMods(veh, mods)
    local fitted = 0
    for _, item in ipairs(mods or {}) do
        local slot = nMenu.U32(_GetVehicleModItemSlot(item))
        if slot ~= 0 and slot ~= TRACKER_SLOT and not TRACKERS[nMenu.U32(item)]
            and Vehicles.PutInSlot(veh, slot, item) then
            fitted = fitted + 1
        end
    end
    Vehicles.RemoveTracker(veh)
    return fitted
end

-- The slots of a group ('paint' for Vehicle Colors, 'livery', 'mods' for the Mod Menu) that this vehicle has parts
-- for: { {slot, label, parts}... }.
local PAINT = {
    manufacturer_paint = true, manufacturer_paint_type = true, paynspray_paint = true, respray_ext_bonnet = true,
    respray_ext_bumper_f = true, respray_ext_bumper_r = true, respray_ext_mirrors = true, respray_ext_roof = true,
    respray_ext_roof_colour = true, respray_ext_spoiler_body = true, respray_ext_trim1 = true,
    respray_chs_frame = true, respray_eng_exh_tips = true, respray_int_stitching = true,
    respray_wheel_brake_caliper = true,
}
function Vehicles.SlotsOf(veh, group)
    local out = {}
    for _, s in ipairs(Vehicles.ModData().slots) do
        local g = PAINT[s.name] and 'paint' or (s.name == 'livery' and 'livery' or 'mods')
        if g == group then
            local parts = Vehicles.PartsInSlot(veh, s.hash)
            if #parts > 0 then out[#out + 1] = { slot = s.hash, label = s.label, parts = parts } end
        end
    end
    return out
end
