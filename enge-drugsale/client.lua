local QBCore = exports['qb-core']:GetCoreObject()

local RegisteredPeds, NpcCooldowns, LastScan = {}, {}, 0
local PlayerReportCooldown = 0

-- Safe time helper for client (seconds)
local function Now()
    return math.floor(GetGameTimer() / 1000)
end

local function Notify(msg, ntype)
    lib.notify({ description = msg, type = ntype or 'inform' })
end

local function IsBlacklistedModel(ped)
    local model = GetEntityModel(ped)
    for _, m in ipairs(Config.BlacklistedModels) do
        if model == m then return true end
    end
    return false
end

local function IsPedEligible(ped)
    if not DoesEntityExist(ped) then return false end
    if IsPedAPlayer(ped) then return false end
    if IsPedDeadOrDying(ped, true) then return false end
    if IsPedInAnyVehicle(ped, false) then return false end
    if IsBlacklistedModel(ped) then return false end
    if not IsPedHuman(ped) then return false end
    return true
end

local function OnNpcCooldown(ped)
    local untilTs = NpcCooldowns[ped]
    return (untilTs and untilTs > Now()) or false
end

local function SetNpcCooldown(ped)
    NpcCooldowns[ped] = Now() + (Config.NpcSellCooldown or 120)
end

local function LoadAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        RequestAnimDict(dict)
        Wait(5)
    end
end

local function FaceEachOther(ped1, ped2)
    local p1, p2 = GetEntityCoords(ped1), GetEntityCoords(ped2)
    TaskTurnPedToFaceCoord(ped1, p2.x, p2.y, p2.z, 1000)
    TaskTurnPedToFaceCoord(ped2, p1.x, p1.y, p1.z, 1000)
end

local function FuzzCoords(coords, radius)
    if (radius or 0.0) <= 0.0 then return coords end
    local a = math.random() * math.pi * 2.0
    local r = math.random() * (radius or 0.0)
    return vec3(coords.x + math.cos(a) * r, coords.y + math.sin(a) * r, coords.z)
end

-- ===== Inventář hráče (QBCore) =====
local CachedItems = {}

local function RebuildCacheFromPlayerData()
    local pdata = QBCore.Functions.GetPlayerData()
    CachedItems = {}
    if not pdata or not pdata.items then return end
    for _, it in pairs(pdata.items) do
        if it and it.name then
            local amt = it.amount or it.count or 0
            CachedItems[it.name] = (CachedItems[it.name] or 0) + amt
        end
    end
end

local function GetItemCount(name)
    if not name then return 0 end
    if not CachedItems or next(CachedItems) == nil then
        RebuildCacheFromPlayerData()
    end
    return CachedItems[name] or 0
end

AddEventHandler('QBCore:Client:OnPlayerLoaded', RebuildCacheFromPlayerData)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(data)
    if data and data.items then
        CachedItems = {}
        for _, it in pairs(data.items) do
            if it and it.name then
                local amt = it.amount or it.count or 0
                CachedItems[it.name] = (CachedItems[it.name] or 0) + amt
            end
        end
    else
        RebuildCacheFromPlayerData()
    end
end)

-- === MENU (ox_lib context) ===
local function OpenSellMenu(netPed)
    local options = {}
    local any = false

    for item, data in pairs(Config.Drugs) do
        local have = GetItemCount(item)
        if have > 0 then
            any = true
            options[#options+1] = {
                title = string.format('%s ($%d–$%d)', data.label or item, data.minPrice, data.maxPrice),
                description = ('Máš: %dx | Vybrat množství'):format(have),
                onSelect = function()
                    OpenQtyMenu(netPed, item, data.label or item, have)
                end
            }
        end
    end

    if not any then
        lib.notify({ description = 'Nemáš u sebe žádné prodejné drogy.', type = 'error' })
        return
    end

    lib.registerContext({
        id = 'enge_drugsale_root',
        title = 'Prodej – vyber drogu',
        options = options
    })
    lib.showContext('enge_drugsale_root')
end

function OpenQtyMenu(netPed, item, label, haveOverride)
    local have = haveOverride or GetItemCount(item)
    if have <= 0 then
        lib.notify({ description = 'Nemáš u sebe žádné '..(label or item)..'.', type = 'error' })
        return
    end

    local opts = {}
    local cap = math.min(have, math.max(1, Config.MaxSellQty or 1))
    for i = 1, cap do
        opts[#opts+1] = {
            title = ('Prodat %sx'):format(i),
            description = ('Zbude ti: %d'):format(have - i),
            onSelect = function()
                TriggerEvent('enge-drugsale:client:ConfirmSale', { item = item, label = label, qty = i, netPed = netPed })
            end
        }
    end

    lib.registerContext({
        id = 'enge_drugsale_qty',
        title = ('%s – vyber množství'):format(label),
        menu = 'enge_drugsale_root',
        options = opts
    })
    lib.showContext('enge_drugsale_qty')
end

RegisterNetEvent('enge-drugsale:client:OpenSellMenu', function(netPed)
    local ped = NetToPed(netPed)
    if not DoesEntityExist(ped) then
        return Notify('Osoba odešla...', 'error')
    end
    if OnNpcCooldown(ped) then
        return Notify('Tahle osoba teď nechce nic kupovat.', 'error')
    end
    OpenSellMenu(netPed)
end)

-- === POTVRZENÍ PRODEJE ===
RegisterNetEvent('enge-drugsale:client:ConfirmSale', function(args)
    local ped = NetToPed(args.netPed)
    if not DoesEntityExist(ped) then
        return Notify('Osoba odešla...', 'error')
    end
    if OnNpcCooldown(ped) then
        return Notify('Tahle osoba teď nechce nic kupovat.', 'error')
    end

    local pPed = PlayerPedId()

    -- ODMÍTNUTÍ NÁKUPU
    if Config.RefuseChance and math.random() < Config.RefuseChance then
        SetNpcCooldown(ped)
        Notify('„Nechci nic kupovat, jdi pryč.“', 'error')

        if Config.Report and Config.Report.Enabled then
            if Now() > (PlayerReportCooldown or 0) then
                if math.random() < (Config.Report.RefusalChance or 0.0) then
                    local coords = GetEntityCoords(pPed)
                    local streetHash = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
                    local street = GetStreetNameFromHashKey(streetHash)
                    local fuzz = FuzzCoords(coords, Config.Report.Radius or 0.0)
                    TriggerServerEvent('enge-drugsale:server:ReportSuspicious', {
                        coords = fuzz,
                        street = street,
                        gender = IsPedMale(pPed) and 'M' or 'F'
                    })
                    PlayerReportCooldown = Now() + (Config.Report.CooldownPlayer or 90)
                end
            end
        end
        return
    end

    -- ANIMACE + PROGRESS (ox_lib)
    local pCoords = GetEntityCoords(pPed)
    local dist = #(GetEntityCoords(ped) - pCoords)
    if dist > 2.0 then TaskGoToEntity(pPed, ped, -1, 1.5, 2.0, 0, 0) end
    FaceEachOther(pPed, ped)

    if Config.UseProgress then
        LoadAnimDict(Config.Anim.dict)
        TaskPlayAnim(pPed, Config.Anim.dict, Config.Anim.anim, 2.0, 2.0, Config.SellDuration, 49, 0, false, false, false)
        TaskPlayAnim(ped,  Config.Anim.dict, Config.Anim.anim, 2.0, 2.0, Config.SellDuration, 49, 0, false, false, false)

        local ok = lib.progressBar({
            duration = Config.SellDuration or 4500,
            label = 'Probíhá předání...',
            useWhileDead = false,
            canCancel = true,
            disable = { move = true, car = true, combat = true }
        })

        if not ok then
            ClearPedTasks(pPed); ClearPedTasks(ped)
            return Notify('Předání přerušeno.', 'error')
        end
        ClearPedTasks(pPed); ClearPedTasks(ped)
    end

    -- ÚSPĚŠNÝ PRODEJ: šance na report (SuccessChance)
    local coords = GetEntityCoords(pPed)
    local streetHash = GetStreetNameAtCoord(coords.x, coords.y, coords.z)
    local street = GetStreetNameFromHashKey(streetHash)
    local fuzz = FuzzCoords(coords, Config.Report and Config.Report.Radius or 0.0)

    local mayReport = false
    if Config.Report and Config.Report.Enabled then
        if Now() > (PlayerReportCooldown or 0) then
            if math.random() < (Config.Report.SuccessChance or 0.0) then
                mayReport = true
                PlayerReportCooldown = Now() + (Config.Report.CooldownPlayer or 90)
            end
        end
    end

    TriggerServerEvent('enge-drugsale:server:TrySell', args.item, tonumber(args.qty) or 1, args.netPed, {
        coords = fuzz,
        street = street,
        mayReport = mayReport,
        gender = IsPedMale(pPed) and 'M' or 'F'
    })
end)

-- === VÝSLEDEK ZE SERVERU ===
RegisterNetEvent('enge-drugsale:client:SaleResult', function(success, msg, netPed)
    if success then
        local ped = NetToPed(netPed)
        if DoesEntityExist(ped) then SetNpcCooldown(ped) end
        Notify(msg or 'Prodej proběhl úspěšně!', 'success')
    else
        Notify(msg or 'Prodej se nepovedl.', 'error')
    end
end)

-- === qb-target registrace ===
RegisterNetEvent('enge-drugsale:client:TargetOpen', function(data)
    local entity = data and (data.entity or data[1] or data.target or data.hitEntity)
    if not entity or type(entity) ~= 'number' then return end
    if not DoesEntityExist(entity) then return end
    local netPed = PedToNet(entity)
    TriggerEvent('enge-drugsale:client:OpenSellMenu', netPed)
end)

CreateThread(function()
    while true do
        Wait(250)
        local now = GetGameTimer()
        if now - LastScan < (Config.PedScanInterval or 2500) then goto continue end
        LastScan = now

        local playerPed = PlayerPedId()
        local pCoords = GetEntityCoords(playerPed)

        local handle, ped = FindFirstPed()
        local success
        repeat
            if ped ~= 0 and ped ~= playerPed then
                local coords = GetEntityCoords(ped)
                local dist = #(coords - pCoords)
                if dist <= 15.0 and IsPedEligible(ped) then
                    if dist <= (Config.TargetDistance or 2.0) then
                        if not RegisteredPeds[ped] then
                            exports['qb-target']:AddTargetEntity(ped, {
                                options = {
                                    {
                                        icon = 'fa-solid fa-cannabis',
                                        label = 'Prodat drogy',
                                        type = 'client',
                                        event = 'enge-drugsale:client:TargetOpen',
                                        canInteract = function(entity, distance, data)
                                            return not OnNpcCooldown(entity)
                                        end
                                    }
                                },
                                distance = Config.TargetDistance or 2.0
                            })
                            RegisteredPeds[ped] = true
                        end
                    end
                end
            end
            success, ped = FindNextPed(handle)
        until not success
        EndFindPed(handle)

        ::continue::
    end
end)
