local guide = { revision = 0, tabs = Config.DefaultRules }
local storageError
local loaded = false
local requests = {}

PauseDB.Ready(function(connected)
    local ok, err = false, 'No SQL connection.'
    if connected then ok, err = PauseDB.EnsureSchema() end
    if ok then
        local defaults = json.encode(Config.DefaultRules)
        local rows = PauseDB.Execute('INSERT INTO f5_pausemenu_guide (id, revision, tabs) VALUES (1, 0, @tabs) ON DUPLICATE KEY UPDATE tabs = COALESCE(tabs, VALUES(tabs))', { ['@tabs'] = defaults }) ~= nil
            and PauseDB.Query('SELECT revision, tabs FROM f5_pausemenu_guide WHERE id = 1')
        local row = type(rows) == 'table' and rows[1]
        local decoded, data = pcall(json.decode, row and row.tabs or '')
        local tabs = decoded and PauseValidation.rules(data)
        if tabs and PauseValidation.finite(tonumber(row.revision), 0, 4294967295) then
            guide = { revision = tonumber(row.revision), tabs = tabs }
        else
            ok, err = false, 'The f5_pausemenu_guide row is unreadable.'
        end
    end
    if not ok then
        storageError = 'The saved handbook could not be loaded. Ask staff to check the server database before saving.'
        print('^1[f5_pausemenu] ' .. tostring(err) .. '^7')
    end
    loaded = true
end)

local function license(source)
    local key = GetPlayerIdentifierByType(source, 'license')
    return key and #key <= 80 and key or nil
end

local function loadSettings(source)
    local key = license(source)
    if not key or storageError then return false end
    local rows = PauseDB.Query('SELECT settings FROM f5_pausemenu_settings WHERE license = @license', { ['@license'] = key })
    if type(rows) ~= 'table' then return false end
    if not rows[1] then return nil end
    local decoded, data = pcall(json.decode, rows[1].settings or '')
    local preferences = decoded and type(data) == 'table' and PauseValidation.preferences(data.preferences)
    if not preferences then return nil end
    return { preferences = preferences, panel = PauseValidation.panel(data.panel) or {} }
end

local function canEdit(source)
    if IsPlayerAceAllowed(source, Config.RulesAce) then return true end
    return Bridge.HasPermission(source, Config.RulesPermissions) == true
end

local function identity(source)
    local player = Bridge.GetIdentity(source)
    if type(player) ~= 'table' then return nil end
    return {
        id = source,
        name = tostring(player.name or ''):match('^%s*(.-)%s*$'),
        job = tostring(player.job or ''),
        grade = tostring(player.grade or ''),
        bank = tonumber(player.bank) or 0,
        cash = tonumber(player.cash) or 0
    }
end

RegisterNetEvent('f5_pausemenu:request', function(id, action, payload)
    local source = source
    if not PauseValidation.finite(id, 1, 2147483647) or id % 1 ~= 0 then return end
    local function reply(data)
        TriggerClientEvent('f5_pausemenu:response', source, id, data)
    end
    if type(action) ~= 'string' then reply({ ok = false, error = 'Invalid request.' }) return end
    local now = GetGameTimer()
    local limit = requests[source]
    if not limit or now - limit.at >= 1000 then limit = { at = now, count = 0 } requests[source] = limit end
    limit.count = limit.count + 1
    if limit.count > 8 then reply({ ok = false, error = 'Too many requests. Try again in a moment.' }) return end
    local player = identity(source)
    if not player then reply({ ok = false, error = 'Your character is not loaded.' }) return end
    if not loaded then reply({ ok = false, error = 'The menu is still loading. Try again in a moment.' }) return end
    if action == 'bootstrap' then
        reply({ ok = true, player = player, guide = guide, canEdit = canEdit(source), defaults = Config.DefaultRules, guideError = storageError, settings = loadSettings(source), clock = os.date('%H:%M  %A') })
    elseif action == 'player' then
        reply({ ok = true, player = player })
    elseif action == 'saveGuide' then
        if not canEdit(source) then reply({ ok = false, error = 'You do not have permission to edit the handbook.' }) return end
        if storageError then reply({ ok = false, error = storageError }) return end
        if type(payload) ~= 'table' or payload.revision ~= guide.revision then
            reply({ ok = false, error = 'The handbook changed on the server. Your draft is kept.' }) return
        end
        local tabs, err = PauseValidation.rules(payload.tabs)
        if not tabs then reply({ ok = false, error = err }) return end
        local nextGuide = { revision = guide.revision + 1, tabs = tabs }
        local changed = PauseDB.Execute('UPDATE f5_pausemenu_guide SET revision = @next, tabs = @tabs WHERE id = 1 AND revision = @revision', { ['@next'] = nextGuide.revision, ['@tabs'] = json.encode(tabs), ['@revision'] = guide.revision })
        if changed == nil then reply({ ok = false, error = 'Saving failed. Your draft is kept. Check the database connection and retry.' }) return end
        if changed ~= 1 then
            reply({ ok = false, error = 'The handbook changed on the server. Your draft is kept.' }) return
        end
        guide = nextGuide
        reply({ ok = true, guide = guide })
        TriggerClientEvent('f5_pausemenu:guide', -1, guide)
    elseif action == 'saveSettings' then
        local key = license(source)
        local preferences = type(payload) == 'table' and PauseValidation.preferences(payload.preferences)
        local panel = type(payload) == 'table' and PauseValidation.panel(payload.panel)
        if not key or not preferences or not panel then reply({ ok = false, error = 'Invalid menu preferences.' }) return end
        local saved = PauseDB.Execute('INSERT INTO f5_pausemenu_settings (license, settings) VALUES (@license, @settings) ON DUPLICATE KEY UPDATE settings = VALUES(settings)', { ['@license'] = key, ['@settings'] = json.encode({ preferences = preferences, panel = panel }) })
        reply(saved ~= nil and { ok = true } or { ok = false, error = 'Your preferences could not be saved. Try again.' })
    elseif action == 'leave' then
        reply({ ok = true })
        DropPlayer(source, 'You left the server.')
    else
        reply({ ok = false, error = 'Unknown action.' })
    end
end)

AddEventHandler('playerDropped', function()
    requests[source] = nil
end)

CreateThread(function()
    local clock = os.date('%H:%M  %A')
    while true do
        Wait(1000)
        local current = os.date('%H:%M  %A')
        if current ~= clock then
            clock = current
            TriggerClientEvent('f5_pausemenu:clock', -1, clock)
        end
    end
end)
