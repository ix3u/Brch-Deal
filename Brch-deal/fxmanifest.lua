fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'Brch-deal'
author 'x3u & Arch'
version '1.0.0'

shared_script 'config.lua'

client_scripts {
    'bridge/client.lua',
    'client.lua',
}

server_scripts {
    'bridge/server.lua',
    'server.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/img/brch-logo.png',
    'html/sound/pay.mp3',
    'html/sound/Failed.mp3',
}
