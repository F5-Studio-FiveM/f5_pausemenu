if Bridge.Base ~= 'qbx' then return end

local core = Bridge.Custom.getCore and Bridge.Custom.getCore()

local function playerData()
    if core then return core.Functions.GetPlayerData() end
    return exports.qbx_core:GetPlayerData()
end

function Bridge.IsLoaded() return LocalPlayer.state.isLoggedIn == true end

function Bridge.IsIncapacitated()
    local metadata = (playerData() or {}).metadata or {}
    return metadata.isdead == true or metadata.inlaststand == true
end

function Bridge.FrameworkNotify(message, kind)
    if core then core.Functions.Notify(message, kind) else exports.qbx_core:Notify(message, kind) end
end

RegisterNetEvent('QBCore:Player:SetPlayerData', function() Bridge.OnChange() end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() Bridge.OnUnload() end)
