local mod = get_mod("TourneyBalance")

NewDamageProfileTemplates = NewDamageProfileTemplates or {}

--- Main update hook
-- `mod.update` is a single field that VMF calls every frame. Only one file can assign it directly.
-- Any feature needing per-frame tick should register through `mod:add_update_function(fn)` instead
-- of assigning `mod.update` itself, so multiple features can coexist.
local _update_functions = {}
function mod.add_update_function(self, func)
    _update_functions[#_update_functions + 1] = func
end
mod.update = function (dt)
    for i = 1, #_update_functions do
        _update_functions[i](dt)
    end
end

--- Settings-changed hook
-- Same single-field-collision problem as `mod.update` above: VMF calls `mod.on_setting_changed`
-- directly, so only one file can assign it directly, i.e. whichever file's  `dofile` runs last
-- silently wins. Register any features through `mod:add_setting_changed_function(fn)` instead
-- of assigning `mod.on_setting_changed` itself, so multiple features can coexist.
local _setting_changed_functions = {}
function mod.add_setting_changed_function(self, func)
    _setting_changed_functions[#_setting_changed_functions + 1] = func
end
mod.on_setting_changed = function (...)
    for i = 1, #_setting_changed_functions do
        _setting_changed_functions[i](...)
    end
end

--- IngameHud per-frame hook
-- Same problem again, but for an engine hook rather than a single mod field: mod_checker.lua and
-- 13_wh_captain.lua each used to call mod:hook_safe(IngameHud, "update", ...) independently, and
-- having this mod hook the exact same (class, method) more than once meant only one of them
-- actually ran. Register through mod:add_ingame_hud_update_function(fn) instead of calling
-- mod:hook_safe(IngameHud, "update", ...) directly, so this mod only ever installs one such hook.
local _ingame_hud_update_functions = {}
function mod.add_ingame_hud_update_function(self, func)
    _ingame_hud_update_functions[#_ingame_hud_update_functions + 1] = func
end
mod:hook_safe(IngameHud, "update", function (self)
    for i = 1, #_ingame_hud_update_functions do
        _ingame_hud_update_functions[i](self)
    end
end)

--- All-mods-loaded hook
-- Same single-field-collision problem as `mod.update`/`mod.on_setting_changed` above. This one is
-- also the right place to do cross-mod setup (e.g. get_mod("SomeOtherMod")): calling get_mod at a
-- file's own top-level load time is NOT safe, since VMF's mod load order between different mods is
-- not guaranteed - a `get_mod` there can silently return nil and get cached in a local that's never
-- refreshed, if the other mod hasn't loaded yet. By the time on_all_mods_loaded fires, every mod is
-- guaranteed loaded regardless of order. Register through mod:add_all_mods_loaded_function(fn)
-- instead of assigning mod.on_all_mods_loaded itself.
local _all_mods_loaded_functions = {}
function mod.add_all_mods_loaded_function(self, func)
    _all_mods_loaded_functions[#_all_mods_loaded_functions + 1] = func
end
mod.on_all_mods_loaded = function (...)
    for i = 1, #_all_mods_loaded_functions do
        _all_mods_loaded_functions[i](...)
    end
end

--- Game-state-changed hook
-- Same single-field-collision problem again. Register through
-- mod:add_game_state_changed_function(fn) instead of assigning mod.on_game_state_changed itself.
local _game_state_changed_functions = {}
function mod.add_game_state_changed_function(self, func)
    _game_state_changed_functions[#_game_state_changed_functions + 1] = func
end
mod.on_game_state_changed = function (...)
    for i = 1, #_game_state_changed_functions do
        _game_state_changed_functions[i](...)
    end
end

--- DamageUtils.apply_buffs_to_damage dispatcher
-- Same hook-collision problem as IngameHud above: 02_damage_taken_changes.lua replaces this function
-- with mod:hook_origin, so any other file calling mod:hook on it as well would not reliably run.
-- The base implementation is set once via mod:set_apply_buffs_to_damage(fn), and features that need to
-- wrap it register through mod:add_apply_buffs_to_damage_wrapper(fn), with fn(func, ...) shaped like a
-- mod:hook callback (func = next wrapper in line, ending at the base implementation).
-- Wrappers run in registration order, outermost first.
local _apply_buffs_to_damage_wrappers = {}
local _apply_buffs_to_damage_base = DamageUtils.apply_buffs_to_damage -- vanilla, until set_apply_buffs_to_damage replaces it
local _apply_buffs_to_damage_chain = nil -- composed lazily, rebuilt when a wrapper is added

function mod.add_apply_buffs_to_damage_wrapper(self, wrapper)
    _apply_buffs_to_damage_wrappers[#_apply_buffs_to_damage_wrappers + 1] = wrapper
    _apply_buffs_to_damage_chain = nil
end

function mod.set_apply_buffs_to_damage(self, base)
    _apply_buffs_to_damage_base = base
    _apply_buffs_to_damage_chain = nil
end

local function compose_apply_buffs_to_damage_chain()
    local chain = _apply_buffs_to_damage_base

    for i = #_apply_buffs_to_damage_wrappers, 1, -1 do
        local wrapper = _apply_buffs_to_damage_wrappers[i]
        local inner = chain

        chain = function (...)
            return wrapper(inner, ...)
        end
    end

    return chain
end

mod:hook_origin(DamageUtils, "apply_buffs_to_damage", function (...)
    if not _apply_buffs_to_damage_chain then
        _apply_buffs_to_damage_chain = compose_apply_buffs_to_damage_chain()
    end

    return _apply_buffs_to_damage_chain(...)
end)

--- PlayerUnitHealthExtension.add_heal dispatcher
-- Same hook-collision problem as IngameHud above: features that wrap add_heal (e.g. 04_es_questingknight.lua quests)
-- register through mod:add_player_add_heal_wrapper(fn) instead of calling
-- mod:hook(PlayerUnitHealthExtension, "add_heal", ...) directly. fn(func, self, ...) is shaped like a mod:hook
-- callback (func = next wrapper in line, ending at the original add_heal).
-- Wrappers run in registration order, outermost first.
local _player_add_heal_wrappers = {}
local _player_add_heal_chain = nil -- composed lazily, rebuilt when a wrapper is added or the original changes
local _player_add_heal_chain_base = nil

function mod.add_player_add_heal_wrapper(self, wrapper)
    _player_add_heal_wrappers[#_player_add_heal_wrappers + 1] = wrapper
    _player_add_heal_chain = nil
end

mod:hook(PlayerUnitHealthExtension, "add_heal", function (func, ...)
    if not _player_add_heal_chain or _player_add_heal_chain_base ~= func then
        local chain = func

        for i = #_player_add_heal_wrappers, 1, -1 do
            local wrapper = _player_add_heal_wrappers[i]
            local inner = chain

            chain = function (...)
                return wrapper(inner, ...)
            end
        end

        _player_add_heal_chain = chain
        _player_add_heal_chain_base = func
    end

    return _player_add_heal_chain(...)
end)

--- DamageUtils.create_explosion dispatcher
-- Same hook-collision problem as IngameHud above: 13_wh_captain.lua (ISJYA marks) and 19_bw_unchained.lua (no friendly
-- fire) both need it. Register through mod:add_create_explosion_wrapper(fn) instead of calling
-- mod:hook/hook_safe(DamageUtils, "create_explosion", ...) directly. fn(func, ...) is shaped like a mod:hook
-- callback (func = next wrapper in line, ending at the original create_explosion).
-- Wrappers run in registration order, outermost first.
local _create_explosion_wrappers = {}
local _create_explosion_chain = nil -- composed lazily, rebuilt when a wrapper is added or the original changes
local _create_explosion_chain_base = nil

function mod.add_create_explosion_wrapper(self, wrapper)
    _create_explosion_wrappers[#_create_explosion_wrappers + 1] = wrapper
    _create_explosion_chain = nil
end

mod:hook(DamageUtils, "create_explosion", function (func, ...)
    if not _create_explosion_chain or _create_explosion_chain_base ~= func then
        local chain = func

        for i = #_create_explosion_wrappers, 1, -1 do
            local wrapper = _create_explosion_wrappers[i]
            local inner = chain

            chain = function (...)
                return wrapper(inner, ...)
            end
        end

        _create_explosion_chain = chain
        _create_explosion_chain_base = func
    end

    return _create_explosion_chain(...)
end)

--- Explosion stuns (AreaDamageSystem._damage_unit + BTStaggerAction.run)
-- Shared by Blackvenom Thicket (12_we_thornsister.lua) and Ranger's Parting Gift (05_dr_ranger.lua). Register through
-- mod:add_explosion_stun(explosion_template_name, duration) instead of hooking either function again.
-- Server only: enemies hit, bosses and lords included, are held in vanilla's stagger state for the duration.
-- If the explosion didn't stagger them, one is forced via AiUtils.stagger (skips immunity checks).
-- Hooks BTStaggerAction.run rather than stagger_time, which some breeds overwrite.
-- Climbing / in-vortex enemies (stagger_prohibited) aren't stunned.
local stagger_types = require("scripts/utils/stagger_types")
local _explosion_stun_durations = {}
local _stun_end_t = setmetatable({}, { __mode = "k" })
local _forced_stagger_types = {} -- breed name -> stagger type, or false

function mod.add_explosion_stun(self, explosion_template_name, duration)
    _explosion_stun_durations[explosion_template_name] = duration
end

local function has_stagger_anims(stagger_anims, stagger_type)
    local anims = stagger_anims and stagger_anims[stagger_type]
    local fwd = anims and anims.fwd

    return fwd ~= nil and #fwd > 0
end

-- Explosion stagger, else heavy. Empty anim tables (some boss types) would crash, so they don't count.
local function get_forced_stagger_type(breed_name)
    local cached = _forced_stagger_types[breed_name]

    if cached == nil then
        local breed_actions = BreedActions[breed_name]
        local stagger_action = breed_actions and breed_actions.stagger
        local stagger_anims = stagger_action and stagger_action.stagger_anims

        if has_stagger_anims(stagger_anims, stagger_types.explosion) then
            cached = stagger_types.explosion
        elseif has_stagger_anims(stagger_anims, stagger_types.heavy) then
            cached = stagger_types.heavy
        else
            cached = false
        end

        _forced_stagger_types[breed_name] = cached
    end

    return cached
end

-- optional_stagger_type: force this type instead of the strongest one. Enemies that can't play it (boss_staggers breeds for anything
-- below explosion) aren't stunned at all.
local function stun_enemy(hit_unit, attacker_unit, hit_direction, duration, optional_stagger_type)
    local blackboard = BLACKBOARDS[hit_unit]

    if not blackboard or not ScriptUnit.has_extension(hit_unit, "ai_system") then
        return
    end

    local breed = blackboard.breed

    if not breed or breed.is_hero or not Managers.state.side:is_enemy(attacker_unit, hit_unit) then
        return
    end

    if optional_stagger_type then
        local breed_actions = BreedActions[breed.name]
        local stagger_action = breed_actions and breed_actions.stagger

        if breed.boss_staggers and optional_stagger_type < stagger_types.explosion or not has_stagger_anims(stagger_action and stagger_action.stagger_anims, optional_stagger_type) then
            return
        end
    end

    local t = Managers.time:time("game")

    _stun_end_t[hit_unit] = math.max(_stun_end_t[hit_unit] or 0, t + duration)

    -- Already staggered: the run hook holds it
    if blackboard.stagger then
        return
    end

    local stagger_type = optional_stagger_type or get_forced_stagger_type(breed.name)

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

-- For stuns that don't come from an explosion (Blur, 11_we_shade.lua). Server only; pushed away from attacker_unit.
function mod.stun_enemy(self, hit_unit, attacker_unit, duration, optional_stagger_type)
    stun_enemy(hit_unit, attacker_unit, Vector3.zero(), duration, optional_stagger_type)
end

mod:hook(AreaDamageSystem, "_damage_unit", function (func, self, aoe_damage_data)
    local stun_duration = self.is_server and _explosion_stun_durations[aoe_damage_data.explosion_template_name]

    if not stun_duration then
        return func(self, aoe_damage_data)
    end

    -- Read before func: the ring buffer entry gets reused
    local hit_unit = aoe_damage_data.hit_unit
    local attacker_unit = aoe_damage_data.attacker_unit
    local hit_direction = aoe_damage_data.hit_direction:unbox()

    func(self, aoe_damage_data)

    if HEALTH_ALIVE[hit_unit] and ALIVE[attacker_unit] then
        stun_enemy(hit_unit, attacker_unit, hit_direction, stun_duration)
    end
end)

mod:hook(BTStaggerAction, "run", function (func, self, unit, blackboard, t, dt)
    local result, evaluate = func(self, unit, blackboard, t, dt)
    local stun_end_t = _stun_end_t[unit]

    if stun_end_t then
        if t < stun_end_t then
            return "running", evaluate
        end

        _stun_end_t[unit] = nil
    end

    return result, evaluate
end)

--- DamageUtils.calculate_damage observers
-- 01_damage_calc_changes.lua replaces calculate_damage with mod:hook_origin, so nothing else can hook it.
-- Debug tools that need to see each calculated hit register through mod:add_calculate_damage_observer(fn).
-- fn(final_damage, base_damage, ...) runs after the calculation, where base_damage is before the stagger
-- multiplier and ... are calculate_damage's own arguments (damage_output, target_unit, attacker_unit, ...).
local _calculate_damage_observers = {}
function mod.add_calculate_damage_observer(self, func)
    _calculate_damage_observers[#_calculate_damage_observers + 1] = func
end
function mod.notify_calculate_damage(self, ...)
    for i = 1, #_calculate_damage_observers do
        _calculate_damage_observers[i](...)
    end
end

--- ActionMeleeStart.client_owner_post_update dispatcher
-- Same hook-collision problem as IngameHud above: features that need to run after it (04_es_questingknight.lua,
-- 09_we_waywatcher.lua) register through mod:add_melee_start_post_update_function(fn)
-- instead of calling mod:hook/hook_safe(ActionMeleeStart, "client_owner_post_update", ...) directly.
-- fn(self, dt, t, world) runs after the original, in registration order.
local _melee_start_post_update_functions = {}
function mod.add_melee_start_post_update_function(self, func)
    _melee_start_post_update_functions[#_melee_start_post_update_functions + 1] = func
end
mod:hook(ActionMeleeStart, "client_owner_post_update", function (func, self, dt, t, world)
    func(self, dt, t, world)

    for i = 1, #_melee_start_post_update_functions do
        _melee_start_post_update_functions[i](self, dt, t, world)
    end
end)

--- ActionSweep.client_owner_start_action dispatcher
-- Same hook-collision problem as IngameHud above: Heroism (04_es_questingknight.lua) and Piston Power (08_dr_engineer.lua)
-- both need it. Register through mod:add_action_sweep_start_function(fn) instead of calling
-- mod:hook/hook_safe(ActionSweep, "client_owner_start_action", ...) directly.
-- fn(self, new_action, t, chain_action_data, power_level, action_init_data) runs after the original, in registration order.
local _action_sweep_start_functions = {}
function mod.add_action_sweep_start_function(self, func)
    _action_sweep_start_functions[#_action_sweep_start_functions + 1] = func
end
mod:hook_safe(ActionSweep, "client_owner_start_action", function (self, ...)
    for i = 1, #_action_sweep_start_functions do
        _action_sweep_start_functions[i](self, ...)
    end
end)

--- CareerExtension.update dispatcher
-- Same hook-collision problem as IngameHud above: features needing a per-frame career tick (01_es_mercenary.lua,
-- On Yer Feet, Mates!) register through mod:add_career_update_function(fn)
-- instead of calling mod:hook/hook_safe(CareerExtension, "update", ...) directly.
-- fn(self, unit, input, dt, context, t) runs after the original, in registration order.
local _career_update_functions = {}
function mod.add_career_update_function(self, func)
    _career_update_functions[#_career_update_functions + 1] = func
end
mod:hook(CareerExtension, "update", function (func, self, unit, input, dt, context, t)
    func(self, unit, input, dt, context, t)

    for i = 1, #_career_update_functions do
        _career_update_functions[i](self, unit, input, dt, context, t)
    end
end)

--- Buff apply conditions
-- To stop specific buffs from being added (e.g. movement penalties), chain a condition onto the template's
-- sub-buffs instead of hooking BuffExtension.add_buff: add_buff checks sub_buff.apply_condition itself, so the
-- check only costs anything when that template is added, not on every add_buff of every unit.
-- condition(unit, sub_buff_template, params) returns false to block the sub-buff. Conditions chain, so
-- several features can gate the same template (e.g. 15_wh_zealot.lua).
-- Never gate "planted_return_to_normal_*": lerped slowdowns are undone by adding those on removal, so blocking them
-- leaves the movement setting permanently scaled down.
function mod.add_buff_apply_condition(self, buff_template_name, condition)
    local buff_template = BuffTemplates[buff_template_name]

    if not (buff_template and buff_template.buffs) then
        return
    end

    for _, sub_buff in ipairs(buff_template.buffs) do
        local original_condition = sub_buff.apply_condition

        sub_buff.apply_condition = function (unit, template, params)
            if not condition(unit, template, params) then
                return false
            end

            if original_condition then
                return original_condition(unit, template, params)
            end

            return true
        end
    end
end

-- Weapon actions pass their own multiplier to movement buffs, above 1 means the action speeds the player up
function mod.is_action_movement_speed_up(self, params)
    local external_multiplier = params and params.external_optional_multiplier

    return not not (external_multiplier and external_multiplier > 1)
end

-- The movement slowdowns of weapon attacks and holding block. Carried objects (sacks, statues, torches) use them too.
local WEAPON_SLOWDOWN_BUFFS = {
    "planted_decrease_movement",
    "planted_fast_decrease_movement",
    "planted_charging_decrease_movement",
}

--- Weapon slowdown removal
-- Features that fully remove the weapon movement slowdown (05_dr_ranger.lua No Dawdling, 07_dr_slayer.lua No Escape,
-- 09_we_waywatcher.lua Fervent Huntress) register through mod:add_weapon_slowdown_removal(weapon_slots, is_active).
-- weapon_slots: set of wielded slot names it applies to, is_active(unit): whether the unit currently has the feature.
-- Actions that speed the player up are never blocked.
local _weapon_slowdown_removals = {}

function mod.add_weapon_slowdown_removal(self, weapon_slots, is_active)
    _weapon_slowdown_removals[#_weapon_slowdown_removals + 1] = {
        weapon_slots = weapon_slots,
        is_active = is_active,
    }
end

local function allows_weapon_slowdown(unit, template, params)
    if mod:is_action_movement_speed_up(params) then
        return true
    end

    local inventory_extension = ScriptUnit.has_extension(unit, "inventory_system")
    local wielded_slot = inventory_extension and inventory_extension:get_wielded_slot_name()

    if not wielded_slot then
        return true
    end

    for i = 1, #_weapon_slowdown_removals do
        local entry = _weapon_slowdown_removals[i]

        if entry.weapon_slots[wielded_slot] and entry.is_active(unit) then
            return false
        end
    end

    return true
end

-- Done after all mods load so a later rewrite of these templates can't drop the condition
mod:add_all_mods_loaded_function(function ()
    for _, buff_name in ipairs(WEAPON_SLOWDOWN_BUFFS) do
        mod:add_buff_apply_condition(buff_name, allows_weapon_slowdown)
    end
end)

--- Melee slowdown reduction talents (apply_action_lerp_movement_buff dispatcher)
-- Talents that shrink the melee weapon movement slowdown (01_es_mercenary.lua Stand Clear, 13_wh_captain.lua
-- Charmed Life) register through mod:add_melee_slowdown_reduction_talent(talent_name, slowdown_multiplier) instead of
-- hooking BuffFunctionTemplates.functions.apply_action_lerp_movement_buff themselves.
-- Melee attacks and holding block slow through the "planted_*_decrease_movement" family. Their final multiplier
-- (template value or the action's external_multiplier) is stored on buff.multiplier when added, and the update
-- funcs lerp towards it every frame, so scaling it once on apply shrinks the whole slowdown. Removal returns the
-- current lerped value, so the slowdown is still fully undone.
-- slowdown_multiplier scales the slowdown itself (0.5 = half), so the result never goes above 1.
-- Hooking the apply func instead of swapping apply_buff_func keeps the name Devotion (15_wh_zealot.lua) looks for.
local _melee_slowdown_sub_buffs = {}
local _melee_slowdown_reduction_talents = {}

function mod.add_melee_slowdown_reduction_talent(self, talent_name, slowdown_multiplier)
    _melee_slowdown_reduction_talents[#_melee_slowdown_reduction_talents + 1] = {
        talent_name = talent_name,
        slowdown_multiplier = slowdown_multiplier,
    }
end

-- Done after all mods load so a later rewrite of these templates is still covered
mod:add_all_mods_loaded_function(function ()
    for _, buff_name in ipairs(WEAPON_SLOWDOWN_BUFFS) do
        local template = BuffTemplates[buff_name]

        for _, sub_buff in ipairs(template and template.buffs or {}) do
            _melee_slowdown_sub_buffs[sub_buff] = true
        end
    end
end)

mod:hook_safe(BuffFunctionTemplates.functions, "apply_action_lerp_movement_buff", function (unit, buff, params)
    local multiplier = buff.multiplier

    if not (_melee_slowdown_sub_buffs[buff.template] and multiplier and multiplier < 1) then
        return
    end

    local talent_extension = ScriptUnit.has_extension(unit, "talent_system")

    if not talent_extension then
        return
    end

    for i = 1, #_melee_slowdown_reduction_talents do
        local entry = _melee_slowdown_reduction_talents[i]

        if talent_extension:has_talent(entry.talent_name) then
            local inventory_extension = ScriptUnit.has_extension(unit, "inventory_system")

            if inventory_extension and inventory_extension:get_wielded_slot_name() == "slot_melee" then
                buff.multiplier = 1 - (1 - multiplier) * entry.slowdown_multiplier
            end

            return
        end
    end
end)

--- In-game localization
-- Replace original strings, if _quick_localize can fetch custom strings
local localization_api = require("scripts/mods/TourneyBalance/_api/_localization_api")
mod:hook("Localize", function(func, text_id)
    local str = localization_api._quick_localize(text_id)
    if str then
        return str
    end
    return func(text_id)
end)

--[[

    Balance Changes

]]
-- Dev tool support - inactive unless the tool is enabled. Must stay before every change file.
mod:dofile("scripts/mods/TourneyBalance/debugging/dev_tools_support")

-- Misc standalone fixes not tied to any other category
mod:dofile("scripts/mods/TourneyBalance/changes/_misc_fixes")

-- Enemies for Spicy
mod:dofile("scripts/mods/TourneyBalance/changes/00_spicy_enemies")

-- THP/Stagger/Damage Related Changes
mod:dofile("scripts/mods/TourneyBalance/changes/01_thp_stagger_damage_changes")

-- Career Changes (Ultimates/Passives/Talents)
mod:dofile("scripts/mods/TourneyBalance/changes/02_career_changes")

-- Trait & Property Changes
mod:dofile("scripts/mods/TourneyBalance/changes/03_trait_and_property_changes")

-- Balance diff export - snapshots Weapons/DamageProfileTemplates/etc. on load
-- Placed here to only export weapon changes
mod:dofile("scripts/mods/TourneyBalance/debugging/balance_diff_export")

-- Weapon Changes
mod:dofile("scripts/mods/TourneyBalance/changes/04_weapon_changes")


--[[

    Utility

]]
-- Performance Logging System
-- Disabled: its mod.update collided with stagger_state_visualizer.lua's
-- mod:dofile("scripts/mods/TourneyBalance/logging_and_qol/performance_logging")

-- Mod Checker
mod:dofile("scripts/mods/TourneyBalance/logging_and_qol/mod_checker")

-- Basic QOL Features
mod:dofile("scripts/mods/TourneyBalance/logging_and_qol/basic_qol")

-- Skeleton Transparency (mod setting)
mod:dofile("scripts/mods/TourneyBalance/logging_and_qol/skeleton_transparency")

-- Debugging Tools
mod:dofile("scripts/mods/TourneyBalance/debugging/stagger_state_visualizer")

-- Career strings export - "/tb_copy_career_strings" copies career ability/passive/perk/talent strings as JSON
mod:dofile("scripts/mods/TourneyBalance/debugging/career_strings_export")


--[[

    Merge Changes


]]
local function updateValues()
	for _, buffs in pairs(TalentBuffTemplates) do
		table.merge_recursive(BuffTemplates, buffs)
	end
	return
end

mod.on_enabled = function (self)
	mod:echo(mod:localize("mod_enabled"))
	updateValues()
	return
end
