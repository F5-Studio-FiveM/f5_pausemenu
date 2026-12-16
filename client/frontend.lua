PauseFrontend = { mode = nil, epoch = 0, blocked = false, revision = -1, sequence = 0 }
local instructions
local nativeControls = { 188, 187, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198, 199, 200, 201, 202, 203, 204, 205, 206, 207, 208, 209, 217, 237, 238, 239, 240, 241, 242 }
local mapControls = { 195, 196, 197, 198, 217, 237, 238, 239, 240, 241, 242 }

local function graphicsPending()
    local pending = PauseMenuIsContextActive(GetHashKey('GFX_Dirty'))
    return pending == true or pending == 1
end

local function call(name, ...)
    if not BeginScaleformMovieMethodOnFrontend(name) then return nil end
    for _, value in ipairs({ ... }) do ScaleformMovieMethodAddParamInt(value) end
    return EndScaleformMovieMethodReturnValue()
end

local function send(name, ...)
    if not BeginScaleformMovieMethodOnFrontend(name) then return end
    for _, value in ipairs({ ... }) do ScaleformMovieMethodAddParamInt(value) end
    EndScaleformMovieMethod()
end

local function read(handle, text, epoch, timeout)
    if not handle then return nil end
    local deadline = GetGameTimer() + (timeout or 1000)
    while not IsScaleformMovieMethodReturnValueReady(handle) do
        if PauseFrontend.epoch ~= epoch or GetGameTimer() >= deadline then return nil end
        Wait(0)
    end
    if PauseFrontend.epoch ~= epoch then return nil end
    if text then return GetScaleformMovieMethodReturnValueString(handle) end
    return GetScaleformMovieMethodReturnValueInt(handle)
end

local function visible(hidden)
    if BeginScaleformMovieMethodOnFrontend('F5_HIDE') then
        ScaleformMovieMethodAddParamBool(hidden)
        EndScaleformMovieMethod()
    end
    if BeginScaleformMovieMethodOnFrontendHeader('F5_HIDE') then
        ScaleformMovieMethodAddParamBool(hidden)
        EndScaleformMovieMethod()
    end
    if instructions and HasScaleformMovieLoaded(instructions) then
        BeginScaleformMovieMethod(instructions, 'F5_HIDE')
        ScaleformMovieMethodAddParamBool(hidden)
        EndScaleformMovieMethod()
    end
end

function PauseFrontend.close(keepActive)
    if not PauseFrontend.mode then return end
    PauseFrontend.epoch = PauseFrontend.epoch + 1
    visible(false)
    if not keepActive then SetFrontendActive(false) end
    SetMouseCursorVisible(true)
    if PauseFrontend.applying then SetNuiFocus(true, true) end
    SetNuiFocusKeepInput(false)
    if instructions then SetScaleformMovieAsNoLongerNeeded(instructions) instructions = nil end
    PauseFrontend.mode, PauseFrontend.ready, PauseFrontend.snapshot = nil, false, nil
    PauseFrontend.revision, PauseFrontend.blocked = -1, false
    PauseFrontend.busy, PauseFrontend.applying, PauseFrontend.pulse, PauseFrontend.reading = false, false, nil, nil
    PauseFrontend.mapFocus = nil
    if PauseFrontend.warning then
        PauseFrontend.warning = false
        SendNUIMessage({ type = 'frontendWarning', active = false })
    end
end

local function attach(begin)
    if not begin('CONTENT.createEmptyMovieClip') then return false end
    ScaleformMovieMethodAddParamPlayerNameString('f5Bridge')
    ScaleformMovieMethodAddParamInt(99998)
    EndScaleformMovieMethod()
    if not begin('CONTENT.f5Bridge.loadMovie') then return false end
    ScaleformMovieMethodAddParamPlayerNameString('resources:/' .. GetCurrentResourceName() .. '/scaleform/f5_frontend_bridge_v2.gfx')
    EndScaleformMovieMethod()
    return true
end

function PauseFrontend.open(mode)
    PauseFrontend.close()
    PauseFrontend.epoch = PauseFrontend.epoch + 1
    local epoch = PauseFrontend.epoch
    PauseFrontend.mode, PauseFrontend.ready = mode, false
    local closing = GetGameTimer() + 1500
    while IsPauseMenuActive() and GetGameTimer() < closing do Wait(0) end
    if PauseFrontend.epoch ~= epoch then return { ok = false, cancelled = true } end
    ActivateFrontendMenu(GetHashKey(mode == 'map' and 'FE_MENU_VERSION_MP_PAUSE' or mode == 'keys' and 'FE_MENU_VERSION_LANDING_KEYMAPPING_MENU' or 'FE_MENU_VERSION_LANDING_MENU'), false, -1)
    SetMouseCursorVisible(false)
    instructions = RequestScaleformMovie('pause_menu_instructional_buttons')
    SetNuiFocusKeepInput(mode == 'map')
    local movies = { BeginScaleformMovieMethodOnFrontend, BeginScaleformMovieMethodOnFrontendHeader, function(name) return BeginScaleformMovieMethod(instructions, name) end }
    local attached = false
    local deadline = GetGameTimer() + 3500
    while PauseFrontend.epoch == epoch and GetGameTimer() < deadline do
        if not attached and IsFrontendReadyForControl() and HasScaleformMovieLoaded(instructions) then
            attached = attach(movies[1]) and attach(movies[2]) and attach(movies[3])
        end
        local ready = attached
        if attached then
            for _, begin in ipairs(movies) do
                if not begin('F5_BUILD') or read(EndScaleformMovieMethodReturnValue(), false, epoch, 50) ~= 2 then
                    ready = false
                    break
                end
            end
        end
        if ready then
            PauseFrontend.ready = true
            visible(true)
            if mode == 'map' then PauseMenuceptionGoDeeper(0) end
            return { ok = true }
        end
        Wait(0)
    end
    if PauseFrontend.epoch == epoch then PauseFrontend.close() end
    return { ok = false, error = 'The GTA frontend bridge could not load. Restart f5_pausemenu and try again.' }
end

function PauseFrontend.frame()
    if not PauseFrontend.mode then return end
    local warning = IsWarningMessageActive()
    warning = warning == true or warning == 1
    SetMouseCursorVisible(warning)
    if warning ~= (PauseFrontend.warning == true) then
        PauseFrontend.warning = warning
        SetNuiFocus(not warning, not warning)
        SetNuiFocusKeepInput(not warning and PauseFrontend.mode == 'map' and not PauseFrontend.blocked)
        SendNUIMessage({ type = 'frontendWarning', active = warning })
    end
    if PauseFrontend.ready then visible(true) end
    for _, group in ipairs({ 0, 2 }) do
        for _, control in ipairs(nativeControls) do DisableControlAction(group, control, true) end
        if warning then
            for _, control in ipairs(nativeControls) do EnableControlAction(group, control, true) end
        elseif PauseFrontend.mode == 'map' and not PauseFrontend.blocked then
            for _, control in ipairs(mapControls) do EnableControlAction(group, control, true) end
        end
    end
    local pulse = PauseFrontend.pulse
    if pulse and not warning then
        local group = pulse.group or 0
        local amount = pulse.release and pulse.frames == 1 and 0.0 or 1.0
        EnableControlAction(group, pulse.control, true)
        SetControlNormal(group, pulse.control, amount)
        pulse.frames = pulse.frames - 1
        if pulse.frames <= 0 then PauseFrontend.pulse = nil end
    end
end

local function keyLabel(token)
    local name = type(token) == 'string' and token:match('^~(INPUT_[%w_]+)~$')
    if not name then return '' end
    local hash = name:match('^INPUT_(%x%x%x%x%x%x%x%x)$')
    local control = hash and (tonumber(hash, 16) | 0x80000000) or PauseKeys.controls[name]
    if not control then return '' end
    local parts = {}
    for part in (GetControlInstructionalButton(2, control, true) or ''):gmatch('[^%%]+') do
        local kind, value = part:match('^(%a)_(.+)$')
        if kind == 't' then parts[#parts + 1] = value
        elseif kind == 'b' then parts[#parts + 1] = PauseKeys.buttons[tonumber(value)] or ('Key ' .. value) end
    end
    return table.concat(parts, ' + ')
end

local function snapshotData()
    if not PauseFrontend.ready then return nil end
    local epoch = PauseFrontend.epoch
    local length = read(call('F5_SNAPSHOT'), false, epoch)
    if not PauseValidation.finite(length, 2, 180000) then return nil end
    local chunks = {}
    for offset = 0, length - 1, 240 do
        local batch = {}
        for position = offset, math.min(offset + 180, length - 1), 60 do
            batch[#batch + 1] = { offset = position, handle = call('F5_CHUNK', position) }
        end
        for _, request in ipairs(batch) do
            local chunk = read(request.handle, true, epoch)
            if type(chunk) ~= 'string' or #chunk ~= math.min(60, length - request.offset) then return nil end
            chunks[#chunks + 1] = chunk
        end
    end
    local raw = table.concat(chunks)
    if #raw ~= length then return nil end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' or type(data.columns) ~= 'table' or #data.columns ~= 3 then return nil end
    if PauseFrontend.mode == 'settings' or PauseFrontend.mode == 'keys' then
        PauseFrontend.sequence = PauseFrontend.sequence + 1
        data.sequence = PauseFrontend.sequence
        data.pending = graphicsPending()
    end
    if PauseFrontend.mode == 'keys' then
        data.keys, data.labels = true, {}
        for index, row in ipairs(data.columns[2]) do data.labels[index] = { keyLabel(row[8]), row[9] == row[8] and row[9] ~= '' and '?' or keyLabel(row[9]) } end
    end
    if PauseFrontend.mode == 'settings' then
        local screen
        for _, row in ipairs(data.columns[1]) do
            if row[2] == 1131 then data.keybindsIndex = row[1] end
            if type(data.selection) == 'table' and row[1] == data.selection[1] then screen = row[2] end
        end
        data.keybinds = screen == 1131
        if data.keybinds then data.columns[2] = {} end
        data.graphics = screen == 1137 or screen == 1138
        if not data.graphics then
            data.note = screen == 1139 and data.memory or nil
            data.memory, data.memoryPercent = nil, nil
        end
    end
    PauseFrontend.snapshot, PauseFrontend.revision = data, data.version
    return data
end

function PauseFrontend.snapshotData()
    if PauseFrontend.reading then return nil end
    local epoch = PauseFrontend.epoch
    PauseFrontend.reading = epoch
    local ok, data = pcall(snapshotData)
    if PauseFrontend.reading == epoch then PauseFrontend.reading = nil end
    if not ok then print('[f5_pausemenu] ' .. tostring(data)) end
    return ok and data or nil
end

function PauseFrontend.focusMap(place, index)
    if PauseFrontend.mode ~= 'map' or not PauseFrontend.ready or PauseFrontend.warning then return { ok = false, error = 'Wait for the map to load.' } end
    local epoch, token, deadline = PauseFrontend.epoch, {}, GetGameTimer() + 7500
    PauseFrontend.mapFocus = token
    while PauseFrontend.reading and PauseFrontend.epoch == epoch and PauseFrontend.mapFocus == token and GetGameTimer() < deadline do Wait(0) end
    local snapshot = PauseFrontend.snapshotData()
    if PauseFrontend.epoch ~= epoch or PauseFrontend.mapFocus ~= token then return { ok = false, cancelled = true } end
    local row
    local colour = tonumber(place.colour:sub(2), 16)
    for _, entry in ipairs(snapshot and snapshot.columns[1] or {}) do
        if entry[2] == 1053 and entry[4] == place.sprite and entry[7] == place.name
            and entry[8] == ((colour >> 16) & 255) and entry[9] == ((colour >> 8) & 255) and entry[10] == (colour & 255) then row = entry break end
    end
    if not row or index >= (tonumber(row[12]) or 1) then
        PauseFrontend.mapFocus = nil
        return { ok = false, error = 'This blip is not in the native map legend.' }
    end
    send('F5_MAP_SELECT', row[1], index)
    local found = false
    while PauseFrontend.epoch == epoch and PauseFrontend.mapFocus == token and not PauseFrontend.warning and GetGameTimer() < deadline do
        Wait(0)
        if not DoesBlipExist(place.blip) then break end
        local point, coords = GetPauseMapPointerWorldPosition(), GetBlipInfoIdCoord(place.blip)
        if (point.x - coords.x) ^ 2 + (point.y - coords.y) ^ 2 <= 4 then found = true break end
    end
    if PauseFrontend.epoch ~= epoch or PauseFrontend.mapFocus ~= token then return { ok = false, cancelled = true } end
    PauseFrontend.mapFocus = nil
    return found and { ok = true, name = place.name } or { ok = false, error = 'The map could not locate this blip. Try again.' }
end

function PauseFrontend.update()
    if not PauseFrontend.ready or (PauseFrontend.mode ~= 'settings' and PauseFrontend.mode ~= 'keys') or PauseFrontend.busy or PauseFrontend.reading or PauseFrontend.warning then return end
    local epoch = PauseFrontend.epoch
    local revision = read(call('F5_VERSION'), false, epoch)
    local pending = graphicsPending()
    if revision and (revision ~= PauseFrontend.revision or not PauseFrontend.snapshot or pending ~= PauseFrontend.snapshot.pending) then
        local snapshot = PauseFrontend.snapshotData()
        if snapshot and PauseFrontend.epoch == epoch then SendNUIMessage({ type = 'settingsSnapshot', snapshot = snapshot }) end
    end
end

function PauseFrontend.select(data)
    if (PauseFrontend.mode ~= 'settings' and PauseFrontend.mode ~= 'keys') or not PauseFrontend.ready or PauseFrontend.busy or PauseFrontend.reading or PauseFrontend.warning then return { ok = false, error = 'Wait for the settings to load.' } end
    local snapshot = PauseFrontend.snapshot
    if not snapshot or data.version ~= snapshot.version then return { ok = false, snapshot = snapshot, error = 'Settings changed in the game. Select the option again.' } end
    if data.column ~= 0 and data.column ~= 1 then return { ok = false } end
    if not PauseValidation.finite(data.index, 0, 599) or data.index % 1 ~= 0 then return { ok = false } end
    local rows = snapshot.columns[data.column + 1]
    local target
    for _, row in ipairs(rows) do if row[1] == data.index then target = row break end end
    if not target or type(target[6]) ~= 'number' or target[6] <= 0 or target[6] == 2 then return { ok = false, error = 'This option is locked by the game.' } end
    if data.direction ~= nil and data.direction ~= -1 and data.direction ~= 1 then return { ok = false } end
    if data.direction and data.column ~= 1 then return { ok = false } end
    if (data.direction or data.value ~= nil) and (not PauseValidation.finite(target[3], 0, 999) or (target[4] ~= 1 and target[4] ~= 2 and target[4] ~= 4)) then return { ok = false, error = 'Open this option in the native GTA settings panel.' } end
    if data.value ~= nil then
        local maximum = target[4] == 1 and #target - 8 or (target[4] == 2 or target[4] == 4) and tonumber(target[8])
        if data.column ~= 1 or not maximum or not PauseValidation.finite(data.value, 0, maximum) or data.value % 1 ~= 0 or data.direction ~= nil then return { ok = false } end
    end
    PauseFrontend.busy = true
    local epoch = PauseFrontend.epoch
    if data.value ~= nil then send('F5_VALUE', data.column, data.index, data.value)
    elseif data.direction then send('F5_STEP', data.column, data.index, data.direction)
    else send('F5_SELECT', data.column, data.index) end
    Wait(180)
    local result = PauseFrontend.epoch == epoch and PauseFrontend.snapshotData() or nil
    if PauseFrontend.epoch == epoch then PauseFrontend.busy = false end
    return result and { ok = true, snapshot = result } or { ok = false, error = 'The game has not returned the new value. Try again.' }
end

function PauseFrontend.apply()
    if PauseFrontend.mode ~= 'settings' or not PauseFrontend.ready then return { ok = false } end
    if PauseFrontend.busy or IsWarningMessageActive() then return { ok = false } end
    if not graphicsPending() then
        return { ok = false, error = 'GTA reports no pending graphics changes.' }
    end
    local epoch = PauseFrontend.epoch
    PauseFrontend.busy, PauseFrontend.applying = true, true
    SetNuiFocus(false, false)
    Wait(0)
    if PauseFrontend.epoch ~= epoch then return { ok = false, cancelled = true } end
    local pulse = { control = 203, group = 2, frames = 2, release = true }
    PauseFrontend.pulse = pulse
    local deadline = GetGameTimer() + 2000
    local pending, warning
    repeat
        Wait(0)
        if PauseFrontend.epoch ~= epoch then return { ok = false, cancelled = true } end
        pending, warning = graphicsPending(), IsWarningMessageActive()
    until warning or (pulse.frames <= 0 and not pending) or GetGameTimer() >= deadline
    PauseFrontend.pulse = nil
    PauseFrontend.busy, PauseFrontend.applying = false, false
    PauseFrontend.revision = -1
    SetNuiFocus(not warning, not warning)
    if warning then return { ok = true, confirmation = true } end
    return not pending and { ok = true } or { ok = false, error = 'GTA did not acknowledge Apply. Your graphics changes are still pending.' }
end

local function press(control, epoch)
    PauseFrontend.pulse = { control = control, group = 2, frames = 2, release = true }
    while PauseFrontend.pulse and PauseFrontend.epoch == epoch do Wait(0) end
    Wait(150)
    return PauseFrontend.epoch == epoch
end

function PauseFrontend.activate(data)
    local snapshot = PauseFrontend.snapshot
    local target
    for _, row in ipairs(PauseFrontend.mode == 'settings' and snapshot and snapshot.columns[2] or {}) do
        if row[1] == data.index then target = row break end
    end
    if not target or target[4] == 1 or target[4] == 2 or target[4] == 4 or target[4] == 6 then return { ok = false } end
    local selected = PauseFrontend.select({ version = data.version, column = 1, index = data.index })
    if not selected.ok then return selected end
    if not press(201, PauseFrontend.epoch) then return { ok = false, cancelled = true } end
    PauseFrontend.close(true)
    return { ok = true }
end

local function keyState(index, epoch)
    return read(call('F5_ROW_TYPE', index), false, epoch, 250)
end

local function keyTarget(data)
    if PauseFrontend.mode ~= 'keys' or not PauseFrontend.ready or PauseFrontend.busy or PauseFrontend.reading or PauseFrontend.warning then return nil, { ok = false, error = 'Wait for the key bindings to load.' } end
    local snapshot = PauseFrontend.snapshot
    if not snapshot or data.version ~= snapshot.version then return nil, { ok = false, snapshot = snapshot, error = 'Key bindings changed in the game. Select the key again.' } end
    if data.slot ~= 0 and data.slot ~= 1 then return nil, { ok = false } end
    if not PauseValidation.finite(data.index, 0, 599) or data.index % 1 ~= 0 then return nil, { ok = false } end
    for _, row in ipairs(snapshot.columns[2]) do
        if row[1] == data.index then
            if type(row[6]) ~= 'number' or row[6] <= 0 or row[4] ~= 0 then return nil, { ok = false, error = 'This binding is locked by the game.' } end
            return snapshot
        end
    end
    return nil, { ok = false, error = 'This binding is no longer available.' }
end

function PauseFrontend.bind(data)
    local snapshot, failure = keyTarget(data)
    if not snapshot then return failure end
    local epoch = PauseFrontend.epoch
    local category = snapshot.selection and snapshot.selection[1]
    local listening = data.slot + 1
    PauseFrontend.busy = true
    send('F5_KEY', data.index, listening, 1)
    local current
    local deadline = GetGameTimer() + 1500
    repeat
        Wait(0)
        if PauseFrontend.epoch ~= epoch then return { ok = false, cancelled = true } end
        current = keyState(data.index, epoch)
    until current == listening or GetGameTimer() >= deadline
    if current ~= listening then
        PauseFrontend.busy = false
        return { ok = false, snapshot = PauseFrontend.snapshotData(), error = 'The game did not start listening for a key. Try again.' }
    end
    local focused = true
    deadline = GetGameTimer() + 5000
    while true do
        Wait(0)
        if PauseFrontend.epoch ~= epoch then return { ok = false, cancelled = true } end
        if IsWarningMessageActive() then
            focused = true
            deadline = GetGameTimer() + 5000
        else
            current = keyState(data.index, epoch)
            if current ~= nil and current ~= listening then break end
            if GetGameTimer() >= deadline then break end
            if focused then
                SetNuiFocus(false, false)
                focused = false
            end
        end
    end
    if current ~= listening then
        PauseFrontend.busy = false
        SetNuiFocus(true, true)
        return { ok = true, snapshot = PauseFrontend.snapshotData() }
    end
    local reopened = PauseFrontend.open('keys')
    if not reopened.ok then return reopened end
    if category then send('F5_SELECT', 0, category) Wait(200) end
    SetNuiFocus(true, true)
    return { ok = false, snapshot = PauseFrontend.snapshotData(), error = 'No key was pressed. The binding is unchanged.' }
end

function PauseFrontend.unbind(data)
    local snapshot, failure = keyTarget(data)
    if not snapshot then return failure end
    local epoch = PauseFrontend.epoch
    PauseFrontend.busy = true
    send('F5_KEY', data.index, data.slot + 1, 0)
    Wait(150)
    if not press(214, epoch) then return { ok = false, cancelled = true } end
    Wait(200)
    PauseFrontend.busy = false
    return { ok = true, snapshot = PauseFrontend.snapshotData() }
end
