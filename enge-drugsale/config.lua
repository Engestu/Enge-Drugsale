Config = {}

-- ==== Počty hlídek / jobs ====
Config.EnforcementJobs = { 'lspd' }  --Joba Leo
Config.MinEnforcers    = 0           --minimalni pocet

-- ==== Target / skenování ====
Config.TargetDistance    = 2.0
Config.PedScanInterval   = 2500 -- ms
Config.NpcSellCooldown   = 120  -- s

-- Blacklist modelů
Config.BlacklistedModels = {
    `s_m_y_cop_01`,
    `s_f_y_cop_01`,
    `s_m_y_hwaycop_01`,
    `s_m_m_paramedic_01`,
    `s_m_y_fireman_01`,
    `u_m_m_fibarchitect`,
    `s_m_m_ciasec_01`
}

-- Drogové položky
Config.Drugs = {
    ['weed_bag']   = { label = 'Marihuana', minPrice = 150, maxPrice = 350 },
    ['cocaine']   = { label = 'Kokain',    minPrice = 500, maxPrice = 900 },
    ['meth_bag']   = { label = 'Meth',      minPrice = 600, maxPrice = 1100 },
    ['heroin_bag'] = { label = 'Heroin',    minPrice = 700, maxPrice = 1200 },
}

Config.MaxSellQty   = 3
Config.RefuseChance = 0.15

-- ==== Animace & progress ====
Config.UseProgress   = true
Config.SellDuration  = 4500
Config.Anim = { dict = 'mp_common', anim = 'givetake1_a' }

-- ==== Nahlášení přes cd_dispatch ====
Config.Report = {
    Enabled = true,
    Jobs    = { 'police' },
    SuccessChance = 0.05,
    RefusalChance = 1.00,
    Radius  = 35.0,
    CooldownPlayer = 90
}
