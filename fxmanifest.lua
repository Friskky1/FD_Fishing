fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'Friskky Developments | discord.gg/xPcKNWZMpG'
description 'Sonar fishing with a living market, feeding hotspots and deep-sea poaching'
version '1.0.0'

shared_scripts {
    'config.lua',
    'shared/fish.lua',
    'shared/locations.lua',
    'shared/conditions.lua',
}

client_script 'client/main.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/database.lua',
    'server/logic.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/fight.js',
    'html/app.js',
    'images/*.png',
}

dependencies {
    'FD-bridge',
    'oxmysql',
}
