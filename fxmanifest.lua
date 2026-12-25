fx_version 'cerulean'
game 'rdr3'
lua54 'yes'

rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'

name 'rm_prop_loader'
author 'RedMorrow'
description 'Free prop loader for RedM. Maps are folders in [rm_maps]; each player gets only the props near them.'
version '1.0.0'

shared_scripts {
    'config.lua',
    'locales/en.lua',
    'shared/grid.lua',
}

server_scripts {
    'server/files.js',
    'server/editor.lua',
    'server/folders.lua',
    'server/importer.lua',
    'server/maps.lua',
    'server/stream.lua',
    'server/commands.lua',
}

client_scripts {
    'client/engine.lua',
    'client/models.lua',
    'client/spawn.lua',
    'client/stream.lua',
    'client/ymaps.lua',
    'client/main.lua',
    'client/commands.lua',
}

escrow_ignore {
    'config.lua',
    'locales/*.lua',
    'mymap/fxmanifest.lua',
    'mymap/mymap.json',
}
