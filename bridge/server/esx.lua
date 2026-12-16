if Bridge.Base ~= 'esx' then return end

local ESX = Bridge.Custom.getCore and Bridge.Custom.getCore() or exports['es_extended']:getSharedObject()

function Bridge.GetIdentity(source)
    local player = ESX.GetPlayerFromId(source)
    if not player then return nil end
    local job, bank = player.getJob() or {}, player.getAccount('bank')
    return {
        name = player.getName() or '',
        job = job.label or '',
        grade = job.grade_label or '',
        bank = bank and bank.money or 0,
        cash = player.getMoney() or 0
    }
end

function Bridge.HasPermission(source, groups)
    local player = ESX.GetPlayerFromId(source)
    local current = player and player.getGroup()
    for _, group in ipairs(groups) do
        if group == current then return true end
    end
    return false
end
