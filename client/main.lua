local opened, opening, nativeOpen, focusOwned = false, false, false, false
local page, session, nextRequest = 'home', 0, 0
local pending = {}
local placesLoading = false
local blurOwned = false
local blurEnabled = Config.Panel.blur
local panel = {}
local function blur(enabled)
    if enabled == blurOwned then return end
    blurOwned = enabled
    if IsScreenblurFadeRunning() then DisableScreenblurFade() end
    if enabled then TriggerScreenblurFadeIn(250.0) else TriggerScreenblurFadeOut(250.0) end
end
local function applyBlur()
    if panel.blur ~= nil then blurEnabled = panel.blur else blurEnabled = Config.Panel.blur end
end
local function nativeMap() return Config.MapMode == 'native' end
local function playerIncapacitated()
    return IsEntityDead(PlayerPedId()) or Bridge.IsIncapacitated()
end
local function mapSession() return nativeMap() and PauseFrontend.epoch or PauseCamera.inputSession end
local preferences = { accent = Config.Panel.accent, volume = 7, postals = true, route = true, routeColor = 'menu', reducedMotion = false }
local stored = GetResourceKvpString('preferences')
if stored then
    local ok, data = pcall(json.decode, stored)
    if ok then preferences = PauseValidation.preferences(data) or preferences end
end
if preferences.accent == '#a8c7de' or preferences.accent == '#d5dc9c' or preferences.accent == '#edb463' then preferences.accent = Config.Panel.accent end

local function serverRequest(action, payload)
    nextRequest = nextRequest % 2147483646 + 1
    local id, response = nextRequest, promise.new()
    pending[id] = response
    TriggerServerEvent('f5_pausemenu:request', id, action, payload)
    SetTimeout(7000, function()
        if pending[id] then pending[id] = nil response:resolve({ ok = false, error = 'The server did not respond. Try again.' }) end
    end)
    return Citizen.Await(response)
end

RegisterNetEvent('f5_pausemenu:response', function(id, data)
    if pending[id] then pending[id]:resolve(data) pending[id] = nil end
end)

RegisterNetEvent('f5_pausemenu:clock', function(clock)
    if opened then SendNUIMessage({ type = 'clock', clock = clock }) end
end)

local function visibility(value)
    LocalPlayer.state:set('pauseMenuOpen', value, false)
    TriggerEvent('f5_pausemenu:visibility', value)
end

local function close(keepOtherNuiHidden)
    session = session + 1
    opened, opening, nativeOpen = false, false, false
    PauseFrontend.close()
    PauseMap.nativeVisibility(false)
    blur(false)
    PauseEnvironment.close()
    PauseMap.releaseRoute()
    PauseMap.resetInteraction()
    PauseBlipCapture.stop()
    SendNUIMessage({ type = 'close', keepOtherNuiHidden = keepOtherNuiHidden == true })
    PauseCamera.close()
    if focusOwned then
        SetNuiFocus(false, false)
        focusOwned = false
    end
    visibility(false)
end

local function open()
    if opened or opening or nativeOpen or IsNuiFocused() or IsPauseMenuActive() or not IsGameplayCamRendering() then return end
    if not Bridge.IsLoaded() or IsEntityDead(PlayerPedId()) then return end
    opening = true
    session = session + 1
    local currentSession = session
    CreateThread(function()
        local data = serverRequest('bootstrap')
        if session ~= currentSession then return end
        opening = false
        if not data.ok then Bridge.Notify(data.error, 'error') return end
        if IsNuiFocused() or IsPauseMenuActive() or not IsGameplayCamRendering() then return end
        if data.settings then preferences, panel = data.settings.preferences, data.settings.panel end
        applyBlur()
        opened, page = true, 'home'
        PauseBlipCapture.rememberRadar()
        PauseCamera.open(preferences.reducedMotion)
        blur(blurEnabled)
        SetNuiFocus(true, true)
        focusOwned = true
        visibility(true)
        data.type, data.page, data.preferences, data.savedPanel, data.importSettings = 'open', page, preferences, panel, data.settings == nil
        data.settings = nil
        data.brand = { name = Config.Name, logo = Config.Logo, discord = Config.Discord ~= '' }
        data.panel, data.mapMode = Config.Panel, Config.MapMode
        data.rulesLimit, data.maxTabs = Config.RulesLimit, Config.MaxTabs
        data.postalCount = #PauseMap.postals
        if GetResourceState('f5_chat') == 'started' then
            local ok, emotes = pcall(function() return exports.f5_chat:GetEmotes() end)
            data.emotes = ok and emotes or nil
        end
        SendNUIMessage(data)
    end)
end

local function nui(name, handler)
    RegisterNUICallback(name, function(data, callback)
        CreateThread(function()
            local ok, result = xpcall(function()
                if not opened then return { ok = false, error = 'The menu is closed.' } end
                if type(data) ~= 'table' then return { ok = false, error = 'Invalid request.' } end
                return handler(data)
            end, debug.traceback)
            if not ok then
                print('[f5_pausemenu] ' .. tostring(result))
                callback({ ok = false, error = 'The action failed. Close the menu and try again.' })
            else
                callback(result or { ok = true })
            end
        end)
    end)
end

local function openFrontend(mode)
    local result = PauseFrontend.open(mode)
    if not result.ok then return result end
    local frontendEpoch = PauseFrontend.epoch
    local snapshot
    local deadline = GetGameTimer() + 2500
    repeat
        snapshot = PauseFrontend.snapshotData()
        if snapshot and #snapshot.columns[1] > 0 then break end
        Wait(100)
    until not opened or page ~= 'settings' or GetGameTimer() >= deadline
    if not snapshot or #snapshot.columns[1] == 0 then
        if PauseFrontend.epoch == frontendEpoch then PauseFrontend.close() end
        return { ok = false, error = 'GTA did not return the settings. Go back and open Settings again.' }
    end
    return { ok = true, snapshot = snapshot }
end

nui('close', function() close() return { ok = true } end)
nui('page', function(data)
    if data.page ~= 'home' and data.page ~= 'map' and data.page ~= 'settings' and data.page ~= 'guide' then return { ok = false, error = 'Unknown page.' } end
    if (data.page == 'map' or data.page == 'settings') and playerIncapacitated() then
        return { ok = false, error = 'Map and settings are unavailable while you are incapacitated.' }
    end
    local previous = page
    if previous == 'settings' and data.page ~= 'settings' then PauseFrontend.close() end
    if data.page == 'map' and previous ~= 'map' then
        blur(false)
        page = data.page
        PauseMap.resetInteraction()
        if nativeMap() then
            PauseCamera.close()
            local result = PauseFrontend.open('map')
            if not result.ok then
                page = 'home'
                PauseCamera.open(preferences.reducedMotion)
                blur(blurEnabled)
                return result
            end
        else
            PauseEnvironment.open()
            PauseCamera.showMap()
        end
        local map = PauseMap.refresh()
        placesLoading = PauseBlips.loading(map.places)
        if nativeMap() then PauseMap.nativeVisibility(true) end
        local hidden = {}
        for name, value in pairs(PauseMap.hidden) do if value then hidden[#hidden + 1] = name end end
        return { ok = true, places = map.places, placesLoading = placesLoading, postals = map.postals, inputSession = mapSession(), mapMode = Config.MapMode, hiddenCategories = hidden }
    elseif previous == 'map' and data.page ~= 'map' then
        PauseEnvironment.close()
        PauseMap.releaseRoute()
        PauseMap.resetInteraction()
        PauseBlipCapture.stop()
        if nativeMap() then
            PauseMap.nativeVisibility(false)
            PauseFrontend.close()
            PauseCamera.open(preferences.reducedMotion)
        else PauseCamera.home() end
        blur(blurEnabled)
    end
    page = data.page
    if page == 'settings' and previous ~= 'settings' then return openFrontend('settings') end
    return { ok = true }
end)
nui('keybinds', function(data)
    if page ~= 'settings' or type(data.open) ~= 'boolean' or playerIncapacitated() then return { ok = false } end
    return openFrontend(data.open and 'keys' or 'settings')
end)
nui('frontendBind', function(data) return PauseFrontend.bind(data) end)
nui('frontendUnbind', function(data) return PauseFrontend.unbind(data) end)
nui('mapInput', function(data)
    if page ~= 'map' or data.session ~= mapSession() then return { ok = false } end
    if nativeMap() then
        if data.kind ~= 'zoom' or (data.delta ~= -1 and data.delta ~= 1) then return { ok = false } end
        PauseFrontend.mapFocus = nil
        PauseFrontend.pulse = { control = data.delta == -1 and 241 or 242, frames = 1 }
        return { ok = true }
    end
    if data.kind == 'interaction' then PauseMap.interact(data) else PauseCamera.move(data) end
    return { ok = true }
end)
RegisterNUICallback('blipTexture', function(data, callback)
    if type(data) ~= 'table' then callback({ ok = false }) return end
    callback(PauseMap.texture(data))
end)
nui('mapClick', function(data)
    if page ~= 'map' or nativeMap() then return { ok = false } end
    return PauseMap.click(data.x, data.y)
end)
nui('place', function(data)
    if page ~= 'map' or type(data.id) ~= 'string' or type(data.waypoint) ~= 'boolean' then return { ok = false } end
    return PauseMap.select(data.id, nativeMap(), data.waypoint)
end)
nui('mapPick', function()
    if page ~= 'map' or not nativeMap() then return { ok = false } end
    return { ok = true, id = PauseMap.nearest(GetPauseMapPointerWorldPosition(), 60) }
end)
nui('nativeMapFocus', function(data)
    if page ~= 'map' or not nativeMap() or type(data.blocked) ~= 'boolean' then return { ok = false } end
    PauseFrontend.blocked = data.blocked
    if not data.blocked and data.interacting == true then PauseFrontend.mapFocus = nil end
    SetNuiFocusKeepInput(not data.blocked)
    return { ok = true }
end)
nui('frontendSelect', function(data) return PauseFrontend.select(data) end)
nui('frontendApply', function() return PauseFrontend.apply() end)
local function saveSettings()
    return serverRequest('saveSettings', { preferences = preferences, panel = panel })
end
nui('panel', function(data)
    local nextPanel = PauseValidation.panel(data.panel)
    if not nextPanel then return { ok = false, error = 'Invalid panel preferences.' } end
    panel = nextPanel
    applyBlur()
    blur(blurEnabled and page ~= 'map')
    return saveSettings()
end)
nui('category', function(data)
    if type(data.category) ~= 'string' or #data.category > 100 or type(data.hidden) ~= 'boolean' then return { ok = false } end
    PauseMap.hidden[data.category] = data.hidden
    if page == 'map' and nativeMap() then PauseMap.nativeVisibility(true) end
    return { ok = true }
end)
nui('clearWaypoint', function() PauseMap.clear() return { ok = true } end)
nui('preferences', function(data)
    local nextPreferences = PauseValidation.preferences(data)
    if not nextPreferences then return { ok = false, error = 'Invalid menu preferences.' } end
    preferences = nextPreferences
    PauseCamera.reducedMotion = preferences.reducedMotion
    return saveSettings()
end)
nui('saveGuide', function(data) return serverRequest('saveGuide', data) end)
nui('leave', function() return serverRequest('leave') end)
nui('discord', function()
    if not Config.Discord:match('^https://discord%.gg/[%w%-]+$') and not Config.Discord:match('^https://discord%.com/invite/[%w%-]+$') then
        return { ok = false, error = 'The server has not configured a Discord invitation.' }
    end
    return { ok = true, url = Config.Discord }
end)
local function returnFromNative(nativeSession)
    CreateThread(function()
        Wait(1000)
        while nativeOpen and session == nativeSession and IsPauseMenuActive() do Wait(150) end
        if nativeOpen and session == nativeSession then
            nativeOpen = false
            SendNUIMessage({ type = 'close' })
            open()
        end
    end)
end
nui('nativeSettings', function(data)
    if playerIncapacitated() then return { ok = false, error = 'Settings are unavailable while you are incapacitated.' } end
    close(true)
    nativeOpen = true
    local nativeSession = session
    local deadline = GetGameTimer() + 1500
    while IsPauseMenuActive() and GetGameTimer() < deadline do Wait(0) end
    if not nativeOpen or session ~= nativeSession then return { ok = true } end
    if data.keybinds then
        ActivateFrontendMenu(GetHashKey('FE_MENU_VERSION_LANDING_KEYMAPPING_MENU'), false, -1)
    else
        ActivateFrontendMenu(GetHashKey('FE_MENU_VERSION_LANDING_MENU'), false, -1)
    end
    returnFromNative(nativeSession)
    return { ok = true }
end)
nui('nativeAction', function(data)
    if page ~= 'settings' or playerIncapacitated() then return { ok = false } end
    local result = PauseFrontend.activate(data)
    if not result.ok then return result end
    close(true)
    nativeOpen = true
    returnFromNative(session)
    return { ok = true }
end)

RegisterNetEvent('f5_pausemenu:guide', function(guide)
    if opened then SendNUIMessage({ type = 'guideUpdate', guide = guide }) end
end)
local refreshing = false
function Bridge.OnChange()
    if not opened or refreshing then return end
    refreshing = true
    CreateThread(function()
        Wait(250)
        refreshing = false
        if not opened then return end
        local data = serverRequest('player')
        if data.ok and opened then SendNUIMessage({ type = 'player', player = data.player }) end
    end)
end
function Bridge.OnUnload() nativeOpen = false close() end
RegisterCommand('pausemenu', function() if opened or opening then close() else open() end end, false)
exports('IsOpen', function() return opened or opening end)
exports('Close', close)

CreateThread(function()
    local lastEscape, lastOverlay = 0, 0
    while true do
        Wait(0)
        if opened then
            DisableAllControlActions(0)
            if PauseFrontend.mode then PauseFrontend.frame()
            elseif not PauseBlipCapture.frame(page == 'map' and PauseCamera.map) then HideHudAndRadarThisFrame() end
            PauseCamera.update()
            if page == 'map' and PauseCamera.map then
                PauseEnvironment.frame()
                PauseMap.draw(preferences)
                if GetGameTimer() - lastOverlay >= 16 then
                    lastOverlay = GetGameTimer()
                    SendNUIMessage(PauseMap.overlay(preferences))
                end
            end
            if IsEntityDead(PlayerPedId()) or ((page == 'map' or page == 'settings') and playerIncapacitated()) then close() end
        elseif nativeOpen and playerIncapacitated() then
            SetFrontendActive(false)
            close()
        elseif Bridge.Framework and not nativeOpen and not IsNuiFocused() and not IsPauseMenuActive() then
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            if IsDisabledControlJustReleased(0, 200) and GetGameTimer() - lastEscape > 250 then
                lastEscape = GetGameTimer()
                if opening then close() else open() end
            end
        end
    end
end)

CreateThread(function()
    while true do
        if opened and page == 'map' and (PauseCamera.map or PauseFrontend.mode == 'map') then
            local now = GetGameTimer()
            local routeInterval = PauseMap.routeStatus == 'calculating' and 250 or 1000
            if not nativeMap() and (not PauseMap.lastRouteAt or now - PauseMap.lastRouteAt >= routeInterval) then
                PauseMap.lastRouteAt = now
                PauseMap.updateRoute()
            end
            if not PauseMap.refreshing then
                local inputSession = mapSession()
                local map
                if not PauseMap.lastRefreshAt or now - PauseMap.lastRefreshAt >= 2000 then
                    map = PauseMap.refresh()
                elseif PauseMap.namesRevision ~= PauseBlips.revision then
                    map = PauseMap.refreshNames()
                end
                local loading = PauseBlips.loading(PauseMap.places)
                if ((map and map.changed) or loading ~= placesLoading) and opened and page == 'map' and inputSession == mapSession() then
                    placesLoading = loading
                    if nativeMap() then PauseMap.nativeVisibility(true) end
                    SendNUIMessage({ type = 'mapPlaces', places = PauseMap.places, placesLoading = loading, inputSession = inputSession })
                end
            end
            if nativeMap() then
                SendNUIMessage({ type = 'nativeMapState', hasWaypoint = IsWaypointActive(), inputSession = mapSession() })
            end
            Wait(250)
        else
            Wait(250)
        end
    end
end)

CreateThread(function()
    while true do
        if opened and page == 'settings' then PauseFrontend.update() end
        Wait(200)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    nativeOpen = false
    close()
    for id, response in pairs(pending) do response:resolve({ ok = false, error = 'Resource stopped.' }) pending[id] = nil end
end)
