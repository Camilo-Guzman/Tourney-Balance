local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")
local reduce_cooldown_percent_on_owner = require("scripts/mods/TourneyBalance/_api/shared_utils").reduce_cooldown_percent_on_owner

--[[
	$BEGIN_TB
		---
		## Unchained
		### Career Ability
		**Living Bomb**
		- Never deals friendly fire.

		### Passives
		**Blood Magic**
		- The overcharge explosion deals no friendly fire.

		### Talents

		**Dissipate**
		- Reduced overcharge vented from blocking to 50% (from 100%).

		**Numb to Flames** (renamed from Numb to Pain)
		- Now also grants a stack on any damage taken (from only venting).

		**Enfeebling Flames**
		- Reduced damage reduction against burning enemies to 10% (from 30%).
		
		**Natural Talent**
		- Increased overcharge reduction to 20% (from 10%).

	$END_TB
]]

--[[

	Passives

]]
-- No friendly fire from Unchained's overcharge explosion or Living Bomb.
local TB_UNCHAINED_NO_FRIENDLY_FIRE_SOURCES = {
	overcharge = true,
	career_ability = true,
}
local tb_no_friendly_fire_templates = setmetatable({}, { __mode = "k" })

mod:add_create_explosion_wrapper(function (func, world, attacker_unit, impact_position, rotation, explosion_template, scale, damage_source, ...)
	local explosion_data = explosion_template and explosion_template.explosion

	if explosion_data and not explosion_data.no_friendly_fire and TB_UNCHAINED_NO_FRIENDLY_FIRE_SOURCES[damage_source] and ALIVE[attacker_unit] then
		local career_extension = ScriptUnit.has_extension(attacker_unit, "career_system")

		if career_extension and career_extension:career_name() == "bw_unchained" then
			local no_friendly_fire_template = tb_no_friendly_fire_templates[explosion_template]

			if not no_friendly_fire_template then
				no_friendly_fire_template = table.clone(explosion_template)
				no_friendly_fire_template.explosion.no_friendly_fire = true
				tb_no_friendly_fire_templates[explosion_template] = no_friendly_fire_template
			end

			explosion_template = no_friendly_fire_template
		end
	end

	return func(world, attacker_unit, impact_position, rotation, explosion_template, scale, damage_source, ...)
end)

--[[

	Talents

]]
--[[
	Dissipate
]]
-- Vanilla add_fatigue_points, plus Dissipate 50% vent (Outburst half stamina push disabled)
local block_breaking_fatigue_types = {
	blocked_attack = true,
	blocked_attack_2 = true,
	blocked_attack_3 = true,
	blocked_berzerker = true,
	blocked_charge = true,
	blocked_headbutt = true,
	blocked_ranged = true,
	blocked_running = true,
	blocked_slam = true,
	blocked_sv_cleave = true,
	blocked_sv_sweep = true,
	blocked_sv_sweep_2 = true,
	chaos_cleave = true,
	chaos_spawn_combo = true,
	complete = true,
	ogre_shove = true,
	shield_blocked_slam = true,
	sv_push = true,
	sv_shove = true,
}
mod:hook_origin(GenericStatusExtension, "add_fatigue_points", function (self, fatigue_type, attacking_unit, blocking_weapon_unit, fatigue_point_costs_multiplier, is_timed_block)
	local buff_extension = self.buff_extension

	if Development.parameter("disable_fatigue_system") then
		return
	end

	local player = self.player

	if player and player.remote then
		Crashify.print_exception("[GenericStatusExtension]", "Tried adding fatigue points to a remote player.")

		return
	end

	local amount = PlayerUnitStatusSettings.fatigue_point_costs[fatigue_type]
	local t = Managers.time:time("game")
	local max_fatigue = PlayerUnitStatusSettings.MAX_FATIGUE
	local max_fatigue_points = self.max_fatigue_points
	local fatigue_cost = amount * (max_fatigue / max_fatigue_points) * (fatigue_point_costs_multiplier or 1)

	if is_timed_block then
		fatigue_cost = buff_extension:apply_buffs_to_value(fatigue_cost, "timed_block_cost")
	end

	if amount and fatigue_point_costs_multiplier and amount < 2 and fatigue_point_costs_multiplier < 1 and buff_extension:has_buff_perk("in_arc_block_cost_reduction") then
		fatigue_cost = 0
	end

	if blocking_weapon_unit then
		fatigue_cost = buff_extension:apply_buffs_to_value(fatigue_cost, "block_cost")

		if buff_extension:has_buff_perk("overcharged_block") then
			local overcharge_extension = ScriptUnit.has_extension(self.unit, "overcharge_system")

			if overcharge_extension and overcharge_extension:above_overcharge_threshold() then
				fatigue_cost = fatigue_cost * 0.5

				amount = amount * 0.5 -- 1

				overcharge_extension:remove_charge(amount)
			end
		end
	end

	local fatigue = math.clamp(self.fatigue + fatigue_cost, 0, max_fatigue)

	self:set_fatigue_points(fatigue, fatigue_type)

	if blocking_weapon_unit then
		buff_extension:trigger_procs("on_block", attacking_unit, fatigue_type, blocking_weapon_unit)
	end

	if max_fatigue <= fatigue and block_breaking_fatigue_types[fatigue_type] then
		self:set_block_broken(true, t, attacking_unit)
	end

	if fatigue_cost > 0 then
		self.last_fatigue_gain_time = t
		self.show_fatigue_gui = true
	end

	if fatigue_type == "action_stun_push" then
		self.action_stun_push = true
	end

	local first_person_extension = self.first_person_extension

	if amount > PlayerUnitStatusSettings.fatigue_points_to_play_heavy_block_sfx and first_person_extension then
		first_person_extension:play_hud_sound_event("Play_player_combat_heavy_block_sweetner", nil, false)
	end
end)

--[[
	Numb to Flames (renamed from Numb to Pain)
]]
mod_api.insert_text("sienna_unchained_reduced_damage_taken_after_venting_2", "Numb to Flames")
-- Any damage taken, not only venting (server)
mod_api.insert_proc_function("tb_sienna_unchained_add_buffs_on_damage_taken", function (owner_unit, buff, params)
	if not ALIVE[owner_unit] then
		return
	end

	local buff_system = Managers.state.entity:system("buff_system")
	local buff_list = buff.template.buffs_to_add

	for i = 1, #buff_list do
		buff_system:add_buff(owner_unit, buff_list[i], owner_unit, false)
	end
end)
mod_api.update_talent_buff_template("bright_wizard", "sienna_unchained_reduced_damage_taken_after_venting", {
	buff_func = "tb_sienna_unchained_add_buffs_on_damage_taken",
})
mod_api.update_talent("bw_unchained", 4, 3, {
	description_values = {},
})
mod_api.insert_text("sienna_unchained_reduced_damage_taken_after_venting_desc_2", "Reduces damage taken by 5.0% and overcharge generated by Blood Magic by 16.6% for 15 seconds after venting or taking damage. Stacks 3 times.")

--[[
	Enfeebling Flames
]]
-- Burning enemies deal 10% less damage (from 30%). The multiplier is read straight from the buff template in
-- thp_stagger_damage_changes/02_damage_taken_changes.lua
mod_api.update_talent_buff_template("bright_wizard", "sienna_unchained_burning_enemies_reduced_damage", {
	multiplier = -0.1, -- -0.3
})
mod_api.update_talent("bw_unchained", 5, 1, { -- update description
	description_values = {
		{
			value_type = "percent",
			value = -0.1, -- buff_tweak_data.sienna_unchained_burning_enemies_reduced_damage.multiplier
		},
	},
})

--[[
	Natural Talent
]]
mod_api.update_talent_buff_template("bright_wizard", "sienna_unchained_reduced_overcharge", {
	multiplier = -0.2, -- -0.1
})
mod_api.update_talent("bw_unchained", 5, 3, { -- update description
	description_values = {
		{
			value_type = "percent",
			value = -0.2, -- buff_tweak_data.sienna_unchained_reduced_overcharge.multiplier
		},
	},
})


