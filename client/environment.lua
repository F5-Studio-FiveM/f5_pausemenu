PauseEnvironment = { active = false }
local snapshot

function PauseEnvironment.open()
    if PauseEnvironment.active then return end
    local first, second, blend = GetWeatherTypeTransition()
    snapshot = {
        first = first, second = second, blend = blend,
        hour = GetClockHours(), minute = GetClockMinutes(), secondOfMinute = GetClockSeconds(),
        clouds = GetCloudHatOpacity(), rain = GetRainLevel()
    }
    PauseEnvironment.active = true
    PauseEnvironment.frame()
end

function PauseEnvironment.frame()
    if not PauseEnvironment.active then return end
    ClearOverrideWeather()
    ClearWeatherTypePersist()
    SetWeatherTypeNowPersist('EXTRASUNNY')
    NetworkOverrideClockTime(8, 0, 0)
    SetCloudsAlpha(0.0)
    SetRainLevel(0.0)
    for _, pool in ipairs({ 'CPed', 'CVehicle' }) do
        for _, entity in ipairs(GetGamePool(pool)) do
            if DoesEntityExist(entity) then SetEntityLocallyInvisible(entity) end
        end
    end
end

function PauseEnvironment.close()
    if not PauseEnvironment.active then return end
    PauseEnvironment.active = false
    local previous = snapshot
    snapshot = nil
    ClearOverrideWeather()
    ClearWeatherTypePersist()
    SetWeatherTypeTransition(previous.first, previous.second, previous.blend)
    NetworkClearClockTimeOverride()
    SetClockTime(previous.hour, previous.minute, previous.secondOfMinute)
    SetCloudsAlpha(previous.clouds)
    SetRainLevel(previous.rain)
end
