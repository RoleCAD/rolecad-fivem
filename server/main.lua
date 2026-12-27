local URL = GetConvar('rolecad_url', 'https://rolecad.app')
local KEY = GetConvar('rolecad_key', '')
local VERSION = GetResourceMetadata(GetCurrentResourceName(), 'version', 0)

local HEADERS = { ['Content-Type'] = 'application/json', ['Authorization'] = 'Bearer ' .. KEY, ['User-Agent'] = 'rolecad-fivem/' .. VERSION }

--- Sends one request and waits for the answer. Returns nil and the HTTP status when it failed.
function Api(action, body)
    if KEY == '' then return nil, 401 end
    local answer = promise.new()
    PerformHttpRequest(('%s/api/game/%s'):format(URL, action), function(status, text)
        answer:resolve({ status = status, text = text })
    end, 'POST', json.encode(body), HEADERS)
    local result = Citizen.Await(answer)
    if result.status ~= 200 then return nil, result.status end
    local ok, data = pcall(json.decode, result.text or '')
    if not ok or type(data) ~= 'table' then return nil, 0 end
    return data
end

local characters = {} -- source -> character
local sources = {}    -- character id -> source
local onDuty = {}     -- character id -> { callsign, status, department }, as rolecad.app sees it
local positions = {}  -- source -> { x, y, location, changed, sent }

local function notify(source, text, kind) TriggerClientEvent('rolecad:notify', source, text, kind) end

local ERRORS = { unlinked = true, noDepartment = true, offDuty = true, denied = true, code = true, clipsFull = true }
local function notifyError(source, reply)
    notify(source, L(reply and ERRORS[reply.error] and reply.error or 'error'), 'error')
end

--- Tells a player what they are on duty as, and puts them on the radio channel of a new department.
local function show(source, unit, before)
    local department = unit and unit[3]
    if department ~= (before and before[3]) then Radio.tune(source, Config.Radio and department and Config.Radio[department]) end
    TriggerClientEvent('rolecad:unit', source, unit and unit[1], unit and unit[2], department, Radio.channel(source))
end

local function setUnit(id, unit)
    local before, source = onDuty[id], sources[id]
    onDuty[id] = unit
    if not source or (not unit and not before) then return end
    if unit and before and unit[1] == before[1] and unit[2] == before[2] and unit[3] == before[3] then return end
    show(source, unit, before)
end

--- Forgets a character after a disconnect or a switch, and ends the shift.
local function forget(source)
    local character = characters[source]
    characters[source], positions[source] = nil, nil
    if not character then return end
    if onDuty[character.id] then
        onDuty[character.id] = nil
        CreateThread(function() Api('leave', { id = character.id }) end)
    end
    if sources[character.id] == source then sources[character.id] = nil end
end

--- Reads the character again. A new job takes effect on rolecad.app at once.
local function refresh(source)
    local before, now = characters[source], Framework.character(source)
    if before and (not now or now.id ~= before.id) then
        if onDuty[before.id] then show(source, nil, onDuty[before.id]) end
        forget(source)
        TriggerClientEvent('rolecad:reset', source)
    end
    if not now then return end
    local sameJob = before and before.id == now.id and before.job == now.job and before.grade == now.grade
    characters[source], sources[now.id] = now, source
    local unit = onDuty[now.id]
    if unit and (not before or before.id ~= now.id) then show(source, unit) end
    if before and before.id == now.id and not sameJob then
        TriggerClientEvent('rolecad:reset', source)
        CreateThread(function() Api('job', { player = now }) end)
    end
    return now
end

---------------------------------------------------------------------------------------------------
-- Connection
---------------------------------------------------------------------------------------------------

local function complain(status)
    print(status == 401 and '^1[rolecad] ' .. L('badKey') .. '^0' or '^3[rolecad] ' .. L('offline', status) .. '^0')
end

CreateThread(function()
    if KEY == '' then print('^1[rolecad] ' .. L('noKey') .. '^0') return end
    Framework.detect()
    local cursor, failures, greeted = nil, 0, false
    while true do
        local units, now = {}, GetGameTimer()
        for id in pairs(onDuty) do
            local source = sources[id]
            local p = source and positions[source]
            -- Someone who stands still reports once a minute, so the shift does not end.
            if p and (p.changed or now - p.sent > 60000) then
                units[#units + 1] = { id = id, x = p.x, y = p.y, location = p.location }
                p.changed, p.sent = false, now
            end
        end
        local reply, status = Api('heartbeat', { sync = SyncReport, version = VERSION, framework = FASTERMP and 'fastermp' or Framework.name, players = GetNumPlayerIndices(), since = cursor, units = units })
        if reply then
            cursor, failures = reply.cursor, 0
            if GlobalState['rolecad:locale'] ~= reply.locale then GlobalState['rolecad:locale'] = reply.locale end
            if not greeted then
                greeted = true
                print('^2[rolecad] ' .. L('connected') .. '^0')
                if reply.latest and reply.latest ~= VERSION then print('^3[rolecad] ' .. L('update', reply.latest) .. '^0') end
            end
            for id in pairs(onDuty) do if not reply.units[id] then setUnit(id, nil) end end
            for id, unit in pairs(reply.units) do setUnit(id, unit) end
            for _, event in ipairs(reply.events) do
                local to = event.to
                event.to = nil
                for _, id in ipairs(to) do if sources[id] then TriggerClientEvent('rolecad:event', sources[id], event) end end
            end
            Wait(next(onDuty) and 3000 or 8000)
        else
            failures = failures + 1
            if failures == 1 or failures % 20 == 0 then complain(status) end
            Wait(math.min(60000, 3000 * failures * failures))
        end
    end
end)

-- Players whose game has loaded this resource. Before that it would miss its duty and its radio channel.
local ready = {}

-- Notices new characters, job changes and logouts, one player at a time.
CreateThread(function()
    if KEY == '' then return end
    while true do
        for _, player in ipairs(GetPlayers()) do
            if ready[tonumber(player)] then refresh(tonumber(player)) end
            Wait(100)
        end
        Wait(2000)
    end
end)

AddEventHandler('playerDropped', function() ready[source] = nil Radio.forget(source) forget(source) end)

---------------------------------------------------------------------------------------------------
-- Requests by players
---------------------------------------------------------------------------------------------------

local lastRequest, lastCall = {}, {}

--- Everything below comes from a client: check the types, and let nobody flood the server.
local function on(name, wait, handler)
    RegisterNetEvent('rolecad:' .. name, function(...)
        local source, now = source, GetGameTimer()
        local key = source .. name
        if now - (lastRequest[key] or -wait) < wait then return end
        lastRequest[key] = now
        handler(source, ...)
    end)
end
AddEventHandler('playerDropped', function()
    local prefix = source .. ''
    lastCall[source] = nil
    for key in pairs(lastRequest) do if key:match('^%d+') == prefix then lastRequest[key] = nil end end
end)

local function text(value, max) return type(value) == 'string' and value:sub(1, max) or '' end
local function number(value) return type(value) == 'number' and value == value and math.abs(value) < 20000 and value or nil end
local function place(at)
    if type(at) ~= 'table' then return nil, nil, '' end
    return number(at.x), number(at.y), text(at.location, 80)
end

on('ready', 1000, function(source) ready[source] = true refresh(source) end)

on('position', 1000, function(source, at)
    local x, y, location = place(at)
    if not x or not y then return end
    local before = positions[source]
    positions[source] = { x = x, y = y, location = location, changed = true, sent = before and before.sent or 0 }
end)

local function openTablet(source)
    local character = refresh(source)
    if not character then return notify(source, L('unlinked'), 'error') end
    local reply = Api('tablet', { player = character })
    if not reply or not reply.url then
        TriggerClientEvent('rolecad:reset', source)
        return notifyError(source, reply)
    end
    TriggerClientEvent('rolecad:open', source, reply.url)
end
on('tablet', 1500, openTablet)

on('duty', 1500, function(source)
    local character = refresh(source)
    if not character then return notify(source, L('unlinked'), 'error') end
    local reply = Api('duty', { player = character, on = onDuty[character.id] == nil })
    if not reply or reply.error then return notifyError(source, reply) end
    setUnit(character.id, reply.on and { reply.callsign, reply.status, reply.department } or nil)
    notify(source, reply.on and L('onDuty', reply.callsign) or L('ended'))
end)

on('status', 700, function(source, status)
    local character = characters[source]
    if not character or not onDuty[character.id] then return notify(source, L('offDuty'), 'error') end
    if type(status) ~= 'string' or not Locales.en.status[status] then return end
    local reply = Api('status', { id = character.id, status = status })
    if not reply or reply.error then return notifyError(source, reply) end
    -- The shift may have ended while rolecad.app was answering.
    local unit = onDuty[character.id]
    if unit then setUnit(character.id, { unit[1], status, unit[3] }) end
end)

on('panic', 3000, function(source, at)
    local character = characters[source]
    if not character or not onDuty[character.id] then return notify(source, L('offDuty'), 'error') end
    local x, y, location = place(at)
    local reply = Api('panic', { id = character.id, x = x, y = y, location = location })
    if not reply or reply.error then return notifyError(source, reply) end
    notify(source, L('panicSent'))
end)

on('radio', 700, function(source, channel)
    local unit = characters[source] and onDuty[characters[source].id]
    if not unit then return notify(source, L('offDuty'), 'error') end
    if not Radio.backend() then return notify(source, L('noVoice'), 'error') end
    if channel == nil then channel = Config.Radio[unit[3]] or 0 end
    if not number(channel) or not Radio.allowed(channel, unit[3]) then return notify(source, L('radioLocked'), 'error') end
    Radio.tune(source, channel)
    TriggerClientEvent('rolecad:unit', source, unit[1], unit[2], unit[3], Radio.channel(source))
end)

on('clip', 1500, function(source)
    local character = characters[source]
    local reply = character and Api('clip', { id = character.id })
    if not reply or not reply.url then notifyError(source, reply) end
    TriggerClientEvent('rolecad:clip', source, reply and reply.url)
end)

-- Automatic scans share a per-server budget so dispatch and heartbeats keep working.
local nextScan = 0
on('anpr', 5000, function(source, plate)
    local character = characters[source]
    local duty = character and onDuty[character.id]
    if not Config.Anpr or not duty or duty[3] ~= 'police' or type(plate) ~= 'string' or not plate:match('%w') then return end
    local now = GetGameTimer()
    if now < nextScan then return end
    nextScan = now + 300
    local reply = Api('plate', { id = character.id, plate = text(plate, 16) })
    if not reply or reply.error or not characters[source] or characters[source].id ~= character.id or not onDuty[character.id] or onDuty[character.id][3] ~= 'police' then return end
    if reply.status == 'stolen' or #(reply.alerts or {}) > 0 then
        TriggerClientEvent('rolecad:plate', source, reply, '', true)
    end
end)

on('plate', 1000, function(source, plate, model)
    local character = characters[source] or refresh(source)
    if not character then return notify(source, L('unlinked'), 'error') end
    local reply = Api('plate', { id = character.id, plate = text(plate, 16) })
    if not reply or reply.error then return notifyError(source, reply) end
    TriggerClientEvent('rolecad:plate', source, reply, text(model, 60))
end)

on('link', 1500, function(source, code)
    local character = refresh(source)
    if not character then return end
    local reply = Api('link', { id = character.id, code = text(code, 12) })
    if not reply or reply.error then return notifyError(source, reply) end
    TriggerClientEvent('rolecad:reset', source)
    notify(source, L('linked'))
end)

on('call', 1000, function(source, message, info, at)
    message = text(message, 1000)
    if message == '' then return end
    local left = Config.CallCooldown - (GetGameTimer() - (lastCall[source] or -Config.CallCooldown * 1000)) / 1000
    if left > 0 then return notify(source, L('callWait', math.ceil(left)), 'error') end
    lastCall[source] = GetGameTimer()
    local character = characters[source] or refresh(source)
    local x, y, location = place(at)
    local reply = Api('call', {
        title = message, body = #message > 110 and message or '', caller = character and character.name or GetPlayerName(source), phone = character and character.phone or '',
        x = x, y = y, location = location, priority = info == true and 3 or 1, targets = info == true and Config.InfoTargets or Config.EmergencyTargets,
    })
    if not reply then
        lastCall[source] = nil
        return notifyError(source)
    end
    notify(source, L('callSent'))
end)

---------------------------------------------------------------------------------------------------
-- For other scripts
---------------------------------------------------------------------------------------------------

--- exports.rolecad:CreateCall({ title = 'Store robbery', coords = vector3(24.5, -1346.2, 29.5), location = 'Innocence Blvd', priority = 1, targets = { 'police' } })
exports('CreateCall', function(call)
    if type(call) ~= 'table' or type(call.title) ~= 'string' then error('CreateCall needs a table with a title') end
    CreateThread(function()
        Api('call', {
            title = call.title, body = call.body, x = call.coords and call.coords.x or call.x, y = call.coords and call.coords.y or call.y, location = call.location,
            priority = call.priority, targets = call.targets, caller = call.caller, phone = call.phone, plate = call.plate,
        })
    end)
end)

--- Callsign, status, department and radio channel of a player, or nil when off duty.
exports('GetUnit', function(source)
    local unit = characters[source] and onDuty[characters[source].id]
    return unit and { callsign = unit[1], status = unit[2], department = unit[3], channel = Radio.channel(source) } or nil
end)

exports('OpenTablet', function(source) CreateThread(function() openTablet(source) end) end)
