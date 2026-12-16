PauseBlips = { revision = 0 }
local entries, queue, pending = {}, {}, {}
local head, tail, movie, requestedAt, retryAt = 1, 0, nil, 0, 0

local function matches(entry)
    return entries[entry.blip] == entry and DoesBlipExist(entry.blip)
        and GetBlipSprite(entry.blip) == entry.sprite
        and GetBlipInfoIdType(entry.blip) == entry.kind
        and GetBlipInfoIdEntityIndex(entry.blip) == entry.entity
end

local function release()
    if movie then SetScaleformMovieAsNoLongerNeeded(movie) movie = nil end
end

local function failed(reason)
    release()
    retryAt = GetGameTimer() + 30000
    for _, entry in pairs(entries) do entry.pending = false end
    queue, pending, head, tail = {}, {}, 1, 0
    print('[f5_pausemenu] Blip name reader: ' .. reason .. '. Retrying on demand in 30 seconds.')
end

function PauseBlips.cachedName(blip)
    local entry = entries[blip]
    return entry and matches(entry) and entry.name or 'Unnamed blip'
end

function PauseBlips.loading(places)
    for _, place in ipairs(places) do
        local entry = entries[place.blip]
        if entry and entry.pending and entry.nextRead == 0 then return true end
    end
    return false
end

function PauseBlips.name(blip)
    if not DoesBlipExist(blip) then entries[blip] = nil return 'Unnamed blip' end
    local entry = entries[blip]
    if not entry or not matches(entry) then
        entry = { blip = blip, sprite = GetBlipSprite(blip), kind = GetBlipInfoIdType(blip), entity = GetBlipInfoIdEntityIndex(blip), nextRead = 0 }
        entries[blip] = entry
    end
    local now = GetGameTimer()
    if not entry.pending and now >= entry.nextRead and now >= retryAt then
        entry.pending = true
        tail = tail + 1
        queue[tail] = entry
    end
    return entry.name or 'Unnamed blip'
end

function PauseBlips.retain(seen)
    for blip in pairs(entries) do if not seen[blip] or not DoesBlipExist(blip) then entries[blip] = nil end end
end

CreateThread(function()
    while true do
        local now = GetGameTimer()
        local active = head <= tail or #pending > 0
        if active then
            if not movie then movie, requestedAt = RequestScaleformMovie('f5_blip_names'), now end
            if HasScaleformMovieLoaded(movie) then
                DrawScaleformMovieFullscreen(movie, 255, 255, 255, 0, 0)
                for index = #pending, 1, -1 do
                    local request = pending[index]
                    if IsScaleformMovieMethodReturnValueReady(request.result) then
                        local name = GetScaleformMovieMethodReturnValueString(request.result)
                        local entry = request.entry
                        if matches(entry) then
                            if type(name) == 'string' and #name <= 2048 then
                                name = name:gsub('~n~', ' '):gsub('~[%w_]+~', ''):gsub('[%c]', ' '):match('^%s*(.-)%s*$')
                                if name == '' or name == 'NULL' or name == 'undefined' then name = nil end
                            else
                                name = nil
                            end
                            if entry.name ~= name then entry.name, PauseBlips.revision = name, PauseBlips.revision + 1 end
                            entry.pending, entry.nextRead = false, now + 5000
                        end
                        table.remove(pending, index)
                    elseif now - request.startedAt >= 2000 then
                        failed('Scaleform return timeout')
                        break
                    end
                end
                local budget = 4 - #pending
                while movie and head <= tail and budget > 0 do
                    local entry = queue[head]
                    queue[head], head = nil, head + 1
                    if matches(entry) then
                        if not BeginScaleformMovieMethod(movie, 'READ_NAME') then failed('READ_NAME unavailable') break end
                        BeginTextCommandScaleformString('STRING')
                        AddTextComponentSubstringBlipName(entry.blip)
                        EndTextCommandScaleformString()
                        pending[#pending + 1] = { entry = entry, result = EndScaleformMovieMethodReturnValue(), startedAt = now }
                        budget = budget - 1
                    end
                end
                if head > tail then queue, head, tail = {}, 1, 0 end
            elseif now - requestedAt >= 5000 then
                failed('Scaleform load timeout')
            end
        end
        Wait(active and 0 or 250)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then release() end
end)

function PauseBlips.appearance(blip, captured, blipAlpha)
    local colour = GetBlipColour(blip)
    local red, green, blue, alpha
    if colour < 0 or colour > 255 then
        red, green, blue, alpha = (colour >> 24) & 255, (colour >> 16) & 255, (colour >> 8) & 255, colour & 255
    else
        red, green, blue, alpha = GetHudColour(GetBlipHudColour(blip))
    end
    local style = {
        red = red, green = green, blue = blue, alpha = math.floor((blipAlpha or GetBlipAlpha(blip)) * alpha / 255),
        scaleX = 1.0, scaleY = 1.0, rotation = GetBlipRotation(blip),
        flashing = IsBlipFlashing(blip), flashAt = 0, flashInterval = 500
    }
    style.flashing = style.flashing == true or style.flashing == 1
    if captured == nil then captured = PauseBlipCapture and PauseBlipCapture.get(blip) end
    if captured then
        style.scaleX, style.scaleY = captured.scaleX, captured.scaleY
        style.number, style.heading = captured.number, captured.heading
    end
    return style
end

function PauseBlips.describe(blip)
    local style = PauseBlips.appearance(blip)
    style.name = PauseBlips.name(blip)
    style.colour = string.format('#%02x%02x%02x', style.red, style.green, style.blue)
    return style
end
