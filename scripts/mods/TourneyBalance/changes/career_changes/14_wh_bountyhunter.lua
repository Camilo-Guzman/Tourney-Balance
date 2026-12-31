local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")
local is_local = require("scripts/mods/TourneyBalance/_api/shared_utils").is_local

--[[
	$BEGIN_TB
		---
		## Bounty Hunter
		### Passives
		**Blessed Shots**
		- Decreased cooldown to 10s (from 12s).
		- Added the 1 ammo reload on melee kills to the description.

		### Talents
		**Steel Crescendo**
		- Corrected talent description to melee power (from power).

		**Weight of Fire**
		- Increased ranged power per max ammo to 0.5% (from 0.4%).

		**Cruel Fortune**
		- Added a separate guaranteed critical hit (melee or ranged, 5s cooldown) on top of Blessed Shots.

		**Salvaged Ammunition**
		- Now triggers at or below 10% ammo remaining (from requiring fully empty).

		**Rile the Mob**
		- Ranged crits also grant the team 10% attack speed for 10s
		- Removed 40% crit damage on melee crits.

		**Job Well Done**
		- Decreased max damage reductions stacks to 20 (from 30).

		**Double Shotted**
		- Increased cooldown reduction to 80% (from 60%).

		**Indiscriminate Blast**
		- Every pellet has massively increased stagger.
	$END_TB
]]

--[[

	Passives

]]
mod_api.update_talent_buff_template("witch_hunter", "victor_bountyhunter_passive_crit_cooldown", {
	duration = 10, -- 12
})
-- The cooldown reduction and the 1 ammo reload on melee kills are both official passives
mod_api.insert_text("career_passive_desc_wh_2a_3", "Guaranteed ranged critical hit every 10 seconds. Melee kills reduce the cooldown by 3 seconds and reload 1 ammo.")

--[[

	Talents

]]

--[[
	Steel Crescendo
]]
mod_api.update_talent("wh_bountyhunter", 2, 2, {
	description_values = { },
})
mod_api.insert_text("victor_bountyhunter_power_burst_on_no_ammo_desc_2", "When his ranged weapon is empty, Victor gains 15% Melee Power and 15% Attack Speed for 10 seconds.")


--[[
	Weight of Fire
]]
mod_api.update_talent_buff_template("witch_hunter", "victor_bountyhunter_power_level_on_clip_size_buff", {
	multiplier = 0.005, -- 0.004
})
mod_api.update_talent("wh_bountyhunter", 2, 3, {
	description_values = {
		{
			value_type = "percent",
			value = 0.005, --buff_tweak_data.victor_bountyhunter_power_level_on_clip_size_buff.multiplier,
		},
	},
})

--[[
	Cruel Fortune
]]
-- A fully separate guaranteed crit, independent of Blessed Shots
mod_api.insert_talent_buff_template("witch_hunter", "tb_wh2_cruel_fortune_crit_buff", {
	bonus = 1,
	icon = "victor_bountyhunter_passive_reduced_cooldown",
	max_stacks = 1,
	stat_buff = "critical_strike_chance",
})
mod_api.insert_proc_function("tb_wh2_cruel_fortune_remove_crit_buff", function (owner_unit, buff, params)
	if not ALIVE[owner_unit] then
		return
	end

	local buff_extension = ScriptUnit.extension(owner_unit, "buff_system")
	local crit_buff = buff_extension:get_non_stacking_buff("tb_wh2_cruel_fortune_crit_buff")

	if crit_buff then
		buff_extension:remove_buff(crit_buff.id)
		buff_extension:add_buff("tb_wh2_cruel_fortune_cooldown_buff")
	end
end)
mod_api.insert_talent_buff_template("witch_hunter", "tb_wh2_cruel_fortune_crit_buff_removal", {
	buff_func = "tb_wh2_cruel_fortune_remove_crit_buff",
	event = "on_critical_action",
})
mod_api.insert_talent_buff_template("witch_hunter", "tb_wh2_cruel_fortune_cooldown_buff", {
	buff_to_add = "tb_wh2_cruel_fortune_crit_buff",
	duration = 5,
	duration_end_func = "add_buff_local",
	icon = "victor_bountyhunter_passive_reduced_cooldown",
	is_cooldown = true,
	max_stacks = 1,
	refresh_durations = true,
})
mod_api.update_talent("wh_bountyhunter", 4, 2, {
	buffs = {
		"tb_wh2_cruel_fortune_crit_buff",
		"tb_wh2_cruel_fortune_crit_buff_removal",
	},
})
mod_api.insert_text("victor_bountyhunter_passive_reduced_cooldown_desc_2", "Reduces the cooldown of Blessed Shots to 5 seconds. Blessed Shot is no longer reduced on melee kill. Gain a separate guaranteed critical strike every 5 seconds.")

--[[
	Salvaged Ammunition
]]
mod_api.update_talent_buff_template("witch_hunter", "victor_bountyhunter_restore_ammo_on_elite_kill", {
	ammo_bonus_fraction = 0.3, -- 0.3
})
mod_api.insert_text("victor_bountyhunter_restore_ammo_on_elite_kill_desc_2", "Killing elites or specials while at or below 10%% ammunition restores 30%% of max ammo. Killing elites or specials in melee fully reloads the ranged weapon.")
-- official proc, but restoring ammo at or below 10% ammo instead of only when empty
local function get_ranged_ammo_extension(inventory_extension)
	local slot_data = inventory_extension:get_slot_data("slot_ranged")
	local right_unit_1p = slot_data.right_unit_1p
	local left_unit_1p = slot_data.left_unit_1p

	return ScriptUnit.has_extension(right_unit_1p, "ammo_system") or ScriptUnit.has_extension(left_unit_1p, "ammo_system")
end
mod_api.insert_proc_function("victor_bounty_hunter_ammo_fraction_gain_out_of_ammo", function (owner_unit, buff, params)
	if not is_local(owner_unit) then
		return
	end

	if ALIVE[owner_unit] then
		local killed_unit_breed_data = params[2]

		if killed_unit_breed_data.elite or killed_unit_breed_data.special then
			local inventory_extension = ScriptUnit.extension(owner_unit, "inventory_system")
			local ammo_extension = get_ranged_ammo_extension(inventory_extension)
			local max_ammo = ammo_extension:max_ammo()

			if ammo_extension:remaining_ammo() + ammo_extension:ammo_count() <= max_ammo * 0.1 then
				local ammo_bonus_fraction = buff.template.ammo_bonus_fraction
				local ammo_amount = math.max(math.round(max_ammo * ammo_bonus_fraction), 1)

				ammo_extension:add_ammo_to_reserve(ammo_amount)
			end

			-- official: elite and special melee kills fully reload the clip from reserve ammo
			local melee_slot_data = inventory_extension:get_slot_data("slot_melee")
			local damage_source_name = params[1][DamageDataIndex.DAMAGE_SOURCE_NAME]

			if not melee_slot_data or damage_source_name ~= melee_slot_data.item_data.name then
				return
			end

			local missing_clip_ammo = ammo_extension:clip_size() - ammo_extension:ammo_count()
			local reload_amount = math.min(missing_clip_ammo, ammo_extension:remaining_ammo())

			if reload_amount > 0 then
				ammo_extension._ammo_immediately_available = true

				ammo_extension:add_ammo(reload_amount)

				ammo_extension._ammo_immediately_available = false

				ammo_extension:remove_ammo(reload_amount)
			end
		end
	end
end)

--[[
	Rile the Mob
]]
-- Ranged crits grant attack speed to Victor and all allies within 40m (same team proc as the vanilla movespeed buff).
mod_api.insert_talent_buff_template("witch_hunter", "tb_wh2_rile_the_mob_attack_speed_buff", {
	stat_buff = "attack_speed",
	multiplier = 0.1,
	duration = 10,
	max_stacks = 1,
	refresh_durations = true,
	-- icon = "victor_bountyhunter_movespeed_on_ranged_crit",
})
mod_api.insert_talent_buff_template("witch_hunter", "tb_wh2_rile_the_mob_attack_speed", {
	buff_func = "add_team_buff_on_ranged_critical_hit",
	buff_to_add = "tb_wh2_rile_the_mob_attack_speed_buff",
	event = "on_hit",
})
mod_api.update_talent("wh_bountyhunter", 5, 1, {
	buffs = {
		"victor_bountyhunter_party_movespeed_on_ranged_crit",
		"tb_wh2_rile_the_mob_attack_speed",
	},
})
mod_api.insert_text("victor_bountyhunter_party_movespeed_on_ranged_crit_desc_2", "Ranged critical hits grant Victor and his allies 10%% movement speed and 10%% attack speed for 10 seconds.")

--[[
	Job Well Done
]]
mod_api.update_talent_buff_template("witch_hunter", "victor_bountyhunter_stacking_damage_reduction_on_elite_or_special_kill_buff", {
	max_stacks = 20 -- 30
})
mod_api.update_talent("wh_bountyhunter", 5, 3, {
    description_values = {
		{
			value_type = "percent",
			value = -0.01
		},
		{
			value = 20 -- 30
		}
	},
})

--[[
	Double-Shotted
]]
mod_api.update_talent_buff_template("witch_hunter", "victor_bountyhunter_activated_ability_railgun_delayed_add", {
    max_stacks = 1,
    multiplier = 0.8, -- 0.6
})
mod_api.insert_text("victor_bountyhunter_activated_ability_railgun_desc_2", "Modifies Victor's sidearm to fire two powerful bullets in a straight line. Scoring a headshot with this attack will reduce the cooldown of Locked and Loaded by 80%%. This can only happen once.")


--[[
	Indiscriminate Blast
]]
-- Official description plus the stagger; own text id so a mod reload does not append it twice
mod_api.insert_text("tb_wh2_indiscriminate_blast_desc", Localize("victor_bountyhunter_activated_ability_blast_shotgun_desc_2") .. " Pellets have massively increased stagger.")
mod_api.update_talent("wh_bountyhunter", 6, 3, {
	description = "tb_wh2_indiscriminate_blast_desc",
})
-- Massive stagger: both shotgun barrels fire with the Indiscriminate Blast pellet profile
local INDISCRIMINATE_BLAST_PELLET_PROFILE = "tb_shot_shotgun_ability_blast"
local tb_indiscriminate_blast_actions = setmetatable({}, { __mode = "k" })

mod:hook(ActionCareerWHBountyhunter, "client_owner_start_action", function (func, self, new_action, ...)
	if self.talent_extension:has_talent("victor_bountyhunter_activated_ability_blast_shotgun") then
		local blast_action = tb_indiscriminate_blast_actions[new_action]

		if not blast_action then
			blast_action = table.shallow_copy(new_action)
			blast_action.damage_profile = INDISCRIMINATE_BLAST_PELLET_PROFILE
			tb_indiscriminate_blast_actions[new_action] = blast_action
		end

		new_action = blast_action
	end

	return func(self, new_action, ...)
end)
