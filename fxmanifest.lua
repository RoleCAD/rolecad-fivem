fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'rolecad'
author 'RoleCAD'
description 'Tablet, 911 calls, bodycam, radio channels and character sync for rolecad.app'
version '1.1.1'
repository 'https://github.com/RoleCAD/rolecad-fivem'

shared_scripts { 'config.lua', 'locales.lua' }
server_scripts { 'server/framework.lua', 'server/radio.lua', 'server/main.lua', 'server/sync.lua' }
client_script 'client/main.lua'

ui_page 'ui/index.html'
files { 'ui/index.html', 'ui/style.css', 'ui/app.js', 'ui/bodycam.js' }
