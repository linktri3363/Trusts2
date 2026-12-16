-- Loads Trusts2.lua with Windower mocked, imports old sets, summons a loadout. python3 tests/run.py tests/main_smoke.lua
package.path = './?.lua;' .. package.path
dofile('tests/harness.lua')
local events, chat, inputs, scheduled = {}, {}, {}, {}
local saved_settings
windower = {
  addon_path = './tests/addon/',
  register_event = function(name, fn) events[name] = fn end,
  add_to_chat = function(_, s) chat[#chat + 1] = s end,
  to_shift_jis = function(s) return s end,
  chat = {input = function(s) inputs[#inputs + 1] = s end},
  ffxi = {
    get_info = function() return {logged_in = true, language = 'English'} end,
    get_player = function() return {id = 1, name = 'Linktri'} end,
    get_key_items = function() return {2886} end,
    get_party = function() return {p0 = {name = 'Linktri'}, p1 = {name = 'Ulmia', mob = {spawn_type = 14, models = {3018}}}} end,
    get_spells = function() return {[910]=true, [998]=true, [952]=true, [914]=true, [979]=true} end,
    get_spell_recasts = function() return {} end,
  },
}
coroutine.schedule = function(fn, d) scheduled[#scheduled + 1] = fn end
coroutine.sleep = function() end
string.color = function(s) return s end
log = function(s) chat[#chat + 1] = s end
package.preload['logger'] = function() return {} end
package.preload['resources'] = function() return dofile('tests/fake_res.lua') end
package.preload['config'] = function() return {load = function(d)
  local s = {}
  for k, v in pairs(d) do s[k] = v end
  function s:save() saved_settings = self.loadouts end
  return s end} end
os.execute('mkdir -p tests/addon/data')
local f = io.open('tests/addon/data/settings.xml', 'w')
f:write("<settings><global><sets><omen><1>Valaineral</1><2>Selh&apos;teus</2><3>Ygnas</3></omen></sets></global></settings>")
f:close()
_addon = {}
dofile('Trusts2.lua')
events['load']()
local fails = 0
local function check(c, w) if not c then fails = fails + 1 print('FAIL: ' .. w) else print('ok   ' .. w) end end
check(saved_settings == "omen:Valaineral,Selh'teus,Ygnas", 'old sets imported and saved: ' .. tostring(saved_settings))
events['addon command']('omen')
check(chat[#chat]:find('Summoning'), 'summon message: ' .. chat[#chat])
local n = #scheduled
scheduled[n]()   -- the first cast (after /retr all)
check(inputs[1] == '/retr all' and inputs[2] == '/ma "Valaineral" <me>', 'sends Ulmia home, then casts in order')
local timeout = scheduled[#scheduled]
events['action']({actor_id = 1, category = 4, param = 910, targets = {}})
timeout()   -- stale timer must do nothing
check(#inputs == 2, 'old timeout ignored after the cast landed')
scheduled[#scheduled]()
check(inputs[#inputs] == "/ma \"Selh'teus\" <me>", 'next trust after the cast lands')
events['addon command']('save', 'Party', 'One')
check(saved_settings:find('Party One:Ulmia'), 'save party')
events['addon command']('nope')
check(chat[#chat]:find('No loadout'), 'unknown loadout')
os.execute('rm -rf tests/addon')
os.remove('tests/linkui_buttons.txt')   -- LinkUI's button dock file (next to the addon folder)
print(fails == 0 and 'ALL PASS' or fails .. ' FAILED')
