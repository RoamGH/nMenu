-- nMenu server: Voice Chat channels (vMenu's channel list). Each client turns its channel's member list into a voice
-- target (client/menus/voice.lua); the server keeps who is in which channel.

local CHANNELS = { ['Channel 1'] = true, ['Channel 2'] = true, ['Channel 3'] = true, ['Channel 4'] = true,
    ['Staff Channel'] = true }

local channelOf = {}

local function members(name)
    local out = {}
    for id, c in pairs(channelOf) do if c == name then out[#out + 1] = id end end
    return out
end

local function send(name)
    local list = members(name)
    for _, id in ipairs(list) do TriggerClientEvent('nMenu:voiceMembers', id, name, list) end
end

local function leave(src)
    local old = channelOf[src]
    channelOf[src] = nil
    if old then send(old) end
end

RegisterNetEvent('nMenu:voiceChannel', function(name)
    local src = tonumber(source)
    if name ~= nil and not CHANNELS[name] then return end
    if not nMenu.Require(src, 'VoiceChat.Menu') then return end
    if name == 'Staff Channel' and not nMenu.Require(src, 'VoiceChat.StaffChannel') then return end
    leave(src)
    if name then
        channelOf[src] = name
        send(name)
    else
        TriggerClientEvent('nMenu:voiceMembers', src, nil, {})
    end
end)

AddEventHandler('playerDropped', function() leave(tonumber(source)) end)
