local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")

--[[
	$BEGIN_TB
		---
		## Sister of the Thorn
		### Ultimate
		**Thornwake**
		Increased ultimate cooldown to 60 seconds (from 40 seconds).

		### Passives
		**A Cluster of Radiants**
		Increased passive cooldown to 80 seconds (from 60 seconds).

		**A Sustenance of Leechlings**
		- Decreased temp health siphon from team to 10% (from 100%).

		**Blackvenom Blades**
		- The melee poison's 12% increased damage taken only applies to trash enemies (not elites, specials or bosses).

		**An Attendance of Munificents**
		- The party's 25% increased healing received only applies to healing from temporary health talents (Execute, Carve, Sting, Second Wind) and healing items (from all healing).

		### Talents
		**Surge of Malice**
		- Lowered required health threshold to 80% (from 90%).

		**Atharti's Delight**
		- Bleed is now only applied by melee headshots against poisoned enemies (from any melee hit).

		**Briar's Malice**
		- Crit stacks granted increased to 3 (from 2)
		- Only consume crit stacks on hit, and at most 1 stack per attack (even against multiple enemies).

		**Bonded Spirit**
		- Updated description: Internal CD of losing cooldown is 1s.

		**Radiant Inheritance**
		- Can also be activated with a non-wall Thornwake (Blackvenom Thicket or Ironbark Thicket's Thornbed).
		- Allies now also see a depleting-icon timer for the buff (previously a static icon).

		**Repel**
		- Additionally grants passive 100% increased stamina recovery.

		**Ironbark Thicket**
		- When holding cast, pressing weapon special key toggles a flat-wall mode (Ironbark Thicket icon)
		- A flat wall no longer blocks enemy movement, but enemies touching it are slowed by 50% for 10s.
		- Enemies inside a flat wall are poisoned with Blackvenom (both stacks with Recursive Toxin), always including the 12% increased damage taken, on all enemies.

		**Tanglegrasp Thicket**
		- Reduced drag amount of Berserkers to 0.1 (from 1). Same as Stormvermin
		- Reduced stagger strength against berserker and armoured enemies to medium_stagger (from heavy_stagger)

		**Blackvenom Thicket**
		- Enemies hit are stunned for 4 seconds (held in stagger, unable to act), including bosses and lords.
		- With Recursive Toxin, a single cast applies both Blackvenom stacks.
		- Its poison always applies the 12% increased damage taken, to all enemies (also upgrading existing melee poison stacks on non-trash enemies).
	$END_TB
]]

--[[

	Ultimate

]]
-- mod_api.update_career_ability_cooldown("we_thornsister", 60) -- 40


--[[
	Passive
]]
--[[
	A Cluster of Radiants
]]
-- PassiveAbilitySettings.we_thornsister.passive_ability_classes[1].init_data.cooldown = 80 -- 60
-- mod_api.insert_text("career_passive_desc_we_thornsister", "Kerillian is granted Radiance (a free use of her career skill) every 80 seconds.")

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
-- Melee poison's damage taken debuff only applies to trash
local THORN_SISTER_POISON = "thorn_sister_passive_poison"
local RECURSIVE_TOXIN_POISON = "thorn_sister_passive_poison_improved"
local melee_poison_params = {}

-- Upgrades melee poison stacks (multiplier 0) to the full debuff in place: a refresh keeps the multiplier,
-- and swapping only the stat entry leaves dot timing and duration alone.
local function upgrade_poison_debuff_stacks(target_unit, dot_template_name)
	local buff_extension = ScriptUnit.has_extension(target_unit, "buff_system")
	local poison_template = buff_extension and BuffTemplates[dot_template_name].buffs[1]
	local stacks = poison_template and buff_extension:get_stacking_buff(poison_template.name)

	if not stacks then
		return
	end

	local full_multiplier = poison_template.multiplier

	for i = 1, #stacks do
		local stack_buff = stacks[i]

		if (stack_buff.multiplier or 0) < full_multiplier and stack_buff.stat_buff_index then
			buff_extension:_remove_stat_buff(stack_buff)

			stack_buff.multiplier = full_multiplier
			stack_buff.stat_buff_index = buff_extension:_add_stat_buff(stack_buff.template, stack_buff)
		end
	end
end

mod_api.insert_proc_function("tb_thorn_sister_add_melee_poison", function (owner_unit, buff, params)
	local hit_unit = params[1]

	if not ALIVE[owner_unit] or not HEALTH_ALIVE[hit_unit] then
		return
	end

	local attack_type = params[2]

	if attack_type ~= "light_attack" and attack_type ~= "heavy_attack" then
		return
	end

	local target_buff_extension = ScriptUnit.has_extension(hit_unit, "buff_system")

	if not target_buff_extension then
		return false
	end

	local template = buff.template
	local poison = template.poison
	local talent_extension = ScriptUnit.has_extension(owner_unit, "talent_system")

	if talent_extension and talent_extension:has_talent("kerillian_thorn_sister_double_poison") then
		poison = template.improved_poison
	end

	local career_extension = ScriptUnit.extension(owner_unit, "career_system")
	local breed = Unit.get_data(hit_unit, "breed")
	local is_trash = breed and not breed.boss and not breed.elite and not breed.special

	table.clear(melee_poison_params)

	melee_poison_params.power_level = career_extension:get_career_power_level()
	melee_poison_params.attacker_unit = owner_unit
	melee_poison_params.external_optional_multiplier = not is_trash and 0 or nil

	Managers.state.entity:system("buff_system"):add_buff_synced(hit_unit, poison, BuffSyncType.LocalAndServer, melee_poison_params)
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_poison_on_hit", {
	buff_func = "tb_thorn_sister_add_melee_poison", -- thorn_sister_add_melee_poison
})
mod_api.insert_text("career_passive_desc_we_thornsister_a_2", "Melee attacks apply a Poison that deals damage and increases damage suffered by 12% for 10 seconds for trash enemies. Applying Poison with Thornwake applies max stacks of increased damage suffered to all enemies.")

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
mod_api.insert_text("kerillian_thorn_sister_attack_speed_on_full_desc", "Increases attack speed by 15% while above 70% health.")

--[[
	Atharti's Delight
]]
-- Bleed only on melee headshots against poisoned enemies. params: hit_unit, attack_type, hit_zone_name, ...
mod_api.insert_proc_function("tb_thorn_sister_add_bleed_on_headshot", function (owner_unit, buff, params)
	local hit_zone_name = params[3]

	if hit_zone_name == "head" or hit_zone_name == "neck" or hit_zone_name == "weakspot" then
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
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_crit_on_any_ability", {
	amount_to_add = 3, -- 2
})
mod_api.update_talent("we_thornsister", 2, 3, {
	description_values = {
		{
			value = 3, -- 2
		},
	},
})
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
	duration = 10, -- 10
	max_stacks = 1,
	refresh_durations = true,
	duration_modifier_func = tb_radiant_thorn_duration_modifier,
	update_func = "tb_radiant_thorn_activate_buff_on_distance",
})
-- Radiance always triggers it, a regular Thornwake only as Blackvenom Thicket or Thornbed. The wall-cast hook
-- below flags those around client_owner_start_action, which fires both events synchronously (Radiance first).
local tb_radiant_regular_ult_qualifies = setmetatable({}, { __mode = "k" })

mod_api.insert_proc_function("tb_radiant_inheritance_on_radiance", function (owner_unit, buff, params)
	-- Don't add the aura again on this cast's on_ability_cooldown_started
	tb_radiant_regular_ult_qualifies[owner_unit] = nil

	return ProcFunctions.add_buff(owner_unit, buff, params)
end)
mod_api.insert_proc_function("tb_radiant_inheritance_on_regular_ult", function (owner_unit, buff, params)
	if tb_radiant_regular_ult_qualifies[owner_unit] then
		tb_radiant_regular_ult_qualifies[owner_unit] = nil

		return ProcFunctions.add_buff(owner_unit, buff, params)
	end
end)
mod_api.update_talent_buff_template("wood_elf", "kerillian_thorn_sister_passive_team_buff", {
	buff_func = "tb_radiant_inheritance_on_radiance", -- add_buff
})
-- Separate talent buff: vanilla asserts one sub-buff per talent buff
mod_api.insert_talent_buff_template("wood_elf", "tb_kerillian_thorn_sister_passive_team_buff_regular_ult", {
	buff_func = "tb_radiant_inheritance_on_regular_ult",
	buff_to_add = "kerillian_thorn_sister_team_buff_aura",
	event = "on_ability_cooldown_started",
})
mod_api.update_talent("we_thornsister", 4, 3, {
	buffs = {
		"kerillian_thorn_sister_passive_team_buff",
		"tb_kerillian_thorn_sister_passive_team_buff_regular_ult",
	},
})
mod_api.insert_text("kerillian_thorn_sister_passive_team_buff_desc", "Consuming Radiance or casting non-wall Thornwake grants Kerillian and nearby allies 15.0%% power and 5.0%% critical strike chance for 10 seconds.")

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
local function tb_scale_velocity_if_slowed(unit, wanted_velocity)
	local buff_extension = ScriptUnit.has_extension(unit, "buff_system")

	if buff_extension and buff_extension:has_buff_type("tb_flat_wall_enemy_slow") then
		return wanted_velocity * TB_FLAT_WALL_ENEMY_SLOW_MULTIPLIER
	end

	return wanted_velocity
end
mod:hook(AILocomotionExtension, "set_wanted_velocity", function (func, self, wanted_velocity)
	func(self, tb_scale_velocity_if_slowed(self._unit, wanted_velocity))
end)
mod:hook(AILocomotionExtensionC, "set_wanted_velocity", function (func, self, wanted_velocity)
	func(self, tb_scale_velocity_if_slowed(self._unit, wanted_velocity))
end)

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
	local wall_tilt_angle = chain_action_data and chain_action_data.wall_tilt_angle or 0
	local owner_unit = self.owner_unit

	self._wall_tilt_angle = wall_tilt_angle

	-- Radiant Inheritance: flag qualifying casts
	tb_radiant_regular_ult_qualifies[owner_unit] = wall_tilt_angle > 0 or self.talent_extension:has_talent("kerillian_thorn_sister_debuff_wall") or nil

	func(self, new_action, t, chain_action_data, power_level, action_init_data)

	tb_radiant_regular_ult_qualifies[owner_unit] = nil
end)
-- Tilt wall_rotation here so it survives the spawn RPC to the server
mod:hook(ActionCareerWEThornsisterWall, "_spawn_wall", function (func, self, num_segments, segments, wall_rotation)
	local should_tilt = self.talent_extension:has_talent("kerillian_thorn_sister_tanky_wall")
	local tilt_angle = should_tilt and self._wall_tilt_angle or 0
	local final_wall_rotation = tilt_angle > 0 and tb_tilt_wall_rotation(wall_rotation, tilt_angle) or wall_rotation

	func(self, num_segments, segments, final_wall_rotation)
end)

local WALL_TYPES = table.enum("default", "bleed")
local UNIT_NAMES = {
	default = "units/beings/player/way_watcher_thornsister/abilities/ww_thornsister_thorn_wall_01",
	bleed = "units/beings/player/way_watcher_thornsister/abilities/ww_thornsister_thorn_wall_01_bleed"
}
SpawnUnitTemplates.thornsister_thorn_wall_unit = {
	spawn_func = function (source_unit, position, rotation, state_int, group_spawn_index)
		local UNIT_NAME = UNIT_NAMES[WALL_TYPES.default]
		local UNIT_TEMPLATE_NAME = "thornsister_thorn_wall_unit"
		local wall_index = state_int
		local despawn_sound_event = "career_ability_kerillian_sister_wall_disappear"
		local life_time = 6
		-- forward.z is ~0 upright, ~±1 flat. Coarse threshold: network compression makes client casts inexact.
		-- Also disables the nav-tag volume, which would block AI regardless of the tilt.
		local is_tilted = math.abs(Quaternion.forward(rotation).z) > 0.5
		local area_damage_params = {
			aoe_dot_damage = 0,
			radius = 0.3,
			area_damage_template = "we_thornsister_thorn_wall",
			invisible_unit = false,
			nav_tag_volume_layer = "temporary_wall",
			create_nav_tag_volume = not is_tilted,
			aoe_init_damage = 0,
			damage_source = "career_ability",
			aoe_dot_damage_interval = 0,
			damage_players = false,
			source_attacker_unit = source_unit,
			life_time = life_time
		}
		local props_params = {
			life_time = life_time,
			owner_unit = source_unit,
			despawn_sound_event = despawn_sound_event,
			wall_index = wall_index
		}
		local health_params = {
			health = 20
		}
		local buffs_to_add = nil
		local source_talent_extension = ScriptUnit.has_extension(source_unit, "talent_system")

		if source_talent_extension then
			if source_talent_extension:has_talent("kerillian_thorn_sister_tanky_wall") then
				local life_time_mult = 1
				local life_time_bonus = 4.2
				area_damage_params.life_time = area_damage_params.life_time * life_time_mult + life_time_bonus
				-- Wide wall duration
				-- props_params.life_time = (6 / 10) * (props_params.life_time * life_time_mult + life_time_bonus)
				props_params.life_time = props_params.life_time * life_time_mult + life_time_bonus
			elseif source_talent_extension:has_talent("kerillian_thorn_sister_debuff_wall") then
				local life_time_mult = 0.17
				local life_time_bonus = 0
				area_damage_params.create_nav_tag_volume = false
				area_damage_params.life_time = area_damage_params.life_time * life_time_mult + life_time_bonus
				props_params.life_time = props_params.life_time * life_time_mult + life_time_bonus
				UNIT_NAME = UNIT_NAMES[WALL_TYPES.bleed]
			end
		end

		local extension_init_data = {
			area_damage_system = area_damage_params,
			props_system = props_params,
			health_system = health_params,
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
		local wall_unit = Managers.state.unit_spawner:spawn_network_unit(UNIT_NAME, UNIT_TEMPLATE_NAME, extension_init_data, position, final_rotation)

		if is_tilted then
			tb_flat_wall_units[wall_unit] = source_unit
		end

		local buff_extension = ScriptUnit.has_extension(wall_unit, "buff_system")

		if buff_extension and buffs_to_add then
			for i = 1, #buffs_to_add do
				buff_extension:add_buff(buffs_to_add[i])
			end
		end

		local thorn_wall_extension = ScriptUnit.has_extension(wall_unit, "props_system")

		if thorn_wall_extension then
			thorn_wall_extension.group_spawn_index = group_spawn_index
		end
	end
}
mod_api.insert_text("kerillian_thorn_sister_tanky_wall_desc_2", "Increase the width of the Thorn Wall and duration to 10 seconds.\n\nWeapon special: Toggles Thornbed, slowing enemies inside by 50%% for 10 seconds and applying Blackvenom to them.")

-- Slows/poisons enemies in flat walls via the wall's per-tick update. Kept last so failing hook can't stop rest of section loading.
local tb_flat_wall_last_check_t = setmetatable({}, { __mode = "k" })
local TB_FLAT_WALL_CHECK_INTERVAL = 0.1 -- per-frame was too expensive
local TB_FLAT_WALL_ENEMY_SLOW_RADIUS = 0.5 -- separate from the "radius" param

-- Thornbed poison: full debuff on every enemy, both stacks with Recursive Toxin. Throttled per enemy.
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

	buff_extension:add_buff(poison, tb_flat_wall_poison_params)

	if poison == RECURSIVE_TOXIN_POISON then
		buff_extension:add_buff(poison, tb_flat_wall_poison_params)
	end

	upgrade_poison_debuff_stacks(enemy_unit, poison)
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
	local poison

	if ALIVE[source_unit] then
		local talent_extension = ScriptUnit.has_extension(source_unit, "talent_system")

		poison = talent_extension and talent_extension:has_talent("kerillian_thorn_sister_double_poison") and RECURSIVE_TOXIN_POISON or THORN_SISTER_POISON
	end

	local enemy_units = side:enemy_units()

	for _, enemy_unit in pairs(enemy_units) do
		local unit_position = POSITION_LOOKUP[enemy_unit]

		if unit_position then
			-- horizontal only, ignores terrain height
			local distance = Vector3.distance_squared(Vector3.flat(unit_position), Vector3.flat(area_damage_position))

			if distance < TB_FLAT_WALL_ENEMY_SLOW_RADIUS * TB_FLAT_WALL_ENEMY_SLOW_RADIUS then
				local buff_extension = ScriptUnit.has_extension(enemy_unit, "buff_system")

				if buff_extension then
					buff_extension:add_buff("tb_flat_wall_enemy_slow")

					if poison and HEALTH_ALIVE[enemy_unit] then
						tb_flat_wall_poison_enemy(enemy_unit, buff_extension, source_unit, poison, t)
					end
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
mod_api.insert_text("kerillian_thorn_sister_debuff_wall_desc_2", "Thornwake instead causes roots to burst from the ground, stunning enemies for 4 seconds and applying Blackvenom to them.")

-- Stun (server): enemies hit, bosses and lords included, are held in vanilla's stagger state.
-- If the explosion didn't stagger them, one is forced via AiUtils.stagger (skips immunity checks).
-- Hooks BTStaggerAction.run rather than stagger_time, which some breeds overwrite.
-- Climbing / in-vortex enemies (stagger_prohibited) aren't stunned.
local BLACKVENOM_THICKET_EXPLOSIONS = {
	we_thornsister_career_skill_explosive_wall_explosion = true,
	we_thornsister_career_skill_explosive_wall_explosion_improved = true,
}
local BLACKVENOM_STUN_DURATION = 4
local tb_blackvenom_stun_end_t = setmetatable({}, { __mode = "k" })

-- Explosion stagger, else heavy. Empty anim tables (some boss types) would crash, so they don't count.
local tb_forced_stagger_type_cache = {}
local function tb_has_stagger_anims(stagger_anims, stagger_type)
	local anims = stagger_anims and stagger_anims[stagger_type]
	local fwd = anims and anims.fwd

	return fwd ~= nil and #fwd > 0
end
local function tb_forced_stagger_type(breed_name)
	local cached = tb_forced_stagger_type_cache[breed_name]

	if cached == nil then
		local breed_actions = BreedActions[breed_name]
		local stagger_action = breed_actions and breed_actions.stagger
		local stagger_anims = stagger_action and stagger_action.stagger_anims

		if tb_has_stagger_anims(stagger_anims, stagger_types.explosion) then
			cached = stagger_types.explosion
		elseif tb_has_stagger_anims(stagger_anims, stagger_types.heavy) then
			cached = stagger_types.heavy
		else
			cached = false
		end

		tb_forced_stagger_type_cache[breed_name] = cached
	end

	return cached
end

local function tb_blackvenom_stun(hit_unit, attacker_unit, hit_direction)
	local blackboard = BLACKBOARDS[hit_unit]

	if not blackboard or not ScriptUnit.has_extension(hit_unit, "ai_system") then
		return
	end

	local breed = blackboard.breed

	if not breed or breed.is_hero or not Managers.state.side:is_enemy(attacker_unit, hit_unit) then
		return
	end

	local t = Managers.time:time("game")

	tb_blackvenom_stun_end_t[hit_unit] = math.max(tb_blackvenom_stun_end_t[hit_unit] or 0, t + BLACKVENOM_STUN_DURATION)

	-- Already staggered: the run hook holds it
	if blackboard.stagger then
		return
	end

	local stagger_type = tb_forced_stagger_type(breed.name)

	if not stagger_type then
		return
	end

	local stagger_direction = Vector3.flat(hit_direction)

	if Vector3.length_squared(stagger_direction) < 0.0001 then
		stagger_direction = Vector3.flat(POSITION_LOOKUP[hit_unit] - POSITION_LOOKUP[attacker_unit])
	end

	local stagger_length = 1
	local stagger_duration = 1 -- run hook sets the real length
	local always_stagger = true

	AiUtils.stagger(hit_unit, blackboard, attacker_unit, Vector3.normalize(stagger_direction), stagger_length, stagger_type, stagger_duration, nil, t, 1, always_stagger, false)
end

mod:hook(AreaDamageSystem, "_damage_unit", function (func, self, aoe_damage_data)
	-- Read before func: the ring buffer entry gets reused
	local hit_unit = aoe_damage_data.hit_unit
	local attacker_unit = aoe_damage_data.attacker_unit
	local is_blackvenom = BLACKVENOM_THICKET_EXPLOSIONS[aoe_damage_data.explosion_template_name]
	local hit_direction = is_blackvenom and aoe_damage_data.hit_direction:unbox()

	func(self, aoe_damage_data)

	if is_blackvenom and self.is_server and HEALTH_ALIVE[hit_unit] and ALIVE[attacker_unit] then
		tb_blackvenom_stun(hit_unit, attacker_unit, hit_direction)
	end
end)

mod:hook(BTStaggerAction, "run", function (func, self, unit, blackboard, t, dt)
	local result, evaluate = func(self, unit, blackboard, t, dt)
	local stun_end_t = tb_blackvenom_stun_end_t[unit]

	if stun_end_t then
		if t < stun_end_t then
			return "running", evaluate
		end

		tb_blackvenom_stun_end_t[unit] = nil
	end

	return result, evaluate
end)

-- Identified by damage profile, so Lingering Blackvenom and melee poison are unaffected.
-- Recursive Toxin fills both stacks in one cast, and every enemy gets the full damage taken debuff.
local BLACKVENOM_THICKET_DAMAGE_PROFILE = "thorn_wall_explosion_improved_damage"

mod:hook(Dots, "poison_dot", function (func, dot_template_name, damage_profile, target_index, power_level, target_unit, ...)
	local applied = func(dot_template_name, damage_profile, target_index, power_level, target_unit, ...)

	if applied and damage_profile and damage_profile.name == BLACKVENOM_THICKET_DAMAGE_PROFILE then
		if dot_template_name == RECURSIVE_TOXIN_POISON then
			func(dot_template_name, damage_profile, target_index, power_level, target_unit, ...)
		end

		upgrade_poison_debuff_stacks(target_unit, dot_template_name)
	end

	return applied
end)