fx_version 'cerulean'
game 'gta5'

name 'mnr_core'
description 'Monarch Devs Framework'
author 'IlMelons'
version '2.0.0'
repository 'https://github.com/Monarch-Devs/mnr_core'
checker 'https://raw.githubusercontent.com/Monarch-Devs/mnr_core/refs/heads/main/version.json'

files {
    'locales/*.json'
}

shared_scripts {
    '@mnr_api/api.lua',
}

client_scripts {
    'client/**/*.lua',
}

server_scripts {
    '@mnr_sql/api.lua',
    'config/*.lua',
    'server/system.lua',
    'server/groups/*.lua',
    'server/groups.lua',
    'server/player/*.lua',
    'server/player.lua',
}