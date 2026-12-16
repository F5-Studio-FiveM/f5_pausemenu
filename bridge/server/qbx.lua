if Bridge.Base ~= 'qbx' then return end

local core = Bridge.Custom.getCore and Bridge.Custom.getCore()

function Bridge.GetIdentity(source)
    if core then return Bridge.QBIdentity(core.Functions.GetPlayer(source)) end
    return Bridge.QBIdentity(exports.qbx_core:GetPlayer(source))
end

function Bridge.HasPermission(source, groups)
    for _, group in ipairs(groups) do
        if IsPlayerAceAllowed(source, group) then return true end
    end
    return false
end
