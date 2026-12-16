if Bridge.Base ~= 'esx' then return end

local ESX = Bridge.Custom.getCore and Bridge.Custom.getCore() or exports['es_extended']:getSharedObject()

function Bridge.IsLoaded() return ESX.IsPlayerLoaded() == true end

function Bridge.IsIncapacitated() return (ESX.GetPlayerData() or {}).dead == true end

function Bridge.FrameworkNotify(message, kind) ESX.ShowNotification(message, kind) end

AddEventHandler('esx:setPlayerData', function(key)
    if key == 'accounts' or key == 'job' then Bridge.OnChange() end
end)
RegisterNetEvent('esx:onPlayerLogout', function() Bridge.OnUnload() end)
