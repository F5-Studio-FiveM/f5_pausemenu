PauseBlipCapture = {}
local current, overlay, initialHidden
local cache, retryAt = {}, 0

local function nativeTrue(value)
    return value == true or value == 1
end

local function beginRead(method, ...)
    assert(CallMinimapScaleformFunction(overlay, method), method .. ' unavailable')
    for _, value in ipairs({ ... }) do
        if type(value) == 'string' then ScaleformMovieMethodAddParamTextureNameString(value)
        else ScaleformMovieMethodAddParamInt(value) end
    end
    return EndScaleformMovieMethodReturnValue()
end

function PauseBlipCapture.rememberRadar()
    initialHidden = nativeTrue(IsRadarHidden())
end

function PauseBlipCapture.stop()
    local state = current
    if not state then return end
    current, cache = nil, {}
    if state.reference and DoesBlipExist(state.reference) then RemoveBlip(state.reference) end
    if state.maskRequested then
        DisplayRadar(not state.hidden)
        if CallMinimapScaleformFunction(overlay, 'RADAR_MASK') then
            ScaleformMovieMethodAddParamInt(0)
            EndScaleformMovieMethod()
        end
    end
end

local function matches(entry)
    return DoesBlipExist(entry.blip) and GetBlipSprite(entry.blip) == entry.sprite
        and GetBlipInfoIdType(entry.blip) == entry.kind and GetBlipInfoIdEntityIndex(entry.blip) == entry.entity
end

function PauseBlipCapture.get(blip, now)
    local entry = cache[blip]
    if entry and current and current.masked and (now or GetGameTimer()) - entry.at < 1000
        and matches(entry) and nativeTrue(IsBlipOnMinimap(blip)) then return entry.style end
    cache[blip] = nil
end

local function run(state)
    local function wait(milliseconds)
        local untilAt = GetGameTimer() + milliseconds
        repeat
            Wait(0)
            assert(current == state, 'cancelled')
        until GetGameTimer() >= untilAt
    end
    local function awaitRead(result)
        assert(result ~= nil, 'Scaleform return unavailable')
        local started = GetGameTimer()
        while not IsScaleformMovieMethodReturnValueReady(result) do
            assert(GetGameTimer() - started < 750, 'Scaleform return timeout')
            wait(0)
        end
        assert(current == state, 'cancelled')
        return GetScaleformMovieMethodReturnValueString(result)
    end
    if not overlay then overlay = AddMinimapOverlay('scaleform/f5_blip_styles_v1.gfx') end
    local started = GetGameTimer()
    while not HasMinimapOverlayLoaded(overlay) do
        assert(GetGameTimer() - started < 5000, 'Scaleform load timeout')
        wait(0)
    end
    assert(awaitRead(beginRead('READY')) == 'F5_STYLES_1', 'Scaleform version mismatch')
    state.maskRequested = true
    assert(awaitRead(beginRead('RADAR_MASK', 3000)) == 'F5_MASK|active', 'radar mask not acknowledged')
    state.masked, state.renewedAt = true, GetGameTimer()
    local coords = GetEntityCoords(PlayerPedId())
    state.reference = AddBlipForCoord(coords.x + 18.0, coords.y + 18.0, coords.z)
    SetBlipSprite(state.reference, 1)
    SetBlipDisplay(state.reference, 5)
    SetBlipScale(state.reference, 1.0)
    SetBlipAsShortRange(state.reference, true)
    while current == state do
        coords = GetEntityCoords(PlayerPedId())
        SetBlipCoords(state.reference, coords.x + 18.0, coords.y + 18.0, coords.z)
        local slots, identities = {}, {}
        local function include(blip)
            if DoesBlipExist(blip) and nativeTrue(IsBlipOnMinimap(blip)) then
                local slot = blip & 65535
                if not identities[slot] then
                    slots[#slots + 1] = slot
                    identities[slot] = { blip = blip, sprite = GetBlipSprite(blip), kind = GetBlipInfoIdType(blip), entity = GetBlipInfoIdEntityIndex(blip) }
                end
            end
        end
        for _, place in ipairs(PauseMap.places) do include(place.blip) end
        include(GetMainPlayerBlipId())
        include(GetFirstBlipInfoId(8))
        local capturedAt = GetGameTimer()
        local header = awaitRead(beginRead('STYLES', table.concat(slots, ','), state.reference & 65535))
        local count, length, checksum = tostring(header):match('^F5_STYLES|(%d+)|(%d+)|(%d+)$')
        count, length, checksum = tonumber(count), tonumber(length), tonumber(checksum)
        assert(count and count >= 1 and count <= #slots + 1 and length > 0 and length <= 65536, 'invalid style snapshot')
        local parts = {}
        for offset = 0, length - 1, 240 do
            assert(GetGameTimer() - capturedAt < 1000, 'style transfer timeout')
            local batch = {}
            for position = offset, math.min(offset + 180, length - 1), 60 do
                batch[#batch + 1] = { offset = position, result = beginRead('READ_CHUNK', position) }
            end
            for _, request in ipairs(batch) do
                local part = awaitRead(request.result)
                assert(type(part) == 'string' and #part == math.min(60, length - request.offset), 'truncated style snapshot')
                parts[#parts + 1] = part
            end
        end
        local value, actual, nextCache, seen = table.concat(parts), 0, {}, {}
        for index = 1, #value do actual = (actual * 31 + value:byte(index)) % 65521 end
        local _, lines = value:gsub('\n', '')
        assert(#value == length and actual == checksum and lines + 1 == count, 'style snapshot checksum mismatch')
        local calibrated = (value:match('^([^\n]+)') or ''):match('^STYLES|([01])$')
        assert(calibrated and (calibrated == '1' or count == 1), 'invalid calibration')
        for line in value:gmatch('\n([^\n]+)') do
            local slot, sx, sy, number, heading = line:match('^(%d+)|([%d%.%-]+)|([%d%.%-]+)|([%dn]+)|([01])$')
            slot, sx, sy = tonumber(slot), tonumber(sx), tonumber(sy)
            local entry = identities[slot]
            assert(entry and not seen[slot] and sx and sy and sx >= 0 and sy >= 0 and sx < math.huge and sy < math.huge, 'invalid blip style')
            assert(number == 'n' or (tonumber(number) and tonumber(number) <= 999), 'invalid blip number')
            seen[slot] = true
            if matches(entry) then
                entry.at = capturedAt
                entry.style = { scaleX = sx, scaleY = sy, number = tonumber(number), heading = heading == '1' }
                nextCache[entry.blip] = entry
            end
        end
        cache = nextCache
        wait(150)
    end
end

function PauseBlipCapture.frame(wanted)
    if not wanted then PauseBlipCapture.stop() return false end
    if not current and GetGameTimer() >= retryAt then
        local state = { hidden = initialHidden == nil and nativeTrue(IsRadarHidden()) or initialHidden }
        current = state
        CreateThread(function()
            local ok, why = xpcall(function() run(state) end, debug.traceback)
            if current == state and not ok then
                PauseBlipCapture.stop()
                retryAt = GetGameTimer() + 30000
                print('[f5_pausemenu] Partial blip capture: ' .. tostring(why) .. '. Retrying in 30 seconds.')
            end
        end)
    end
    local state = current
    if not state or not state.masked then return false end
    if GetGameTimer() - state.renewedAt >= 2000 then
        PauseBlipCapture.stop()
        retryAt = GetGameTimer() + 30000
        return false
    end
    if GetGameTimer() - state.renewedAt >= 500 then
        if not CallMinimapScaleformFunction(overlay, 'RADAR_MASK') then
            PauseBlipCapture.stop()
            retryAt = GetGameTimer() + 30000
            return false
        end
        ScaleformMovieMethodAddParamInt(3000)
        EndScaleformMovieMethod()
        state.renewedAt = GetGameTimer()
    end
    DisplayRadar(true)
    for component = 1, 22 do HideHudComponentThisFrame(component) end
    return true
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    PauseBlipCapture.stop()
    if overlay and CallMinimapScaleformFunction(overlay, 'DISPOSE') then EndScaleformMovieMethod() end
    overlay = nil
end)
