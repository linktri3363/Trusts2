-- Clicks through the window with Windower mocked out. Run from the repo root: python3 tests/run.py tests/ui_smoke.lua
package.path = './?.lua;' .. package.path
dofile('tests/harness.lua')
windower = windower or {addon_path = '/tmp/tru_addons/Trusts2/'}   -- where LinkUI's button dock file goes
os.remove('/tmp/tru_addons/linkui_buttons.txt')
local core = require('core')
core.build_index(dofile('tests/fake_res.lua'), 'english')
local saved, msgs, summoned = 0, {}, nil
local settings = {current = 1, ui = {pos = {x = 100, y = 100}, font = 'Consolas', font_size = 10, show_help = true,
  sort = 'role', filter = 'All', learned_only = true}}
function settings:save() saved = saved + 1 end
local L = {{name = 'Omen', ids = {910, 998}}}
local learned = {[910]=true, [909]=true, [907]=true, [1009]=true, [952]=true, [998]=true, [914]=true, [981]=true, [979]=true}
local UI = require('ui')
UI.init({settings = function() return settings end, loadouts = function() return L end, save = function() saved = saved + 1 end,
  msg = function(s) msgs[#msgs + 1] = s end, summon = function(lo) summoned = lo end,
  party_ids = function() return {952, 914} end, party_state = function() return {}, 2 end,
  trust_limit = function() return 5 end, learned = function() return learned end})
local fails = 0
local function check(c, w) if not c then fails = fails + 1 print('FAIL: ' .. w) else print('ok   ' .. w) end end
local function click(id) local r = UI.rect(id); UI.mouse(0, r[1], r[2]); UI.mouse(1, r[1], r[2]); UI.mouse(2, r[1], r[2]) end
local function rclick(id) local r = UI.rect(id); UI.mouse(0, r[1], r[2]); UI.mouse(4, r[1], r[2]); UI.mouse(5, r[1], r[2]) end
local function text(id) return UI.widget(id).label._text end

local ok, err = pcall(UI.open)
check(ok, 'open: ' .. tostring(err))
check(UI.widget('slot1').box._shown and text('slot1'):find('Valaineral'), 'slot 1 shows Valaineral')
check(text('entry1'):find('Valaineral'), 'role sort: tank first in the list')

-- hover shows behavior
local r = UI.rect('entry1'); UI.mouse(0, r[1], r[2])
check(text('behav'):find('Tank') and text('behav'):find('PLD/WAR'), 'hovering a trust shows its role, job and notes')

-- add / remove by clicking the list
click('filter6')   -- Healer
check(settings.ui.filter == 'Healer', 'filter picked')
check(text('entry1'):find('Mihli') or text('entry1'):find('Ygnas'), 'healers listed')
click('filter1')
local function entry_for(name) for n = 1, 40 do local w = UI.widget('entry' .. n); if w.visible ~= false and w.label._text:find(name, 1, true) then return 'entry' .. n end end end
click(entry_for('Koru-Moru'))
check(#L[1].ids == 3 and L[1].ids[3] == 952, 'click a trust adds it to the end')
click(entry_for('Koru-Moru'))
check(#L[1].ids == 2, 'click it again takes it out')
click(entry_for('Lion II'))
click(entry_for('Lion'))
check(#L[1].ids == 3 and msgs[#msgs]:find('same person'), 'Lion II blocks Lion')

-- swap and remove slots
click('slot1'); check(UI.state().picked == 1, 'click slot picks it up')
click('slot3'); check(L[1].ids[1] == 1009 and L[1].ids[3] == 910, 'click another slot swaps')
rclick('slot1'); check(#L[1].ids == 2 and L[1].ids[1] == 998, 'right-click removes and closes the gap')

-- loadouts
click('new')
for _, k in ipairs({31, 24, 50, 49, 57, 4}) do UI.keyboard(k, true); UI.keyboard(k, false) end  -- "Somn 3"
UI.keyboard(28, true)
check(#L == 2 and L[2].name == 'somn 3' and settings.current == 2, 'New + typing a name makes a loadout')
-- cancel typing: Cancel button, right-click, Esc
click('new'); check(UI.state().typing == 'new' and UI.widget('cancel').box._shown and not UI.widget('new').box._shown, 'typing swaps in OK/Cancel')
UI.keyboard(30, true); click('cancel'); check(not UI.state().typing and #L == 2 and UI.widget('new').box._shown, 'Cancel stops a new loadout')
click('rename'); rclick('slot1'); check(not UI.state().typing and L[2].name == 'somn 3' and #L[2].ids == 0, 'right-click cancels rename')
click('loname'); check(UI.state().typing == 'rename', 'clicking the name starts rename')
click('loname'); check(UI.state().typing == 'rename', 'clicking it again keeps typing')
UI.keyboard(1, true); check(not UI.state().typing, 'Esc cancels')
click('loname'); UI.keyboard(14, true); UI.keyboard(3, true); click('ok')
check(L[2].name == 'somn 2', 'OK saves a rename: ' .. L[2].name)
click('saveparty'); check(L[2].ids[1] == 952 and L[2].ids[2] == 914, 'Save Party copies the party')
click('copy'); check(#L == 3 and L[3].name == 'somn 2 copy' and #L[3].ids == 2, 'Copy')
click('delete'); check(#L == 3 and UI.state().del_armed, 'Delete asks first')
click('delete'); check(#L == 2 and settings.current == 2, 'second click deletes')
click('loprev'); check(settings.current == 1, 'previous loadout')
click('summon'); check(summoned == L[1], 'Summon sends the loadout')

-- sort, learned toggle, help, close
click('sort3'); check(settings.ui.sort == 'name' and text('entry1'):find('Koru'), 'A-Z sort')
click('learned'); check(not settings.ui.learned_only, 'show all toggle')
click('helpbtn'); check(not UI.widget('help').box._shown, 'help hides')
check(text('info'):find('1 player'), 'info counts other players')
click('close'); check(not UI.is_open() and not UI.widget('slot1').box._shown, 'close hides')
-- the Trust button
settings.ui.button = {x = -9999, y = -9999}
UI.build_button()
check(settings.ui.button.x == 260, 'button starts in the row after Hub, EB2 and SB')
local bx, by = 260 + 10, settings.ui.button.y + 10
UI.mouse(0, bx, by); UI.mouse(1, bx, by); UI.mouse(2, bx, by)
check(UI.is_open(), 'clicking the button opens the window')
UI.mouse(0, bx, by); UI.mouse(1, bx, by); UI.mouse(2, bx, by)
check(not UI.is_open(), 'clicking it again closes it')
UI.mouse(1, bx, by); UI.mouse(0, bx + 60, by + 40); UI.mouse(2, bx + 60, by + 40)
check(settings.ui.button.x == 320 and not UI.is_open(), 'dragging moves it without opening')
UI.button_command('lock'); bx = 320 + 10; by = settings.ui.button.y + 10
UI.mouse(0, bx, by); UI.mouse(1, bx, by); UI.mouse(2, bx, by)
check(UI.is_open() and settings.ui.button_locked, 'locked button still opens on click')
UI.button_command(''); check(settings.ui.show_button == false, '//tru button hides it')
UI.button_command('reset'); check(settings.ui.button.x == 260, 'reset moves it back')
-- shared launcher size, centered label, LinkUI button dock
do
  local ui = require('linkui')
  local DOCK = '/tmp/tru_addons/linkui_buttons.txt'
  local function dock() local f = io.open(DOCK); if not f then return '' end; local t = f:read('*a'); f:close(); return t end
  settings.ui.show_button = true; settings.ui.button_locked = false
  settings.ui.button = {x = 198, y = 740}; UI.build_button()
  check(settings.ui.button.x == 260, 'old starting spot (198) moves to the new row')
  local b = UI.button:get('b')
  check(b.w == 46 and b.h == 20 and b.center == true, 'shared 46x20 size, centered label')
  check(dock():find('\nTrust 260 740 46 20\n'), 'in the button dock')
  local f = io.open(DOCK, 'a'); f:write('SB 210 740 46 20\n'); f:close()
  -- drag it away, then drop just right of SB -> snaps back flush
  local bx, by = 270, 750
  UI.mouse(1, bx, by); UI.mouse(0, 500, 500); UI.mouse(2, 500, 500)
  check(settings.ui.button.x == 490, 'dragged away')
  UI.mouse(1, 500, 500); UI.mouse(0, 263 + 10, 745 + 10); UI.mouse(2, 263 + 10, 745 + 10)
  check(settings.ui.button.x == 260 and settings.ui.button.y == 740, 'dropped near SB: snaps flush beside it')
  check(dock():find('\nTrust 260 740 46 20\n'), 'dock updated')
  UI.hide_button(); check(not dock():find('\nTrust '), 'hidden: out of the dock')
end


-- [Btn] in the window turns the One-Touch Button on/off
do
  settings.ui.show_button = true; UI.build_button()
  if not UI.is_open() then UI.open() end
  local ob, hb = UI.widget('otbtn'), UI.widget('helpbtn')
  check(ob and ob.x + ob.w <= hb.x and ob.label._text:find('255,215,120'), '[Btn] left of [?], gold while on')
  click('otbtn')
  check(settings.ui.show_button == false and not UI.button:is_open(), '[Btn] turns the Trust button off')
  check(ob.label._text:find('150,158,172'), '[Btn] dim while off')
  click('otbtn')
  check(settings.ui.show_button == true and UI.button:is_open(), '[Btn] turns it back on')
  UI.hide_button()
end
print(fails == 0 and 'ALL PASS' or fails .. ' FAILED')
