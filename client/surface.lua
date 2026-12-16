PauseSurface = {}
local entries, queue, pending = {}, {}, {}
local head, tail = 1, 0

function PauseSurface.resolve(id, coords, visible, now)
    local entry = entries[id]
    if not entry then
        entry = { id = id, x = coords.x, y = coords.y, baseZ = coords.z, due = 0 }
        entries[id] = entry
    elseif not entry.requested and (entry.x ~= coords.x or entry.y ~= coords.y) then
        entry.x, entry.y, entry.baseZ, entry.due = coords.x, coords.y, coords.z, 0
    end
    if visible and not entry.requested and (now or GetGameTimer()) >= entry.due then
        entry.requested = true
        tail = tail + 1
        queue[tail] = entry
    end
    if entry.z then return { x = coords.x, y = coords.y, z = math.max(coords.z, entry.z) + .5 } end
end

function PauseSurface.update()
    local now = GetGameTimer()
    for index = #pending, 1, -1 do
        local job = pending[index]
        local status, hit, coords = GetShapeTestResult(job.handle)
        if status ~= 1 or now - job.started >= 1000 then
            local entry = job.entry
            local found = status == 2 and (hit == true or hit == 1)
            if found then entry.z = coords.z end
            entry.due, entry.requested = now + (found and 5000 or 1000), false
            table.remove(pending, index)
        end
    end
    local started = 0
    while #pending < 4 and head <= tail and started < 4 do
        local entry = queue[head]
        queue[head], head = nil, head + 1
        if entries[entry.id] == entry then
            RequestCollisionAtCoord(entry.x, entry.y, entry.baseZ)
            local handle = StartShapeTestRay(entry.x, entry.y, math.max(10000.0, entry.baseZ + 1000.0), entry.x, entry.y, -1000.0, 209, PlayerPedId(), 0)
            pending[#pending + 1] = { entry = entry, handle = handle, started = now }
            started = started + 1
        end
    end
    if head > tail then queue, head, tail = {}, 1, 0 end
end

function PauseSurface.retain(places)
    for id in pairs(entries) do
        if id ~= 'player' and id ~= 'waypoint' and not places[id] then entries[id] = nil end
    end
end
