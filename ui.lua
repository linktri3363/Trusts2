--------------------------------------------------------------------------------------------------
-- ui.lua - Trusts2's window: your trusts, sorted and filtered, and loadouts of up to 5.
-- Part of Trusts2, by Linktri @ Asura. MIT License.
--
-- Click a trust to add it to the loadout (click it again to take it out). Click a slot, then
-- another slot, to swap them. Right-click a slot to remove it. Hover anything to read how it fights.
--------------------------------------------------------------------------------------------------
local ui = require('linkui')   -- shared window toolkit (copy of the LinkUI library)
local core = require('core')

local UI = {}

-- Layout (pixels from the window's top-left corner)
local PAD, GAP, ROW_H = 8, 4, 22
local SLOT_W, SLOT_H = 150, 38
local W = 2 * PAD + 5 * SLOT_W + 4 * GAP
local COLS, ROWS = 4, 10
local ENTRY_W = math.floor((W - 2 * PAD - (COLS - 1) * GAP) / COLS)
local ENTRY_H = 20
local Y_TITLE, Y_LOAD, Y_SLOTS = 0, 26, 52
local Y_INFO = Y_SLOTS + SLOT_H + GAP
local Y_SORT = Y_INFO + ROW_H + GAP
local Y_FILTER = Y_SORT + ROW_H + GAP
local Y_LIST = Y_FILTER + ROW_H + GAP
local Y_BEHAV = Y_LIST + ROWS * (ENTRY_H + 2) + 2
local BEHAV_H = 66
local Y_HELP = Y_BEHAV + BEHAV_H + GAP
local HELP_H = 50
local PER_PAGE = COLS * ROWS

local C = ui.palette({
	inlo   = {255, 92, 78, 40},     -- trust already in this loadout
	armed  = {255, 150, 118, 36},   -- slot picked up for a swap
	warn   = {255, 120, 52, 52},    -- delete armed
})

local WHITE, DIM, GOLD, GREEN, RED, BLUE = ui.WHITE, ui.DIM, ui.GOLD, ui.GREEN, ui.RED, ui.BLUE
local ROLE_COLOR = {
	Tank = '\\cs(120,180,255)', Melee = '\\cs(255,150,120)', Ranged = '\\cs(240,200,110)',
	Caster = '\\cs(200,150,255)', Healer = '\\cs(130,225,150)', Support = '\\cs(110,220,220)',
	Special = '\\cs(235,235,235)', ['?'] = DIM,
}
local SORTS = {{'role', 'Role'}, {'job', 'Job'}, {'name', 'A-Z'}}

local ctx
local state = {open = false, page = 1, picked = nil, typing = nil, del_armed = false, learned = {}}
local input
local cancel_typing

--------------------------------------------------------------------------------------------------
-- Window
--------------------------------------------------------------------------------------------------
local function S() return ctx.settings() end
local function help_visible() return S().ui.show_help end
local function window_h() return help_visible() and (Y_HELP + HELP_H + PAD) or (Y_HELP + PAD - GAP) end

local render
local wheel, right_click

local win = ui.window{
	pos = function() return S().ui.pos end,
	save = function() S():save() end,
	width = W,
	height = function() return window_h() end,
	font = function() return S().ui.font, S().ui.font_size end,
	title_h = ROW_H,
	render = function() render() end,
	on_wheel = function(x, y, delta) return wheel(x, y, delta) end,
	on_right = function(x, y, w) right_click(w) end,
}
local by_id = win.by_id
local function add(id, x, y, w, h, opts) return win:add(id, x, y, w, h, opts) end

--------------------------------------------------------------------------------------------------
-- Data
--------------------------------------------------------------------------------------------------
local function loadouts() return ctx.loadouts() end
local function current() return loadouts()[S().current] end

local function view()
	return core.view(S().ui.sort, S().ui.filter, state.learned, S().ui.learned_only)
end
local function page_count() return math.max(1, math.ceil(#view() / PER_PAGE)) end

local function in_loadout(id)
	for k, v in ipairs(current().ids) do if v == id then return k end end
	return nil
end

-- How many trusts you can have out right now
local function room()
	local _, players = ctx.party_state()
	return math.max(0, math.min(ctx.trust_limit(), 6 - players)), players
end

local function changed() ctx.save(); render() end

--------------------------------------------------------------------------------------------------
-- Actions
--------------------------------------------------------------------------------------------------
local function click_trust(t)
	local lo = current()
	local k = in_loadout(t.id)
	if k then
		table.remove(lo.ids, k)
	else
		local ok, why = core.can_add(lo.ids, t.id)
		if not ok then ctx.msg(why) render() return end
		if not state.learned[t.id] then ctx.msg('Heads up: you haven\'t learned ' .. t.en .. ' yet.') end
		lo.ids[#lo.ids + 1] = t.id
	end
	state.picked = nil
	changed()
end

local function click_slot(i)
	local lo = current()
	if state.picked then
		local a = state.picked
		state.picked = nil
		if a ~= i and (lo.ids[a] or lo.ids[i]) then
			local ai, bi = lo.ids[a], lo.ids[i]
			if not bi then   -- moving into an empty slot: just move to the end
				table.remove(lo.ids, a)
				lo.ids[#lo.ids + 1] = ai
			else
				lo.ids[a], lo.ids[i] = bi, ai
			end
			changed()
			return
		end
	elseif lo.ids[i] then
		state.picked = i
	end
	render()
end

local function remove_slot(i)
	local lo = current()
	if lo.ids[i] then table.remove(lo.ids, i) end
	state.picked = nil
	changed()
end

local function go_loadout(delta)
	local n = #loadouts()
	S().current = (S().current - 1 + delta) % n + 1
	state.picked, state.del_armed = nil, false
	changed()
end

local function unique_name(base)
	base = base:sub(1, 24)
	if not core.find(loadouts(), base) then return base end
	for n = 2, 99 do
		local s = base:sub(1, 21) .. ' ' .. n
		if not core.find(loadouts(), s) then return s end
	end
	return base
end

local function new_loadout(name, ids)
	local L = loadouts()
	L[#L + 1] = {name = unique_name(name), ids = ids or {}}
	S().current = #L
	state.picked = nil
	changed()
end

local function delete_loadout()
	local L = loadouts()
	if not state.del_armed then state.del_armed = true render() return end
	state.del_armed = false
	if #L <= 1 then ctx.msg('Keep at least one loadout. (Right-click its slots to empty it.)') render() return end
	local name = L[S().current].name
	table.remove(L, S().current)
	S().current = math.min(S().current, #L)
	ctx.msg('Deleted "' .. name .. '".')
	changed()
end

local function start_typing(mode)
	state.typing = mode
	state.del_armed = false
	input:start(mode == 'rename' and current().name or '')
	render()
end

local function finish_typing(text)
	local mode = state.typing
	state.typing = nil
	local name = core.clean_name(text)
	if not name then ctx.msg('Loadout names can use letters, numbers, spaces, - and _ (24 at most).') render() return end
	local other, k = core.find(loadouts(), name)
	if mode == 'rename' then
		if other and k ~= S().current then ctx.msg('You already have a loadout named "' .. other.name .. '".') render() return end
		current().name = name
		changed()
	else
		new_loadout(name)
	end
end

cancel_typing = function()
	if not state.typing then return end
	input:stop()
	state.typing = nil
	render()
end

local function save_party_here()
	local ids = ctx.party_ids()
	if #ids == 0 then ctx.msg('No trusts in your party to save.') return end
	current().ids = ids
	ctx.msg(('Saved your party to "%s": %s'):format(current().name, core.list_names(ids)))
	changed()
end

local function go_page(delta)
	state.page = math.max(1, math.min(page_count(), state.page + delta))
	render()
end

--------------------------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------------------------
local built = false

local function build()
	if built then return end
	built = true
	local small = S().ui.font_size - 1
	add('bg', 0, 0, W, 10, {color = C.window, label = false})
	add('title', 0, Y_TITLE, W, ROW_H, {color = C.bar, text = 'Trusts2'})
	-- [Btn]: turns the Trust One-Touch Button on or off (same as //tru button)
	add('otbtn', W - 86, Y_TITLE + 2, 30, ROW_H - 4, {text = 'Btn', center = true, on_click = function()
		S().ui.show_button = S().ui.show_button == false; S():save(); UI.build_button(); render() end})
	add('helpbtn', W - 52, Y_TITLE + 2, 22, ROW_H - 4, {text = '?', text_dy = 1, on_click = function()
		S().ui.show_help = not S().ui.show_help; S():save(); render() end})
	add('close', W - 26, Y_TITLE + 2, 22, ROW_H - 4, {text = 'X', text_dy = 1, on_click = function() UI.close() end})

	-- Loadout row
	add('loprev', PAD, Y_LOAD, 22, ROW_H, {text = '<', visible = function() return not state.typing end, on_click = function() go_loadout(-1) end})
	local function not_typing() return not state.typing end
	local function typing() return state.typing ~= nil end
	-- Click the name to rename it (while typing, clicking it just keeps typing)
	add('loname', PAD + 24, Y_LOAD, 240, ROW_H, {color = C.slot, on_click = function()
		if not state.typing then start_typing('rename') end end})
	add('lonext', PAD + 266, Y_LOAD, 22, ROW_H, {text = '>', visible = not_typing, on_click = function() go_loadout(1) end})
	add('new', PAD + 296, Y_LOAD, 48, ROW_H, {text = 'New', visible = not_typing, on_click = function() start_typing('new') end})
	add('rename', PAD + 348, Y_LOAD, 66, ROW_H, {text = 'Rename', visible = not_typing, on_click = function() start_typing('rename') end})
	add('copy', PAD + 418, Y_LOAD, 48, ROW_H, {text = 'Copy', visible = not_typing, on_click = function()
		local lo = current(); new_loadout(lo.name .. ' copy', {unpack(lo.ids)}) end})
	add('delete', PAD + 470, Y_LOAD, 62, ROW_H, {text = 'Delete', visible = not_typing, on_click = delete_loadout})
	-- While typing a name, these take the place of the buttons above
	add('ok', PAD + 296, Y_LOAD, 48, ROW_H, {color = C.go, text = 'OK', visible = typing,
		on_click = function() finish_typing(input.text or '') end})
	add('cancel', PAD + 348, Y_LOAD, 66, ROW_H, {text = 'Cancel', visible = typing, on_click = function() cancel_typing() end})
	add('saveparty', W - PAD - 84 - GAP - 96, Y_LOAD, 96, ROW_H, {text = 'Save Party', on_click = save_party_here})
	add('summon', W - PAD - 84, Y_LOAD, 84, ROW_H, {color = C.go, text = 'Summon', on_click = function()
		ctx.summon(current()) end})

	-- Slots
	for i = 1, core.MAX do
		add('slot' .. i, PAD + (i - 1) * (SLOT_W + GAP), Y_SLOTS, SLOT_W, SLOT_H, {color = C.slot, data = i, text_dy = 3,
			on_click = function() click_slot(i) end, on_right = function() remove_slot(i) end})
	end
	add('info', PAD, Y_INFO, W - 2 * PAD, ROW_H, {color = C.window, size = small})

	-- Sort and filter
	add('sortlabel', PAD, Y_SORT, 40, ROW_H, {color = C.window, text = 'Sort'})
	for k, s in ipairs(SORTS) do
		add('sort' .. k, PAD + 42 + (k - 1) * 58, Y_SORT, 54, ROW_H, {text = s[2], on_click = function()
			S().ui.sort = s[1]; state.page = 1; S():save(); render() end})
	end
	add('learned', PAD + 42 + 3 * 58 + 12, Y_SORT, 130, ROW_H, {on_click = function()
		S().ui.learned_only = not S().ui.learned_only; state.page = 1; S():save(); render() end})
	add('pageprev', W - PAD - 150, Y_SORT, 22, ROW_H, {text = '<', on_click = function() go_page(-1) end})
	add('pagelabel', W - PAD - 126, Y_SORT, 102, ROW_H, {color = C.window})
	add('pagenext', W - PAD - 22, Y_SORT, 22, ROW_H, {text = '>', on_click = function() go_page(1) end})

	add('showlabel', PAD, Y_FILTER, 40, ROW_H, {color = C.window, text = 'Show'})
	local fx = PAD + 42
	for k, f in ipairs(core.FILTERS) do
		local w = 16 + #f * 7
		add('filter' .. k, fx, Y_FILTER, w, ROW_H, {text = f, on_click = function()
			S().ui.filter = f; state.page = 1; S():save(); render() end})
		fx = fx + w + GAP
	end
	add('count', fx + 8, Y_FILTER, W - PAD - fx - 8, ROW_H, {color = C.window, size = small})

	-- Trust list
	for r = 0, ROWS - 1 do
		for c = 0, COLS - 1 do
			local n = r * COLS + c + 1
			add('entry' .. n, PAD + c * (ENTRY_W + GAP), Y_LIST + r * (ENTRY_H + 2), ENTRY_W, ENTRY_H,
				{color = C.entry, data = n, text_dy = 2, on_click = function()
					local t = view()[(state.page - 1) * PER_PAGE + n]
					if t then click_trust(t) end
				end})
		end
	end

	-- How the hovered trust fights
	add('behav', PAD, Y_BEHAV, W - 2 * PAD, BEHAV_H, {color = C.help})

	add('help', PAD, Y_HELP, W - 2 * PAD, HELP_H, {color = C.help, size = small, visible = help_visible, text =
		DIM .. 'Click a trust to add it to the loadout; click it again to take it out.  Trusts are called left to right.\n' ..
		'Click a slot, then another slot, to swap them.  Right-click a slot to remove it.  Scroll the list to page.\n' ..
		'//tru <loadout> summons from chat.   //tru save <name> saves the trusts in your party.   [?] hides this help'})
end

--------------------------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------------------------
local ENTRY_CHARS = function() return ui.chars(ENTRY_W, S().ui.font_size) end

local function entry_text(t)
	local n = ENTRY_CHARS()
	local job = t.job ~= '?' and t.job or ''
	local name = ui.pad(t.en, math.max(6, n - #job - 1))
	if not state.learned[t.id] then return DIM .. name .. ' ' .. job .. '\\cr' end
	return (ROLE_COLOR[t.role] or WHITE) .. name .. '\\cr ' .. DIM .. job .. '\\cr'
end

local function behavior_text(t, where)
	if not t then
		return DIM .. 'Hover a trust or a slot to see how it fights.\n' ..
			'Tip: put tanks first so they grab hate, and healers last if you want to stay ahead on MP.'
	end
	local head = (ROLE_COLOR[t.role] or WHITE) .. t.en .. '\\cr  ' .. DIM .. t.role .. '  ' .. t.job ..
		(t.uc and '  Unity leader' or '') .. (state.learned[t.id] and '' or (RED .. '  not learned')) ..
		(where and (DIM .. '  ' .. where) or '') .. '\\cr'
	local body = t.b or 'No notes for this trust yet.'
	return head .. '\n' .. WHITE .. ui.wrap(body, ui.chars(W - 2 * PAD, S().ui.font_size), 3) .. '\\cr'
end

render = function()
	if not state.open then return end
	local L, lo = loadouts(), current()
	local list = view()
	if state.page > page_count() then state.page = page_count() end
	local can, players = room()

	by_id.bg.box:size(W, window_h())
	by_id.title.label:text(WHITE .. 'Trusts2' .. DIM .. '   trust loadouts\\cr')

	-- Loadout row
	if state.typing then
		by_id.loname.label:text(GOLD .. (state.typing == 'new' and 'New: ' or 'Name: ') .. (input.text or '') .. '_\\cr')
		win:set_color(by_id.loname, C.focus)
	else
		by_id.loname.label:text(('%s%d/%d  %s%s\\cr'):format(DIM, S().current, #L, WHITE, ui.short(lo.name, 22)))
		win:set_color(by_id.loname, win.hovered == 'loname' and C.hover or C.slot)
	end
	by_id.delete.label:text(state.del_armed and (GOLD .. 'Sure?\\cr') or 'Delete')
	win:set_color(by_id.delete, state.del_armed and C.warn or win:hover_color(by_id.delete))
	win:set_color(by_id.summon, win.hovered == 'summon' and C.hover or C.go)
	win:set_color(by_id.ok, win.hovered == 'ok' and C.hover or C.go)

	-- Slots
	for i = 1, core.MAX do
		local wdg, id = by_id['slot' .. i], lo.ids[i]
		local t = id and core.by_id[id]
		if t then
			local over = i > can and (RED .. '  no room') or ''
			wdg.label:text(('%s%d %s%s\\cr\n%s%s  %s%s\\cr'):format(DIM, i, WHITE, ui.short(t.en, 17),
				ROLE_COLOR[t.role] or DIM, t.role, DIM .. t.job, over))
		else
			wdg.label:text(DIM .. i .. ' (empty)\\cr')
		end
		local c = t and C.filled or C.slot
		if state.picked == i then c = C.armed
		elseif win.hovered == wdg.id then c = C.hover end
		win:set_color(wdg, c)
	end

	local info = ('%s%d of 5 trusts   %sParty: you%s + %d = %d of 6   Your trust limit: %d   Room now: %d'):format(
		WHITE, #lo.ids, DIM, players > 1 and (' and ' .. (players - 1) .. ' player(s)') or '',
		#lo.ids, players + #lo.ids, ctx.trust_limit(), can)
	if state.typing then info = GOLD .. 'Type a name, then Enter or OK.  Esc, Cancel or right-click cancels.  Backspace deletes.'
	elseif state.picked then info = GOLD .. 'Slot ' .. state.picked .. ' picked up - click another slot to swap, right-click to remove.' end
	by_id.info.label:text(info .. '\\cr')

	-- Sort and filter
	for k, s in ipairs(SORTS) do
		local wdg = by_id['sort' .. k]
		win:set_color(wdg, S().ui.sort == s[1] and C.active or win:hover_color(wdg))
	end
	by_id.learned.label:text(S().ui.learned_only and 'Learned only' or 'Showing all')
	win:set_color(by_id.learned, win:hover_color(by_id.learned))
	for k, f in ipairs(core.FILTERS) do
		local wdg = by_id['filter' .. k]
		win:set_color(wdg, S().ui.filter == f and C.active or win:hover_color(wdg))
	end
	by_id.count.label:text(DIM .. #list .. ' trust' .. (#list == 1 and '' or 's') .. '\\cr')
	by_id.pagelabel.label:text(('Page %d / %d'):format(state.page, page_count()))

	-- List
	local hovered
	for n = 1, PER_PAGE do
		local wdg, t = by_id['entry' .. n], list[(state.page - 1) * PER_PAGE + n]
		wdg.visible = t ~= nil
		if t then
			wdg.label:text(entry_text(t))
			local c = in_loadout(t.id) and C.inlo or C.entry
			if win.hovered == wdg.id then c = C.hover; hovered = t end
			win:set_color(wdg, c)
		end
	end

	-- Behavior strip: hovered trust, else hovered slot, else picked slot
	local where
	if not hovered and win.hovered then
		local i = tonumber(win.hovered:match('^slot(%d+)$') or '')
		if i and lo.ids[i] then hovered, where = core.by_id[lo.ids[i]], 'slot ' .. i end
	end
	if not hovered and state.picked and lo.ids[state.picked] then
		hovered, where = core.by_id[lo.ids[state.picked]], 'slot ' .. state.picked
	end
	if hovered and not where and in_loadout(hovered.id) then where = 'in this loadout (click to take out)' end
	by_id.behav.label:text(behavior_text(hovered, where))

	for _, id in ipairs({'helpbtn', 'close', 'loprev', 'lonext', 'new', 'rename', 'copy', 'saveparty', 'cancel', 'pageprev', 'pagenext', 'otbtn'}) do
		win:set_color(by_id[id], win:hover_color(by_id[id]))
	end
	-- [Btn]: gold when the One-Touch Button is on, dim when it's off
	win:set_text('otbtn', (S().ui.show_button ~= false and ui.GOLD or ui.DIM) .. 'Btn')
	win:apply_visibility()
end

--------------------------------------------------------------------------------------------------
-- Open / close
--------------------------------------------------------------------------------------------------
function UI.init(c)
	ctx = c
	input = ui.text_input{max = 24, on_enter = finish_typing,
		on_cancel = function() state.typing = nil; render() end,
		on_change = function() render() end}
end

function UI.open()
	if not S() then return end
	build()
	state.open = true
	state.learned = ctx.learned()
	state.picked, state.del_armed = nil, false
	win:open()
	render()
end

function UI.close()
	state.open, state.picked, state.typing, state.del_armed = false, nil, nil, false
	if input then input:stop() end
	win:close()
end

function UI.toggle() if state.open then UI.close() else UI.open() end end
function UI.is_open() return state.open end
function UI.render() if state.open then render() end end
function UI.party_changed() if state.open then render() end end
function UI.state() return state end                       -- for tests
function UI.widget(id) return by_id[id] end                -- for tests
function UI.rect(id) local x, y = win:center(id); return x and {x, y} end

--------------------------------------------------------------------------------------------------
-- Input
--------------------------------------------------------------------------------------------------
right_click = function(w)
	if state.typing then cancel_typing() return end
	if state.picked then state.picked = nil; render() end
	if state.del_armed then state.del_armed = false; render() end
end

wheel = function(x, y, delta)
	local _, oy = win:origin()
	if y >= oy + Y_LIST and y < oy + Y_BEHAV then go_page(delta > 0 and -1 or 1) return true end
	if y >= oy + Y_LOAD and y < oy + Y_LOAD + ROW_H then go_loadout(delta > 0 and -1 or 1) return true end
	return false
end

function UI.window_mouse(kind, x, y, delta)
	if not state.open then return false end
	-- A click outside the window cancels typing a name
	if state.typing and kind == 1 and not win:inside(x, y) then cancel_typing() end
	-- Right-click anywhere in the window cancels typing (before it reaches a slot)
	if state.typing and (kind == 4 or kind == 5) and win:inside(x, y) then
		if kind == 4 then cancel_typing() end
		return true
	end
	return win:mouse(kind, x, y, delta)
end

function UI.keyboard(dik, down)
	if not state.open or not state.typing then return false end
	return input:key(dik, down)
end

--------------------------------------------------------------------------------------------------
-- The "Trust" button: same look as Hub's and EB2's buttons, and sits just right of them.
-- Drag it to move it (unless locked); a click (less than 3 pixels of movement) opens the window.
-- //tru button shows or hides it; //tru button lock|unlock|reset.
--------------------------------------------------------------------------------------------------
local BW, BH = ui.BUTTON_W, ui.BUTTON_H   -- the size every launcher button shares (LinkUI)
local DOCK_NAME = 'Trust'
local press_pos, button_hover
local button
button = ui.window{
	pos = function() return S().ui.button end,
	width = BW, height = BH,
	font = function() return 'Consolas', 10 end,
	title_h = BH,
	render = function()
		local b = button:get('b')
		if b then button:set_color(b, button_hover and C.hover or C.bar) end
	end,
	on_moved = function()
		local p = S().ui.button
		if press_pos and math.abs(p.x - press_pos.x) < 3 and math.abs(p.y - press_pos.y) < 3 then
			p.x, p.y = press_pos.x, press_pos.y   -- a click, not a drag
			button:place()
			UI.toggle()
		else
			-- snap flush to a nearby Hub/EB2/SB/DI button (LinkUI's button dock)
			p.x, p.y = ui.dock.snap(DOCK_NAME, p.x, p.y, BW, BH)
			button:place()
			ui.dock.set(DOCK_NAME, p.x, p.y, BW, BH)
			S():save()
		end
	end,
}

UI.button = button

-- Starting spot: in the row Hub 110, EB2 160, SB 210, Trust 260, DI 310 (46 wide, 4 apart),
-- bottom-left above the compass
local function default_button_pos()
	local ws = windower and windower.get_windower_settings and windower.get_windower_settings() or {}
	return {x = 260, y = math.max(100, (ws.ui_y_res or 1080) - 340)}
end

function UI.build_button()
	button:clear()
	local s = S()
	if not s then button:close() return end
	if not s.ui.button or not s.ui.button.x or s.ui.button.x < -5000 then
		s.ui.button = default_button_pos()
		s:save()
	end
	-- the old starting spot (x 198) is now SB's: move to the new one
	if s.ui.button.x == 198 and s.ui.button.y == default_button_pos().y then
		s.ui.button = default_button_pos()
		s:save()
	end
	if s.ui.show_button == false then button:close(); ui.dock.set(DOCK_NAME) return end
	button:add('b', 0, 0, BW, BH, {color = C.bar, text = GOLD .. 'Trust', center = true,
		on_click = s.ui.button_locked and function() UI.toggle() end or nil})
	button:open()
	button:apply_visibility()
	ui.dock.set(DOCK_NAME, s.ui.button.x, s.ui.button.y, BW, BH)
end

function UI.hide_button() button:close(); ui.dock.set(DOCK_NAME) end

function UI.button_command(sub)
	local s = S()
	sub = (sub or ''):lower()
	if sub == 'lock' or sub == 'unlock' then
		s.ui.button_locked = (sub == 'lock')
		ctx.msg('Button ' .. (s.ui.button_locked and 'locked (click opens the window).' or 'unlocked (drag to move, click to open).'))
	elseif sub == 'reset' then
		s.ui.button = default_button_pos()
		ctx.msg('Button moved back to its starting spot.')
	else
		s.ui.show_button = s.ui.show_button == false
		ctx.msg('Button ' .. (s.ui.show_button and 'shown.' or 'hidden. //tru still opens the window; //tru button brings it back.'))
	end
	s:save()
	UI.build_button()
end

function UI.mouse(kind, x, y, delta)
	if kind == 1 and S() and S().ui.button then press_pos = {x = S().ui.button.x, y = S().ui.button.y} end
	-- Hover highlight (an unlocked button has no click action - dragging handles it - so check here)
	if kind == 0 then
		local over = button:is_open() and button:inside(x, y) or false
		if over ~= (button_hover or false) then
			button_hover = over
			local b = button:get('b')
			if b then button:set_color(b, over and C.hover or C.bar) end
		end
	end
	if button:mouse(kind, x, y, delta) then return true end
	return UI.window_mouse(kind, x, y, delta)
end

return UI
