Config = {
    -- Server name and logo shown in the menu. The logo path is relative to html/.
    Name = 'RefreshRP',
    Logo = 'assets/brand/refresh-placeholder.svg',

    -- mode: 'auto', 'qbx', 'qb', 'esx' or 'custom'. 'custom' is for a modified core built on `base`.
    -- notify: 'auto' uses ox_lib when it is running, 'framework' always uses the core's own notifications.
    Framework = { mode = 'auto', notify = 'auto', custom = { base = 'qbx' } },

    -- 'native' is the GTA map, '3d' is the camera flying over the city.
    MapMode = 'native',

    -- Look of the menu until a player changes it in settings.
    -- layout: 'tabs' or 'sidebar'. corners: 'round' or 'sharp'.
    -- menuScale: 0.65, 0.85, 1 or 1.15. textScale: 0.9, 1.15, 1.35 or 1.5.
    Panel = { layout = 'tabs', corners = 'round', accent = '#9ae1c6', menuScale = 0.85, textScale = 1.15, blur = true },

    -- Discord invite behind the Discord button. Leave empty to hide the button.
    Discord = 'https://discord.com/invite/4xJCc6tzE9',

    -- Who can edit the handbook: anyone with this ACE, or one of these framework groups.
    RulesAce = 'f5_pausemenu.rules',
    RulesPermissions = { 'god', 'admin' },

    -- Handbook limits: characters per section and number of sections.
    RulesLimit = 20000,
    MaxTabs = 12,

    -- Sections a fresh install starts with, and what "Restore defaults" brings back.
    DefaultRules = {
        { id = 'server-rules', title = 'Server rules', icon = 'rules', content = '' },
        { id = 'crime-police', title = 'Crime & police', icon = 'shield', content = '' },
        { id = 'getting-started', title = 'Getting started', icon = 'compass', content = '' }
    },

    -- Postal codes for the map: { code = '123', x = 0.0, y = 0.0, z = 0.0 }. Empty turns them off.
    Postals = {},

    -- 3D map camera: fly-in time in ms and the lowest and highest zoom, in metres.
    Camera = { transition = 1400, minHeight = 100, maxHeight = 6500 }
}
