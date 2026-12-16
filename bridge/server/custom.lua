if Bridge.Framework ~= 'custom' then return end

if type(Bridge.Custom.getIdentity) == 'function' then Bridge.GetIdentity = Bridge.Custom.getIdentity end
if type(Bridge.Custom.hasPermission) == 'function' then Bridge.HasPermission = Bridge.Custom.hasPermission end
