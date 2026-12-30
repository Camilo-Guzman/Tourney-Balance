local mod = get_mod("TourneyBalance")
local mod_api = require("scripts/mods/TourneyBalance/_api/_mod_api")
local random_utils = require("scripts/mods/TourneyBalance/_api/random_utils")

--[[
	$BEGIN_TB
		---
		## Ranger Veteran
		### Passives
		**Fast Hands**
		- Added double effective range for ranged weapons.
		- Added 10% increased ranged power.

		### Talents
		**Last Resort**
		- Now triggers when the weapon's clip is empty, instead of when totally out of ammo.
		- Reloading now keeps the buff until hit hit.
		- Fixed a bug where the buff would never trigger for non-host players.

		**Foe-Feller**
		- Attack speed increased to 15% (from 5%).

		**Drunken Brawler**
		- Lowered drinking time to 0.8s (from 1.9s).
		- Pseudo-random 50% (bag size 20 with 10 winning tickets).

		**Scavenger**
		- Removed bomb drops and reduced drop chance to pseudo-random 6% (from real-random 20%) (bag size 50 with 3 winning tickets).
		- Potions drop pseudo-random from bag size 6 with 2 of each potion (speed, strength, cooldown reduction).

		**No Dawdling**
		- Additionally removes the limit on dodging efficiently.
		- Additionally removes the movement slowdown from melee weapons.

		**Exuberance**
		- Reduced damage reduction to 20% (from 30%).

		**Exhilarating Vapours**
		- Fixed a bug where repeatedly stepping in and out of the smoke cloud granted extra temp health.

		**Surprise Guest**
		- Added 30% cooldown reduction.

		**Ranger's Parting Gift**
		- Free bomb only applies to engineer bombs.
		- The free engineer bomb stuns all enemies hit for 5 seconds (held in stagger, unable to act).
		- Added pseudo-random 8% chance to drop engineer bombs with every Survivalist drop (bag size 50 with 4 winning tickets).
	$END_TB
]]

--[[

	Passives

]]
--[[
	Scavenger
]]
-- State variables for pseudo-random drop chance
local ale_bag_state = {}
local bomb_bag_state = {}
local potion_spawn_bag_state = {}
local draw_ranger_potion = random_utils.shuffle_bag({
	"damage_boost_potion",
	"damage_boost_potion",
	"speed_boost_potion",
	"speed_boost_potion",
	"cooldown_reduction_potion",
	"cooldown_reduction_potion",
})
-- Pseudo-random surivalist drops
mod_api.insert_proc_function("bardin_ranger_scavenge_proc", function (owner_unit, buff, params)
	if not Managers.state.network.is_server then
		return
	end

	local offset_position_1 = Vector3(0, 0.25, 0)
	local offset_position_2 = Vector3(0, -0.25, 0)

	if ALIVE[owner_unit] then
		local drop_chance = buff.template.drop_chance
		local talent_extension = ScriptUnit.extension(owner_unit, "talent_system")
		local result = math.random(1, 100)

		if result < drop_chance * 100 then
			local player_pos = POSITION_LOOKUP[owner_unit] + Vector3.up() * 0.1
			local raycast_down = true
			local pickup_system = Managers.state.entity:system("pickup_system")

			-- Ranger's Parting Gift: 8% chance for engineer bomb
			if talent_extension:has_talent("bardin_ranger_ability_free_grenade") and random_utils.roll_virtual_bag(bomb_bag_state, 50, 4) then
				pickup_system:buff_spawn_pickup("engineer_grenade_t1", player_pos, raycast_down)
			elseif talent_extension:has_talent("bardin_ranger_passive_spawn_potions_or_bombs") then
				-- 6% chance for random potion
				if random_utils.roll_virtual_bag(potion_spawn_bag_state, 50, 3) then
					pickup_system:buff_spawn_pickup(draw_ranger_potion(), player_pos, raycast_down)
				else
					pickup_system:buff_spawn_pickup("ammo_ranger", player_pos, raycast_down)
				end
			elseif talent_extension:has_talent("bardin_ranger_passive_improved_ammo") then
				pickup_system:buff_spawn_pickup("ammo_ranger_improved", player_pos, raycast_down)
			elseif talent_extension:has_talent("bardin_ranger_passive_ale") then
				if random_utils.roll_virtual_bag(ale_bag_state, 20, 10) then
					pickup_system:buff_spawn_pickup("bardin_survival_ale", player_pos + offset_position_1, raycast_down)
					pickup_system:buff_spawn_pickup("ammo_ranger", player_pos + offset_position_2, raycast_down)
				else
					pickup_system:buff_spawn_pickup("ammo_ranger", player_pos, raycast_down)
				end
			else
				pickup_system:buff_spawn_pickup("ammo_ranger", player_pos, raycast_down)
			end
		end
	end
end)
-- Engineer bomb pickup prompt reuses the frag bomb's text ("Bomb") in vanilla
-- AllPickups holds the same table reference, so the interaction prompt picks this up
Pickups.grenades.engineer_grenade_t1.hud_description = "tb_engineer_grenade_pickup"
mod_api.insert_text("tb_engineer_grenade_pickup", "Engineer Bomb")
mod_api.insert_text("bardin_ranger_passive_spawn_potions_or_bombs_desc", "Killing a special has a 6%% chance to drop a potion instead of a Survivalist cache.")


--[[
	Fast Hands
]]
mod_api.insert_talent_buff_template("dwarf_ranger", "dwarf_ranger_ranged_power", {
	max_stacks = 1,
	multiplier = 0.1,
	stat_buff = "power_level_ranged",
})
mod_api.insert_career_passives("dr_3", {
	"dwarf_ranger_ranged_power",
	"markus_huntsman_passive_no_damage_dropoff",
})
mod_api.insert_text("career_passive_desc_dr_3c_2", "Double effective range for ranged weapons, 10% increased ranged power, and 15% increased reload speed.")

--[[

	Talents

]]
--[[
	Last Resort
]]
-- Empty clip: power buff. Reload: swapped for a charge (copy of it) that lasts for the next melee or ranged hit.
-- All server-side. The charge is removed after the hit, never in the proc: on_hit fires BEFORE the hit's damage
-- is calculated, so removing it right away would take the power off that very hit.
local LAST_RESORT_BUFF = "bardin_ranger_melee_damage_on_no_ammo"
local LAST_RESORT_CHARGE_BUFF = "tb_bardin_ranger_last_resort_charge"
local last_resort_template = BuffTemplates[LAST_RESORT_BUFF].buffs[1]

mod_api.insert_talent_buff_template("dwarf_ranger", LAST_RESORT_CHARGE_BUFF, {
	icon = last_resort_template.icon,
	max_stacks = 1,
	multiplier = last_resort_template.multiplier,
	priority_buff = true,
	stat_buff = "power_level",
})

local function tb_last_resort_add(owner_unit, buff_extension, buff_name)
	if buff_extension:get_non_stacking_buff(buff_name) then
		return
	end

	local server_buff_id = Managers.state.entity:system("buff_system"):add_buff(owner_unit, buff_name, owner_unit, true)
	local added_buff = buff_extension:get_non_stacking_buff(buff_name)

	if added_buff then
		added_buff.server_buff_id = server_buff_id
	end
end

local function tb_last_resort_remove(owner_unit, buff_extension, buff_name)
	local active_buff = buff_extension:get_non_stacking_buff(buff_name)

	if not (active_buff and active_buff.server_buff_id) then
		return false
	end

	Managers.state.entity:system("buff_system"):remove_server_controlled_buff(owner_unit, active_buff.server_buff_id)

	return true
end

-- Owner -> game time at which their used charge gets removed
local tb_last_resort_spent = {}
-- A melee swing hits its targets over several frames, keep the charge for the rest of the cleave
local LAST_RESORT_MELEE_LINGER = 0.3

mod_api.insert_proc_function("tb_bardin_ranger_last_resort_empty", function (owner_unit, buff, params)
	if not Managers.state.network.is_server then
		return
	end

	local buff_extension = ScriptUnit.has_extension(owner_unit, "buff_system")

	if buff_extension then
		tb_last_resort_spent[owner_unit] = nil
		tb_last_resort_remove(owner_unit, buff_extension, LAST_RESORT_CHARGE_BUFF)
		tb_last_resort_add(owner_unit, buff_extension, LAST_RESORT_BUFF)
	end
end)

mod_api.insert_proc_function("tb_bardin_ranger_last_resort_reload", function (owner_unit, buff, params)
	if not Managers.state.network.is_server then
		return
	end

	local buff_extension = ScriptUnit.has_extension(owner_unit, "buff_system")

	if buff_extension and tb_last_resort_remove(owner_unit, buff_extension, LAST_RESORT_BUFF) then
		tb_last_resort_add(owner_unit, buff_extension, LAST_RESORT_CHARGE_BUFF)
	end
end)

mod_api.insert_proc_function("tb_bardin_ranger_last_resort_hit", function (owner_unit, buff, params)
	local attack_type = params[2]

	-- bombs don't use the charge
	if not Managers.state.network.is_server or attack_type == "grenade" or tb_last_resort_spent[owner_unit] then
		return
	end

	local buff_extension = ScriptUnit.has_extension(owner_unit, "buff_system")

	if buff_extension and buff_extension:get_non_stacking_buff(LAST_RESORT_CHARGE_BUFF) then
		local linger = RangedAttackTypes[attack_type] and 0 or LAST_RESORT_MELEE_LINGER

		tb_last_resort_spent[owner_unit] = Managers.time:time("game") + linger
	end
end)

mod:add_update_function(function (dt)
	if not next(tb_last_resort_spent) then
		return
	end

	local t = Managers.time:time("game") -- nil once the level is gone

	for owner_unit, remove_t in pairs(tb_last_resort_spent) do
		if not t or t >= remove_t then
			tb_last_resort_spent[owner_unit] = nil

			local buff_extension = t and ALIVE[owner_unit] and ScriptUnit.has_extension(owner_unit, "buff_system")

			if buff_extension then
				tb_last_resort_remove(owner_unit, buff_extension, LAST_RESORT_CHARGE_BUFF)
			end
		end
	end
end)

mod_api.update_talent_buff_template("dwarf_ranger", "bardin_ranger_increased_melee_damage_on_no_ammo_add", {
	event = "on_ammo_clip_used", -- on_last_ammo_used
	buff_func = "tb_bardin_ranger_last_resort_empty", -- bardin_ranger_add_power_on_no_ammo_proc
})
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_ranger_increased_melee_damage_on_no_ammo_remove", {
	event = "on_hit", -- on_gained_ammo_from_no_ammo
	buff_func = "tb_bardin_ranger_last_resort_hit", -- bardin_ranger_remove_power_on_no_ammo_proc
})
mod_api.insert_talent_buff_template("dwarf_ranger", "tb_bardin_ranger_last_resort_reload", {
	event = "on_reload",
	buff_func = "tb_bardin_ranger_last_resort_reload",
})
mod_api.update_talent("dr_ranger", 2, 1, {
	buffs = {
		"bardin_ranger_increased_melee_damage_on_no_ammo_add",
		"bardin_ranger_increased_melee_damage_on_no_ammo_remove",
		"tb_bardin_ranger_last_resort_reload",
	},
})
mod_api.insert_text("bardin_ranger_increased_melee_damage_on_no_ammo_desc", "Increases power by 25%% while the weapon's clip is empty. Reloading keeps the bonus until your next hit.")

-- buff is handled server-side
-- explicitly forwards to the server via rpc_proc_event
-- fixed index (not #NetworkLookup.proc_events + 1): vanilla ships exactly 7 entries, so this
-- always claims slot 8 regardless of what other mods append to the table on either peer -
-- a dynamic index desyncs host/client if the table's length differs between them at load time
local event_index = 8

NetworkLookup.proc_events[event_index] = "on_ammo_clip_used"
NetworkLookup.proc_events.on_ammo_clip_used = event_index

mod:hook(GenericAmmoUserExtension, "_check_ammo", function (func, self, ...)
	local will_empty_clip = self._shots_fired > 0 and self._current_ammo - self._shots_fired == 0

	func(self, ...)

	if not will_empty_clip or self._is_server or LEVEL_EDITOR_TEST then
		return
	end

	local owner_player = Managers.player:owner(self.owner_unit)

	if not owner_player or owner_player.bot_player then
		return
	end

	local peer_id = owner_player:network_id()
	local local_player_id = owner_player:local_player_id()
	local event_id = NetworkLookup.proc_events.on_ammo_clip_used

	Managers.state.network.network_transmit:send_rpc_server("rpc_proc_event", peer_id, local_player_id, event_id)
end)

--[[
	Foe Feller
]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_ranger_attack_speed", {
	multiplier = 0.15 --0.05
})
mod_api.update_talent("dr_ranger", 2, 3, {
	description_values = { -- update description
		{
			value_type = "percent",
			value = 0.15, -- buff_tweak_data.bardin_ranger_attack_speed.multiplie
		}
	},
})

--[[
	Drunken Brawler
]]
Weapons.bardin_survival_ale.actions.action_one.default.total_time = 0.8 -- 1.9

--[[
	No Dawdling
]]
mod_api.insert_text("bardin_ranger_movement_speed_desc", "Increases movement speed by 10%%. Removes the limit on dodging efficiently and the movement slowdown from melee weapons.")

-- Removes the "planted_*_decrease_movement" family's move-speed penalty (attacks and holding block use these)
-- while a melee weapon is wielded. Same approach as Virtue of the Joust (04_es_questingknight.lua)
local TB_NO_DAWDLING_MOVEMENT_PENALTY_BUFFS = {
	"planted_decrease_movement",
	"planted_fast_decrease_movement",
	"planted_charging_decrease_movement",
}

local function tb_no_dawdling_removes_movement_penalty(unit)
	local talent_extension = ScriptUnit.has_extension(unit, "talent_system")

	if not (talent_extension and talent_extension:has_talent("bardin_ranger_movement_speed")) then
		return false
	end

	local inventory_extension = ScriptUnit.has_extension(unit, "inventory_system")

	return not not (inventory_extension and inventory_extension:get_wielded_slot_name() == "slot_melee")
end

-- Done after all mods load so a later rewrite of these templates can't drop the condition
mod:add_all_mods_loaded_function(function ()
	for _, buff_name in ipairs(TB_NO_DAWDLING_MOVEMENT_PENALTY_BUFFS) do
		mod:add_buff_apply_condition(buff_name, function (unit, template, params)
			return mod:is_action_movement_speed_up(params) or not tb_no_dawdling_removes_movement_penalty(unit)
		end)
	end
end)

-- Grants 99 dodge count regardless of the wielded weapon's own dodge_count value
mod:hook(GenericStatusExtension, "get_dodge_item_data", function (func, self, ...)
	func(self, ...)

	local talent_extension = ScriptUnit.has_extension(self.unit, "talent_system")

	if talent_extension and talent_extension:has_talent("bardin_ranger_movement_speed") then
		self.dodge_count = 99
	end
end)

--[[
	Exuberance
]]
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_ranger_reduced_damage_taken_headshot_buff", {
	multiplier = -0.2, -- -0.3
})
mod_api.update_talent("dr_ranger", 5, 2, {
    description_values = {},
})
mod_api.insert_text("bardin_ranger_reduced_damage_taken_headshot_desc_2", "Bardin takes 20.0% less damage from behind. Whenever he scores a headshots, this bonus applies to all damage taken for 7 seconds.")

--[[
	Exhilarating Vapours
]]
-- Fix: Increased thp gain by stepping in and out of the smoke repeatedly.
local smoke_heal_next_tick = setmetatable({}, { __mode = "k" })

mod_api.insert_buff_function("bardin_ranger_heal_smoke", function (unit, buff, params)
	if not Managers.state.network.is_server then
		return
	end

	local t = params.t
	local buff_template = buff.template
	local next_heal_tick = smoke_heal_next_tick[unit] or 0

	if next_heal_tick < t and HEALTH_ALIVE[unit] then
		local talent_extension = ScriptUnit.has_extension(unit, "talent_system")

		if talent_extension then
			local status_extension = ScriptUnit.has_extension(unit, "status_system")

			if not status_extension then
				return
			end

			local heal_amount = buff_template.heal_amount

			if not status_extension:is_knocked_down() and not status_extension:is_assisted_respawning() then
				DamageUtils.heal_network(unit, unit, heal_amount, "heal_from_proc")
			end
		end

		smoke_heal_next_tick[unit] = t + buff_template.time_between_heals
	end
end)

--[[
	Surprise Guest
]]
-- Added 30% CDR
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_ranger_activated_ability_stealth_outside_of_smoke", {
	stat_buff = "activated_cooldown",
	multiplier = -0.3,
	max_stacks = 1
})
mod_api.insert_text("bardin_ranger_activated_ability_stealth_outside_of_smoke_desc", "Disengage's stealth does not break on moving beyond the smoke cloud. Reduces the cooldown of Disengage by 30%.")

--[[
	Ranger's Parting Gift
]]
-- Only a free engineer bomb consumes the buff
local is_throwing_free_bomb = false -- only true during that throw, see the fire_charged_projectile hook below
mod_api.insert_proc_function("tb_ranger_consume_free_bomb", function (owner_unit, buff, params)
	return is_throwing_free_bomb
end)
-- Remove free grenade perk
mod_api.update_talent_buff_template("dwarf_ranger", "bardin_ranger_ability_free_grenade_buff", {
	perks = {},
	buff_func = "tb_ranger_consume_free_bomb",
})

local TB_FREE_BOMB_EXPLOSION = "tb_engineer_grenade_free"
local TB_FREE_BOMB_SUB_ACTION = "tb_throw_free"
local TB_FREE_BOMB_STUN_DURATION = 5

local free_bomb_explosion = table.clone(ExplosionTemplates.engineer_grenade)
free_bomb_explosion.name = TB_FREE_BOMB_EXPLOSION
ExplosionTemplates[TB_FREE_BOMB_EXPLOSION] = free_bomb_explosion

-- projectile_info stays shared with throw, dr_engineer_bomb.lua changes its model in place
local engineer_bomb_actions = Weapons.engineer_grenade_t1.actions.action_one
local free_throw_action = table.shallow_copy(engineer_bomb_actions.throw)
free_throw_action.impact_data = table.shallow_copy(free_throw_action.impact_data)
free_throw_action.impact_data.aoe = free_bomb_explosion
free_throw_action.timed_data = table.shallow_copy(free_throw_action.timed_data)
free_throw_action.timed_data.aoe = free_bomb_explosion
engineer_bomb_actions[TB_FREE_BOMB_SUB_ACTION] = free_throw_action

-- NetworkLookup tables error on a missing key, so check with rawget
local function add_network_lookup(lookup, name)
	if not rawget(lookup, name) then
		local index = #lookup + 1

		lookup[index] = name
		lookup[name] = index
	end
end
add_network_lookup(NetworkLookup.explosion_templates, TB_FREE_BOMB_EXPLOSION)
add_network_lookup(NetworkLookup.sub_actions, TB_FREE_BOMB_SUB_ACTION)

-- Stun every enemy hit (shared hooks in TourneyBalance.lua)
mod:add_explosion_stun(TB_FREE_BOMB_EXPLOSION, TB_FREE_BOMB_STUN_DURATION)

-- Free engineer grenade
mod:hook(ActionChargedProjectileUtility, "fire_charged_projectile", function (func, projectile_context, ...)
	local buff_extension = projectile_context.buff_extension
	local is_first_throw = projectile_context.is_grenade and not projectile_context.grenade_thrown

	-- item_name is the ItemMasterList key ("grenade_engineer")
	-- not the pickup/weapon template name ("engineer_grenade_t1")
	if not (is_first_throw and projectile_context.item_name == "grenade_engineer" and buff_extension:has_buff_type("bardin_ranger_ability_free_grenade_buff")) then
		return func(projectile_context, ...)
	end

	-- Kept on the context, so extra bombs from the same throw stun too
	projectile_context.action_data = free_throw_action

	local real_has_buff_perk = buff_extension.has_buff_perk

	buff_extension.has_buff_perk = function (self, perk_name)
		return perk_name == "free_grenade" or real_has_buff_perk(self, perk_name)
	end

	-- Forwards errors in hooked function, and its return value (trigger_wield)
	is_throwing_free_bomb = true

	local ok, result = pcall(func, projectile_context, ...)

	is_throwing_free_bomb = false
	buff_extension.has_buff_perk = real_has_buff_perk

	if not ok then
		error(result, 0)
	end

	return result
end)
-- 8% engineer bomb drop on Survivalist drops: see bardin_ranger_scavenge_proc above
mod_api.insert_text("bardin_ranger_ability_free_grenade_desc", "Activating Disengage causes the next engineer bomb to not be consumed and stun all enemies hit for 5 seconds. Survivalist gains a 8% chance to drop an engineer bomb.")
