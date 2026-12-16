if Bridge.Base ~= 'qb' then return end

local core = Bridge.Custom.getCore and Bridge.Custom.getCore() or exports['qb-core']:GetCoreObject()

function Bridge.GetIdentity(source)
    return Bridge.QBIdentity(core.Functions.GetPlayer(source))
end

function Bridge.HasPermission(source, groups)
    return core.Functions.HasPermission(source, groups) == true
end
