-- Reads characters from the running framework. Nothing in here writes.

Framework = { name = 'standalone' }

local core
local CANDIDATES = {
    { name = 'qbox', resource = 'qbx_core' },
    { name = 'qbcore', resource = 'qb-core', load = function() return exports['qb-core']:GetCoreObject() end },
    { name = 'esx', resource = 'es_extended', load = function() return exports.es_extended:getSharedObject() end },
}

--- Frameworks may start after this resource, so this runs until one is found.
function Framework.detect()
    if Framework.name ~= 'standalone' then return end
    for _, candidate in ipairs(CANDIDATES) do
        if GetResourceState(candidate.resource) == 'started' then
            local ok, object = pcall(candidate.load or function() return true end)
            if ok and object then
                core, Framework.name = object, candidate.name
                return
            end
        end
    end
end

function Framework.core() return core end

--- rolecad.app expects "prefix:id". ESX has "char1:…" already, QBCore only the citizen id.
local function prefixed(id)
    id = tostring(id)
    return id:find(':', 1, true) and id or ('char:' .. id)
end

---@return { id: string, name: string, job: string, grade: number, phone: string }?
local function read(source)
    if Config.GetCharacter then
        local c = Config.GetCharacter(source)
        return c and { id = prefixed(c.id), name = c.name or GetPlayerName(source), job = c.job or '', grade = tonumber(c.grade) or 0, phone = c.phone or '' }
    end
    if Framework.name == 'qbox' or Framework.name == 'qbcore' then
        local player
        if Framework.name == 'qbox' then player = exports.qbx_core:GetPlayer(source) else player = core.Functions.GetPlayer(source) end
        local data = player and player.PlayerData
        if not data then return end
        local info, job = data.charinfo or {}, data.job or {}
        return {
            id = prefixed(data.citizenid), name = ('%s %s'):format(info.firstname or '', info.lastname or ''),
            job = job.name or '', grade = tonumber(job.grade and job.grade.level) or 0, phone = tostring(info.phone or ''),
        }
    end
    if Framework.name == 'esx' then
        local player = core.GetPlayerFromId(source)
        if not player or not player.identifier then return end
        local job = player.job or {}
        return { id = prefixed(player.identifier), name = player.getName(), job = job.name or '', grade = tonumber(job.grade) or 0, phone = '' }
    end
    local license = GetPlayerIdentifierByType(source, 'license')
    return license and { id = license, name = GetPlayerName(source) or '', job = '', grade = 0, phone = '' }
end

function Framework.character(source)
    Framework.detect()
    local ok, character = pcall(read, source)
    if not ok then
        print(('^1[rolecad] %s: %s^0'):format(Framework.name, character))
        return
    end
    return character
end
