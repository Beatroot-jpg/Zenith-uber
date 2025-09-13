fx_version 'cerulean'
game 'gta5'

author 'YourName'
description 'QBox Uber Taxi System with NPC Depot'
version '1.0.0'

shared_scripts {
    'config.lua',
    '@ox_lib/init.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

client_scripts {
    'client.lua',
}

dependencies {
    'qbx_core', -- FIXED: Accurate dependency comment
    'ox_lib',
    'ox_target',
    'oxmysql'
}