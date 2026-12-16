if Bridge.Framework ~= 'custom' then return end

if type(Bridge.Custom.isLoaded) == 'function' then Bridge.IsLoaded = Bridge.Custom.isLoaded end
if type(Bridge.Custom.isIncapacitated) == 'function' then Bridge.IsIncapacitated = Bridge.Custom.isIncapacitated end
if type(Bridge.Custom.notify) == 'function' then Bridge.Notify = Bridge.Custom.notify end
