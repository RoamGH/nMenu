-- Voice Chat Settings (vMenu's VoiceChat menu) on Roam's Mumble natives.
--
-- - Enable Voice Chat: MumbleSetActive.
-- - Show Current Speaker: the names of players in range who are talking.
-- - Proximity: with roam-voice running, its own ranges (it owns the talking range); without it, vMenu's list through
--   MumbleSetTalkerProximity.
-- - Channels: vMenu's channel list. roam-voice owns each player's Mumble channel, so an nMenu channel is a voice
--   target holding its members (the server keeps the member lists): while in one, your voice goes to its members at
--   full volume instead of to the people near you. The Staff Channel needs nMenu.VoiceChat.StaffChannel.

local UI = nMenu.UI
local S = function(key, default) return nMenu.GetSetting(key, default) end

local TARGET = 28
local RANGES = { { '5 m', 5.0 }, { '10 m', 10.0 }, { '15 m', 15.0 }, { '20 m', 20.0 }, { '100 m', 100.0 }, { '300 m', 300.0 },
    { '1 km', 1000.0 } }
local CHANNELS = { 'Proximity (Default)', 'Channel 1', 'Channel 2', 'Channel 3', 'Channel 4', 'Staff Channel' }

local function roamVoice() return GetResourceState('roam-voice') == 'started' end

local channel = { name = nil, members = 0 }

RegisterNetEvent('nMenu:voiceMembers', function(name, list)
    MumbleClearVoiceTargetPlayers(TARGET)
    channel.name, channel.members = name, 0
    if not name then
        MumbleSetVoiceTarget(0)
        return
    end
    local me = nMenu.ServerId()
    for _, id in ipairs(list or {}) do
        if id ~= me then
            MumbleAddVoiceTargetPlayerByServerId(TARGET, id)
            channel.members = channel.members + 1
        end
    end
    MumbleSetVoiceTarget(TARGET)
end)

-- Show current speaker.
nMenu.OnTick(function()
    if not (nMenu.Allowed('VoiceChat.ShowSpeaker') and S('voice.showspeaker', false)) then return end
    local names = {}
    for _, player in ipairs(GetActivePlayers()) do
        if MumbleIsPlayerTalking(player) then names[#names + 1] = GetPlayerName(player) end
    end
    if #names > 0 then nMenu.Text('Talking: ' .. table.concat(names, ', '), 0.5, 0.06, 0.32, true) end
end)

-- vMenu's default range override, for servers without roam-voice.
AddEventHandler('nMenu:spawned', function()
    local range = nMenu.Config.override_voicechat_default_range
    if range and range > 0 and not roamVoice() then MumbleSetTalkerProximity(range + 0.0) end
end)

nMenu.AddModule('main', 100, function(main)
    if not nMenu.Allowed('VoiceChat.Menu') then return end
    UI.Sub(main, 'Voice Chat Settings', 'Change Voice Chat options here.', function(menu)
        if nMenu.Allowed('VoiceChat.Enable') then
            UI.Check(menu, 'Enable Voice Chat', 'Enable or disable voice chat.', MumbleIsActive(), function(on) MumbleSetActive(on) end)
        end
        if nMenu.Allowed('VoiceChat.ShowSpeaker') then
            UI.SettingCheck(menu, 'Show Current Speaker', 'Shows who is currently talking.', 'voice.showspeaker', false)
        end
        if roamVoice() then
            local ok, index = pcall(function() return exports['roam-voice']:getProximity() end)
            UI.List(menu, 'Voice Chat Proximity', { 'Whisper', 'Normal', 'Shout' }, ok and index or 2,
                'How far you can be heard (roam-voice\'s ranges).', function(i)
                    pcall(function() exports['roam-voice']:setProximity(i) end)
                end)
        else
            local labels = {}
            for i, r in ipairs(RANGES) do labels[i] = r[1] end
            UI.List(menu, 'Voice Chat Proximity', labels, S('voice.range', 4), 'How far you can be heard.', function(i)
                nMenu.SetSetting('voice.range', i)
                MumbleSetTalkerProximity(RANGES[i][2])
            end)
        end
        local list, at = {}, 1
        for _, c in ipairs(CHANNELS) do
            if c ~= 'Staff Channel' or nMenu.Allowed('VoiceChat.StaffChannel') then
                list[#list + 1] = c
                if c == channel.name then at = #list end
            end
        end
        UI.List(menu, 'Voice Chat Channel', list, at, 'Talk to everyone in a channel instead of the people near you. Press Enter.',
            nil, function(i)
                local name = list[i]
                TriggerServerEvent('nMenu:voiceChannel', i == 1 and nil or name)
                nMenu.Notify(i == 1 and 'Back to proximity voice chat.' or ('Joined %s.'):format(name))
            end)
    end)
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= nMenu.Resource then return end
    if channel.name then
        MumbleClearVoiceTargetPlayers(TARGET)
        MumbleSetVoiceTarget(0)
    end
end)
