local QBCore = exports['qb-core']:GetCoreObject()

local function Notify(src, msg, ntype)
    TriggerClientEvent('ox_lib:notify', src, {description = msg, type = ntype or 'inform'})
end

local function GetEnforcersOnDuty()
    local xPlayers = QBCore.Functions.GetQBPlayers()
    local n = 0
    local list = {}
    for _, j in ipairs(Config.EnforcementJobs or {}) do list[j] = true end
    for _, xPlayer in pairs(xPlayers) do
        local job = xPlayer.PlayerData.job
        if job and job.onduty and list[job.name] then
            n = n + 1
        end
    end
    return n
end

local function SendCdDispatch(coords, street, playerGender)
    if not (Config.Report and Config.Report.Enabled) then return end
    if GetResourceState('cd_dispatch') ~= 'started' then return end
    if not coords then return end

    local jobs = Config.Report.Jobs or {'police'}
    local msgTitle = 'Podezření na prodej drog'
    local msg = ('Hlášení: možná transakce drog.\nUlice: %s'):format(street or 'Neznámá')
    local blip = { sprite = 51, colour = 1, scale = 1.0, duration = 60000, text = 'Drogy – hlášení' }

    TriggerEvent('cd_dispatch:AddNotification', {
        job_table = jobs,
        coords = coords,
        title = msgTitle,
        message = msg,
        flash = 0,
        blip = blip,
        unique_id = tostring(math.random(111111,999999)),
        sound = 1
    })
end

RegisterNetEvent('enge-drugsale:server:ReportSuspicious', function(saleContext)
    if not (Config.Report and Config.Report.Enabled) then return end
    if GetResourceState('cd_dispatch') ~= 'started' then return end
    if not saleContext or not saleContext.coords then return end
    SendCdDispatch(saleContext.coords, saleContext.street or 'Neznámá', saleContext.gender or 'M')
end)

RegisterNetEvent('enge-drugsale:server:TrySell', function(item, qty, netPed, saleContext)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    qty = tonumber(qty) or 1
    if qty < 1 then qty = 1 end

    local enforcers = GetEnforcersOnDuty()
    if enforcers < (Config.MinEnforcers or 0) then
        TriggerClientEvent('enge-drugsale:client:SaleResult', src, false,
            ('Není dostatek hlídek ve službě (%d/%d).'):format(enforcers, Config.MinEnforcers or 0), netPed)
        return
    end

    local cfg = Config.Drugs[item]
    if not cfg then
        TriggerClientEvent('enge-drugsale:client:SaleResult', src, false, 'Tuhle položku nelze prodávat.', netPed)
        return
    end

    if cfg.minPrice > cfg.maxPrice then
        cfg.minPrice, cfg.maxPrice = cfg.maxPrice, cfg.minPrice
    end

    local invItem = Player.Functions.GetItemByName(item)
    local have = invItem and invItem.amount or 0
    if have < qty then
        TriggerClientEvent('enge-drugsale:client:SaleResult', src, false, ('Nemáš dostatek (%sx).'):format(qty), netPed)
        return
    end

    local unitPrice = math.random(cfg.minPrice, cfg.maxPrice)
    local totalPrice = unitPrice * qty

    if not Player.Functions.RemoveItem(item, qty) then
        TriggerClientEvent('enge-drugsale:client:SaleResult', src, false, 'Nepodařilo se odebrat položky.', netPed)
        return
    end

    Player.Functions.AddMoney('cash', totalPrice, 'drug-sale')
    TriggerClientEvent('enge-drugsale:client:SaleResult', src, true,
        ('Prodáno %sx %s za $%s.'):format(qty, cfg.label or item, totalPrice), netPed)

    if saleContext and saleContext.mayReport and saleContext.coords then
        SendCdDispatch(saleContext.coords, saleContext.street or 'Neznámá', saleContext.gender or 'M')
    end
end)
