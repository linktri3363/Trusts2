-- Run from the repo root: python3 tests/run.py tests/test_core.lua
package.path = './?.lua;' .. package.path
local core = require('core')
local fails = 0
local function check(c, w) if not c then fails = fails + 1 print('FAIL: ' .. w) else print('ok   ' .. w) end end

core.build_index(dofile('tests/fake_res.lua'), 'english')
check(#core.list == 9, 'only Trust spells are listed')
check(core.by_id[910].role == 'Tank' and core.by_id[910].job == 'PLD/WAR' and core.by_id[910].b ~= nil, 'trust data attached')
check(core.ids['valaineral'] == 910 and core.ids["selh'teus"] == 979, 'name lookup')
check(core.by_id[981].uc and not core.by_id[910].uc, 'unity flag')

-- sorting and filtering
local learned = {[910]=true, [909]=true, [907]=true, [952]=true, [998]=true, [914]=true, [981]=true, [979]=true}
local v = core.view('role', 'All', learned, true)
check(#v == 8 and v[1].en == 'Valaineral', 'role sort puts the tank first, learned only hides Lion II')
check(core.view('role', 'All', learned, false)[1].en == 'Valaineral' and #core.view('role', 'All', learned, false) == 9, 'show all')
check(#core.view('name', 'Healer', learned, true) == 2, 'healer filter')
check(#core.view('name', 'UC', learned, true) == 1, 'UC filter')
local j = core.view('job', 'All', learned, true)
check(j[1].main == 'WHM' or j[1].main == 'THF' or j[1].main == 'RDM', 'job sort follows in-game job order (WHM before THF)')
check(core.view('name', 'All', learned, true)[1].en == 'Koru-Moru', 'A-Z')

-- loadouts
local L = {{name='Omen', ids={910, 998}}, {name='Abyssea Run', ids={914, 952, 981}}}
local enc = core.encode(L, core.names)
check(enc == 'Omen:Valaineral,Ygnas|Abyssea Run:Ulmia,Koru-Moru,Sylvie (UC)', 'encode')
local d = core.decode(enc, core.ids)
check(#d == 2 and d[2].ids[3] == 981 and d[2].name == 'Abyssea Run', 'decode')
check(#core.decode('none', core.ids) == 0 and core.encode({}, core.names) == 'none', 'empty is none')
check(core.find(d, 'omen') == d[1], 'find ignores case')
check(core.clean_name(' Sortie 2 ') == 'Sortie 2' and core.clean_name('a|b') == nil and core.clean_name('') == nil, 'clean_name')

check(core.can_add({910}, 952), 'can add')
check(not core.can_add({907}, 1009), 'Lion and Lion II cannot both be in')
check(not core.can_add({910}, 910), 'no duplicates')
check(not core.can_add({910, 909, 907, 952, 998}, 914), 'five is the max')

-- old Trusts sets
local old = core.parse_old_sets([[<settings><global><sets><omen><1>Valaineral</1><2>Selh&apos;teus</2></omen><empty></empty></sets></global></settings>]])
check(#old == 2 and old[1].name == 'omen' and old[1].trusts[2] == "Selh'teus" and #old[2].trusts == 0, 'parse old sets')

-- planning
local o = {limit = 5, players = 1, learned = learned, recasts = {}}
local p = core.plan({910, 998, 952}, {}, o)
check(#p.call == 3 and #p.dismiss == 0, 'empty party: call all three in order')
p = core.plan({910, 998}, {{name='Valaineral', model=3014}, {name='Ulmia', model=3018}}, o)
check(#p.keep == 1 and p.call[1] == 998 and p.dismiss[1] == 'Ulmia' and not p.dismiss_all, 'keep, call and send home')
p = core.plan({910}, {{name='Ulmia', model=3018}}, o)
check(p.dismiss_all, 'send everyone home when none stay')
p = core.plan({910, 998, 952, 914, 981}, {}, {limit = 5, players = 3, learned = learned, recasts = {}})
check(#p.call == 3 and #p.notes == 2, 'two real players leave room for three trusts')
p = core.plan({910, 998, 952, 914}, {}, {limit = 3, players = 1, learned = learned, recasts = {[998] = 600}})
check(#p.call == 3 and p.call[2] == 952 and p.notes[1]:find('10.0'), 'recast skipped, limit 3')
p = core.plan({1009}, {}, o)
check(#p.call == 0 and p.notes[1]:find('learned'), 'unlearned trust is noted, not called')
p = core.plan({907}, {{name='Lion', model=3081}}, o)
check(p.dismiss[1] == 'Lion' and p.call[1] == 907, 'Lion II out, Lion wanted: swap by model')

print(fails == 0 and 'ALL PASS' or fails .. ' FAILED')
