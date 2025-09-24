fx_version 'cerulean'
game 'gta5'

name 'enge-drugsale'
author 'Engetsu'
description 'Prodej drog '
version '1.0.1'

shared_scripts {
    '@qb-core/shared/locale.lua',
    '@ox_lib/init.lua',
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua'
}

dependencies {
    'qb-core',
    'qb-target',
    'ox_lib'
}
