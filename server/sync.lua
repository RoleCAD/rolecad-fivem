-- Copies characters, vehicles and licences to rolecad.app. Only SELECT, in small pages, and only
-- what changed since the last round.

local PAGE = 250
local full = false -- the limit of rolecad.app was reported
local sent = { citizens = {}, vehicles = {} } -- id -> what was sent last

local function query(sql, params)
    local answer = promise.new()
    exports.oxmysql:query(sql, params or {}, function(rows) answer:resolve(rows or false) end)
    -- A failing query never calls back.
    SetTimeout(20000, function() answer:resolve(false) end)
    return Citizen.Await(answer) or nil
end

local function columns(name)
    local found = {}
    for _, row in ipairs(query('SELECT COLUMN_NAME AS name FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?', { name }) or {}) do found[row.name] = true end
    return next(found) and found or nil
end

local function decode(value)
    if type(value) ~= 'string' or value == '' then return type(value) == 'table' and value or {} end
    local ok, data = pcall(json.decode, value)
    return ok and type(data) == 'table' and data or {}
end

--- 24/12/1990 and 24.12.1990 become 1990-12-24. Month first only where it cannot be a day.
local function date(value)
    local a, b, year = tostring(value or ''):match('^(%d%d?)[/.-](%d%d?)[/.-](%d%d%d%d)$')
    if not a then return tostring(value or ''):sub(1, 10) end
    local day, month = tonumber(a), tonumber(b)
    if month > 12 then day, month = month, day end
    return ('%s-%02d-%02d'):format(year, month, day)
end

local GENDER = { ['0'] = 'm', ['1'] = 'f', m = 'm', f = 'f', male = 'm', female = 'f' }
local function gender(value) return GENDER[tostring(value or ''):lower()] or '' end

local function changed(list, id, row)
    local state = json.encode(row)
    if sent[list][id] == state then return false end
    sent[list][id] = state
    return true
end

local function push(list, rows)
    local size = list == 'citizens' and 100 or PAGE
    for first = 1, #rows, size do
        local reply, status = Api('sync', { [list] = { table.unpack(rows, first, math.min(first + size - 1, #rows)) } })
        if not reply then
            for _, row in ipairs(rows) do sent[list][row.id or row.plate] = nil end -- next round again
            error(L('syncFailed', list, status), 0)
        end
        if reply.full then
            if not full then print('^3[rolecad] ' .. L('syncFull') .. '^0') end
            full = true
            for _, row in ipairs(rows) do sent[list][row.id or row.plate] = nil end
        end
        Wait(250)
    end
end

--- Walks a table by its text key. `map` turns a row into what rolecad.app stores.
local function walk(list, sql, key, map)
    local last, total = '', 0
    while true do
        local rows = query(sql, { last, PAGE })
        if not rows then error('Database query failed: ' .. list, 0) end
        if #rows == 0 then return total end
        local batch = {}
        for _, row in ipairs(rows) do
            local item = map(row)
            if item and changed(list, item.id or item.plate, item) then batch[#batch + 1] = item end
        end
        push(list, batch)
        total, last = total + #rows, rows[#rows][key]
        Wait(50)
    end
end

local function syncQb()
    local people = walk('citizens', 'SELECT citizenid, charinfo, job, metadata FROM players WHERE citizenid > ? ORDER BY citizenid LIMIT ?', 'citizenid', function(row)
        local info, job, licences = decode(row.charinfo), decode(row.job), decode(row.metadata).licences or {}
        return {
            id = row.citizenid, firstName = info.firstname or '', lastName = info.lastname or '', birthDate = date(info.birthdate), gender = gender(info.gender),
            phone = tostring(info.phone or ''), job = job.label or job.name or '', nationality = info.nationality or '',
            licenses = { driver = licences.driver == true, weapon = licences.weapon == true },
        }
    end)
    local names = {}
    local ok, list = pcall(function() return Framework.name == 'qbox' and exports.qbx_core:GetVehiclesByName() or Framework.core().Shared.Vehicles end)
    for model, v in pairs(ok and list or {}) do names[model] = ('%s %s'):format(v.brand or '', v.name or model):match('^%s*(.-)%s*$') end
    local cars = walk('vehicles', 'SELECT plate, vehicle, citizenid FROM player_vehicles WHERE plate > ? ORDER BY plate LIMIT ?', 'plate', function(row)
        return { plate = row.plate, model = names[row.vehicle] or row.vehicle or '', owner = row.citizenid or '' }
    end)
    return people, cars
end

local ESX_LICENSES = { drive = 'driver', drive_bike = 'motorcycle', drive_truck = 'truck', weapon = 'weapon', hunting = 'hunting', pilot = 'pilot', aircraft = 'pilot', boat = 'boat' }

local function syncEsx()
    local has = columns('users') or {}
    local function pick(name, ...)
        for _, column in ipairs({ ... }) do if has[column] then return ('u.`%s` AS %s'):format(column, name) end end
        return ("'' AS %s"):format(name)
    end
    local labels, licenses = {}, {}
    for _, row in ipairs(query('SELECT name, label FROM jobs') or {}) do labels[row.name] = row.label end
    if columns('user_licenses') then
        for _, row in ipairs(query('SELECT owner, type FROM user_licenses') or {}) do
            local kind = ESX_LICENSES[row.type]
            if kind then licenses[row.owner] = licenses[row.owner] or {}; licenses[row.owner][kind] = true end
        end
    end
    local people = walk('citizens', ('SELECT u.identifier, %s, %s, %s, %s, %s, %s, %s FROM users u WHERE u.identifier > ? ORDER BY u.identifier LIMIT ?'):format(
        pick('firstname', 'firstname'), pick('lastname', 'lastname'), pick('birth', 'dateofbirth'), pick('sex', 'sex'), pick('phone', 'phone_number', 'phone'), pick('job', 'job'), pick('nationality', 'nationality')
    ), 'identifier', function(row)
        return {
            id = row.identifier, firstName = row.firstname or '', lastName = row.lastname or '', birthDate = date(row.birth), gender = gender(row.sex),
            phone = tostring(row.phone or ''), job = labels[row.job] or row.job or '', nationality = row.nationality or '', licenses = licenses[row.identifier] or {},
        }
    end)
    local names = {}
    if columns('vehicles') then for _, row in ipairs(query('SELECT name, model FROM vehicles') or {}) do names[joaat(row.model) & 0xFFFFFFFF] = row.name end end
    local cars = walk('vehicles', 'SELECT plate, owner, vehicle FROM owned_vehicles WHERE plate > ? ORDER BY plate LIMIT ?', 'plate', function(row)
        local model = decode(row.vehicle).model
        return { plate = row.plate, model = type(model) == 'number' and names[math.tointeger(model) and model & 0xFFFFFFFF] or type(model) == 'string' and model or '', owner = row.owner or '' }
    end)
    return people, cars
end

SyncReport = { state = Config.Sync and 'starting' or 'disabled' }
CreateThread(function()
    if not Config.Sync or GetConvar('rolecad_key', '') == '' then return end
    Wait(15000) -- the framework and its tables come first
    Framework.detect()
    if Framework.name == 'standalone' then SyncReport.state = 'standalone' return end
    if GetResourceState('oxmysql') ~= 'started' then SyncReport.state = 'mysql' print('^3[rolecad] ' .. L('syncOff') .. '^0') return end
    local first = true
    while true do
        full = false
        local ok, people, cars = pcall(Framework.name == 'esx' and syncEsx or syncQb)
        SyncReport = { state = not ok and 'failed' or full and 'full' or 'ok', at = os.time() }
        if ok then SyncReport.people, SyncReport.cars = people, cars end
        if not ok then print('^1[rolecad] ' .. tostring(people) .. '^0')
        elseif first then print('^2[rolecad] ' .. L('synced', people, cars) .. '^0') first = false end
        Wait(math.max(5, Config.SyncInterval) * 60000)
    end
end)
