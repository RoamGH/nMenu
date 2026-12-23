-- NoClip (vMenu's, permission nMenu.NoClip), the trainer's flight (world/travel.rs): the player (or the vehicle they
-- drive) is frozen with collision off and moved along the camera each frame. Toggled with the key mapping
-- (default F2, nmenu_noclip_toggle_key) or from Misc Settings.
--
-- Keys: W/S forward/back, A/D left/right, Q/Z up/down, Left Shift changes the speed. Position syncs to other players
-- as usual; nothing slows the simulation.

local SPEEDS = { { 'Very Slow', 1.0 }, { 'Slow', 3.0 }, { 'Normal', 8.0 }, { 'Fast', 16.0 }, { 'Very Fast', 32.0 },
    { 'Extremely Fast', 64.0 }, { 'Max Speed', 120.0 } }
local VK = { W = 0x57, S = 0x53, A = 0x41, D = 0x44, Q = 0x51, Z = 0x5A, SHIFT = 0xA0 }

local active = nil -- { entity, speed }

local function release()
    if not active then return end
    local e = active.entity
    if DoesEntityExist(e) then
        SetEntityCollision(e, true, true, false)
        SetEntityVelocity(e, vector3(0.0, 0.0, 0.0))
        FreezeEntityPosition(e, false)
    end
    active = nil
end

function nMenu.ToggleNoclip()
    if not nMenu.Allowed('NoClip') then
        nMenu.Notify('~r~You are not allowed to use NoClip.')
        return
    end
    if active then
        release()
        nMenu.Notify('NoClip off.')
        return
    end
    if nMenu.IsTeleporting() then return end
    local ped = PlayerPedId()
    local veh = nMenu.DrivenVehicle(ped)
    active = { entity = veh ~= 0 and veh or ped, speed = nMenu.GetSetting('noclip.speed', 3) }
    nMenu.Notify('NoClip on.')
end

function nMenu.NoclipActive() return active ~= nil end

RegisterCommand('nmenu_noclip', function() nMenu.ToggleNoclip() end, false)
RegisterKeyMapping('nmenu_noclip', 'Toggle nMenu NoClip', 'keyboard', nMenu.Config.noclip_toggle_key)

local function axis(plus, minus)
    return (IsRawKeyDown(plus) and 1.0 or 0.0) - (IsRawKeyDown(minus) and 1.0 or 0.0)
end

nMenu.OnTick(function(ped)
    if not active then return end
    local e = active.entity
    -- The vehicle went away, or the player got out: end it.
    if not DoesEntityExist(e) or (e ~= ped and nMenu.DrivenVehicle(ped) ~= e) or IsEntityDead(ped) then
        release()
        return
    end
    FreezeEntityPosition(e, true)
    SetEntityCollision(e, false, false, false)
    local menuOpen = nMenu.UI.pool:IsAnyMenuOpen()
    if IsRawKeyPressed(VK.SHIFT) and not menuOpen then
        active.speed = active.speed % #SPEEDS + 1
        nMenu.SetSetting('noclip.speed', active.speed)
    end
    local speed = SPEEDS[active.speed]
    nMenu.Text(('NoClip: %s (%.0f m/s)   W/S forward/back   A/D left/right   Q/Z up/down   Shift speed')
        :format(speed[1], speed[2]), 0.5, 0.955, 0.3, true)
    local rot = GetFinalRenderedCamRot(2)
    SetEntityHeading(e, rot.z)
    if menuOpen then return end
    local strafe, forward, up = axis(VK.D, VK.A), axis(VK.W, VK.S), axis(VK.Q, VK.Z)
    if strafe == 0.0 and forward == 0.0 and up == 0.0 then return end
    -- The trainer's step: script camera angles are radians, pitch at X, yaw at Z.
    local sp, cp = math.sin(rot.x), math.cos(rot.x)
    local sy, cy = math.sin(rot.z), math.cos(rot.z)
    local x = strafe * cy - forward * sy * cp
    local y = strafe * sy + forward * cy * cp
    local z = up + forward * sp
    local len = math.max(1.0, math.sqrt(x * x + y * y + z * z))
    local step = speed[2] * math.min(0.1, math.max(0.0, GetFrameTime())) / len
    local pos = GetEntityCoords(e, false)
    local target = vector3(pos.x + x * step, pos.y + y * step, pos.z + z * step)
    if math.abs(target.x) < 50000 and math.abs(target.y) < 50000 and math.abs(target.z) < 10000 then
        SetEntityCoordsNoOffset(e, target, false, true, true, -1.0)
    end
end)

AddEventHandler('nMenu:permissionsChanged', function()
    if active and not nMenu.Allowed('NoClip') then release() end
end)

AddEventHandler('onResourceStop', function(name)
    if name == nMenu.Resource then release() end
end)
