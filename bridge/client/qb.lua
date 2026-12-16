if Bridge.Base ~= 'qb' then return end

local core = Bridge.Custom.getCore and Bridge.Custom.getCore() or exports['qb-core']:GetCoreObject()

function Bridge.IsLoaded() return LocalPlayer.state.isLoggedIn == true end

function Bridge.IsIncapacitated()
    local metadata = (core.Functions.GetPlayerData() or {}).metadata or {}
    return metadata.isdead == true or metadata.inlaststand == true
end

function Bridge.FrameworkNotify(message, kind) core.Functions.Notify(message, kind) end

RegisterNetEvent('QBCore:Player:SetPlayerData', function() Bridge.OnChange() end)
RegisterNetEvent('QBCore:Client:OnPlayerUpdated', function() Bridge.OnChange() end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() Bridge.OnUnload() end)
