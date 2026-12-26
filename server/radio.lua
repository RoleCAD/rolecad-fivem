-- Puts units on the radio channel of their department, through the voice script the server runs already.

Radio = {}

local BACKENDS = {
    {
        resource = 'pma-voice',
        join = function(source, channel) exports['pma-voice']:setPlayerRadio(source, channel) end,
        leave = function(source, channel)
            -- Another radio script may have moved the player on since.
            if Player(source).state.radioChannel == channel then exports['pma-voice']:setPlayerRadio(source, 0) end
        end,
    },
    {
        resource = 'saltychat',
        -- The server export does nothing while a player has a main channel, for example from a radio item. The one on the
        -- client replaces it, as pma-voice does.
        join = function(source, channel) TriggerClientEvent('rolecad:saltychat', source, tostring(channel)) end,
        leave = function(source, channel) exports.saltychat:RemovePlayerRadioChannel(source, tostring(channel)) end,
    },
}

local tuned = {} -- source -> the channel this script put the player on

function Radio.backend()
    if not Config.Radio then return end
    for _, backend in ipairs(BACKENDS) do
        if GetResourceState(backend.resource) == 'started' then return backend end
    end
end

--- Moves a player to a channel. 0 or nil takes them off the radio, but only off a channel this script chose.
function Radio.tune(source, channel)
    local backend, before = Radio.backend(), tuned[source]
    channel = channel and channel > 0 and math.floor(channel) or nil
    tuned[source] = nil
    if not backend then return end
    local ok, problem = pcall(function()
        if before and before ~= channel then backend.leave(source, before) end
        if channel then backend.join(source, channel) end
    end)
    if not ok then return print(('^3[rolecad] %s: %s^0'):format(backend.resource, problem)) end
    tuned[source] = channel
end

function Radio.channel(source) return tuned[source] end
--- The voice script cleans up by itself when somebody leaves the server.
function Radio.forget(source) tuned[source] = nil end

--- Every channel is open to every unit, except the main channels of the other departments.
function Radio.allowed(channel, department)
    if channel ~= math.floor(channel) or channel < 0 or channel > Config.RadioChannels then return false end
    for owner, own in pairs(Config.Radio) do
        if own == channel and channel ~= Config.Radio[department] then return false end
    end
    return true
end
