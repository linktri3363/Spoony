dofile('tests/harness.lua')
os.execute('mkdir -p /tmp/spoony_test/x; rm -f /tmp/spoony_test/linkui_buttons.txt')
dofile('Spoony.lua')
local panel = require('panel')
local good, bad = 0, 0
local function plain() return (panel.text():gsub('\\cs%b()', ''):gsub('\\cr', '')) end
local function row(name) for l in (plain() .. '\n'):gmatch('(.-)\n') do if l:find(name, 1, true) == 1 then return (l:gsub('%s+', ' '):gsub(' $', '')) end end return 'NO ROW' end
local function eq(what, got, want) if got == want then good = good + 1 else bad = bad + 1; print('FAIL ' .. what .. '\n  got  <' .. tostring(got) .. '>\n  want <' .. tostring(want) .. '>') end end
local function cmd(...) fire('addon command', ...) end
local function cols() local a = {} for l in (plain() .. '\n'):gmatch('(.-)\n') do a[#a + 1] = l end return a end

fire('load')
wait(1)
eq('starts empty', row('Linktri'), 'Linktri no songs')

-- 1. AoE songs that hit you too: exact time for everyone
sing(ME, 417, {ME, ALLY, WHM}); mine{{214, 330}}; party{[ALLY] = {214}, [WHM] = {214}}
wait(3)
sing(ME, 398, {ME, ALLY, WHM}); mine{{214, 327}, {198, 330}}; party{[ALLY] = {214, 198}, [WHM] = {214, 198}}
wait(3)
sing(ME, 397, {ME, ALLY, WHM}); mine{{214, 324}, {198, 327}, {198, 330}}; party{[ALLY] = {214, 198, 198}, [WHM] = {214, 198, 198}}
wait(10)
eq('you', row('Linktri'), 'Linktri 5:14 5:17 5:20')
eq('party member shares your exact time', row('Lacia'), 'Lacia 5:14 5:17 5:20')
eq('header names the songs', cols()[1]:gsub('%s+', ' ') .. cols()[2]:gsub('%s+', ' '), ' March Minuet Minuet  Honor V IV ')
print(plain())

-- 2. dispel on yourself: known exactly, even with two Minuets
mine{{214, 314}, {198, 320}}; wait(2)
eq('you lost Minuet V, not IV', row('Linktri'), 'Linktri 5:12 -- 5:18')
-- 3. dispel on a party member: the game only says "a Minuet"
party{[ALLY] = {214, 198}, [WHM] = {214, 198, 198}}; wait(2)
eq('one of two Minuets', row('Lacia'), 'Lacia 5:10 5:13? 5:16?')
party{[ALLY] = {198}, [WHM] = {214, 198, 198}}; wait(2)
eq('March dispelled too', row('Lacia'), 'Lacia -- 5:11? 5:14?')
-- resing V: that settles it
sing(ME, 398, {ALLY}); party{[ALLY] = {198}, [WHM] = {214, 198, 198}}; wait(7)
eq('resung V, so IV is the lost one or was replaced', row('Lacia'), 'Lacia -- ~5:23 --')

-- 4. KO: everything gone, nobody else touched
MOBS[WHM].status = 3; wait(1)
eq('KO', row('Ripapa'), 'Ripapa KO')
MOBS[WHM].status = 0; party{[ALLY] = {198}, [WHM] = {1}}; wait(3)
eq('raised', row('Ripapa'), 'Ripapa -- -- --')

-- 5. overwriting: 5th song on a 4-song bard replaces the shortest
cmd('clear')
mine{}; party{[ALLY] = {}, [WHM] = {}}; wait(3)
sing(ME, 378, {ME, ALLY}); mine{{195, 120}}; party{[ALLY] = {195}, [WHM] = {}}; wait(2)
eq('dummy', row('Lacia'), 'Lacia 1:58')
sing(ME, 398, {ME, ALLY}); mine{{198, 330}}; party{[ALLY] = {198}, [WHM] = {}}; wait(2)
eq('dummy overwritten', row('Lacia'), 'Lacia 5:28')
sing(ME, 397, {ME, ALLY}); mine{{198, 328}, {198, 330}}; party{[ALLY] = {198, 198}, [WHM] = {}}; wait(2)
sing(ME, 396, {ME, ALLY}); mine{{198, 328}, {198, 330}}; party{[ALLY] = {198, 198}, [WHM] = {}}; wait(8)
eq('Minuet over Minuet: shortest replaced', row('Lacia'), 'Lacia 5:20 5:22')
eq('same for you', row('Linktri'), 'Linktri 5:20 5:22')
eq('which are IV and III', cols()[2]:gsub('%s+', ' '), ' IV III ')

-- 6. you were out of range: estimate from that bard's last known duration; Troubadour doubles it
wait(330); mine{}; party{[ALLY] = {}, [WHM] = {}}; wait(6)
eq('ran out', row('Lacia'), 'Lacia no songs')
sing(ME, 420, {ALLY}); party{[ALLY] = {214}, [WHM] = {}}; wait(2)
eq('estimate', row('Lacia'), 'Lacia ~5:28')
mine{{348, 60}}; sing(ME, 417, {ALLY}); party{[ALLY] = {214, 214}, [WHM] = {}}; wait(2)
eq('Troubadour', row('Lacia'), 'Lacia ~5:26 ~10:58')
-- the buff list arriving before the action is fine
party{[ALLY] = {214, 214, 222}, [WHM] = {}}; sing(ME, 470, {ALLY}); wait(2)
eq('list first', row('Lacia'), 'Lacia ~10:58 ~5:24 ~10:56')
-- late list: waits instead of dropping the song
sing(ME, 400, {ALLY}); wait(3); party{[ALLY] = {214, 214, 222, 199}, [WHM] = {}}; wait(2)
eq('late list', row('Lacia'), 'Lacia ~10:53 ~5:19 ~10:51 ~10:55')

-- 7. zoning: blank lists don't wipe songs
mine{{214, 300}, {198, 290}}; wait(2)
eq('loaded mid-song: unknown tier, exact time', row('Linktri'), 'Linktri -- -- -- 4:58 -- 4:48')
fire('incoming chunk', 0x00A, ''); mine{}; wait(2)
eq('zoning', row('Linktri'), 'Linktri -- -- -- 4:56 -- 4:46')
mine{}; wait(2); mine{{214, 294}}; wait(2)
eq('blank for a moment', row('Linktri'):find('4:52', 1, true) ~= nil, true)

-- 8. trusts
sing(TRUST, 419, {WHM, TRUST}); party{[ALLY] = {214, 214, 222, 199}, [WHM] = {214}}; wait(1)
eq('trust song', row('Ulmia'):find('~1:59', 1, true) ~= nil, true)
cmd('trusts'); eq('trusts hidden', row('Ulmia'), 'NO ROW'); cmd('trusts')

-- 9. alliance: from actions and messages only
eq('alliance not shown in party view', row('Tanky'), 'NO ROW')
for _, s in ipairs{398, 397, 417, 420} do sing(BRD2, s, {BRD2, ALLI}); wait(2) end
cmd('alliance')
eq('alliance', row('Tanky'), 'Tanky ~3:58 ~3:56 ~3:52 ~3:54')
sing(BRD2, 400, {BRD2, ALLI}); wait(1)
eq('song limit: shortest goes', row('Tanky'), 'Tanky ~3:57 ~3:55 ~3:59 ~3:53')
fire('action', {actor_id = 0x1001000, category = 11, param = 1, targets = {{id = ALLI, actions = {{message = 159, param = 214}}}}}); wait(1)
eq('dispelled one of two marches', row('Tanky'), 'Tanky ~3:56? ~3:54? ~3:58 ~3:52')
fire('action message', 0, ALLI, 0, 0, 206, 214); wait(1)
eq('and the other', row('Tanky'), 'Tanky -- -- ~3:57 ~3:51')
fire('action message', 0, ALLI, 0, 0, 6, 0); wait(1)
eq('alliance KO', row('Tanky'), 'Tanky -- -- -- --')

-- a party dispel right after a song isn't mistaken for an overwrite
cmd('party')
party{[ALLY] = {}, [WHM] = {}}; wait(12)
sing(ME, 398, {WHM}); party{[WHM] = {198}}; wait(3); sing(ME, 397, {WHM}); party{[WHM] = {198, 198}}; wait(2)
fire('action', {actor_id = 0x1001000, category = 4, param = 260, targets = {{id = WHM, actions = {{message = 341, param = 198}}}}}); party{[WHM] = {198}}; wait(2)
eq('quick dispel', select(2, row('Ripapa'):gsub('%?', '')), 2)
cmd('alliance')

-- 10. everyone
eq('outsiders not in alliance view', row('Passerby'), 'NO ROW')
sing(OUT, 450, {OUT}); sing(OUT, 418, {OUT}); cmd('all')
eq('all players', row('Passerby'), 'Passerby Carol Ltng. II ~4:00 Aria ~4:00')
sing(0x1007777, 398, {0x1007777}); wait(1)
print('\n' .. plain())
wait(400); eq('others expire', row('Passerby'), 'NO ROW')
fire('zone change')

-- 11. window and button
local win = panel.window()
local function click(x, y) fire('mouse', 0, x, y, 0, false); fire('mouse', 1, x, y, 0, false); return fire('mouse', 2, x, y, 0, false) end
click(win:center('party')); eq('Party button', SETTINGS.scope, 'party')
click(win:center('all')); eq('All button', SETTINGS.scope, 'all')
click(win:center('help')); eq('legend', plain():find('missing', 1, true) ~= nil, true); click(win:center('help'))
click(win:center('close')); eq('closed', panel.is_open(), false)
click(SETTINGS.button.x + 5, SETTINGS.button.y + 5); eq('Songs button opens it', panel.is_open(), true)
local x0, y0 = SETTINGS.pos.x, SETTINGS.pos.y
fire('mouse', 1, x0 + 10, y0 + 8, 0, false); fire('mouse', 0, x0 + 60, y0 + 28, 0, false); fire('mouse', 2, x0 + 60, y0 + 28, 0, false)
eq('drag', SETTINGS.pos.x .. ',' .. SETTINGS.pos.y, (x0 + 50) .. ',' .. (y0 + 20))
eq('clicks outside pass through', click(5, 5) or false, false)
cmd('size', '12'); cmd('opacity', '50'); cmd('guess', '300'); cmd('cap', '5'); cmd('help'); cmd('button'); cmd('next')
eq('settings', SETTINGS.font_size .. ' ' .. SETTINGS.opacity .. ' ' .. SETTINGS.guess .. ' ' .. SETTINGS.cap .. ' ' .. SETTINGS.scope, '12 0.5 300 5 party')

-- 12. someone leaves the party; relog
PARTY.p1 = nil; wait(1); eq('left the party', row('Lacia'), 'NO ROW')
fire('logout'); INFO.logged_in = false; wait(1); INFO.logged_in = true; fire('login')
-- the homepoint countdown in 0x037 (66 minutes ahead) must not be taken for the time
fire('incoming chunk', 0x037, ('\0'):rep(0x3C) .. pack(4, 237600) .. pack(4, math.floor(server() + 3960)) .. ('\0'):rep(8))
sing(ME, 398, {ME, WHM}); mine{{198, 330}}; party{[WHM] = {198}}; wait(2)
eq('0x037 ignored', row('Ripapa'):match('5:2[789]') ~= nil, true)
cmd('debug'); eq('debug', CHAT[#CHAT], 'Spoony:   Minuet: 328s left')
-- 13. on BRD: whoever you target is picked out, if the toggle covers them
cmd('party'); wait(1)
TARGET = WHM; wait(1)
eq('target on top', cols()[1] .. '/' .. cols()[2]:gsub('%s+', ' '), 'Target/Ripapa Minuet V 5:26 ')
TARGET = ALLI; wait(1); eq('alliance target, party toggle', cols()[1] ~= 'Target', true)
cmd('alliance'); wait(1); eq('alliance target, alliance toggle', cols()[2]:gsub('%s+', ' '), 'Tanky no songs')
TARGET = OUT; wait(1); eq('outsider, alliance toggle', cols()[1] ~= 'Target', true)
cmd('all'); wait(1); eq('outsider, all toggle', cols()[2]:gsub('%s+', ' '), 'Passerby none seen')
sing(OUT, 418, {OUT}); wait(1); eq('outsider with a song', cols()[2]:gsub('%s+', ' '), 'Passerby Aria ~4:59 ')
TARGET = nil; cmd('party')

-- 14. any other job: only your own songs
local strip = require('strip')
local function own() return (strip.text():gsub('\\cs%b()', ''):gsub('\\cr', ''):gsub(' +', ' ')) end
PLAYER.main_job = 'WAR'; mine{}; wait(20)
eq('table closed off BRD', panel.is_open(), false)
eq('hidden with no songs', strip.is_up(), false)
sing(BRD2, 417, {ME, WHM}); mine{{214, 330}}; wait(2)
sing(BRD2, 378, {ME, WHM}); mine{{214, 328}, {195, 120}}; wait(2)
eq('own songs, soonest first', own(), "Army's Paeon 1:58\nHonor March 5:26")
sing(BRD2, 398, {ME, WHM}); mine{{214, 326}, {198, 330}}; wait(2)
eq('overwritten is not LOST', own(), 'Honor March 5:24\nValor Minuet V 5:28')
print('\n' .. (strip.text():gsub('\\cs%b()', '')))
fire('action', {actor_id = 0x1001000, category = 4, param = 260, targets = {{id = ME, actions = {{message = 341, param = 198}}}}}); mine{{214, 324}}; wait(2)
eq('dispelled', own(), 'Valor Minuet V LOST\nHonor March 5:22')
wait(11); eq('LOST goes away', own(), 'Honor March 5:11')
MOBS[ME].status = 3; wait(1); eq('KO', own(), 'Honor March LOST')
mine{}; wait(12); eq('hidden after KO', strip.is_up(), false); MOBS[ME].status = 0
sing(BRD2, 417, {ME}); mine{{214, 330}}; wait(330); mine{}; wait(3)
eq('ran out normally: no LOST', strip.is_up(), false)
local sb = SETTINGS.button
click(sb.x + 5, sb.y + 5); eq('button brings it up empty, to place it', own(), 'No songs')
local mx, my = SETTINGS.mine.x, SETTINGS.mine.y
fire('mouse', 1, mx + 10, my + 8, 0, false); fire('mouse', 0, mx + 40, my + 18, 0, false); fire('mouse', 2, mx + 40, my + 18, 0, false)
eq('own drag spot', SETTINGS.mine.x - mx .. ',' .. SETTINGS.mine.y - my, '30,10')
wait(12); eq('hides again', strip.is_up(), false); eq('still on', SETTINGS.open, true)
sing(BRD2, 417, {ME}); mine{{214, 330}}; wait(2); eq('back with a song', strip.is_up(), true)
click(strip.window():center('close')); wait(2); eq('X turns it off', strip.is_up() or SETTINGS.open, false)
cmd(); wait(1); eq('on again', strip.is_up(), true)
PLAYER.main_job = 'BRD'; wait(1); eq('back to BRD', panel.is_open() and not strip.is_up(), true)
print(('\n%d passed, %d failed'):format(good, bad))
if bad > 0 then os.exit(1) end
