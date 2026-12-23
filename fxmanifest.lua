fx_version 'cerulean'
game 'gta6'

name 'nMenu'
author 'nMenu contributors (based on vMenu by Tom Grobbe)'
description 'A vMenu-style trainer for Roam, with vMenu\'s ace permissions. Based on vMenu: https://github.com/TomGrobbe/vMenu'
version '1.0.0'
repository 'https://github.com/TomGrobbe/vMenu'

shared_scripts {
    'shared/config.lua',
    'shared/perms.lua',
}

server_scripts {
    'server/main.lua',
    'server/players.lua',
    'server/world.lua',
    'server/vehicles.lua',
    'server/voice.lua',
}

client_scripts {
    '@NativeUI/NativeUI.lua',
    'client/core.lua',
    'client/lib/*.lua',
    'client/menus/*.lua',
}

ui_page 'html/input.html'

files {
    'html/input.html',
    'data/*.json',
}
