PauseMap = { places = {}, postals = {}, hidden = {}, route = {}, routeStatus = 'idle' }
local byId = {}
local maxSprite = 921
local textureDictionary, textureName
local textures = {}
local drawnMarkers = {}
local routeBlip
local routeOnFoot
local routeStartedAt
local distanceMetrics
local interaction = { sequence = 0 }
local selectedAt
local nativeMasks = {}

function PauseMap.resetInteraction()
    interaction = { sequence = 0 }
    PauseMap.hover = nil
end

function PauseMap.interact(data)
    if not PauseValidation.finite(data.sequence, 1, 2147483647) or data.sequence <= interaction.sequence or type(data.surface) ~= 'boolean' or type(data.reducedMotion) ~= 'boolean' then return end
    if data.place ~= nil and (type(data.place) ~= 'string' or #data.place > 100) then return end
    interaction = { sequence = data.sequence, surface = data.surface, place = data.place, reducedMotion = data.reducedMotion }
end

local function byName(a, b) return a.name == b.name and a.id < b.id or a.name < b.name end
local function rgb(hex) return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) end
local function hitMarker(markers, x, y, width, height)
    local selected, nearest
    for _, marker in ipairs(markers) do
        local dx, dy = math.abs((x - marker.x) * width), math.abs((y - marker.y) * height)
        local distance = dx * dx + dy * dy
        if dx <= marker.radiusX and dy <= marker.radiusY and (not nearest or distance < nearest) then selected, nearest = marker, distance end
    end
    return selected
end

local function prepareTextures()
    if textureDictionary then return end
    textureName = GetCurrentResourceName() .. '_blips'
    textureDictionary = CreateRuntimeTxd(textureName)
    CreateRuntimeTextureFromImage(textureDictionary, 'fallback', 'html/assets/blips/radar_level.png')
end

function PauseMap.texture(data)
    if not PauseValidation.finite(data.sprite, 0, maxSprite) or data.sprite % 1 ~= 0 or type(data.image) ~= 'string' or #data.image > 32768 or not data.image:match('^data:image/png;base64,[%w+/=]+$') then return { ok = false } end
    prepareTextures()
    local existing = textures[data.sprite]
    if existing then return { ok = SetRuntimeTextureImage(existing, data.image) } end
    local handle = CreateRuntimeTextureFromImage(textureDictionary, tostring(data.sprite), data.image)
    if not handle or handle == 0 then return { ok = false } end
    textures[data.sprite] = handle
    return { ok = true }
end

local function validCoords(coords)
    return type(coords) == 'table' and PauseValidation.finite(coords.x, -5000, 5000) and PauseValidation.finite(coords.y, -5000, 9000) and PauseValidation.finite(coords.z or 30, -200, 2000)
end

local function liveBlip(blip, player)
    if not blip or not DoesBlipExist(blip) or blip == (player or GetMainPlayerBlipId()) then return false end
    local alpha = GetBlipAlpha(blip)
    if alpha <= 0 then return false end
    local kind, display = GetBlipInfoIdType(blip), GetBlipInfoIdDisplay(blip)
    local masked = nativeMasks[blip]
    if masked and display == 5 and GetBlipSprite(blip) == masked.sprite then display = masked.display end
    return (kind == 1 or kind == 2 or kind == 3 or kind == 4 or kind == 6) and (display == 2 or display == 3 or display == 4 or display == 6 or display == 8 or display >= 10), alpha
end

function PauseMap.nativeVisibility(active)
    local hidden = {}
    if active then
        for _, place in ipairs(PauseMap.places) do
            if place.blip and PauseMap.hidden[place.category] and place.sprite ~= 8 and place.blip ~= GetMainPlayerBlipId() then hidden[place.blip] = place end
        end
    end
    for blip, original in pairs(nativeMasks) do
        if not hidden[blip] or not DoesBlipExist(blip) or GetBlipSprite(blip) ~= original.sprite or GetBlipInfoIdDisplay(blip) ~= 5 then
            if DoesBlipExist(blip) and GetBlipSprite(blip) == original.sprite and GetBlipInfoIdDisplay(blip) == 5 then SetBlipDisplay(blip, original.display) end
            nativeMasks[blip] = nil
        end
    end
    for blip, place in pairs(hidden) do
        if DoesBlipExist(blip) and not nativeMasks[blip] then
            nativeMasks[blip] = { display = GetBlipInfoIdDisplay(blip), sprite = GetBlipSprite(blip) }
            SetBlipDisplay(blip, 5)
        end
    end
end

for index, postal in ipairs(Config.Postals) do
    if validCoords(postal) and (type(postal.code) == 'string' or type(postal.code) == 'number') then
        PauseMap.postals[#PauseMap.postals + 1] = { id = 'postal:' .. index, name = 'Postal ' .. tostring(postal.code), code = tostring(postal.code), coords = { x = postal.x, y = postal.y, z = postal.z or 30.0 }, sprite = 8, category = 'Postal codes' }
    end
end

function PauseMap.refresh()
    while PauseMap.refreshing do Wait(0) end
    PauseMap.refreshing, PauseMap.lastRefreshAt = true, GetGameTimer()
    local namesRevision = PauseBlips.revision
    local places, seen = {}, {}
    local origin = Config.MapMode == 'native' and GetEntityCoords(PlayerPedId())
    local work = 0
    for sprite = 1, maxSprite do
        if sprite ~= 8 then
            local blip = GetFirstBlipInfoId(sprite)
            local handles = {}
            while DoesBlipExist(blip) and #handles < 1000 do
                handles[#handles + 1] = blip
                blip = GetNextBlipInfoId(sprite)
            end
            for _, blip in ipairs(handles) do
                if not seen[blip] and liveBlip(blip) then
                    local actualSprite = GetBlipSprite(blip)
                    local coords = GetBlipInfoIdCoord(blip)
                    local style = PauseBlips.describe(blip)
                    places[#places + 1] = { id = 'blip:' .. blip, blip = blip, name = style.name, category = style.name, sprite = actualSprite, colour = style.colour, alpha = style.alpha, scaleX = style.scaleX, scaleY = style.scaleY, coords = { x = coords.x, y = coords.y, z = coords.z } }
                    if origin then places[#places].distance = math.floor(math.sqrt((coords.x - origin.x) ^ 2 + (coords.y - origin.y) ^ 2) + .5) end
                    seen[blip] = true
                end
                work = work + 1
                if work >= 64 then Wait(0) work = 0 end
            end
        end
        work = work + 1
        if work >= 64 then Wait(0) work = 0 end
    end
    table.sort(places, byName)
    local changed = #places ~= #PauseMap.places
    for index, place in ipairs(places) do
        local previous = PauseMap.places[index]
        if not previous or previous.id ~= place.id or previous.sprite ~= place.sprite or previous.name ~= place.name or previous.colour ~= place.colour or previous.alpha ~= place.alpha or previous.scaleX ~= place.scaleX or previous.scaleY ~= place.scaleY or previous.distance ~= place.distance then changed = true break end
    end
    PauseMap.places, byId = places, {}
    for _, place in ipairs(places) do byId[place.id] = place end
    for _, postal in ipairs(PauseMap.postals) do byId[postal.id] = postal end
    PauseBlips.retain(seen)
    PauseMap.namesRevision = namesRevision
    PauseSurface.retain(byId)
    PauseMap.refreshing = false
    return { places = places, postals = PauseMap.postals, changed = changed }
end

function PauseMap.refreshNames()
    local changed = false
    for _, place in ipairs(PauseMap.places) do
        local name = PauseBlips.cachedName(place.blip)
        if name ~= place.name then
            place.name, place.category, changed = name, name, true
        end
    end
    if changed then table.sort(PauseMap.places, byName) end
    PauseMap.namesRevision = PauseBlips.revision
    return { places = PauseMap.places, changed = changed }
end

function PauseMap.select(id, native, waypoint)
    local place = byId[id]
    if not place then return { ok = false, error = 'This place is no longer available. Reopen the map to refresh.' } end
    if place.blip then
        if not liveBlip(place.blip) then return { ok = false, error = 'This blip is no longer available.' } end
        local coords = GetBlipInfoIdCoord(place.blip)
        place.coords = { x = coords.x, y = coords.y, z = coords.z }
    end
    if native and not waypoint then
        if not place.blip then return { ok = false, error = 'This postal has no map blip. Double-click to set a waypoint.' } end
        local index, blip = 0, GetFirstBlipInfoId(place.sprite)
        while DoesBlipExist(blip) and blip ~= place.blip do
            local member = byId['blip:' .. blip]
            if member and member.name == place.name and member.colour == place.colour then index = index + 1 end
            blip = GetNextBlipInfoId(place.sprite)
        end
        return PauseFrontend.focusMap(place, index)
    end
    if native then
        PauseFrontend.mapFocus = nil
        local blip = GetFirstBlipInfoId(8)
        if DoesBlipExist(blip) then
            local coords = GetBlipInfoIdCoord(blip)
            if (coords.x - place.coords.x) ^ 2 + (coords.y - place.coords.y) ^ 2 <= 4 then
                PauseMap.clear()
                return { ok = true, hasWaypoint = false, name = place.name }
            end
        end
    end
    if not native then PauseCamera.locate(place.coords) end
    PauseMap.setWaypoint(place.coords)
    PauseMap.destination = place.name
    return { ok = true, hasWaypoint = true, name = place.name }
end

function PauseMap.nearest(point, radius)
    local id, nearest
    for _, place in ipairs(PauseMap.places) do
        if not PauseMap.hidden[place.category] and liveBlip(place.blip) then
            local coords = GetBlipInfoIdCoord(place.blip)
            local distance = (coords.x - point.x) ^ 2 + (coords.y - point.y) ^ 2
            if distance <= radius * radius and (not nearest or distance < nearest) then id, nearest = place.id, distance end
        end
    end
    return id
end

function PauseMap.releaseRoute()
    if routeOnFoot then
        ClearGpsMultiRoute()
    elseif routeBlip and DoesBlipExist(routeBlip) then
        SetBlipRoute(routeBlip, false)
    end
    routeBlip, routeOnFoot = nil, nil
    routeStartedAt, PauseMap.routeStatus = nil, 'idle'
    PauseMap.route, PauseMap.distance = {}, nil
    PauseMap.lastRouteAt = 0
end

function PauseMap.setWaypoint(coords)
    PauseMap.releaseRoute()
    SetNewWaypoint(coords.x, coords.y)
    PauseMap.waypoint = { x = coords.x, y = coords.y, z = coords.z }
    routeStartedAt, PauseMap.routeStatus = GetGameTimer(), 'calculating'
    selectedAt, PauseMap.destination = routeStartedAt, nil
end

function PauseMap.clear()
    PauseMap.releaseRoute()
    SetWaypointOff()
    PauseMap.route, PauseMap.waypoint, PauseMap.distance = {}, nil, nil
    PauseMap.destination = nil
end

function PauseMap.click(x, y)
    if not PauseValidation.finite(x, 0, 1) or not PauseValidation.finite(y, 0, 1) or not PauseCamera.cam or PauseCamera.transitioning then
        return { ok = false, error = 'Wait for the camera to arrive.' }
    end
    local width, height = GetActiveScreenResolution()
    local selected = hitMarker(drawnMarkers, x, y, width, height)
    if selected then return PauseMap.select(selected.id) end
    local camera = PauseCamera.cam
    local position, rotation = GetCamCoord(camera), GetCamRot(camera, 2)
    local pitch, yaw = math.rad(rotation.x), math.rad(rotation.z)
    local tangent = math.tan(math.rad(GetCamFov(camera)) / 2)
    local horizontal, vertical = (x * 2 - 1) * tangent * width / height, (1 - y * 2) * tangent
    local forward = vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    local right = vector3(math.cos(yaw), math.sin(yaw), 0.0)
    local up = vector3(math.sin(yaw) * math.sin(pitch), -math.cos(yaw) * math.sin(pitch), math.cos(pitch))
    local destination = position + (forward + right * horizontal + up * vertical) * 15000.0
    local ray = StartShapeTestRay(position.x, position.y, position.z, destination.x, destination.y, destination.z, 17, PlayerPedId(), 7)
    local status, hit, coords
    local deadline = GetGameTimer() + 400
    repeat
        Wait(0)
        status, hit, coords = GetShapeTestResult(ray)
    until status ~= 1 or GetGameTimer() > deadline
    if PauseCamera.cam ~= camera or PauseCamera.mode ~= 'map' then return { ok = false, error = 'Map closed.' } end
    if status == 2 and (hit == 1 or hit == true) then
        PauseMap.setWaypoint(coords)
        return { ok = true }
    end
    return { ok = false, error = 'Terrain is not loaded here. Zoom in and try again.' }
end

local function projectionFrame()
    local right, forward, up, position = GetCamMatrix(PauseCamera.cam)
    local width, height = GetActiveScreenResolution()
    return { right = right, forward = forward, up = up, position = position, width = width, height = height, tangent = math.tan(math.rad(GetCamFov(PauseCamera.cam)) / 2) }
end

local function project(coords, frame, padding)
    local dx, dy, dz = coords.x - frame.position.x, coords.y - frame.position.y, coords.z - frame.position.z
    local depth = dx * frame.forward.x + dy * frame.forward.y + dz * frame.forward.z
    if depth <= .1 then return end
    local span = depth * frame.tangent
    local x = .5 + (dx * frame.right.x + dy * frame.right.y + dz * frame.right.z) / (2 * span * frame.width / frame.height)
    local y = .5 - (dx * frame.up.x + dy * frame.up.y + dz * frame.up.z) / (2 * span)
    local marginX, marginY = (padding or 0) / frame.width, (padding or 0) / frame.height
    if x >= -marginX and x <= 1 + marginX and y >= -marginY and y <= 1 + marginY then return { x = x, y = y, depth = depth } end
end

local function drawRoute(frame, preferences)
    if not preferences or not preferences.route or #PauseMap.route < 2 then return end
    local colour = preferences.routeColor == 'white' and '#ffffff' or preferences.routeColor == 'blue' and '#66c4ef' or preferences.accent
    local red, green, blue = rgb(colour)
    local pixels = 5 * math.min(frame.width / 1920, frame.height / 1080)
    local halfWidth = pixels / frame.height * frame.tangent
    local function edge(coords, point, normal)
        local center = vector3(coords.x, coords.y, coords.z)
        local offset = normal * (halfWidth * point.depth)
        local elevation = frame.position.z - center.z
        if elevation > 0 then
            local scale = (elevation - math.min(.05, elevation * .001)) / (elevation + math.abs(offset.z))
            center = frame.position + (center - frame.position) * scale
            offset = offset * scale
        end
        return center + offset, center - offset, center
    end
    local function triangle(a, b, c)
        local abx, aby, abz = b.x - a.x, b.y - a.y, b.z - a.z
        local acx, acy, acz = c.x - a.x, c.y - a.y, c.z - a.z
        local facing = (aby * acz - abz * acy) * (frame.position.x - a.x)
            + (abz * acx - abx * acz) * (frame.position.y - a.y) + (abx * acy - aby * acx) * (frame.position.z - a.z)
        if facing == 0 then return end
        if facing < 0 then b, c = c, b end
        DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, red, green, blue, 255)
    end
    local previousLeft, previousRight, previousNormal
    local a = project(PauseMap.route[1], frame, math.huge)
    local marginX, marginY = pixels / frame.width, pixels / frame.height
    for index = 2, #PauseMap.route do
        local from, to = PauseMap.route[index - 1], PauseMap.route[index]
        local b = project(to, frame, math.huge)
        if a and b and math.max(a.x, b.x) >= -marginX and math.min(a.x, b.x) <= 1 + marginX
            and math.max(a.y, b.y) >= -marginY and math.min(a.y, b.y) <= 1 + marginY then
            local dx, dy = (b.x - a.x) * frame.width, (b.y - a.y) * frame.height
            local length = math.sqrt(dx * dx + dy * dy)
            if length > .001 then
                local normal = frame.right * (-dy / length) - frame.up * (dx / length)
                local leftA, rightA, center
                if previousNormal and previousNormal.x == normal.x and previousNormal.y == normal.y and previousNormal.z == normal.z then
                    leftA, rightA = previousLeft, previousRight
                else
                    leftA, rightA, center = edge(from, a, normal)
                end
                local leftB, rightB = edge(to, b, normal)
                triangle(leftA, leftB, rightA)
                triangle(rightA, leftB, rightB)
                if previousLeft and center then
                    triangle(center, previousLeft, leftA)
                    triangle(center, rightA, previousRight)
                end
                previousLeft, previousRight, previousNormal = leftB, rightB, normal
            else
                previousLeft, previousRight, previousNormal = nil, nil, nil
            end
        else
            previousLeft, previousRight, previousNormal = nil, nil, nil
        end
        a = b
    end
end

local function routeLabel()
    local distance = PauseMap.distance
    if distance then return distance >= 1000 and ('%.1f km'):format(distance / 1000) or ('%d m'):format(math.floor(distance + .5)) end
    return PauseMap.routeStatus == 'unavailable' and 'GPS unavailable. Try a nearby road.' or 'Calculating route...'
end

local function drawDistance(coords, frame)
    local label = routeLabel()
    local scale = math.min(frame.width / 1920, frame.height / 1080)
    SetDrawOrigin(coords.x, coords.y, coords.z, 0)
    SetTextFont(0)
    SetTextScale(0.0, .22 * scale)
    SetTextColour(255, 255, 255, 255)
    SetTextCentre(true)
    if not distanceMetrics or distanceMetrics.label ~= label or distanceMetrics.width ~= frame.width or distanceMetrics.height ~= frame.height then
        BeginTextCommandGetWidth('STRING')
        AddTextComponentSubstringPlayerName(label)
        distanceMetrics = { label = label, width = frame.width, height = frame.height, textWidth = EndTextCommandGetWidth(true) }
    end
    local width = distanceMetrics.textWidth
    DrawRect(0.0, 26 * scale / frame.height, width + 12 * scale / frame.width, 20 * scale / frame.height, 24, 59, 80, 255)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandDisplayText(0.0, 17 * scale / frame.height)
    ClearDrawOrigin()
end

local function drawFocus(coords, point, frame, red, green, blue, alpha, spread)
    local scale = math.min(frame.width / 1920, frame.height / 1080)
    local unit = 2 * point.depth * frame.tangent / frame.height
    local halfX, halfY = point.radiusX + spread * scale, point.radiusY + spread * scale
    local right, up = frame.right * unit, frame.up * unit
    local center = vector3(coords.x, coords.y, coords.z)
    local elevation = frame.position.z - center.z
    if elevation > 0 then
        local depthScale = (elevation - math.min(.3, elevation * .001)) / (elevation + math.abs(right.z) * halfX + math.abs(up.z) * halfY)
        center = frame.position + (center - frame.position) * depthScale
        right, up = right * depthScale, up * depthScale
    end
    local function bar(x1, y1, x2, y2)
        local a, b = center + right * x1 + up * y2, center + right * x1 + up * y1
        local c, d = center + right * x2 + up * y2, center + right * x2 + up * y1
        DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, red, green, blue, alpha)
        DrawPoly(c.x, c.y, c.z, b.x, b.y, b.z, d.x, d.y, d.z, red, green, blue, alpha)
    end
    for _, x in ipairs({ -1, 1 }) do
        for _, y in ipairs({ -1, 1 }) do
            local left, bottom = x < 0 and -halfX or halfX - 7 * scale, y < 0 and -halfY or halfY - 1.5 * scale
            bar(left, bottom, left + 7 * scale, bottom + 1.5 * scale)
            left, bottom = x < 0 and -halfX or halfX - 1.5 * scale, y < 0 and -halfY or halfY - 7 * scale
            bar(left, bottom, left + 1.5 * scale, bottom + 7 * scale)
        end
    end
end

function PauseMap.draw(preferences)
    prepareTextures()
    drawnMarkers = {}
    local frame = projectionFrame()
    local width, height = frame.width, frame.height
    local scale = math.min(width / 1920, height / 1080)
    local now, player, ped = GetGameTimer(), GetMainPlayerBlipId(), PlayerPedId()
    local reducedMotion = preferences and preferences.reducedMotion or interaction.reducedMotion
    local accent = preferences and preferences.accent or '#66c4ef'
    local accentRed, accentGreen, accentBlue = rgb(accent)
    local focus
    local yaw = GetCamRot(PauseCamera.cam, 2).z
    DrawRect(.5, .5, 1.0, 1.0, 4, 12, 22, 56)
    drawRoute(frame, preferences)
    local function sprite(coords, id, size, heading, key, style, point)
        local red, green, blue, alpha = 255, 255, 255, 255
        local sizeX, sizeY = 1, 1
        if style then
            red, green, blue, alpha = style.red, style.green, style.blue, style.alpha
            sizeX, sizeY = style.scaleX, style.scaleY
            if style.flashing and math.floor((now - style.flashAt) / style.flashInterval) % 2 ~= 0 then return end
        end
        if alpha <= 0 or sizeX <= 0 or sizeY <= 0 then return end
        if key == 'player' and preferences and not reducedMotion then alpha = math.floor(alpha * (.86 + .14 * math.cos(now * math.pi * 2 / 2200))) end
        local padding = size * scale * math.max(sizeX, sizeY)
        if not point then
            coords = PauseSurface.resolve(key, coords, project(coords, frame, padding) ~= nil, now)
            if not coords then return end
            point = project(coords, frame, padding)
            if not point then return end
        end
        local half = size * scale / height * point.depth * frame.tangent
        local angle = math.rad(heading or 0.0)
        local cosine, sine = math.cos(angle), math.sin(angle)
        point.radiusX = math.max(16 * scale, size * scale * (math.abs(cosine) * sizeX + math.abs(sine) * sizeY) * .5)
        point.radiusY = math.max(16 * scale, size * scale * (math.abs(sine) * sizeX + math.abs(cosine) * sizeY) * .5)
        local right = (frame.right * cosine - frame.up * sine) * (half * sizeX)
        local up = (frame.right * sine + frame.up * cosine) * (half * sizeY)
        local center = vector3(coords.x, coords.y, coords.z)
        local elevation = frame.position.z - center.z
        if elevation > 0 then
            local extent = style and style.heading and 1.6 or 1.0
            local depthScale = (elevation - math.min(.25, elevation * .001)) / (elevation + (math.abs(right.z) + math.abs(up.z)) * extent)
            center = frame.position + (center - frame.position) * depthScale
            right, up = right * depthScale, up * depthScale
        end
        local topLeft, bottomLeft = center - right + up, center - right - up
        local topRight, bottomRight = center + right + up, center + right - up
        local texture = textures[id] and tostring(id) or 'fallback'
        if key == 'waypoint' and preferences then
            local progress = reducedMotion and 1 or math.min(1, (now - (selectedAt or now - 600)) / 600)
            drawFocus(coords, point, frame, accentRed, accentGreen, accentBlue, 210, 5 + 12 * (1 - progress) ^ 3)
        end
        if style and style.heading then
            local tip, left, rightEdge = center + up * 1.6, center + up * 1.05 - right * .3, center + up * 1.05 + right * .3
            DrawPoly(tip.x, tip.y, tip.z, left.x, left.y, left.z, rightEdge.x, rightEdge.y, rightEdge.z, 255, 255, 255, alpha)
            DrawPoly(tip.x, tip.y, tip.z, rightEdge.x, rightEdge.y, rightEdge.z, left.x, left.y, left.z, 255, 255, 255, alpha)
        end
        Citizen.InvokeNative(0x29280002282F1928, topLeft.x, topLeft.y, topLeft.z, bottomLeft.x, bottomLeft.y, bottomLeft.z, topRight.x, topRight.y, topRight.z, red, green, blue, alpha, textureName, texture, 0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0, 0.0, 1.0)
        Citizen.InvokeNative(0x29280002282F1928, topRight.x, topRight.y, topRight.z, bottomLeft.x, bottomLeft.y, bottomLeft.z, bottomRight.x, bottomRight.y, bottomRight.z, red, green, blue, alpha, textureName, texture, 1.0, 0.0, 1.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0)
        if style and style.number then
            SetTextFont(0)
            SetTextScale(0.0, .24 * scale)
            SetTextColour(255, 255, 255, alpha)
            SetTextCentre(true)
            SetTextOutline()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentInteger(style.number)
            EndTextCommandDisplayText(point.x, point.y - 7 * scale / height)
        end
        return point, coords
    end
    for _, place in ipairs(PauseMap.places) do
        local live, alpha
        if not PauseMap.hidden[place.category] then live, alpha = liveBlip(place.blip, player) end
        if live then
            local coords = GetBlipInfoIdCoord(place.blip)
            local captured = PauseBlipCapture and PauseBlipCapture.get(place.blip, now)
            local padding = 28 * scale * (captured and math.max(captured.scaleX, captured.scaleY) or 1)
            coords = PauseSurface.resolve(place.id, coords, project(coords, frame, padding) ~= nil, now)
            local point = coords and project(coords, frame, padding)
            if point then
                local style = PauseBlips.appearance(place.blip, captured or false, alpha)
                local heading = style.rotation == 0 and 0 or yaw - style.rotation
                point = sprite(coords, GetBlipSprite(place.blip), 28, heading, place.id, style, point)
                if point then
                    point.id = place.id
                    point.coords, point.name = coords, place.name
                    drawnMarkers[#drawnMarkers + 1] = point
                    if interaction.place == place.id then focus = point end
                end
            end
        end
    end
    if interaction.surface and not PauseCamera.transitioning then
        local x, y = GetNuiCursorPosition()
        focus = hitMarker(drawnMarkers, x / width, y / height, width, height)
    end
    if focus and not PauseCamera.transitioning then
        drawFocus(focus.coords, focus, frame, accentRed, accentGreen, accentBlue, 255, 5)
        PauseMap.hover = { id = focus.id, name = focus.name }
    else
        PauseMap.hover = nil
    end
    if PauseMap.waypoint and IsWaypointActive() then
        local waypoint = GetFirstBlipInfoId(8)
        if DoesBlipExist(waypoint) then
            local point, coords = sprite(GetBlipInfoIdCoord(waypoint), GetBlipSprite(waypoint), 32, 0, 'waypoint', PauseBlips.appearance(waypoint))
            if point then drawDistance(coords, frame) end
        end
    end
    local playerExists = DoesBlipExist(player)
    sprite(GetEntityCoords(ped), 6, 30, yaw - GetEntityHeading(ped), 'player', playerExists and PauseBlips.appearance(player) or nil)
    PauseSurface.update()
end

local function waitForRoute()
    local now = GetGameTimer()
    routeStartedAt = routeStartedAt or now
    PauseMap.route, PauseMap.distance = {}, nil
    PauseMap.routeStatus = now - routeStartedAt >= 15000 and 'unavailable' or 'calculating'
end

function PauseMap.updateRoute()
    local blip = GetFirstBlipInfoId(8)
    if not IsWaypointActive() or not DoesBlipExist(blip) then
        PauseMap.releaseRoute()
        PauseMap.route, PauseMap.waypoint, PauseMap.distance = {}, nil, nil
        return
    end
    local coords = GetBlipInfoIdCoord(blip)
    local previous = PauseMap.waypoint
    local changed = not previous or math.abs(previous.x - coords.x) > 2 or math.abs(previous.y - coords.y) > 2
    if changed then
        PauseMap.waypoint = { x = coords.x, y = coords.y, z = coords.z }
        PauseMap.destination, selectedAt = nil, nil
    end
    local found, ground = GetGroundZFor_3dCoord(coords.x, coords.y, 1000.0, false)
    if found then PauseMap.waypoint.z = ground end
    local onFoot = not IsPedInAnyVehicle(PlayerPedId(), false)
    if routeBlip ~= blip or changed or routeOnFoot ~= onFoot then
        PauseMap.releaseRoute()
        routeBlip, routeOnFoot = blip, onFoot
        routeStartedAt, PauseMap.routeStatus = GetGameTimer(), 'calculating'
        if onFoot then
            StartGpsMultiRoute(142, true, true)
            AddPointToGpsMultiRoute(PauseMap.waypoint.x, PauseMap.waypoint.y, PauseMap.waypoint.z)
            SetGpsMultiRouteRender(true)
        else
            SetBlipRoute(blip, true)
            SetBlipRouteColour(blip, 38)
        end
        return
    end
    if (not routeOnFoot and not DoesBlipHaveGpsRoute(blip)) or not GetGpsBlipRouteFound() then waitForRoute() return end
    local length = GetGpsBlipRouteLength()
    if length <= 0 then waitForRoute() return end
    local route = {}
    local steps = math.min(450, math.max(1, math.ceil(length / 8)))
    for index = 0, steps do
        local ok, point = GetPosAlongGpsTypeRoute(true, length * index / steps, 1)
        if ok and point then
            route[#route + 1] = { x = point.x, y = point.y, z = point.z }
        elseif index == steps and #route > 0 then
            local low, high = length * (index - 1) / steps, length
            local last
            for _ = 1, 8 do
                if high - low <= .25 then break end
                local middle = (low + high) * .5
                local valid, endpoint = GetPosAlongGpsTypeRoute(true, middle, 1)
                if valid and endpoint then low, last = middle, endpoint else high = middle end
            end
            if last then route[#route + 1] = { x = last.x, y = last.y, z = last.z } end
        else
            waitForRoute()
            return
        end
    end
    if #route < 2 then waitForRoute() return end
    PauseMap.route = route
    PauseMap.distance = length
    routeStartedAt, PauseMap.routeStatus = nil, 'ready'
end

function PauseMap.overlay(preferences)
    local postals = {}
    local frame = projectionFrame()
    if preferences.postals and PauseCamera.view.height < 2400 then
        for _, postal in ipairs(PauseMap.postals) do
            local point = project(postal.coords, frame)
            if point and #postals < 180 then point.code = postal.code postals[#postals + 1] = point end
        end
    end
    local yaw = GetCamRot(PauseCamera.cam, 2).z
    local map = PauseCamera.view
    if not PauseMap.locationAt or GetGameTimer() - PauseMap.locationAt >= 250 then
        PauseMap.locationAt = GetGameTimer()
        local street = GetStreetNameAtCoord(map.x, map.y, map.z)
        local zone = GetNameOfZone(map.x, map.y, map.z)
        local area = GetLabelText(zone)
        local nearest, nearestDistance
        for _, postal in ipairs(PauseMap.postals) do
            local distance = (postal.coords.x - map.x) ^ 2 + (postal.coords.y - map.y) ^ 2
            if not nearestDistance or distance < nearestDistance then nearest, nearestDistance = postal.code, distance end
        end
        PauseMap.location = { area = area ~= 'NULL' and area or zone, street = GetStreetNameFromHashKey(street), city = map.y > 2500 and 'BLAINE COUNTY' or 'LOS SANTOS', postal = nearest }
    end
    local location = PauseMap.location
    return { type = 'mapFrame', postals = postals, hasWaypoint = IsWaypointActive(), distance = PauseMap.distance, routeStatus = PauseMap.routeStatus, routeLabel = routeLabel(), destination = PauseMap.destination, hover = PauseMap.hover, hoverSequence = interaction.sequence, area = location.area, street = location.street, city = location.city, postal = location.postal, yaw = yaw }
end
