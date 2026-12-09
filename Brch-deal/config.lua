Config = {}

Config.Framework = 'qbx_core' -- Custom Framework / qb-core / qbx_core / vrp / standalone

Config.MaxPrice        = 10000000
Config.MaxDealDistance = 5.0
Config.OfferTimeout    = 30
Config.DecisionTimeout = 20
Config.SellCooldown    = 600
Config.ScamTime        = 600
Config.FightCountdown  = 5
Config.RobDuration     = 6000
Config.SoundRange      = 15.0
Config.SoundVolume     = 0.45

-- max is the most that can be sold in one deal
Config.Items = {
    { name = 'WEAPON_HEAVYPISTOL', max = 1 },
    { name = 'WEAPON_PISTOL_MK2',  max = 1 },
    { name = 'ammo-9',             max = 250 },
    { name = 'radio',              max = 2 },
    { name = 'bandage',            max = 20 },
}

Config.Text = {
    target_deal    = 'Offer a deal',
    target_recover = 'Take your money back',

    cooldown       = 'Lay low for now, you can sell again in %s',
    busy           = 'One of you is already in a deal',
    too_far        = 'You are too far from each other',
    invalid        = 'This deal is not valid',
    failed         = 'The deal could not be sent',
    no_item        = 'The item is no longer available',
    no_money       = 'Not enough money',
    buyer_full     = 'The buyer has no room for this item',

    declined       = 'The buyer turned down the deal',
    done           = 'Deal completed',
    cancelled      = 'The deal was cancelled',

    scammed        = 'You got scammed, take them down to get your money back',
    scammer        = 'You took the money, now watch your back',
    scam_expired   = 'Too late, the money is gone',
    not_down       = 'Take them down first',
    robbing        = 'Taking your money back',
    recovered      = 'You took back $%s',
    robbed         = '$%s was taken from you',
    nothing_left   = 'They have no cash left on them',
}
