PauseCamera = { cam = nil, mode = 'home', map = nil, focusOwned = false }

local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
local function interpolate(a, b, t) return a + (b - a) * t end
local function angle(a, b, t) return a + ((b - a + 180) % 360 - 180) * t end

function PauseCamera.homePose()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 then ped = vehicle end
    local model = GetEntityModel(ped)
    if PauseCamera.homeModel ~= model then
        PauseCamera.homeMinimum, PauseCamera.homeMaximum = GetModelDimensions(model)
        PauseCamera.homeModel = model
    end
    local minimum, maximum = PauseCamera.homeMinimum, PauseCamera.homeMaximum
    local width, height = GetActiveScreenResolution()
    local fov, aspect = 44.0, width / height
    local halfFov = math.tan(math.rad(fov * 0.5))
    local horizontalFov = halfFov * aspect
    local bodyHeight = maximum.z - minimum.z
    local bodyRadius = math.sqrt((maximum.x - minimum.x) ^ 2 + (maximum.y - minimum.y) ^ 2) * 0.5
    local distance = math.max(
        bodyHeight / (2 * halfFov * 0.78),
        bodyHeight / (2 * halfFov * 0.92) + bodyRadius,
        bodyRadius * math.sqrt(1 + (0.24 * horizontalFov) ^ 2) / (0.32 * horizontalFov),
        bodyRadius * math.sqrt(1 + (0.92 * horizontalFov) ^ 2) / (0.36 * horizontalFov)
    )
    local offset = distance * halfFov * aspect * 0.56
    local center = GetOffsetFromEntityInWorldCoords(ped, (minimum.x + maximum.x) * 0.5, (minimum.y + maximum.y) * 0.5, (minimum.z + maximum.z) * 0.5)
    local heading = math.rad(PauseCamera.heading or GetEntityHeading(ped))
    local target = vector3(center.x + math.cos(heading) * offset, center.y + math.sin(heading) * offset, center.z)
    local position = vector3(target.x - math.sin(heading) * distance, target.y + math.cos(heading) * distance, target.z)
    return { position = position, target = target, fov = fov }
end

local function rotation(pose)
    local dx, dy, dz = pose.target.x - pose.position.x, pose.target.y - pose.position.y, pose.target.z - pose.position.z
    return vector3(math.deg(math.atan(dz, math.sqrt(dx * dx + dy * dy))), 0.0, math.deg(math.atan(-dx, dy))), math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function pose(pose)
    local rot = rotation(pose)
    SetCamCoord(PauseCamera.cam, pose.position.x, pose.position.y, pose.position.z)
    SetCamRot(PauseCamera.cam, rot.x, rot.y, rot.z, 2)
    SetCamFov(PauseCamera.cam, pose.fov)
    PauseCamera.currentPose = pose
end

local function transition(target, duration, trackPlayer)
    local startRotation, startDistance = rotation(PauseCamera.currentPose)
    local endRotation = rotation(target)
    PauseCamera.transitioning = { from = PauseCamera.currentPose, rotation = startRotation, distance = startDistance, yaw = angle(startRotation.z, endRotation.z, 1), target = target, anchor = trackPlayer and GetEntityCoords(PlayerPedId()), start = GetGameTimer(), duration = math.max(duration, 1) }
end

function PauseCamera.open(reducedMotion)
    PauseCamera.reducedMotion = reducedMotion
    PauseCamera.mode = 'home'
    PauseCamera.transitioning = false
    PauseCamera.heading = GetEntityHeading(PlayerPedId())
    PauseCamera.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    pose(PauseCamera.homePose())
    SetCamFarClip(PauseCamera.cam, 16000.0)
    RenderScriptCams(true, not reducedMotion, reducedMotion and 0 or 350, true, true)
end

function PauseCamera.mapPose(map)
    map = map or PauseCamera.map
    local yaw = math.rad(map.yaw)
    local offset = map.height * 0.42
    return { position = vector3(map.x + math.sin(yaw) * offset, map.y - math.cos(yaw) * offset, map.z + map.height), target = vector3(map.x, map.y, map.z), fov = 55.0 }
end

function PauseCamera.showMap()
    if not PauseCamera.cam then return end
    local player = GetEntityCoords(PlayerPedId())
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) and not IsEntityPositionFrozen(ped) then
        FreezeEntityPosition(ped, true)
        PauseCamera.frozenPed = ped
    end
    PauseCamera.map = { x = player.x, y = player.y, z = player.z, height = 850.0, yaw = 0.0 }
    PauseCamera.view = { x = player.x, y = player.y, z = player.z, height = 850.0, yaw = 0.0 }
    PauseCamera.keys = nil
    PauseCamera.inputSession = (PauseCamera.inputSession or 0) + 1
    PauseCamera.mode = 'map'
    PauseCamera.focusOwned = true
    SetFocusPosAndVel(player.x, player.y, player.z, 0.0, 0.0, 0.0)
    transition(PauseCamera.mapPose(), Config.Camera.transition, true)
end

function PauseCamera.home()
    if not PauseCamera.cam then return end
    PauseCamera.mode = 'home'
    PauseCamera.keys = nil
    if PauseCamera.focusOwned and GetRenderingCam() == PauseCamera.cam then ClearFocus() PauseCamera.focusOwned = false end
    if PauseCamera.frozenPed and DoesEntityExist(PauseCamera.frozenPed) then FreezeEntityPosition(PauseCamera.frozenPed, false) end
    PauseCamera.frozenPed = nil
    transition(PauseCamera.homePose(), Config.Camera.transition, true)
end

function PauseCamera.move(input)
    local map = PauseCamera.map
    if not map or PauseCamera.mode ~= 'map' then return end
    if input.kind == 'keys' then
        for _, key in ipairs({ 'x', 'y', 'rotate', 'zoom' }) do if not PauseValidation.finite(input[key], -1, 1) then return end end
        PauseCamera.keys, PauseCamera.keysAt = input, GetGameTimer()
        return
    end
    if PauseCamera.transitioning then return end
    if input.kind == 'motion' then
        if not PauseValidation.finite(input.x, -1, 1) or not PauseValidation.finite(input.y, -1, 1) or not PauseValidation.finite(input.rotate, -180, 180) or not PauseValidation.finite(input.zoom, -4, 4) then return end
        PauseCamera.move({ kind = 'pan', x = input.x, y = input.y })
        map.yaw = map.yaw + input.rotate
        map.height = clamp(map.height * math.exp(input.zoom * .18), Config.Camera.minHeight, Config.Camera.maxHeight)
    elseif input.kind == 'pan' and PauseValidation.finite(input.x, -1, 1) and PauseValidation.finite(input.y, -1, 1) then
        local yaw, height = math.rad(PauseCamera.view.yaw), PauseCamera.view.height
        map.x = clamp(map.x + (input.x * math.cos(yaw) - input.y * math.sin(yaw)) * height, -4500, 4500)
        map.y = clamp(map.y + (input.x * math.sin(yaw) + input.y * math.cos(yaw)) * height, -4500, 8500)
    elseif input.kind == 'zoom' and PauseValidation.finite(input.delta, -1, 1) then
        map.height = clamp(map.height * math.exp(input.delta * .18), Config.Camera.minHeight, Config.Camera.maxHeight)
    elseif input.kind == 'north' then
        map.yaw = angle(PauseCamera.view.yaw, 0.0, 1.0)
    elseif input.kind == 'center' then
        local coords = GetEntityCoords(PlayerPedId())
        PauseCamera.locate(coords)
    end
end

function PauseCamera.locate(coords)
    if not PauseCamera.map or not PauseCamera.cam then return end
    PauseCamera.map.x, PauseCamera.map.y, PauseCamera.map.z = coords.x, coords.y, coords.z or 30.0
    PauseCamera.map.height = math.min(PauseCamera.map.height, 1000.0)
    for key, value in pairs(PauseCamera.map) do PauseCamera.view[key] = value end
    transition(PauseCamera.mapPose(), 700)
end

function PauseCamera.update()
    local cam = PauseCamera.cam
    if not cam then return end
    local dt = math.min(GetFrameTime(), .05)
    PauseCamera.heading = angle(PauseCamera.heading, GetEntityHeading(PlayerPedId()), 1 - math.exp(-8 * dt)) % 360
    local moving = PauseCamera.transitioning
    local target
    if moving then
        local progress = PauseCamera.reducedMotion and 1 or clamp((GetGameTimer() - moving.start) / moving.duration, 0, 1)
        local t = progress * progress * progress * (progress * (progress * 6 - 15) + 10)
        local from, destination = moving.from, moving.target
        local shift = vector3(0.0, 0.0, 0.0)
        if moving.anchor then
            local player = GetEntityCoords(PlayerPedId())
            shift = vector3(player.x - moving.anchor.x, player.y - moving.anchor.y, player.z - moving.anchor.z)
            if PauseCamera.mode == 'map' then
                for _, map in ipairs({ PauseCamera.map, PauseCamera.view }) do map.x, map.y, map.z = player.x, player.y, player.z end
                destination = PauseCamera.mapPose()
            else
                destination = PauseCamera.homePose()
            end
        end
        local endRotation, endDistance = rotation(destination)
        moving.yaw = angle(moving.yaw, endRotation.z, 1)
        local distance = math.exp(interpolate(math.log(moving.distance), math.log(endDistance), t))
        local dx, dy = destination.target.x - from.target.x - shift.x, destination.target.y - from.target.y - shift.y
        local clearance = math.sqrt(dx * dx + dy * dy) * .4 * math.sin(math.pi * t)
        distance = math.sqrt(distance * distance + clearance * clearance)
        local pitch, yaw = math.rad(angle(moving.rotation.x, endRotation.x, t)), math.rad(interpolate(moving.rotation.z, moving.yaw, t))
        local aim = vector3(interpolate(from.target.x + shift.x, destination.target.x, t), interpolate(from.target.y + shift.y, destination.target.y, t), interpolate(from.target.z + shift.z, destination.target.z, t))
        target = { position = vector3(aim.x + math.sin(yaw) * math.cos(pitch) * distance, aim.y - math.cos(yaw) * math.cos(pitch) * distance, aim.z - math.sin(pitch) * distance), target = aim, fov = interpolate(from.fov, destination.fov, t) }
        if progress >= 1 then PauseCamera.transitioning = false end
    elseif PauseCamera.mode ~= 'map' then
        target = PauseCamera.homePose()
    else
        local keys = PauseCamera.keys
        if keys and GetGameTimer() - PauseCamera.keysAt < 350 then
            local length = math.max(1, math.sqrt(keys.x * keys.x + keys.y * keys.y))
            PauseCamera.move({ kind = 'motion', x = keys.x / length * dt * .85, y = keys.y / length * dt * .85, rotate = keys.rotate * dt * 55, zoom = keys.zoom * dt * 6 })
        end
        local t, view = 1 - math.exp(-12 * dt), PauseCamera.view
        for _, key in ipairs({ 'x', 'y', 'z', 'height' }) do view[key] = interpolate(view[key], PauseCamera.map[key], t) end
        view.yaw = interpolate(view.yaw, PauseCamera.map.yaw, t)
        target = PauseCamera.mapPose(view)
    end
    pose(target)
    if PauseCamera.mode == 'map' and (not PauseCamera.focusAt or GetGameTimer() - PauseCamera.focusAt > 200) then
        PauseCamera.focusAt = GetGameTimer()
        SetFocusPosAndVel(target.target.x, target.target.y, target.target.z, 0.0, 0.0, 0.0)
    end
end

function PauseCamera.close()
    PauseCamera.transitioning = false
    PauseCamera.currentPose = nil
    PauseCamera.heading = nil
    PauseCamera.homeModel = nil
    PauseCamera.keys = nil
    local cam = PauseCamera.cam
    if cam then
        local rendering = GetRenderingCam()
        local owns = rendering == cam or not DoesCamExist(rendering)
        if owns then
            RenderScriptCams(false, false, 0, true, true)
            if PauseCamera.focusOwned then ClearFocus() end
        end
        DestroyCam(cam, false)
        PauseCamera.cam = nil
    end
    PauseCamera.focusOwned = false
    if PauseCamera.frozenPed and DoesEntityExist(PauseCamera.frozenPed) then FreezeEntityPosition(PauseCamera.frozenPed, false) end
    PauseCamera.frozenPed = nil
end
