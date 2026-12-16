fx_version 'cerulean'
game 'gta5'

name 'f5_pausemenu'
author 'https://f5stud.io'
description 'Pause menu with native GTA map and settings for Qbox, QBCore and ESX - https://f5stud.io'
version '1.0.0'

ui_page 'html/index.html'

shared_scripts {
    'config.lua',
    'shared/validation.lua',
    'bridge/init.lua'
}

client_scripts {
    'bridge/client/qbx.lua',
    'bridge/client/qb.lua',
    'bridge/client/esx.lua',
    'bridge/client/custom.lua',
    'client/camera.lua',
    'client/environment.lua',
    'client/surface.lua',
    'client/blip-state.lua',
    'client/blip-capture.lua',
    'client/map.lua',
    'client/keys.lua',
    'client/frontend.lua',
    'client/main.lua'
}

server_scripts {
    'bridge/server/qbx.lua',
    'bridge/server/qb.lua',
    'bridge/server/esx.lua',
    'bridge/server/custom.lua',
    'server/sql.lua',
    'server/main.lua'
}

files {
    'scaleform/f5_frontend_bridge_v2.gfx',
    'scaleform/f5_blip_styles_v1.gfx',
    'html/index.html',
    'html/styles.css',
    'html/app.js',
    'html/motion.js',
    'html/nui-visibility.js',
    'html/vendor/anime.min.js',
    'html/vendor/LICENSE-anime.md',
    'html/model.js',
    'html/native-settings.js',
    'html/icons.js',
    'html/blips.js',
    'html/blip-cache.js',
    'html/assets/blips/radar_level.png',
    'html/assets/brand/*',
    'html/fonts/Manrope-Variable.ttf',
    'html/fonts/OFL-Manrope.txt'
}

