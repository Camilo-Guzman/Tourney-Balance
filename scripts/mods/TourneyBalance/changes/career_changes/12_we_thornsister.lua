local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")

--[[
	$BEGIN_TB
		---
		## Sister of the Thorn
		### Passives
		**A Cluster of Radiants**
		- Radiance starts out ready.

		**A Sustenance of Leechlings**
		- Decreased temp health siphon from team to 10% (from 100%).

		**Blackvenom Blades**
		- Lowered damage taken debuff to 8% (from 12%) per stack.
		- Melee attacks only apply poison to man-sized enemies.
		- Melee headshots poison all enemies.

		**An Attendance of Munificents**
		- The party's 25% increased healing received only applies to healing from temporary health talents (Execute, Carve, Sting, Second Wind) and healing items (from all healing).

		### Talents
		**Surge of Malice**
		- Lowered required health threshold to 80% (from 90%).

		**Atharti's Delight**
		- Changed to melee headshots (from melee hits) against poisoned enemies to apply bleed.

		**Briar's Malice**
		- Only consume crit stacks on hit, and at most 1 stack per attack (even against multiple enemies).

		**Bonded Spirit**
		- Updated description: Internal CD of losing cooldown is 1s.

		**Radiant Inheritance**
		- Activates on any Thornwake cast, regular or Radiance (from only when consuming Radiance).
		- Allies now also see a depleting-icon timer for the buff (previously a static icon).

		**Recursive Toxin**
		- Blackvenom now stacks up to 3 times (from 2).

		**Repel**
		- Additionally grants passive 100% increased stamina recovery.

		**Ironbark Thicket**
		- When holding cast, pressing weapon special key toggles a flat-wall mode (Ironbark Thicket icon)
		- A flat wall no longer blocks enemy movement, but enemies touching it are slowed by 50% for 10s.
		- All enemies inside a flat wall are poisoned with max Blackvenom stacks (3 with Recursive Toxin).

		**Tanglegrasp Thicket**
		- Reduced drag amount of Berserkers to 0.1 (from 1). Same as Stormvermin
		- Reduced stagger strength against berserker and armoured enemies to medium_stagger (from heavy_stagger)

		**Blackvenom Thicket**
		- Enemies hit are stunned for 4 seconds (held in stagger, unable to act), including bosses and lords.
		- With Recursive Toxin, a single cast applies all 3 Blackvenom stacks.
	$END_TB
]]

--[[

	Passive

]]
--[[
	A Cluster of Radiants
]]
-- Start with all Radiance charges ready
mod:hook_safe(PassiveAbilityThornsister, "extensions_ready", function (self)
	local career_extension = self._career_extension

	if career_extension then
		local _, max_uses = career_extension:get_extra_ability_uses()

		career_extension:modify_extra_ability_uses(max_uses)
	end
end)

--[[
	A Sustenance of Leechlings
]]
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_passive_temp_health_funnel_aura_buff", {
	multiplier = 0.10
})

--[[
	An Attendance of Munificents
]]
-- The 25% only applies to THP talent and healing item heals
local MUNIFICENTS_BUFF = "kerillian_thorn_sister_passive_healing_received_aura_buff"
local MUNIFICENTS_MULTIPLIER = BuffTemplates[MUNIFICENTS_BUFF].buffs[1].multiplier -- 0.25 (vanilla tweak data)
local MUNIFICENTS_ITEM_HEAL_TYPES = {
	healing_draught = true,
	healing_draught_temp_health = true,
	bandage = true,
	bandage_temp_health = true,
	bandage_trinket = true, -- trinket self-heal
	buff_shared_medpack = true, -- medical supplies trait
	buff_shared_medpack_temp_health = true,
}

BuffTemplates[MUNIFICENTS_BUFF].buffs[1].stat_buff = nil
TalentBuffTemplates.wood_elf[MUNIFICENTS_BUFF].buffs[1].stat_buff = nil

mod:hook(DamageUtils, "apply_buffs_to_heal", function (func, healed_unit, healer_unit, heal_amount, heal_type, healed_units)
	local buffed_heal_amount, shared_medpack = func(healed_unit, healer_unit, heal_amount, heal_type, healed_units)

	if MUNIFICENTS_ITEM_HEAL_TYPES[heal_type] or mod:is_thp_talent_heal() then
		local buff_extension = ScriptUnit.has_extension(healed_unit, "buff_system")

		-- Added on the base amount: stacks additively like the stat did
		if buff_extension and buff_extension:has_buff_type(MUNIFICENTS_BUFF) then
			buffed_heal_amount = buffed_heal_amount + heal_amount * MUNIFICENTS_MULTIPLIER
		end
	end

	return buffed_heal_amount, shared_medpack
end)
mod_api.insert_text("career_passive_desc_we_thornsister_c", "Healing received by the party from temporary health talents and healing items is increased by 25%.")

--[[
	Blackvenom Blades
]]
local THORN_SISTER_POISON = "thorn_sister_passive_poison"
local RECURSIVE_TOXIN_POISON = "thorn_sister_passive_poison_improved"
local BLACKVENOM_DEBUFF_MULTIPLIER = 0.08 -- 0.12

BuffTemplates[THORN_SISTER_POISON].buffs[1].multiplier = BLACKVENOM_DEBUFF_MULTIPLIER
BuffTemplates[RECURSIVE_TOXIN_POISON].buffs[1].multiplier = BLACKVENOM_DEBUFF_MULTIPLIER

local function get_blackvenom_poison(owner_unit)
	local talent_extension = ScriptUnit.has_extension(owner_unit, "talent_system")
	local has_recursive_toxin = talent_extension and talent_extension:has_talent("kerillian_thorn_sister_double_poison")

	return has_recursive_toxin and RECURSIVE_TOXIN_POISON or THORN_SISTER_POISON
end

local function is_headshot(hit_zone_name)
	return hit_zone_name == "head" or hit_zone_name == "neck" or hit_zone_name == "weakspot"
end

-- Melee attacks only poison man-sized enemies (no Lords, Monsters or super-armoured enemies), headshots poison all.
-- params: hit_unit, attack_type, hit_zone_name, ...
local melee_poison_params = {}

mod_api.insert_proc_function("tb_thorn_sister_add_melee_poison", function (owner_unit, buff, params)
	local hit_unit = params[1]

	if not ALIVE[owner_unit] or not HEALTH_ALIVE[hit_unit] then
		return
	end

	local attack_type = params[2]

	if attack_type ~= "light_attack" and attack_type ~= "heavy_attack" then
		return
	end

	local breed = Unit.get_data(hit_unit, "breed")
	local is_man_sized = breed and not breed.boss and not breed.primary_armor_category

	if not is_man_sized and not is_headshot(params[3]) then
		return
	end

	if not ScriptUnit.has_extension(hit_unit, "buff_system") then
		return
	end

	table.clear(melee_poison_params)

	melee_poison_params.power_level = ScriptUnit.extension(owner_unit, "career_system"):get_career_power_level()
	melee_poison_params.attacker_unit = owner_unit

	Managers.state.entity:system("buff_system"):add_buff_synced(hit_unit, get_blackvenom_poison(owner_unit), BuffSyncType.LocalAndServer, melee_poison_params)
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_poison_on_hit", {
	buff_func = "tb_thorn_sister_add_melee_poison", -- thorn_sister_add_melee_poison
})
mod_api.insert_text("career_passive_desc_we_thornsister_a_2", "Melee attacks against man-sized enemies apply a Poison that deals damage and increases damage suffered by 8% for 10 seconds. Max 1 stack. Melee headshots apply it to all enemies.")

--[[

	Talents

]]
--[[
	Surge of Malice
]]
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_attack_speed_on_full", {
	health_threshold = 0.8, -- 0.9
})
mod_api.update_talent("we_thornsister", 2, 1, {
	description_values = {},
})
mod_api.insert_text("kerillian_thorn_sister_attack_speed_on_full_desc", "Increases attack speed by 15% while above 80% health.")

--[[
	Atharti's Delight
]]
-- Bleed only on melee headshots against poisoned enemies
mod_api.insert_proc_function("tb_thorn_sister_add_bleed_on_headshot", function (owner_unit, buff, params)
	if is_headshot(params[3]) then
		return ProcFunctions.thorn_sister_add_bleed_on_hit(owner_unit, buff, params)
	end
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_big_bleed", {
	buff_func = "tb_thorn_sister_add_bleed_on_headshot", -- thorn_sister_add_bleed_on_hit
})
mod_api.insert_text("kerillian_thorn_sister_crit_big_bleed_desc_2", "Melee headshots against poisoned enemies inflict bleed.")

--[[
	Briar's Malice
]]
-- Consume 1 stack, only on hit
local TB_CRIT_STACK_AOE_WINDOW = 0.5
local tb_crit_stack_last_aoe_consume_t = setmetatable({}, { __mode = "k" })
mod_api.insert_proc_function("tb_thorn_sister_remove_crit_stack_on_first_hit", function (owner_unit, buff, params)
	local attack_type = params[2]
	local target_number = params[4]

	if target_number and target_number > 1 then
		return
	end

	if attack_type == "aoe" or attack_type == "grenade" then
		local t = Managers.time:time("game")
		local last_consume_t = tb_crit_stack_last_aoe_consume_t[owner_unit]

		if last_consume_t and t - last_consume_t < TB_CRIT_STACK_AOE_WINDOW then
			return
		end

		tb_crit_stack_last_aoe_consume_t[owner_unit] = t
	end

	return ProcFunctions.remove_ref_buff_stack_woods(owner_unit, buff, params)
end)
-- Deepwood Staff's Lift also consumes a stack
mod_api.insert_proc_function("tb_thorn_sister_remove_crit_stack_on_lift", function (owner_unit, buff, params)
	local action_kind = params[1]

	if action_kind ~= "spirit_storm" then
		return
	end

	return ProcFunctions.remove_ref_buff_stack_woods(owner_unit, buff, params)
end)
mod_api.insert_talent_buff_template("wood_elf", "kerillian_thorn_sister_crit_on_any_ability_handler", {
	{
		name = "kerillian_thorn_sister_crit_on_any_ability_handler",
		buff_func = "tb_thorn_sister_remove_crit_stack_on_first_hit",
		buff_to_remove = "kerillian_thorn_sister_crit_on_any_ability_buff",
		event = "on_hit",
		max_stacks = 1,
	},
	{
		name = "kerillian_thorn_sister_crit_on_any_ability_handler_lift",
		buff_func = "tb_thorn_sister_remove_crit_stack_on_lift",
		buff_to_remove = "kerillian_thorn_sister_crit_on_any_ability_buff",
		event = "on_critical_action",
		max_stacks = 1,
	},
})

--[[
	Bonded Spirit
]]
mod_api.insert_text("kerillian_thorn_sister_faster_passive_desc", "Reduce the cooldown of Radiance by 50%%, taking damage increases the cooldown by 2 seconds (1 second internal cooldown).")

--[[
	Radiant Inheritance
]]
-- Depleting-icon timer for allies
local radiant_thorn_ally_timer_ids = setmetatable({}, { __mode = "k" })
mod_api.insert_talent_buff_template("wood_elf", "tb_radiant_inheritance_ally_timer", {
	icon = "kerillian_thornsister_avatar",
	max_stacks = 1,
	refresh_durations = true,
})
local function tb_radiant_thorn_refresh_ally_timer(ally_unit, remaining_duration)
	local buff_system = Managers.state.entity:system("buff_system")
	local buff_id = buff_system:add_buff_synced(ally_unit, "tb_radiant_inheritance_ally_timer", BuffSyncType.All, {
		external_optional_duration = remaining_duration,
	})

	-- A refresh returns -1: keep the tracked id so it can still be removed
	if buff_id and buff_id ~= -1 then
		radiant_thorn_ally_timer_ids[ally_unit] = buff_id
	end
end
local function tb_radiant_thorn_duration_modifier(unit, sub_buff_template, duration, buff_extension, params)
	-- Push the new duration to allies in range
	if Managers.state.network.is_server then
		local side = Managers.state.side.side_by_unit[unit]

		if side then
			local range = sub_buff_template.range
			local range_squared = range * range
			local caster_position = POSITION_LOOKUP[unit]
			local player_and_bot_units = side.PLAYER_AND_BOT_UNITS

			for i = 1, #player_and_bot_units do
				local ally_unit = player_and_bot_units[i]

				if ally_unit ~= unit and HEALTH_ALIVE[ally_unit] and Vector3.distance_squared(caster_position, POSITION_LOOKUP[ally_unit]) < range_squared then
					tb_radiant_thorn_refresh_ally_timer(ally_unit, duration)
				end
			end
		end
	end

	return duration
end
-- Piggybacks on the aura buff's range check
local tb_radiant_thorn_vanilla_activate_buff_on_distance = BuffFunctionTemplates.functions.activate_buff_on_distance
mod_api.insert_buff_function("tb_radiant_thorn_activate_buff_on_distance", function (owner_unit, buff, params)
	tb_radiant_thorn_vanilla_activate_buff_on_distance(owner_unit, buff, params)

	if not Managers.state.network.is_server then
		return
	end

	local side = Managers.state.side.side_by_unit[owner_unit]

	if not side then
		return
	end

	local remaining_duration = buff.duration and buff.start_time + buff.duration - Managers.time:time("game")
	local range = buff.range
	local range_squared = range * range
	local caster_position = POSITION_LOOKUP[owner_unit]
	local buff_system = Managers.state.entity:system("buff_system")
	local player_and_bot_units = side.PLAYER_AND_BOT_UNITS

	for i = 1, #player_and_bot_units do
		local ally_unit = player_and_bot_units[i]

		if ally_unit ~= owner_unit and HEALTH_ALIVE[ally_unit] then
			local inside = Vector3.distance_squared(caster_position, POSITION_LOOKUP[ally_unit]) < range_squared
			local timer_id = radiant_thorn_ally_timer_ids[ally_unit]

			if inside and not timer_id and remaining_duration and remaining_duration > 0 then
				tb_radiant_thorn_refresh_ally_timer(ally_unit, remaining_duration)
			elseif not inside and timer_id then
				buff_system:remove_buff_synced(ally_unit, timer_id)
				radiant_thorn_ally_timer_ids[ally_unit] = nil
			end
		end
	end
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_team_buff_aura", {
	refresh_durations = true,
	duration_modifier_func = tb_radiant_thorn_duration_modifier,
	update_func = "tb_radiant_thorn_activate_buff_on_distance",
})
-- Fires once on every cast, both regular Thornwake and Radiance
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_passive_team_buff", {
	event = "on_ability_cooldown_started", -- on_extra_ability_consumed
})
mod_api.insert_text("kerillian_thorn_sister_passive_team_buff_desc", "Casting Thornwake grants Kerillian and nearby allies 15.0%% power and 5.0%% critical strike chance for 10 seconds.")

--[[
	Recursive Toxin
]]
local RECURSIVE_TOXIN_MAX_STACKS = 3 -- 2

BuffTemplates[RECURSIVE_TOXIN_POISON].buffs[1].max_stacks = RECURSIVE_TOXIN_MAX_STACKS
mod_api.update_talent("we_thornsister", 5, 1, {
	description = "kerillian_thorn_sister_double_poison_desc",
	description_values = {},
})
mod_api.insert_text("kerillian_thorn_sister_double_poison_desc", "Blackvenom effects can now stack. Max 2 stacks.")

--[[
	Repel
]]
mod_api.insert_talent_buff_template("wood_elf", "tb_repel_stamina_recovery", {
	stat_buff = "fatigue_regen",
	multiplier = 1.0,
})
mod_api.update_talent("we_thornsister", 5, 3, {
	description = "kerillian_thorn_sister_big_push_desc",
	description_values = {},
	buffs = {
		"kerillian_thorn_sister_big_push",
		"tb_repel_stamina_recovery",
	},
})
mod_api.insert_text("kerillian_thorn_sister_big_push_desc", "Pushing at full stamina increases the strength and range of the push by 100%. Increases stamina recovery by 100%.")

--[[
	Ironbark Thicket
]]
-- Tanky wall only: action_three toggles a flat wall while aiming. It doesn't block movement, but slows enemies.
local function tb_tilt_wall_rotation(wall_rotation, tilt_angle)
	local up = Vector3.up()
	local forward = Quaternion.forward(wall_rotation)
	local cos_t = math.cos(tilt_angle)
	local sin_t = math.sin(tilt_angle)
	local tilted_up = up * cos_t + forward * sin_t
	local tilted_forward = forward * cos_t - up * sin_t

	return Quaternion.look(tilted_forward, tilted_up)
end

-- Flat wall segment -> caster. Set in spawn_func (server-only).
local tb_flat_wall_units = setmetatable({}, { __mode = "k" })
local TB_FLAT_WALL_ENEMY_SLOW_MULTIPLIER = 0.5 -- 50% slowdown, used by both slows

-- AI movement has two paths, so the slow is applied twice:
-- (1) navbot pathing, via the movement-modifier stack
mod_api.insert_buff_function("tb_apply_flat_wall_enemy_slow", function (unit, buff, params, world)
	if Managers.state.network.is_server then
		local navigation_extension = ScriptUnit.has_extension(unit, "ai_navigation_system")

		if navigation_extension then
			buff.movement_modifier_id = navigation_extension:add_movement_modifier(buff.template.multiplier)
		end
	end
end)
mod_api.insert_buff_function("tb_remove_flat_wall_enemy_slow", function (unit, buff, params, world)
	if Managers.state.network.is_server and buff.movement_modifier_id then
		local navigation_extension = ScriptUnit.has_extension(unit, "ai_navigation_system")

		if navigation_extension then
			navigation_extension:remove_movement_modifier(buff.movement_modifier_id)
		end
	end
end)
mod_api.insert_buff_template("tb_flat_wall_enemy_slow", {
	apply_buff_func = "tb_apply_flat_wall_enemy_slow",
	remove_buff_func = "tb_remove_flat_wall_enemy_slow",
	multiplier = TB_FLAT_WALL_ENEMY_SLOW_MULTIPLIER, -- direct factor
	duration = 10, -- not refreshed on purpose
	max_stacks = 1,
})
-- (2) charges/lunges, which set velocity directly (normal movement never does, so no double slow).
-- Lua and engine-optimized extensions both need the hook.
local function tb_set_slowed_wanted_velocity(func, self, wanted_velocity)
	local buff_extension = ScriptUnit.has_extension(self._unit, "buff_system")

	if buff_extension and buff_extension:has_buff_type("tb_flat_wall_enemy_slow") then
		wanted_velocity = wanted_velocity * TB_FLAT_WALL_ENEMY_SLOW_MULTIPLIER
	end

	func(self, wanted_velocity)
end
mod:hook(AILocomotionExtension, "set_wanted_velocity", tb_set_slowed_wanted_velocity)
mod:hook(AILocomotionExtensionC, "set_wanted_velocity", tb_set_slowed_wanted_velocity)

-- Icon shown while flat-wall mode is on
mod_api.insert_buff_template("tb_flat_wall_mode_active", {
	icon = "kerillian_thornsister_healing_wall",
	max_stacks = 1,
})
local function tb_remove_buff_type(buff_extension, buff_name)
	local stacks = buff_extension:get_stacking_buff(buff_name)

	if stacks then
		for i = 1, #stacks do
			buff_extension:remove_buff(stacks[i].id)
		end
	end
end
-- Edge-detected toggle, stored per owner_unit so it persists across casts
local tb_flat_wall_toggle_state = setmetatable({}, { __mode = "k" })
mod:hook_safe(ActionCareerWEThornsisterTargetWall, "_update_targeting", function (self)
	if self.is_bot then
		self._wall_tilt_angle = 0
		return
	end

	local owner_unit = self.owner_unit
	local talent_extension = ScriptUnit.has_extension(owner_unit, "talent_system")

	if not (talent_extension and talent_extension:has_talent("kerillian_thorn_sister_tanky_wall")) then
		tb_flat_wall_toggle_state[owner_unit] = nil
		self._tb_action_three_was_held = false
		self._wall_tilt_angle = 0
		return
	end

	local input_extension = ScriptUnit.extension(owner_unit, "input_system")
	local action_three_held = input_extension:get("action_three")

	if action_three_held and not self._tb_action_three_was_held then
		local is_now_active = not tb_flat_wall_toggle_state[owner_unit]

		tb_flat_wall_toggle_state[owner_unit] = is_now_active

		local buff_extension = ScriptUnit.has_extension(owner_unit, "buff_system")

		if buff_extension then
			if is_now_active then
				buff_extension:add_buff("tb_flat_wall_mode_active")
			else
				tb_remove_buff_type(buff_extension, "tb_flat_wall_mode_active")
			end
		end
	end

	self._tb_action_three_was_held = action_three_held
	self._wall_tilt_angle = tb_flat_wall_toggle_state[owner_unit] and math.pi / 2 or 0
end)
-- Carry the tilt angle to spawn_func
mod:hook(ActionCareerWEThornsisterTargetWall, "finish", function (func, self, reason, data)
	local targeting_data = func(self, reason, data)

	if targeting_data then
		targeting_data.wall_tilt_angle = self._wall_tilt_angle or 0
	end

	-- Keep the toggle when chaining into another targeting sub-action (still aiming)
	local next_action_settings = data and data.new_action_settings

	if next_action_settings and next_action_settings.kind == "career_we_thornsister_target_wall" then
		return targeting_data
	end

	-- Otherwise reset here, the one guaranteed exit (targeting_data can be non-nil without a cast).
	-- A real cast already copied the angle above.
	local owner_unit = self.owner_unit

	tb_flat_wall_toggle_state[owner_unit] = nil

	local buff_extension = ScriptUnit.has_extension(owner_unit, "buff_system")

	if buff_extension then
		tb_remove_buff_type(buff_extension, "tb_flat_wall_mode_active")
	end

	return targeting_data
end)
mod:hook(ActionCareerWEThornsisterWall, "client_owner_start_action", function (func, self, new_action, t, chain_action_data, power_level, action_init_data)
	self._wall_tilt_angle = chain_action_data and chain_action_data.wall_tilt_angle or 0

	func(self, new_action, t, chain_action_data, power_level, action_init_data)
end)
-- Tilt wall_rotation here so it survives the spawn RPC to the server
mod:hook(ActionCareerWEThornsisterWall, "_spawn_wall", function (func, self, num_segments, segments, wall_rotation)
	local should_tilt = self.talent_extension:has_talent("kerillian_thorn_sister_tanky_wall")
	local tilt_angle = should_tilt and self._wall_tilt_angle or 0
	local final_wall_rotation = tilt_angle > 0 and tb_tilt_wall_rotation(wall_rotation, tilt_angle) or wall_rotation

	func(self, num_segments, segments, final_wall_rotation)
end)

local WALL_UNIT_NAME = "units/beings/player/way_watcher_thornsister/abilities/ww_thornsister_thorn_wall_01"
local BLEED_WALL_UNIT_NAME = "units/beings/player/way_watcher_thornsister/abilities/ww_thornsister_thorn_wall_01_bleed"
SpawnUnitTemplates.thornsister_thorn_wall_unit = {
	spawn_func = function (source_unit, position, rotation, state_int, group_spawn_index)
		-- forward.z is ~0 upright, ~±1 flat. Coarse threshold: network compression makes client casts inexact.
		-- Also disables the nav-tag volume, which would block AI regardless of the tilt.
		local is_tilted = math.abs(Quaternion.forward(rotation).z) > 0.5
		local unit_name = WALL_UNIT_NAME
		local life_time = 6
		local create_nav_tag_volume = not is_tilted
		local talent_extension = ScriptUnit.has_extension(source_unit, "talent_system")

		if talent_extension then
			if talent_extension:has_talent("kerillian_thorn_sister_tanky_wall") then
				life_time = life_time + 4.2
			elseif talent_extension:has_talent("kerillian_thorn_sister_debuff_wall") then
				life_time = life_time * 0.17
				create_nav_tag_volume = false
				unit_name = BLEED_WALL_UNIT_NAME
			end
		end

		local extension_init_data = {
			area_damage_system = {
				aoe_dot_damage = 0,
				radius = 0.3,
				area_damage_template = "we_thornsister_thorn_wall",
				invisible_unit = false,
				nav_tag_volume_layer = "temporary_wall",
				create_nav_tag_volume = create_nav_tag_volume,
				aoe_init_damage = 0,
				damage_source = "career_ability",
				aoe_dot_damage_interval = 0,
				damage_players = false,
				source_attacker_unit = source_unit,
				life_time = life_time
			},
			props_system = {
				life_time = life_time,
				owner_unit = source_unit,
				despawn_sound_event = "career_ability_kerillian_sister_wall_disappear",
				wall_index = state_int
			},
			health_system = {
				health = 20
			},
			death_system = {
				death_reaction_template = "thorn_wall",
				is_husk = false
			},
			hit_reaction_system = {
				is_husk = false,
				hit_reaction_template = "level_object"
			}
		}
		-- Set at spawn: clients wouldn't reliably get a large rotation change afterwards
		local random_spin = Quaternion(Vector3.up(), math.random() * 2 * math.pi - math.pi)
		local final_rotation = is_tilted and Quaternion.multiply(rotation, random_spin) or random_spin
		local wall_unit = Managers.state.unit_spawner:spawn_network_unit(unit_name, "thornsister_thorn_wall_unit", extension_init_data, position, final_rotation)

		if is_tilted then
			tb_flat_wall_units[wall_unit] = source_unit
		end

		local thorn_wall_extension = ScriptUnit.has_extension(wall_unit, "props_system")

		if thorn_wall_extension then
			thorn_wall_extension.group_spawn_index = group_spawn_index
		end
	end
}
mod_api.insert_text("kerillian_thorn_sister_tanky_wall_desc_2", "Increase the width of the Thorn Wall and duration to 10 seconds.\n\nWeapon special: Toggles Thornbed, slowing enemies inside by 50%% for 10 seconds and applying max stacks of max stacks of Blackvenom Poison.")

-- Slows/poisons enemies in flat walls via the wall's per-tick update. Kept last so failing hook can't stop rest of section loading.
local tb_flat_wall_last_check_t = setmetatable({}, { __mode = "k" })
local TB_FLAT_WALL_CHECK_INTERVAL = 0.1 -- per-frame was too expensive
local TB_FLAT_WALL_EFFECT_RADIUS_SQ = 0.5 * 0.5 -- separate from the "radius" param

-- Thornbed poison: max stacks on every enemy. Throttled per enemy.
local TB_FLAT_WALL_POISON_INTERVAL = 0.5
local tb_flat_wall_poison_next_t = setmetatable({}, { __mode = "k" })
local tb_flat_wall_poison_params = {}

local function tb_flat_wall_poison_enemy(enemy_unit, buff_extension, source_unit, poison, t)
	local next_t = tb_flat_wall_poison_next_t[enemy_unit]

	if next_t and t < next_t then
		return
	end

	tb_flat_wall_poison_next_t[enemy_unit] = t + TB_FLAT_WALL_POISON_INTERVAL

	table.clear(tb_flat_wall_poison_params)

	tb_flat_wall_poison_params.power_level = ScriptUnit.extension(source_unit, "career_system"):get_career_power_level()
	tb_flat_wall_poison_params.attacker_unit = source_unit

	for _ = 1, BuffUtils.get_max_stacks(poison) do
		buff_extension:add_buff(poison, tb_flat_wall_poison_params)
	end
end

mod:hook(AreaDamageTemplates.templates.we_thornsister_thorn_wall.client, "update", function (func, world, radius, aoe_unit, ...)
	func(world, radius, aoe_unit, ...)

	local source_unit = tb_flat_wall_units[aoe_unit]

	if not source_unit then
		return
	end

	local t = Managers.time:time("game")
	local last_check_t = tb_flat_wall_last_check_t[aoe_unit]

	if last_check_t and t - last_check_t < TB_FLAT_WALL_CHECK_INTERVAL then
		return
	end

	tb_flat_wall_last_check_t[aoe_unit] = t

	local side = Managers.state.side.side_by_unit[aoe_unit]

	if not side then
		return
	end

	local area_damage_position = POSITION_LOOKUP[aoe_unit]

	if not area_damage_position then
		return
	end

	-- Poison needs a living caster, the slow doesn't
	local poison = ALIVE[source_unit] and get_blackvenom_poison(source_unit)
	local flat_wall_position = Vector3.flat(area_damage_position) -- horizontal only, ignores terrain height

	for _, enemy_unit in pairs(side:enemy_units()) do
		local unit_position = POSITION_LOOKUP[enemy_unit]

		if unit_position and Vector3.distance_squared(Vector3.flat(unit_position), flat_wall_position) < TB_FLAT_WALL_EFFECT_RADIUS_SQ then
			local buff_extension = ScriptUnit.has_extension(enemy_unit, "buff_system")

			if buff_extension then
				buff_extension:add_buff("tb_flat_wall_enemy_slow")

				if poison and HEALTH_ALIVE[enemy_unit] then
					tb_flat_wall_poison_enemy(enemy_unit, buff_extension, source_unit, poison, t)
				end
			end
		end
	end
end)

--[[
	Tanglegrasp Thicket
]]
-- Give Berserkers same drag as Armoured Enemies.
local stagger_types = require("scripts/utils/stagger_types")
local thorn_wall_push_data = DamageWaveTemplates.templates.thornsister_thorn_wall_push.ai_push_data
thorn_wall_push_data.wave_drag_multiplier_table[5] = thorn_wall_push_data.wave_drag_multiplier_table[2]
-- Maulers (armored for stagger)
thorn_wall_push_data.stagger_impact[2] = stagger_types.medium
thorn_wall_push_data.stagger_impact[5] = stagger_types.medium

--[[
	Blackvenom Thicket
]]
mod_api.insert_text("kerillian_thorn_sister_debuff_wall_desc_2", "Thornwake instead causes roots to burst from the ground, stunning enemies for 3 seconds and applying max stacks of Blackvenom Poison.")

-- Stun every enemy hit (shared hooks in TourneyBalance.lua)
local BLACKVENOM_STUN_DURATION = 3

mod:add_explosion_stun("we_thornsister_career_skill_explosive_wall_explosion", BLACKVENOM_STUN_DURATION)
mod:add_explosion_stun("we_thornsister_career_skill_explosive_wall_explosion_improved", BLACKVENOM_STUN_DURATION)

-- Identified by damage profile, so Lingering Blackvenom and melee poison are unaffected.
-- Fills all stacks in one cast (Recursive Toxin).
local BLACKVENOM_THICKET_DAMAGE_PROFILE = "thorn_wall_explosion_improved_damage"

mod:hook(Dots, "poison_dot", function (func, dot_template_name, damage_profile, target_index, power_level, target_unit, ...)
	local applied = func(dot_template_name, damage_profile, target_index, power_level, target_unit, ...)

	if applied and damage_profile and damage_profile.name == BLACKVENOM_THICKET_DAMAGE_PROFILE then
		-- The call above already added the first stack
		for _ = 2, BuffUtils.get_max_stacks(dot_template_name) do
			func(dot_template_name, damage_profile, target_index, power_level, target_unit, ...)
		end
	end

	return applied
end)


