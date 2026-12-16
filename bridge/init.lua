Bridge = {}

local settings = Config.Framework or {}
local bases = { qbx = true, qb = true, esx = true }
local function started(name) return GetResourceState(name) == 'started' end

local mode = settings.mode or 'auto'
if mode == 'auto' then
    mode = started('qbx_core') and 'qbx' or started('qb-core') and 'qb' or started('es_extended') and 'esx' or nil
end

Bridge.Custom = mode == 'custom' and type(settings.custom) == 'table' and settings.custom or {}
Bridge.Base = mode == 'custom' and Bridge.Custom.base or mode
if not bases[Bridge.Base] then
    print(('[f5_pausemenu] No supported framework (mode %s, base %s). Start qbx_core, qb-core or es_extended before this resource, or set Config.Framework.'):format(tostring(settings.mode or 'auto'), tostring(Bridge.Base)))
    mode, Bridge.Base = nil, nil
end
Bridge.Framework = mode

if IsDuplicityVersion() then
    function Bridge.GetIdentity() return nil end
    function Bridge.HasPermission() return false end
    function Bridge.QBIdentity(player)
        local data = player and player.PlayerData
        if not data then return nil end
        local character, job, money = data.charinfo or {}, data.job or {}, data.money or {}
        return {
            name = (character.firstname or '') .. ' ' .. (character.lastname or ''),
            job = job.label or '',
            grade = type(job.grade) == 'table' and job.grade.name or '',
            bank = money.bank or 0,
            cash = money.cash or 0
        }
    end
else
    function Bridge.IsLoaded() return false end
    function Bridge.IsIncapacitated() return false end
    function Bridge.FrameworkNotify() end
    function Bridge.Notify(message, kind)
        if settings.notify ~= 'framework' and started('ox_lib') then
            TriggerEvent('ox_lib:notify', { description = message, type = kind })
        else
            Bridge.FrameworkNotify(message, kind)
        end
    end
    function Bridge.OnChange() end
    function Bridge.OnUnload() end
end
