local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")

--[[
	$BEGIN_TB
		---
		## Shade
		### Career Ability
		- Lord and Boss boost_curve_multiplier_override incresed to 2 (from 1.8/1.5).
		- Reduced Infiltrate stealth duration to 3s (from 5s).

		### Passives
		**Blur**
		- Parrying an attack makes the next melee attack within 3.5s a guaranteed critical strike.
		- Quickly dodging (within 1.5s) after a parry stuns all enemies targeting Kerillian (except monsters and most lords) for 2s with a weak stagger and lets her pass through enemies for 2s.

		**Wicked Strike**
		- Increased critical strike chance bonus to 10% (from 5%).

		**Murderous Prowess**
		- Charged critical backstabs only instantly slay up to 2 man-sized enemies an attack hits.
		- Dual weapon attacks that swing both weapons at once are limited to 1 per weapon (2 in total).

		### Talents
		**Cruelty**
		- Increased crit damage bonus to 80% (from 50%).

		**Chain Killer**
		- Charged headshots also grant and keep stacks.
		- Stacks also increase headshot damage by 25% each.

		**Focused Slaying**
		- Headshot kills grant half the cooldown regeneration (50%) for 3s.

		**Bloodfletcher**
		- Reduced ammo refund to 5% (from 10%).
		- Added a 2s cooldown to the ammo refund.
		- Headshot kills on Elites and Specials refund 2.5% ammo (half of the backstab refund), sharing the cooldown.

		**Blood Drinker**
		- Critical hits also make all attacks uninterruptible for 5s.

		**Spring-Heeled Assassin**
		- Parrying an attack also increases the attack speed of the next melee attack by 20%.

		**Quicker than the Eye**
		- Blur grants stealth for 2s (from 2.25s) instead of stunning enemies.

		**Shimmer Strike**
		- Limited extending stealth to 4 times.
		- Increased duration granted from extending to 3s (from 1s).
		- Extending stealth reduces ultimate cooldown by 5%.

		**Vanish**
		- Grants Infiltrate's stealth for 3s without the damage bonus (from Blur's stealth).
		- Attacking no longer breaks the stealth.
	$END_TB
]]

--[[

	Ultimate

]]
-- Raises the vanilla boss/elite cap on boost_damage_multiplier
-- The only source big enough to hit this cap is Shade's ult (shade_melee_boost grants 4)
-- Force-load Minotaur
if not Breeds.beastmen_minotaur then
	dofile("scripts/settings/breeds/breed_beastmen_minotaur")
end
local shade_boost_capped_breeds = {
	"chaos_exalted_sorcerer", -- 1.8
	"chaos_exalted_sorcerer_drachenfels", -- 1.8
	"chaos_spawn", -- 1.8
	"chaos_troll", -- 1.8
	"skaven_grey_seer", -- 1.8
	"skaven_rat_ogre", -- 1.8
	"skaven_storm_vermin_warlord", -- 1.8
	"skaven_stormfiend", -- 1.8
	"skaven_stormfiend_boss", -- 1.8
	"beastmen_minotaur", -- 1.5
	"chaos_exalted_champion_warcamp", -- 1.5
	"chaos_exalted_champion_norsca", -- 1.5
}
for _, breed_name in ipairs(shade_boost_capped_breeds) do
	Breeds[breed_name].boost_curve_multiplier_override = 2
end

--[[
	Infiltrate
	Shimmer Strike
	Cloak of Pain
]]
-- Reduce ult stealth duration
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_activated_ability", {
	duration = 3 -- 5
})
-- internal
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_activated_ability_short_blocker", {
	duration = 3 -- 5
})
--[[
	Cloak of Pain
]]
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_activated_ability_restealth", {
	duration = 3 -- 5
})
mod_api.insert_text("career_active_desc_we_1_2", "Kerillian becomes undetectable, can pass through enemies, and deals greatly increased melee damage. Lasts for 3 seconds or until she deals damage.")

--[[

	Passive
]]
--[[
	Blur
]]
-- A guaranteed melee crit for 3.5 seconds after a parry, used up by the next melee attack that hits.
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_blur_crit_parry", {
	buff_func = "add_buff_local",
	buff_to_add = "tb_kerillian_shade_blur_crit_buff",
	event = "on_timed_block",
})
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_blur_crit_buff", {
	duration = 3.5,
	max_stacks = 1,
	refresh_durations = true,
	icon = "kerillian_shade_perk_dagger_in_the_dark",
	stat_buff = "critical_strike_chance_melee", -- "critical_strike_chance" (melee and ranged)
	bonus = 1,
})
-- Removed on melee hit (vanilla remove_buff_stack, as the passive's kerillian_shade_stealth_crits_remover), so ranged
-- hits don't use it up
mod_api.insert_proc_function("tb_shade_remove_buff_stack_on_melee_hit", function (owner_unit, buff, params)
	local attack_type = params[2]

	if attack_type == "light_attack" or attack_type == "heavy_attack" then
		ProcFunctions.remove_buff_stack(owner_unit, buff, params)
	end
end)
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_blur_crit_consumer", {
	buff_func = "tb_shade_remove_buff_stack_on_melee_hit", -- "remove_buff_stack"
	event = "on_hit",
	remove_buff_stack_data = {
		{
			buff_to_remove = "tb_kerillian_shade_blur_crit_buff",
			num_stacks = 1,
			server_controlled = false,
		},
	},
})
-- Dodging within 1.5 seconds after a parry (vanilla kerillian_shade_dash_stealth window): stun all enemies targeting Shade
-- and pass through enemies, or vanilla Blur's stealth with Quicker than the Eye.
local BLUR_STUN_DURATION = 2
local BLUR_STAGGER_TYPE = require("scripts/utils/stagger_types").weak -- short flinch; monsters and most lords are immune to it

mod_api.insert_proc_function("tb_shade_blur_on_dodge", function (owner_unit, buff, params)
	if not ALIVE[owner_unit] then
		return
	end

	local template = buff.template
	local talent_extension = ScriptUnit.has_extension(owner_unit, "talent_system")
	local has_stealth_talent = talent_extension and talent_extension:has_talent("kerillian_shade_blur_stealth_duration")
	local buff_to_add = has_stealth_talent and template.stealth_buff_to_add or template.buff_to_add

	Managers.state.entity:system("buff_system"):add_buff(owner_unit, buff_to_add, owner_unit, false)
	ScriptUnit.extension(owner_unit, "buff_system"):remove_buff(buff.id)
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_dash_stealth", {
	buff_func = "tb_shade_blur_on_dodge", -- "kerillian_thorn_sister_add_buff_remove"
	buff_to_add = "tb_kerillian_shade_blur_disorient", -- "kerillian_shade_dash_stealth_active"
	stealth_buff_to_add = "kerillian_shade_dash_stealth_active",
})
-- The buff is added on every peer: pass-through matters on the owner, the stun only runs on the server
mod_api.insert_buff_function("tb_shade_blur_disorient_apply", function (unit, buff, params)
	if not ALIVE[unit] then
		return
	end

	ScriptUnit.extension(unit, "status_system"):set_noclip(true, "tb_shade_blur")

	if Managers.state.network.is_server then
		local enemies = Managers.state.conflict:spawned_enemies()

		for i = 1, #enemies do
			local enemy_unit = enemies[i]
			local blackboard = HEALTH_ALIVE[enemy_unit] and BLACKBOARDS[enemy_unit]

			if blackboard and blackboard.target_unit == unit then
				mod:stun_enemy(enemy_unit, unit, BLUR_STUN_DURATION, BLUR_STAGGER_TYPE)
			end
		end
	end
end)
mod_api.insert_buff_function("tb_shade_blur_disorient_remove", function (unit, buff, params)
	if ALIVE[unit] then
		ScriptUnit.extension(unit, "status_system"):set_noclip(false, "tb_shade_blur")
	end
end)
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_blur_disorient", {
	apply_buff_func = "tb_shade_blur_disorient_apply",
	reapply_buff_func = "tb_shade_blur_disorient_apply", -- stun again when refreshed
	remove_buff_func = "tb_shade_blur_disorient_remove",
	duration = 2,
	max_stacks = 1,
	refresh_durations = true,
	icon = "kerillian_shade_perk_blur",
})
mod_api.insert_career_passives("we_1", {
	"tb_kerillian_shade_blur_crit_parry",
	"tb_kerillian_shade_blur_crit_consumer",
})
mod_api.insert_text("career_passive_desc_we_1d_2", "Parrying an attack makes the next melee attack within 3.5 seconds a guaranteed critical strike. Quickly dodging after a parry increases the speed of that dodge by 50%, disorients attacking enemies (excluding Lords and Bosses) and lets Kerillian pass through enemies for 2 seconds.")

--[[
	Wicked Strike
]]
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_passive_crit", {
	bonus = 0.1, -- 0.05
})
mod_api.insert_text("career_passive_desc_we_1e", "Increases critical strike chance by 10%.")

--[[
	Murderous Prowess
]]
-- Vanilla instakill (kerillian_shade_passive_backstab_killing_blow), limited to the first 2 enemies each attack hits.
-- The limit is applied where the perk is read, in the calculate_damage override
-- (thp_stagger_damage_changes/01_damage_calc_changes.lua)
mod_api.insert_text("career_passive_desc_we_1a_3", "Charged critical backstabs instantly slay up to 2 man-sized enemies.")

--[[

	Talents

]]
--[[
	Cruelty
]]
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_increased_critical_strike_damage", {
	multiplier = 0.8 -- 0.5
})
mod_api.update_talent("we_shade", 2, 1, {
	description = "kerillian_shade_increased_critical_strike_damage_desc",
	description_values = {},
	buffs = {
		"kerillian_shade_increased_critical_strike_damage",
	},
})
mod_api.insert_text("kerillian_shade_increased_critical_strike_damage_desc", "Increases critical strike damage bonus by 80.0%.")

--[[
	Row 4: headshots also trigger the backstab effects
]]
-- Direct melee and ranged hits only: damage over time has no attack type, but its ticks hit the neck
local HEADSHOT_ATTACK_TYPES = {
	light_attack = true,
	heavy_attack = true,
	projectile = true,
	instant_projectile = true,
	heavy_instant_projectile = true,
}

local function tb_shade_is_headshot(breed, hit_zone_name, attack_type)
	return HEADSHOT_ATTACK_TYPES[attack_type] and hit_zone_name and DamageUtils.get_breed_damage_multiplier_type(breed, hit_zone_name) == "headshot"
end

-- Returns backstab, headshot. A kill that is both only counts as a backstab. on_kill params: killing_blow, breed, killed_unit
local function tb_shade_get_kill_type(params)
	local killing_blow = params[1]
	local backstab_multiplier = killing_blow[DamageDataIndex.BACKSTAB_MULTIPLIER]

	if backstab_multiplier and backstab_multiplier > 1 then
		return true, false
	end

	return false, tb_shade_is_headshot(params[2], killing_blow[DamageDataIndex.HIT_ZONE], killing_blow[DamageDataIndex.ATTACK_TYPE])
end

--[[
	Chain Killer
]]
-- Vanilla: charged backstabs add a stack, any other hit clears them. Charged headshots now add a stack too.
local tb_vanilla_buff_on_charged_backstab = ProcFunctions.kerillian_shade_buff_on_charged_backstab

mod_api.insert_proc_function("tb_shade_buff_on_charged_backstab_or_headshot", function (owner_unit, buff, params)
	local hit_unit = params[1]
	local attack_type = params[2]

	if not ALIVE[owner_unit] or not ALIVE[hit_unit] then
		return
	end

	if attack_type ~= "heavy_attack" or not tb_shade_is_headshot(Unit.get_data(hit_unit, "breed"), params[3], attack_type) then
		return tb_vanilla_buff_on_charged_backstab(owner_unit, buff, params)
	end

	local buff_extension = ScriptUnit.extension(owner_unit, "buff_system")

	-- Vanilla blocker: one stack per swing
	if not buff_extension:has_buff_type("kerillian_shade_passive_improved_crit_blocker") then
		buff_extension:add_buff(buff.template.buff_to_add)
		buff_extension:add_buff("kerillian_shade_passive_improved_crit_blocker")
	end
end)
-- Vanilla kerillian_shade_charged_backstabs_buff plus headshot damage. The first sub-buff needs the template's name, since
-- the vanilla function counts and removes stacks by it (removing one removes both sub-buffs)
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_chain_killer_buff", {
	{
		name = "tb_kerillian_shade_chain_killer_buff",
		icon = "kerillian_shade_passive_improved",
		duration = 5,
		max_stacks = 2,
		refresh_durations = true,
		stat_buff = "backstab_multiplier",
		bonus = 0.25,
	},
	{
		name = "tb_kerillian_shade_chain_killer_headshot_buff",
		duration = 5,
		max_stacks = 2,
		refresh_durations = true,
		stat_buff = "headshot_multiplier",
		multiplier = 0.25,
	},
})
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_charged_backstabs", {
	buff_func = "tb_shade_buff_on_charged_backstab_or_headshot", -- "kerillian_shade_buff_on_charged_backstab"
	buff_to_add = "tb_kerillian_shade_chain_killer_buff", -- "kerillian_shade_charged_backstabs_buff"
})
mod_api.update_talent("we_shade", 4, 1, {
	description_values = {},
})
mod_api.insert_text("kerillian_shade_charged_backstabs_desc", "Successive charged backstabs or headshots increase backstab and headshot damage by 25% for 5 seconds. Stacks up to 2 times.")

--[[
	Focused Slaying
]]
-- Vanilla: backstab kills grant 100% cooldown regeneration for 3s. Headshot kills now grant half of it.
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_headshots_cooldown_regeneration_buff", {
	icon = "kerillian_shade_passive_stealth_on_backstab_kill",
	duration = 3,
	max_stacks = 1,
	refresh_durations = true,
	stat_buff = "cooldown_regen",
	multiplier = 0.5,
})
mod_api.insert_proc_function("tb_shade_cooldown_regen_on_kill", function (owner_unit, buff, params)
	local player = Managers.player:owner(owner_unit)

	if not ALIVE[owner_unit] or not player or player.remote then
		return
	end

	local backstab, headshot = tb_shade_get_kill_type(params)
	local buff_to_add = backstab and buff.template.buff_to_add or headshot and buff.template.headshot_buff_to_add

	if buff_to_add then
		ScriptUnit.extension(owner_unit, "buff_system"):add_buff(buff_to_add)
	end
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_backstabs_cooldown_regeneration", {
	buff_func = "tb_shade_cooldown_regen_on_kill", -- "kerillian_shade_cooldown_regen_on_backstab_kill"
	headshot_buff_to_add = "tb_kerillian_shade_headshots_cooldown_regeneration_buff",
})
mod_api.update_talent("we_shade", 4, 2, {
	description_values = {},
})
mod_api.insert_text("kerillian_shade_backstabs_cooldown_regeneration_desc", "Killing an enemy with a backstab increases cooldown regeneration by 100% for 3 seconds. Headshot kills grant half the effect.")

--[[
	Bloodfletcher
]]
-- Vanilla shade_backstab_ammo_gain (ammo or energy on backstab kills against Elites and Specials), with half the refund
-- on headshot kills and a cooldown shared by both
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_backstabs_replenishes_ammunition_cooldown", {
	icon = "kerillian_shade_backstabs_replenishes_ammunition",
	duration = 2,
})
mod_api.insert_proc_function("tb_shade_ammo_gain_on_kill", function (owner_unit, buff, params)
	local player = Managers.player:owner(owner_unit)

	if not ALIVE[owner_unit] or not player or player.remote then
		return
	end

	local buff_extension = ScriptUnit.extension(owner_unit, "buff_system")

	if buff_extension:has_buff_type("tb_kerillian_shade_backstabs_replenishes_ammunition_cooldown") then
		return
	end

	local template = buff.template
	local backstab, headshot = tb_shade_get_kill_type(params)
	local fraction = backstab and template.bonus_fraction or headshot and template.headshot_bonus_fraction

	if not fraction then
		return
	end

	local slot_data = ScriptUnit.extension(owner_unit, "inventory_system"):get_slot_data("slot_ranged")
	local ammo_extension = slot_data and GearUtils.get_ammo_extension(slot_data.right_unit_1p, slot_data.left_unit_1p)

	if ammo_extension and ammo_extension:total_remaining_ammo() < ammo_extension:max_ammo() then
		ammo_extension:add_ammo_to_reserve(math.max(math.round(ammo_extension:max_ammo() * fraction), 1))
	end

	local energy_extension = ScriptUnit.has_extension(owner_unit, "energy_system")

	if energy_extension and energy_extension:get_current() < energy_extension:get_max() then
		energy_extension:add_energy(fraction * energy_extension:get_max())
	end

	buff_extension:add_buff("tb_kerillian_shade_backstabs_replenishes_ammunition_cooldown")
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_backstabs_replenishes_ammunition", {
	buff_func = "tb_shade_ammo_gain_on_kill", -- "shade_backstab_ammo_gain"
	bonus_fraction = 0.05, -- 0.1
	headshot_bonus_fraction = 0.025,
})
mod_api.update_talent("we_shade", 4, 3, {
	description_values = {},
})
mod_api.insert_text("kerillian_shade_backstabs_replenishes_ammunition_desc_4", "Killing an Elite or Special with a backstab restores 5% of maximum ammunition. Headshot kills restore half the amount. 2 second cooldown.")

--[[
	Blood Drinker
]]
-- The vanilla damage reduction buff is synced from the server to the owner, where the perk is read
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_damage_reduction_on_critical_hit_buff", {
	perks = {
		"uninterruptible",
	},
})
mod_api.update_talent("we_shade", 5, 1, {
	description = "kerillian_shade_damage_reduction_on_critical_hit_desc",
	description_values = {},
})
mod_api.insert_text("kerillian_shade_damage_reduction_on_critical_hit_desc", "Critical hits reduce damage taken by 20% and make all attacks uninterruptible for 5 seconds.")

--[[
	Spring-Heeled Assassin
]]
-- Lasts until the next melee attack that hits, like Blur's guaranteed crit
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_attack_speed_parry", {
	buff_func = "add_buff_local",
	buff_to_add = "tb_kerillian_shade_attack_speed_parry_buff",
	event = "on_timed_block",
})
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_attack_speed_parry_buff", {
	max_stacks = 1,
	icon = "kerillian_shade_movement_speed",
	stat_buff = "attack_speed_melee",
	multiplier = 0.2,
})
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_attack_speed_parry_consumer", {
	buff_func = "tb_shade_remove_buff_stack_on_melee_hit",
	event = "on_hit",
	remove_buff_stack_data = {
		{
			buff_to_remove = "tb_kerillian_shade_attack_speed_parry_buff",
			num_stacks = 1,
			server_controlled = false,
		},
	},
})
mod_api.update_talent("we_shade", 5, 2, {
	description = "kerillian_shade_movement_speed_on_critical_hit_desc",
	description_values = {},
	buffs = {
		"kerillian_shade_movement_speed_on_critical_hit",
		"tb_kerillian_shade_attack_speed_parry",
		"tb_kerillian_shade_attack_speed_parry_consumer",
	},
})
mod_api.insert_text("kerillian_shade_movement_speed_on_critical_hit_desc", "Critical hits increase movement speed by 20% for 5 seconds. Parrying an attack increases the attack speed of the next melee attack by 20%.")

--[[
	Quicker than the Eye
]]
-- Blur grants stealth instead of the stun (see tb_shade_blur_on_dodge). Vanilla hardcodes its 2.25s in the apply function
local QUICKER_THAN_THE_EYE_DURATION = 2 -- 2.25
local tb_vanilla_on_apply_shade_dash_stealth = BuffFunctionTemplates.functions.on_apply_shade_dash_stealth

-- A refresh resets the buff to the template's duration, so this also runs as reapply_buff_func
local function tb_shade_set_stealth_duration(unit, buff)
	local player = Managers.player:owner(unit)
	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")

	if player and not player.remote and talent_extension and talent_extension:has_talent("kerillian_shade_blur_stealth_duration") then
		buff.duration = QUICKER_THAN_THE_EYE_DURATION
	end
end

mod_api.insert_buff_function("tb_shade_dash_stealth_apply", function (unit, buff, params, world)
	tb_vanilla_on_apply_shade_dash_stealth(unit, buff, params, world)
	tb_shade_set_stealth_duration(unit, buff)
end)
mod_api.insert_buff_function("tb_shade_dash_stealth_reapply", tb_shade_set_stealth_duration)
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_dash_stealth_active", {
	apply_buff_func = "tb_shade_dash_stealth_apply", -- "on_apply_shade_dash_stealth"
	reapply_buff_func = "tb_shade_dash_stealth_reapply",
})
mod_api.update_talent("we_shade", 5, 3, {
	description = "kerillian_shade_blur_stealth_duration_desc",
	description_values = {},
})
mod_api.insert_text("kerillian_shade_blur_stealth_duration_desc", "Blur grants stealth for 2 seconds instead of disorienting enemies.")

--[[
	Shimmer Strike
]]
-- protects from proccing multiple times per swing
mod_api.insert_talent_buff_template("wood_elf", "tb_shimmer_abuser", {
	duration = 0.1,
	max_stacks = 1
})
-- removes a shimmer charge when you kill an elite/special
mod_api.insert_talent_buff_template("wood_elf", "tb_shimmer_handler", {
	buff_func = "tb_shimmer_control",
	buff_to_remove = "tb_shimmer_charges",
	event = "on_kill_elite_special",
	max_stacks = 1
})
mod_api.insert_talent_buff_template("wood_elf", "tb_shimmer_activator", {
	buff_func = "add_buff_reff_buff_stack",
	buff_to_add = "tb_shimmer_charges",
	event = "on_ability_activated",
	max_stacks = 1,
	amount_to_add = 4, -- gives 4 shimmer uses when you ult
})
-- controls how many shimmer uses you have left
mod_api.insert_talent_buff_template("wood_elf", "tb_shimmer_charges", {
	max_stacks = 4, -- maximum shimmer uses at once
	icon = "kerillian_shade_passive_stealth_on_backstab_kill"
})
mod_api.insert_talent_buff_template("wood_elf", "kerillian_shade_ult_invis_combo_window", {
	buff_func = "shade_combo_stealth_extend_on_kill",
	duration = 0.3,
	refresh_durations = true,
	event = "on_kill_elite_special",
	extend_time = 3, -- 1
	max_stacks = 1,
	icon = "kerillian_shade_passive_stealth_on_backstab_kill",
	remove_buff_func = "kerillian_shade_missed_combo_window"
})
-- Fix: clear leftover shimmer charges once the stealth extension ends, so they can't be
-- silently spent on an unrelated kill outside of Infiltrate
local tb_shimmer_vanilla_on_shade_activated_ability_remove = BuffFunctionTemplates.functions.on_shade_activated_ability_remove
mod_api.insert_buff_function("tb_shade_ult_invis_remove", function (unit, buff, params, world)
	tb_shimmer_vanilla_on_shade_activated_ability_remove(unit, buff, params, world)

	if ALIVE[unit] then
		local buff_extension = ScriptUnit.extension(unit, "buff_system")
		local shimmer_charges = buff_extension:get_stacking_buff("tb_shimmer_charges")

		if shimmer_charges then
			for i = #shimmer_charges, 1, -1 do
				buff_extension:remove_buff(shimmer_charges[i].id)
			end
		end
	end
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_shade_ult_invis", {
	remove_buff_func = "tb_shade_ult_invis_remove",
})
mod_api.insert_proc_function("shade_combo_stealth_on_hit", function (owner_unit, buff, params)
	if ALIVE[owner_unit] then
		local buff_extension = ScriptUnit.extension(owner_unit, "buff_system")
		
		if not buff_extension:has_buff_type("kerillian_shade_ult_invis_combo_blocker") then
			if buff_extension:num_buff_stacks("tb_shimmer_charges") > 0 then -- only gives shimmer buff if you have charges
				buff_extension:add_buff("kerillian_shade_ult_invis_combo_window")
			end
			if buff_extension:num_buff_stacks("tb_shimmer_charges") <= 0 then -- always removes invis if you have no charges and hit an enemy
				buff_extension:remove_buff(buff.id)
			end
		end
	end
end)
mod_api.insert_proc_function("tb_shimmer_control", function (owner_unit, buff, params)
	if ALIVE[owner_unit] then
		local buff_template = buff.template
		local buff_name = buff_template.buff_to_remove
		local buff_extension = ScriptUnit.extension(owner_unit, "buff_system")
		local buffs = buff_extension:get_stacking_buff(buff_name)
		
		if buffs then
			local num_stacks = #buffs
			
			if not buff_extension:has_buff_type("tb_shimmer_abuser") then
				if num_stacks > 0 then
					local buff_id = buffs[num_stacks].id

					buff_extension:remove_buff(buff_id)
					buff_extension:add_buff("tb_shimmer_abuser")

					-- Refund 5% of the ultimate's cooldown for each shimmer consumed
					local career_extension = ScriptUnit.extension(owner_unit, "career_system")

					career_extension:reduce_activated_ability_cooldown_percent(0.05)
				end
			end
		end
	end
end)
mod_api.update_talent("we_shade", 6, 1, {
	description = "kerillian_shade_activated_stealth_combo_desc",
	description_values = {},
	buffs = {
		"tb_shimmer_activator", -- adds necessary buffs to shimmer talent to handle having capped uses
		"tb_shimmer_handler"
	}
})
mod_api.insert_text("kerillian_shade_activated_stealth_combo_desc", "Leaving Infiltrate grants stealth for 3 seconds. Killing an Elite or Special extends this duration by 3 seconds and refunds 5.0% of the ultimate's cooldown, up to a maximum of 4 times.")

--[[
	Vanish
]]
-- Infiltrate's stealth without its damage perk (shade_melee_boost) and without the on_hit event that ends it.
-- Keeps the vanilla talent buffs (extra charge, cooldown reduction).
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_shade_vanish_stealth", {
	apply_buff_func = "apply_shade_activated_ability",
	remove_buff_func = "on_shade_activated_ability_remove",
	continuous_effect = "fx/screenspace_shade_skill_01",
	duration = 3,
	max_stacks = 1,
	refresh_durations = true,
	icon = "passive_bonus_kerillian_shade",
}, {
	deactivation_effect = "fx/screenspace_shade_skill_02",
})

-- Vanilla _run_ability grants Blur's stealth with this talent. This is its regular Infiltrate branch with the buff above.
mod:hook(CareerAbilityWEShade, "_run_ability", function (func, self, ...)
	local owner_unit = self._owner_unit
	local talent_extension = ScriptUnit.extension(owner_unit, "talent_system")

	if not talent_extension:has_talent("kerillian_shade_activated_ability_enter_blur") then
		return func(self, ...)
	end

	local status_extension = self._status_extension
	local career_extension = self._career_extension
	local first_person_extension = self._first_person_extension
	local was_invisible = status_extension:is_invisible()

	self._buff_extension:add_buff("tb_kerillian_shade_vanish_stealth")
	first_person_extension:play_hud_sound_event("Play_career_ability_kerillian_shade_enter", nil, true)
	first_person_extension:play_remote_hud_sound_event("Play_career_ability_kerillian_shade_loop_husk")

	if not self._bot_player then
		if not was_invisible then
			first_person_extension:play_hud_sound_event("Play_career_ability_kerillian_shade_loop")
		end

		first_person_extension:animation_event("shade_stealth_ability")
		career_extension:set_state("kerillian_activate_shade")
	end

	local network_manager = self._network_manager

	if network_manager:game() then
		status_extension:set_is_dodging(true)
		network_manager.network_transmit:send_rpc_server("rpc_status_change_bool", NetworkLookup.statuses.dodging, true, network_manager:unit_game_object_id(owner_unit), 0, false)
	end

	career_extension:start_activated_ability_cooldown()
	self:_play_vo()
end)
mod_api.update_talent("we_shade", 6, 2, {
	description = "kerillian_shade_activated_ability_enter_blur_desc_2",
	description_values = {},
})
mod_api.insert_text("kerillian_shade_activated_ability_enter_blur_desc_2", "Infiltrate no longer grants bonus damage, but attacking does not end stealth. Reduce the cooldown of infiltrate by 40% and increase maximum charges by 1.")
