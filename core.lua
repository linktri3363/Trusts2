--------------------------------------------------------------------------------------------------
-- core.lua - Trusts2's logic with no screen parts: the trust list, sorting, loadouts, and
-- working out who to call and who to send home. Kept apart so it can be tested outside the game.
-- Part of Trusts2, by Linktri @ Asura. MIT License.
--------------------------------------------------------------------------------------------------
local data = require('trustdata')

local core = {MAX = 5, list = {}, by_id = {}, ids = {}, names = {}}

local function trim(s) return (s or ''):gsub('^%s+', ''):gsub('%s+$', '') end

--------------------------------------------------------------------------------------------------
-- The trust list, from Windower's resources plus Trusts2's notes
--------------------------------------------------------------------------------------------------
function core.build_index(res, lang)
	core.list, core.by_id, core.ids, core.names = {}, {}, {}, {}
	for id, s in pairs(res.spells) do
		if s.type == 'Trust' then
			local d = data.get(id, s.en) or {}
			local main, sub = (d.job or ''):match('^(%a+)/(%a+)$')
			local t = {id = id, en = s.en, ja = s.ja, role = d.role or '?', job = d.job or '?', main = main or '?',
				sub = sub or '?', uc = d.uc or s.en:find('%(UC%)') ~= nil, b = d.b, party = d.party, model = d.model,
				base = data.base(id, s.en)}
			core.list[#core.list + 1] = t
			core.by_id[id] = t
			core.ids[s.en:lower()] = id
			if s.ja then core.ids[s.ja:lower()] = id end
			core.names[id] = s.en
		end
	end
	table.sort(core.list, function(a, b) return a.en < b.en end)
end

function core.ids_for(names)
	local out = {}
	for _, n in ipairs(names) do
		local id = core.ids[n:lower()]
		if id then out[#out + 1] = id end
	end
	return out
end

function core.list_names(ids)
	local out = {}
	for _, id in ipairs(ids) do out[#out + 1] = core.names[id] or ('#' .. id) end
	return #out > 0 and table.concat(out, ', ') or '(empty)'
end

-- Which trust a party member is (by model, so Lion and Lion II are told apart)
function core.id_for_member(p)
	for _, t in ipairs(core.list) do
		if t.model and p.model == t.model then return t.id end
	end
	for _, t in ipairs(core.list) do
		if (t.party or t.en:gsub('[^%w]', '')) == p.name then return t.id end
	end
	return nil
end

--------------------------------------------------------------------------------------------------
-- Sorting and filtering
--------------------------------------------------------------------------------------------------
core.FILTERS = {'All', 'Tank', 'Melee', 'Ranged', 'Caster', 'Healer', 'Support', 'Special', 'UC'}

local function job_rank(j) return data.JOB_ORDER[j] or 99 end
local function role_rank(r) return data.ROLE_ORDER[r] or 99 end

-- mode: 'role', 'job' or 'name'.  filter: one of core.FILTERS.  learned: spell id -> true
function core.view(mode, filter, learned, learned_only)
	local out = {}
	for _, t in ipairs(core.list) do
		local ok = filter == 'All' or (filter == 'UC' and t.uc) or t.role == filter
		if ok and learned_only and not learned[t.id] then ok = false end
		if ok then out[#out + 1] = t end
	end
	table.sort(out, function(a, b)
		if mode == 'role' and a.role ~= b.role then return role_rank(a.role) < role_rank(b.role) end
		if mode == 'job' then
			if a.main ~= b.main then return job_rank(a.main) < job_rank(b.main) end
			if a.sub ~= b.sub then return job_rank(a.sub) < job_rank(b.sub) end
		end
		return a.en < b.en
	end)
	return out
end

--------------------------------------------------------------------------------------------------
-- Loadouts: {name = 'Omen', ids = {910, 998}}
-- Saved in one line, "name:Trust,Trust|name:Trust", or "none"
--------------------------------------------------------------------------------------------------
function core.clean_name(name)
	name = trim(name)
	if name == '' or #name > 24 or name:find('[^%w %-_]') then return nil end
	return name
end

function core.encode(loadouts, names)
	local parts = {}
	for _, l in ipairs(loadouts) do
		local t = {}
		for _, id in ipairs(l.ids) do t[#t + 1] = names[id] or tostring(id) end
		parts[#parts + 1] = l.name .. ':' .. table.concat(t, ',')
	end
	return #parts > 0 and table.concat(parts, '|') or 'none'
end

function core.decode(raw, ids)
	local out = {}
	if type(raw) ~= 'string' or raw == 'none' then return out end
	for part in raw:gmatch('[^|]+') do
		local name, list = part:match('^([^:]*):(.*)$')
		name = trim(name)
		if name ~= '' then
			local l = {name = name, ids = {}}
			for n in (list or ''):gmatch('[^,]+') do
				local id = ids[trim(n):lower()] or tonumber(trim(n))
				if id and #l.ids < core.MAX then l.ids[#l.ids + 1] = id end
			end
			out[#out + 1] = l
		end
	end
	return out
end

function core.find(loadouts, name)
	local needle = trim(name):lower()
	for k, l in ipairs(loadouts) do
		if l.name:lower() == needle then return l, k end
	end
	return nil
end

-- Can this trust join this loadout?  Returns true, or false and why
function core.can_add(ids, id)
	local t = core.by_id[id]
	if not t then return false, 'Unknown trust.' end
	for _, other in ipairs(ids) do
		if other == id then return false, t.en .. ' is already in this loadout.' end
		local o = core.by_id[other]
		if o and o.base == t.base then return false, t.en .. ' and ' .. o.en .. ' are the same person - only one can be out.' end
	end
	if #ids >= core.MAX then return false, 'A loadout holds 5 trusts. Right-click a slot to make room.' end
	return true
end

-- Read the sets the original Trusts addon saved (any <sets> block in its settings.xml)
function core.parse_old_sets(text)
	local out = {}
	local function unxml(s) return (s:gsub('&apos;', "'"):gsub('&quot;', '"'):gsub('&lt;', '<'):gsub('&gt;', '>'):gsub('&amp;', '&')) end
	for block in (text or ''):gmatch('<sets>(.-)</sets>') do
		for name, body in block:gmatch('<([%w_%-]+)>(.-)</%1>') do
			local list = {}
			for n, v in body:gmatch('<(%d+)>(.-)</%1>') do list[tonumber(n)] = trim(unxml(v)) end
			local trusts = {}
			for k = 1, 5 do if list[k] and list[k] ~= '' then trusts[#trusts + 1] = list[k] end end
			out[#out + 1] = {name = name, trusts = trusts}
		end
	end
	return out
end

--------------------------------------------------------------------------------------------------
-- Who to call and who to send home
--   ids      the loadout, in summon order
--   present  trusts in the party now: {name =, model =}
--   o        {limit = your trust limit, players = real players in party (you included),
--             learned = spell id -> true, recasts = spell id -> 1/60 seconds}
--------------------------------------------------------------------------------------------------
function core.plan(ids, present, o)
	local p = {call = {}, dismiss = {}, keep = {}, notes = {}, dismiss_all = false}
	local matched = {}
	local missing = {}
	for _, id in ipairs(ids) do
		local hit
		for k, m in ipairs(present) do
			if not matched[k] and core.id_for_member(m) == id then hit = k break end
		end
		if hit then matched[hit] = true; p.keep[#p.keep + 1] = id else missing[#missing + 1] = id end
	end
	for k, m in ipairs(present) do
		if not matched[k] then p.dismiss[#p.dismiss + 1] = m.name end
	end
	p.dismiss_all = #p.dismiss > 0 and #p.dismiss == #present

	local room = math.max(0, math.min(o.limit, 6 - o.players)) - #p.keep
	for _, id in ipairs(missing) do
		local name = core.names[id] or ('#' .. id)
		if not o.learned[id] then
			p.notes[#p.notes + 1] = 'You haven\'t learned ' .. name .. '.'
		elseif (o.recasts[id] or 0) > 0 then
			p.notes[#p.notes + 1] = ('%s needs %.1f more seconds.'):format(name, math.floor(o.recasts[id] / 6) / 10)
		elseif room <= 0 then
			p.notes[#p.notes + 1] = 'No room for ' .. name .. ' (party is full or you\'re at your trust limit).'
		else
			p.call[#p.call + 1] = id
			room = room - 1
		end
	end
	return p
end

return core
