local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")

--[[
	$BEGIN_TB
		---
		## Slayer
		### Passive
		**Trophy Hunter**
		- Each stack additionally grants 5% attack speed.
		- Damage bonus now also applies to ranged weapons.

		**Path of Carnage**
		- Attack speed increased to 10% (from 7.5%).

		### Career Skill
		**Leap**
		- Attack speed reduced to 15% (from 30%).

		### Talents
		**Slayer Skill**
		- Attack speed increased to 15% (from 10%).

		**Impatience**
		- Trophy Hunter stacks last 5 seconds (from 2).

		**Grimnir's Focus**
		- Reduced damage reduction to 30% (from 40%).

		**Barge**
		- Stagger strength on dodge increased to medium_push (from light_push).
		- Stagger radius on dodge increased to 3 (from 1.5).

		**No Escape**
		- Melee and ranged attacks no longer slow movement while Leap is active.
	$END_TB
]]

--[[

	Passive

]]

local function tb_slayer_has_talent(unit, talent_name)
	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")

	return not not (talent_extension and talent_extension:has_talent(talent_name, "dwarf_ranger", true))
end

-- Impatience extends Trophy Hunter stacks, runs wherever the buff is added (server and owner)
local TB_IMPATIENCE_STACK_DURATION = 5

local function tb_slayer_trophy_hunter_duration(unit, sub_buff_template, duration, buff_extension, params)
	if duration and tb_slayer_has_talent(unit, "bardin_slayer_passive_movement_speed") then
		duration = TB_IMPATIENCE_STACK_DURATION
	end

	return duration, nil
end

--[[
	Trophy Hunter
]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_passive_stacking_damage_buff", {
	stat_buff = "increased_weapon_damage", -- increased_weapon_damage_melee, now ranged too (High Tally's stack already uses this)
	duration_modifier_func = tb_slayer_trophy_hunter_duration, -- Added
})

-- 5% attack speed per stack. High Tally gets its own template since max_stacks lives on the sub-buff
mod_api.insert_talent_buff_template("dwarf_ranger", "tb_bardin_slayer_passive_attack_speed", {
	stat_buff = "attack_speed",
	multiplier = 0.05,
	max_stacks = 3,
	duration = 2,
	refresh_durations = true,
	duration_modifier_func = tb_slayer_trophy_hunter_duration,
})
mod_api.insert_talent_buff_template("dwarf_ranger", "tb_bardin_slayer_passive_attack_speed_high_tally", {
	stat_buff = "attack_speed",
	multiplier = 0.05,
	max_stacks = 4, -- High Tally
	duration = 2,
	refresh_durations = true,
})
mod_api.insert_text("career_passive_desc_dr_2a_3", "Hitting an enemy grants a stack of Trophy Hunter, increasing weapon damage by 10% and attack speed by 5%. Lasts 2 seconds, stacks up to 3 times.")

-- Buffs making up one Trophy Hunter stack for this Slayer's talents (Impatience, High Tally, Adrenaline Surge)
local function tb_slayer_trophy_hunter_buff_names(owner_unit)
	local talent_extension = ScriptUnit.extension(owner_unit, "talent_system")
	local buff_names = {
		"bardin_slayer_passive_stacking_damage_buff",
		"tb_bardin_slayer_passive_attack_speed",
	}

	if talent_extension:has_talent("bardin_slayer_passive_increased_max_stacks", "dwarf_ranger", true) then
		buff_names[1] = "bardin_slayer_passive_increased_max_stacks"
		buff_names[2] = "tb_bardin_slayer_passive_attack_speed_high_tally"
	end

	if talent_extension:has_talent("bardin_slayer_passive_movement_speed", "dwarf_ranger", true) then
		buff_names[#buff_names + 1] = "bardin_slayer_passive_movement_speed"
	end

	if talent_extension:has_talent("bardin_slayer_passive_cooldown_reduction_on_max_stacks", "dwarf_ranger", true) then
		buff_names[#buff_names + 1] = "bardin_slayer_passive_cooldown_reduction_on_max_stacks"
	end

	return buff_names
end

mod_api.insert_proc_function("add_bardin_slayer_passive_buff", function(owner_unit, buff, params)
	if not Managers.state.network.is_server or not Unit.alive(owner_unit) then
		return
	end

	local buff_system = Managers.state.entity:system("buff_system")

	for _, buff_name in ipairs(tb_slayer_trophy_hunter_buff_names(owner_unit)) do
		buff_system:add_buff(owner_unit, buff_name, owner_unit, false)
	end
end)

--[[
	Path of Carnage
]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_passive_attack_speed", {
	multiplier = 0.1, -- 0.075
})
mod_api.insert_text("career_passive_desc_dr_2b_2", "Increases attack speed by 10%.")

--[[

	Career Skill

]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_activated_ability", {
	name = TalentBuffTemplates.dwarf_ranger.bardin_slayer_activated_ability.buffs[1].name, -- keep sub-buff name, the api would reset it to the template key
	multiplier = 0.15, -- 0.3
})
mod_api.insert_text("career_active_desc_dr_2_2", "Bardin leaps forward, staggering enemies where he lands. Grants 15% attack speed for 10 seconds.")

--[[

	Talents

]]

--[[
	Slayer Skill
]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_attack_speed_on_double_one_handed_weapons", {
	multiplier = 0.15 -- 0.1
})
mod_api.update_talent("dr_slayer", 2, 1, { -- update description
	description_values = {
		{
			value_type = "percent",
			value = 0.15, --buff_tweak_data.bardin_slayer_attack_speed_on_double_one_handed_weapons_buff.multiplier,
		},
		{
			value_type = "percent",
			value = 0.15, --buff_tweak_data.bardin_slayer_power_on_double_two_handed_weapons_buff.multiplier,
		},
},
})

--[[
	Impatience
]]
-- Only granted with Impatience, so it uses the extended Trophy Hunter duration directly
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_passive_movement_speed", {
	duration = TB_IMPATIENCE_STACK_DURATION, -- 2
	icon = "bardin_slayer_passive_movement_speed", -- Added, Impatience's talent icon
})
mod_api.insert_text("bardin_slayer_passive_movement_speed_desc", "Each stack of Trophy Hunter increases movement speed by 10.0%%. Trophy Hunter stacks now last 5 seconds.")

--[[
	Adrenaline Surge
]]
--[[
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_passive_cooldown_reduction_on_max_stacks", {
	duration = 2,
	multiplier = 0.67, -- Added
	max_stacks = 3, -- 1
})
mod_api.insert_text("bardin_slayer_passive_cooldown_reduction_on_max_stacks_desc", "Each stack of Trophy Hunter increases cooldown regeneration by 67%.")
--]]

--[[
	Barge
]]
-- Medium push
ExplosionTemplates.bardin_slayer_push_on_dodge.explosion.damage_profile = "medium_push" -- light_push
ExplosionTemplates.bardin_slayer_push_on_dodge.explosion.radius = 3 -- 1.5
ExplosionTemplates.bardin_slayer_push_on_dodge.explosion.max_damage_radius = 3 -- 1.5


--[[
	Grimnir's Focus
]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_slayer_damage_reduction_on_melee_charge_action_buff", {
	multiplier = -0.3, -- -0.4
})
mod_api.update_talent("dr_slayer", 5, 2, { -- update description
	description_values = {
		{
			value_type = "percent",
			value = -0.3, -- buff_tweak_data.bardin_slayer_damage_reduction_on_melee_charge_action_buff.multiplier
		},
		{
			value = 5, -- buff_tweak_data.bardin_slayer_damage_reduction_on_melee_charge_action_buff.duration
		},
	},
})

--[[
	No Escape
]]
-- While the No Escape Leap buff is up, melee and ranged weapon actions don't slow movement.
-- Carried objects (sacks, statues, torches) use the same buffs, so only the weapon slots are affected
local TB_NO_ESCAPE_MOVEMENT_PENALTY_BUFFS = {
	"planted_decrease_movement",
	"planted_fast_decrease_movement",
	"planted_charging_decrease_movement",
}
local TB_NO_ESCAPE_WEAPON_SLOTS = {
	slot_melee = true,
	slot_ranged = true,
}

local function tb_no_escape_removes_movement_penalty(unit)
	local buff_extension = ScriptUnit.has_extension(unit, "buff_system")

	if not (buff_extension and buff_extension:has_buff_type("bardin_slayer_activated_ability_movement")) then
		return false
	end

	local inventory_extension = ScriptUnit.has_extension(unit, "inventory_system")

	return not not (inventory_extension and TB_NO_ESCAPE_WEAPON_SLOTS[inventory_extension:get_wielded_slot_name()])
end

-- Done after all mods load so a later rewrite of these templates can't drop the condition
mod:add_all_mods_loaded_function(function ()
	for _, buff_name in ipairs(TB_NO_ESCAPE_MOVEMENT_PENALTY_BUFFS) do
		mod:add_buff_apply_condition(buff_name, function (unit, template, params)
			return mod:is_action_movement_speed_up(params) or not tb_no_escape_removes_movement_penalty(unit)
		end)
	end
end)
mod_api.insert_text("bardin_slayer_activated_ability_movement_desc_2", "Leap increases movement speed by %g%% and removes movement slowdown from weapons.")

