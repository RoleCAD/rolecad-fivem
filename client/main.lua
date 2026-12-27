local unit            -- { callsign, status, department, channel } while on duty
local tabletOpen = false
local loadedAt        -- the tablet page stays in memory between two looks
local prop
local lastPosition

local function ui(type, data)
    data = data or {}
    data.type = type
    SendNUIMessage(data)
end

local function notify(text, kind) ui('note', { title = text, kind = kind }) end
RegisterNetEvent('rolecad:notify', notify)

local function here()
    local at = GetEntityCoords(PlayerPedId())
    local street, crossing = GetStreetNameAtCoord(at.x, at.y, at.z)
    local name = GetStreetNameFromHashKey(street)
    if crossing ~= 0 then name = name .. ' / ' .. GetStreetNameFromHashKey(crossing) end
    return { x = at.x, y = at.y, location = name }
end

---------------------------------------------------------------------------------------------------
-- Tablet
---------------------------------------------------------------------------------------------------

local ANIMATION <const> = 'amb@code_human_in_bus_passenger_idles@female@tablet@base'
local TABLET <const> = `prop_cs_tablet`

local function hold()
    -- FasterMP has neither this animation nor a way to make the prop.
    if FASTERMP or not Config.TabletAnimation or IsPedInAnyVehicle(PlayerPedId(), false) then return end
    RequestAnimDict(ANIMATION)
    RequestModel(TABLET)
    local deadline = GetGameTimer() + 2000
    while not (HasAnimDictLoaded(ANIMATION) and HasModelLoaded(TABLET)) do
        if GetGameTimer() > deadline then return end
        Wait(20)
    end
    if not tabletOpen or prop then return end
    local ped = PlayerPedId()
    prop = CreateObject(TABLET, 0.0, 0.0, 0.0, true, true, false)
    AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, 60309), 0.03, 0.002, 0.0, 10.0, 160.0, 0.0, true, false, false, false, 2, true)
    SetModelAsNoLongerNeeded(TABLET)
    TaskPlayAnim(ped, ANIMATION, 'base', 3.0, 3.0, -1, 49, 0.0, false, false, false)
end

local function putAway()
    if not prop then return end
    StopAnimTask(PlayerPedId(), ANIMATION, 'base', 3.0)
    DeleteEntity(prop)
    prop = nil
end

local function closeTablet()
    if not tabletOpen then return end
    tabletOpen = false
    SetNuiFocus(false, false)
    ui('close')
    putAway()
    -- The Escape that closed the tablet must not open the pause menu as well.
    CreateThread(function()
        local blockedUntil = GetGameTimer() + 300
        while GetGameTimer() < blockedUntil do
            DisableControlAction(0, 200, true)
            Wait(0)
        end
    end)
end

--- FasterMP shows a website only after the player allowed it. After a yes it loads the page again, and the next key press opens the tablet.
local function allowed()
    if not FASTERMP then return true end
    local asked, why = RequestNuiNetwork()
    if not asked and why ~= 'allowed already' then notify(L('tabletBlocked', why), 'error') end
    return why == 'allowed already'
end

local function openTablet(url)
    if tabletOpen or not allowed() then return end
    tabletOpen = true
    if url then loadedAt = GetGameTimer() end
    ui('open', { url = url, loading = L('loading'), closeLabel = L('close') })
    SetNuiFocus(true, true)
    CreateThread(hold)
    CreateThread(function()
        while tabletOpen do
            if IsEntityDead(PlayerPedId()) then closeTablet() end
            Wait(300)
        end
    end)
end
RegisterNetEvent('rolecad:open', openTablet)

local HOUR <const> = 3600000
local function requestTablet()
    if tabletOpen or IsPauseMenuActive() or IsNuiFocused() or IsEntityDead(PlayerPedId()) then return end
    -- The session on the tablet lasts 12 hours.
    if loadedAt and GetGameTimer() - loadedAt < 11 * HOUR then return openTablet() end
    TriggerServerEvent('rolecad:tablet')
end

--- Another character, another job: the next look at the tablet starts fresh.
RegisterNetEvent('rolecad:reset', function()
    loadedAt = nil
    closeTablet()
    ui('unload')
end)

RegisterNUICallback('close', function(_, done) closeTablet() done({}) end)
-- The page freed its memory after a while.
RegisterNUICallback('unloaded', function(_, done) loadedAt = nil done({}) end)
RegisterNUICallback('waypoint', function(data, done)
    local x, y = tonumber(data.x), tonumber(data.y)
    if x and y then
        SetNewWaypoint(x + 0.0, y + 0.0)
        closeTablet()
    end
    done({})
end)

---------------------------------------------------------------------------------------------------
-- Duty and calls
---------------------------------------------------------------------------------------------------

local function showUnit()
    ui('unit', Config.ShowUnitCard and unit and { callsign = unit.callsign, status = unit.status, label = L('status')[unit.status], radio = unit.channel and L('channel', unit.channel) } or {})
end

-- The page is the last part to load. FasterMP can load it again later, without the tablet and the card it had.
RegisterNUICallback('ready', function(_, done)
    loadedAt = nil
    if unit then showUnit() end
    TriggerServerEvent('rolecad:ready')
    done({})
end)

RegisterNetEvent('rolecad:unit', function(callsign, status, department, channel)
    if callsign and not unit then lastPosition = nil end
    unit = callsign and { callsign = callsign, status = status, department = department, channel = channel } or nil
    if not unit then ui('bodycam') end
    showUnit()
end)

CreateThread(function()
    while true do
        Wait(unit and 2500 or 1000)
        if unit then
            local at = GetEntityCoords(PlayerPedId())
            if not lastPosition or #(at - lastPosition) > 5.0 then
                lastPosition = at
                TriggerServerEvent('rolecad:position', here())
            end
        end
    end
end)

local BLIPS = { call = { sprite = 161, colour = 5, seconds = 90 }, panic = { sprite = 161, colour = 1, seconds = 120 }, assigned = { sprite = 161, colour = 3, seconds = 180 } }

local function mark(event)
    local look = BLIPS[event.type]
    if not look or not event.x or not event.y then return end
    local blip = AddBlipForCoord(event.x + 0.0, event.y + 0.0, 0.0)
    SetBlipSprite(blip, look.sprite)
    SetBlipColour(blip, look.colour)
    SetBlipFlashes(blip, event.type == 'panic')
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(('#%s %s'):format(event.number, event.title))
    EndTextCommandSetBlipName(blip)
    SetTimeout(look.seconds * 1000, function() RemoveBlip(blip) end)
end

RegisterNetEvent('rolecad:saltychat', function(channel) exports.saltychat:SetRadioChannel(channel, true) end)

RegisterNetEvent('rolecad:event', function(event)
    local heading = ({ call = 'newCall', assigned = 'yourCall', panic = 'panic' })[event.type]
    if not heading then return end
    ui('note', { kind = event.type, heading = ('%s #%s'):format(L(heading), event.number), title = event.title, text = event.location })
    mark(event)
    if event.type == 'panic' then
        PlaySoundFrontend(-1, 'TIMER_STOP', 'HUD_MINI_GAME_SOUNDSET', true)
    else
        PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    end
    if event.type == 'assigned' and event.x and event.y then SetNewWaypoint(event.x + 0.0, event.y + 0.0) end
end)

RegisterNetEvent('rolecad:plate', function(result, model, automatic)
    if automatic then PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true) end
    if not result.found and #result.alerts == 0 then return notify(L('plateUnknown', result.plate), 'warning') end
    local lines = {}
    if result.owner then lines[#lines + 1] = L('plateOwner', result.owner) end
    if result.status then lines[#lines + 1] = L('vehicle')[result.status] or result.status end
    for _, alert in ipairs(result.alerts) do lines[#lines + 1] = alert end
    local bad = #result.alerts > 0 or (result.status and result.status ~= 'valid')
    ui('note', { kind = bad and 'panic' or 'plate', heading = result.plate, title = result.model or model, text = table.concat(lines, '\n') })
end)

---------------------------------------------------------------------------------------------------
-- Bodycam
---------------------------------------------------------------------------------------------------

local recording = false

local function hasBodycam()
    for _, department in ipairs(Config.BodycamDepartments) do if unit.department == department then return true end end
end

local function toggleBodycam()
    if recording then return ui('bodycam') end
    if not unit then return notify(L('offDuty'), 'error') end
    if not hasBodycam() then return notify(L('noBodycam'), 'error') end
    ui('bodycam', { on = true, seconds = math.min(60, Config.BodycamSeconds), callsign = unit.callsign })
end

RegisterNUICallback('bodycam', function(data, done)
    recording = data.state == 'on'
    if data.state == 'failed' then notify(L('bodycamFailed'), 'error')
    elseif data.state == 'busy' then notify(L('bodycamBusy'), 'warning')
    else PlaySoundFrontend(-1, recording and 'Start_Squelch' or 'End_Squelch', 'CB_RADIO_SFX', true) end
    done({})
end)
-- A clip is ready: rolecad.app gives out an address for it, and the page uploads it there by itself.
RegisterNUICallback('clip', function(_, done) TriggerServerEvent('rolecad:clip') done({}) end)
RegisterNetEvent('rolecad:clip', function(url) ui('upload', { url = url }) end)
RegisterNUICallback('clipDone', function(data, done)
    notify(L(data.ok and 'clipSaved' or 'clipFailed'), not data.ok and 'error' or nil)
    done({})
end)

---------------------------------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------------------------------

local function nearestVehicle()
    local ped = PlayerPedId()
    local own, at = GetVehiclePedIsIn(ped, false), GetEntityCoords(ped)
    -- In a car the one ahead counts, on foot the closest one.
    local from, best, distance = own ~= 0 and GetOffsetFromEntityInWorldCoords(own, 0.0, 8.0, 0.0) or at, nil, 10.0
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local away = #(GetEntityCoords(vehicle) - from)
        if vehicle ~= own and away < distance then best, distance = vehicle, away end
    end
    return best
end

if Config.Anpr then
    local models = {}
    for _, name in ipairs(Config.Anpr) do models[joaat(name)] = true end
    CreateThread(function()
        local last, scannedAt
        while true do
            Wait(2500)
            if unit and unit.department == 'police' then
                local ped = PlayerPedId()
                local car = GetVehiclePedIsIn(ped, false)
                if car ~= 0 and models[GetEntityModel(car)] and GetPedInVehicleSeat(car, -1) == ped then
                    local target = nearestVehicle()
                    if target and HasEntityClearLosToEntity(car, target, 17) then
                        local pos = GetEntityCoords(target)
                        local offset = GetOffsetFromEntityGivenWorldCoords(car, pos.x, pos.y, pos.z)
                        local plate, now = GetVehicleNumberPlateText(target), GetGameTimer()
                        if offset.y > 0 and math.abs(offset.x) < 4 and plate and (plate ~= last or now - scannedAt >= 60000) then
                            TriggerServerEvent('rolecad:anpr', plate)
                            last, scannedAt = plate, now
                            Wait(3000)
                        end
                    end
                end
            end
        end
    end)
end

local function command(key, handler, help)
    local name = Config.Commands[key]
    if not name then return end
    RegisterCommand(name, function(_, args) handler(table.concat(args, ' '), name) end, false)
    if help then CreateThread(function() Wait(5000) TriggerEvent('chat:addSuggestion', '/' .. name, L(help, name)) end) end
end

local function call(info)
    return function(message, name)
        if message == '' then return notify(L('callEmpty', name), 'warning') end
        TriggerServerEvent('rolecad:call', message, info, here())
    end
end

command('tablet', requestTablet)
command('emergency', call(false), 'callEmpty')
command('info', call(true), 'callEmpty')
command('duty', function() TriggerServerEvent('rolecad:duty') end)
command('panic', function() TriggerServerEvent('rolecad:panic', here()) end)
if Config.Radio then
    command('radio', function(channel, name)
        if channel ~= '' and not tonumber(channel) then return notify(L('radioUsage', name, Config.RadioChannels), 'warning') end
        TriggerServerEvent('rolecad:radio', tonumber(channel))
    end)
end
-- FasterMP does not give the picture of the game to a page.
local bodycam = Config.Commands.bodycam and not FASTERMP
if bodycam then command('bodycam', toggleBodycam) end
command('link', function(code) TriggerServerEvent('rolecad:link', code) end)
command('status', function(status, name)
    if not Locales.en.status[status] then return notify(L('statusUsage', name), 'warning') end
    TriggerServerEvent('rolecad:status', status)
end, 'statusUsage')
command('plate', function(plate, name)
    if plate ~= '' then return TriggerServerEvent('rolecad:plate', plate) end
    local vehicle = nearestVehicle()
    if not vehicle then return notify(L('noVehicle', name), 'warning') end
    local model = GetLabelText(GetDisplayNameFromVehicleModel(GetEntityModel(vehicle)))
    TriggerServerEvent('rolecad:plate', GetVehicleNumberPlateText(vehicle), model ~= 'NULL' and model or nil)
end)

RegisterCommand('rolecad_tablet', requestTablet, false)
RegisterKeyMapping('rolecad_tablet', 'RoleCAD tablet', 'keyboard', FASTERMP and Config.TabletKeyFasterMP or Config.TabletKey)
if bodycam then
    RegisterCommand('rolecad_bodycam', toggleBodycam, false)
    RegisterKeyMapping('rolecad_bodycam', 'RoleCAD bodycam', 'keyboard', Config.BodycamKey)
end

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if tabletOpen then SetNuiFocus(false, false) end
    putAway()
end)
