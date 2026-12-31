local mod = get_mod("TourneyBalance")

--[[
    Bounty Shotgun ability: no friendly fire (index 4 = player armor), everything else stays official
]]
local shotgun_ability = DamageProfileTemplates.shot_shotgun_ability

shotgun_ability.critical_strike.attack_armor_power_modifer[4] = 0 -- 0.5
shotgun_ability.critical_strike.impact_armor_power_modifer[4] = 0 -- 0.25
shotgun_ability.armor_modifier_near.attack[4] = 0 -- 0.4
shotgun_ability.armor_modifier_near.impact[4] = 0 -- 0.25
shotgun_ability.armor_modifier_far.attack[4] = 0 -- 0.25
shotgun_ability.armor_modifier_far.impact[4] = 0 -- 0.25

--[[
    Indiscriminate Blast pellets: same profile with massive (explosion) stagger on every pellet
]]
NewDamageProfileTemplates.tb_shot_shotgun_ability_blast = table.clone(shotgun_ability)

local blast_pellets = NewDamageProfileTemplates.tb_shot_shotgun_ability_blast

blast_pellets.critical_strike.impact_armor_power_modifer = { 100, 100, 200, 0, 100, 100 } -- { 1, 0.5, 200, 0, 1, 0.05 }
blast_pellets.armor_modifier_near.impact = { 100, 100, 200, 0, 100, 100 } -- { 1, 0.5, 100, 0, 1, 0 }
blast_pellets.armor_modifier_far.impact = { 100, 100, 200, 0, 100, 100 } -- { 1, 0.5, 200, 0, 1, 0 }
blast_pellets.default_target.power_distribution_near.impact = 100 -- 0.5
blast_pellets.default_target.power_distribution_far.impact = 100 -- 0.05
