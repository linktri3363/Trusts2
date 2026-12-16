--[[
Trusts2 - trust loadouts with an in-game window.
By Linktri @ Asura. Built on Trusts by from20020516 (BSD license below).

//tru                 open or close the window
//tru <loadout>       summon a loadout
//tru save <name>     save the trusts in your party as a loadout
//tru list            list your loadouts
//tru check           list the trusts you haven't learned
//tru random          summon random trusts
//tru stop            stop summoning
//tru help            all commands

Copyright © 2018, from20020516
All rights reserved.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright
    notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above copyright
    notice, this list of conditions and the following disclaimer in the
    documentation and/or other materials provided with the distribution.
    * Neither the name of Trusts nor the
    names of its contributors may be used to endorse or promote products
    derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL from20020516 BE LIABLE FOR ANY
DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
]]
_addon.name = 'Trusts2'
_addon.author = 'Linktri @ Asura (based on Trusts by from20020516)'
_addon.version = '2.0.0'
_addon.commands = {'trusts2', 'tru', 't2'}

config = require('config')
res = require('resources')
require('logger')
local core = require('core')
local UI = require('ui')

local defaults = {
	wait = {aftercast = 3, retr = 1.25, retrall = 3, timeout = 15},
	-- Loadouts are kept in one line: name:Trust,Trust,...|name:...  ("none" = no loadouts yet)
	loadouts = 'none',
	current = 1,
	imported = false,
	ui = {pos = {x = 300, y = 180}, font = 'Consolas', font_size = 10, show_help = true,
		sort = 'role', filter = 'All', learned_only = true,
		button = {x = -9999, y = -9999}, show_button = true, button_locked = false},   -- button placed next to Hub's/EB2's on first load
}

settings = nil

local function msg(s) windower.add_to_chat(207, 'Trusts2: ' .. s) end
local function lang() return (windower.ffxi.get_info().language or 'English'):lower() end

--------------------------------------------------------------------------------------------------
-- Saving
--------------------------------------------------------------------------------------------------
local loadouts = {}   -- {{name = 'Omen', ids = {910, 998, ...}}, ...}

local function save()
	settings.loadouts = core.encode(loadouts, core.names)
	settings:save()
end

-- Old Trusts sets (from data/settings.xml here, or the Trusts addon folder next to this one)
local function import_old_sets()
	local found, seen = {}, {}
	for _, path in ipairs({windower.addon_path .. 'data/settings.xml', windower.addon_path .. '../Trusts/data/settings.xml'}) do
		local f = io.open(path, 'r')
		if f then
			local text = f:read('*a')
			f:close()
			for _, set in ipairs(core.parse_old_sets(text)) do
				if not seen[set.name:lower()] then
					local ids = {}
					for _, n in ipairs(set.trusts) do
						local id = core.ids[n:lower()]
						if id then ids[#ids + 1] = id end
					end
					if #ids > 0 then
						seen[set.name:lower()] = true
						found[#found + 1] = {name = set.name, ids = ids}
					end
				end
			end
		end
	end
	return found
end

local function load_settings()
	settings = config.load(defaults)
	core.build_index(res, lang())
	loadouts = core.decode(settings.loadouts, core.ids)
	if not settings.imported then
		local old = import_old_sets()
		for _, l in ipairs(old) do
			if not core.find(loadouts, l.name) then loadouts[#loadouts + 1] = l end
		end
		if #old > 0 then msg(('Imported %d loadout(s) from your old Trusts sets.'):format(#old)) end
		if #loadouts == 0 then
			loadouts[1] = {name = 'Default', ids = core.ids_for({'Valaineral', 'Mihli Aliapoh', 'Tenzen', 'Adelheid', 'Joachim'})}
		end
		settings.imported = true
		save()
	end
	if #loadouts == 0 then loadouts[1] = {name = 'Default', ids = {}} end
	settings.current = math.max(1, math.min(#loadouts, tonumber(settings.current) or 1))
end

--------------------------------------------------------------------------------------------------
-- Party
--------------------------------------------------------------------------------------------------
-- How many trusts you may call (Trust Permit 3, Rhapsodies key items 4 and 5)
local function trust_limit()
	local limit = 0
	for _, ki in ipairs(windower.ffxi.get_key_items() or {}) do
		if ki == 2497 or ki == 2499 or ki == 2501 then limit = math.max(limit, 3)
		elseif ki == 2884 then limit = math.max(limit, 4)
		elseif ki == 2886 then limit = math.max(limit, 5) end
	end
	return limit
end

-- Trusts in your party, and how many real players (you included)
local function party_state()
	local party = windower.ffxi.get_party() or {}
	local trusts, players = {}, 1
	for i = 1, 5 do
		local m = party['p' .. i]
		if m and m.mob and m.mob.spawn_type == 14 then
			trusts[#trusts + 1] = {name = m.name, model = m.mob.models and m.mob.models[1]}
		elseif m and m.name then
			players = players + 1
		end
	end
	return trusts, players
end

--------------------------------------------------------------------------------------------------
-- Summoning
--------------------------------------------------------------------------------------------------
local queue, pending, token = {}, nil, 0

local function cast_next()
	if #queue == 0 then pending = nil return end
	local id = queue[1]
	local t = core.by_id[id]
	pending = id
	token = token + 1
	local mine = token
	local name = t[lang() == 'japanese' and 'ja' or 'en'] or t.en
	windower.chat.input('/ma "' .. windower.to_shift_jis(name) .. '" <me>')
	-- If nothing happens (busy, moved, out of MP), skip ahead
	coroutine.schedule(function()
		if mine == token and pending == id then
			msg(t.en .. ' did not answer. Moving on.')
			table.remove(queue, 1)
			cast_next()
		end
	end, settings.wait.timeout)
end

local function stop()
	queue, pending, token = {}, nil, token + 1
end

local function start(list, dismiss, dismiss_all)
	stop()
	queue = list
	local delay = 0
	if dismiss_all then
		windower.chat.input('/retr all')
		delay = settings.wait.retrall
	elseif #dismiss > 0 then
		coroutine.schedule(function()
			for k, name in ipairs(dismiss) do
				windower.chat.input('/retr ' .. name)
				if k < #dismiss then coroutine.sleep(settings.wait.retr) end
			end
		end, 0)
		delay = settings.wait.retr * #dismiss
	end
	if #queue > 0 then coroutine.schedule(cast_next, delay) end
end

local function summon(lo)
	if not lo then return end
	local trusts, players = party_state()
	local limit = trust_limit()
	if limit == 0 then msg('You can\'t call trusts yet.') return end
	local plan = core.plan(lo.ids, trusts, {
		limit = limit, players = players,
		learned = windower.ffxi.get_spells() or {},
		recasts = windower.ffxi.get_spell_recasts() or {},
	})
	for _, note in ipairs(plan.notes) do msg(note) end
	if #plan.call == 0 and #plan.dismiss == 0 then
		msg(#plan.keep > 0 and ('"' .. lo.name .. '" is already out.') or 'Nothing to summon.')
		return
	end
	msg(('Summoning "%s"%s.'):format(lo.name, #plan.call > 0 and (': ' .. core.list_names(plan.call)) or ''))
	start(plan.call, plan.dismiss, plan.dismiss_all)
end

local function summon_random()
	local trusts, players = party_state()
	local limit = trust_limit()
	local room = math.min(limit, 6 - players)
	if room <= 0 then msg('No room for trusts.') return end
	local learned, recasts = windower.ffxi.get_spells() or {}, windower.ffxi.get_spell_recasts() or {}
	local pool, used, pick = {}, {}, {}
	for _, t in ipairs(core.list) do
		if learned[t.id] and (recasts[t.id] or 0) == 0 then pool[#pool + 1] = t end
	end
	while #pick < room and #pool > 0 do
		local t = table.remove(pool, math.random(1, #pool))
		if not used[t.base] then used[t.base] = true; pick[#pick + 1] = t.id end
	end
	msg('Your fortune today: ' .. core.list_names(pick))
	start(pick, {}, #trusts > 0)
end

windower.register_event('action', function(act)
	if not pending then return end
	local me = windower.ffxi.get_player()
	if not me or act.actor_id ~= me.id then return end
	if act.category == 4 and act.param == pending then
		table.remove(queue, 1)
		pending = nil
		token = token + 1
		coroutine.schedule(cast_next, settings.wait.aftercast)
	elseif act.category == 8 and act.param == 28787 and act.targets[1] and act.targets[1].actions[1]
		and act.targets[1].actions[1].param == pending then
		token = token + 1
		coroutine.schedule(cast_next, settings.wait.aftercast)   -- interrupted: try again
	end
end)

--------------------------------------------------------------------------------------------------
-- Loadout helpers (shared with the window)
--------------------------------------------------------------------------------------------------
local function party_ids()
	local trusts = party_state()
	local ids = {}
	for _, p in ipairs(trusts) do
		local id = core.id_for_member(p)
		if id then ids[#ids + 1] = id end
	end
	return ids
end

local function save_party(name)
	local ids = party_ids()
	if #ids == 0 then msg('No trusts in your party to save.') return end
	name = core.clean_name(name)
	if not name then msg('Loadout names can use letters, numbers, spaces, - and _.') return end
	local lo, k = core.find(loadouts, name)
	if lo then lo.ids = ids else loadouts[#loadouts + 1] = {name = name, ids = ids}; k = #loadouts end
	settings.current = k
	save()
	msg(('Saved "%s": %s'):format(name, core.list_names(ids)))
	UI.render()
end

local ctx = {
	settings = function() return settings end,
	loadouts = function() return loadouts end,
	save = save,
	msg = msg,
	summon = summon,
	party_ids = party_ids,
	party_state = party_state,
	trust_limit = trust_limit,
	learned = function() return windower.ffxi.get_spells() or {} end,
}

--------------------------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------------------------
windower.register_event('load', function()
	math.randomseed(os.time())
	UI.init(ctx)
	if windower.ffxi.get_info().logged_in then load_settings(); UI.build_button() end
end)

windower.register_event('login', function()
	coroutine.schedule(function() load_settings(); UI.build_button(); UI.render() end, 2)
end)

windower.register_event('logout', function() stop(); UI.close(); UI.hide_button() end)
windower.register_event('unload', function() UI.hide_button() end)   -- leave LinkUI's button dock

windower.register_event('mouse', function(kind, x, y, delta, blocked)
	if blocked then return end
	return UI.mouse(kind, x, y, delta)
end)

windower.register_event('keyboard', function(dik, down, flags, blocked)
	if blocked then return end
	return UI.keyboard(dik, down)
end)

windower.register_event('incoming chunk', function(id)
	if id == 0x0DD or id == 0x0C8 then UI.party_changed() end   -- party list changed
end)

--------------------------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------------------------
local function show_help()
	local c = string.color
	windower.add_to_chat(1, 'Trusts2 - commands:')
	windower.add_to_chat(207, '//tru  --Open or close the window.')
	windower.add_to_chat(207, '//tru ' .. c('<loadout>', 166, 160) .. '  --Summon a loadout.')
	windower.add_to_chat(207, '//tru save ' .. c('<name>', 166, 160) .. '  --Save the trusts in your party as a loadout.')
	windower.add_to_chat(207, '//tru list  --List your loadouts.')
	windower.add_to_chat(207, '//tru check  --List the trusts you haven\'t learned.')
	windower.add_to_chat(207, '//tru random  --What\'s your fortune today?')
	windower.add_to_chat(207, '//tru stop  --Stop summoning.')
	windower.add_to_chat(207, '//tru button [lock|unlock|reset]  --Show/hide the Trust button, lock it, or move it back.')
end

windower.register_event('addon command', function(...)
	if not settings then msg('Log in first.') return end
	local args = {...}
	local cmd = (args[1] or ''):lower()
	local rest = table.concat(args, ' ', 2)
	if cmd == '' or cmd == 'ui' or cmd == 'open' or cmd == 'show' then
		UI.toggle()
	elseif cmd == 'help' then
		show_help()
	elseif cmd == 'button' then
		UI.button_command(args[2])
	elseif cmd == 'save' then
		if rest == '' then msg('Give it a name: //tru save <name>') else save_party(rest) end
	elseif cmd == 'list' then
		msg('Your loadouts:')
		for k, l in ipairs(loadouts) do windower.add_to_chat(207, ('  %d. %s: %s'):format(k, l.name, core.list_names(l.ids))) end
	elseif cmd == 'check' then
		local learned, missing = windower.ffxi.get_spells() or {}, {}
		for _, t in ipairs(core.list) do
			if not learned[t.id] and not t.en:find('%(UC%)') then missing[#missing + 1] = t.en end
		end
		table.sort(missing)
		for _, n in ipairs(missing) do log(n) end
		log(('You haven\'t learned %d trust(s) yet.'):format(#missing))
	elseif cmd == 'random' then
		summon_random()
	elseif cmd == 'stop' then
		stop()
		msg('Stopped.')
	else
		local name = table.concat(args, ' ')
		local lo = core.find(loadouts, name)
		if lo then summon(lo) else msg('No loadout named "' .. name .. '". //tru list shows them.') end
	end
end)
