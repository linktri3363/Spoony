dofile('tests/harness.lua')
os.execute('mkdir -p /tmp/spoony_test/x; rm -f /tmp/spoony_test/linkui_buttons.txt')
dofile('Spoony.lua')
local hud, window = require('hud'), require('config_ui')
local good, bad = 0, 0
-- The screen as text: texts sharing a top edge are columns; put their lines side by side
local function plain()
  local out, l, i = {}, hud.layout(), 1
  while i <= #l do
    local y, lines = l[i].y, {}
    while l[i] and l[i].y == y do
      if not l[i].item.t._shown then error('hidden column') end
      local n, k = 0, 0
      local clean = l[i].item.str:gsub('\\cs%b()', ''):gsub('\\cr', '')
      for s in (clean .. '\n'):gmatch('(.-)\n') do k = k + 1; n = math.max(n, #s); lines[k] = (lines[k] or '') end
      k = 0
      for s in (clean .. '\n'):gmatch('(.-)\n') do k = k + 1; lines[k] = lines[k] .. s .. (' '):rep(n - #s + 2) end
      i = i + 1
    end
    for _, s in ipairs(lines) do out[#out + 1] = s end
  end
  return table.concat(out, '\n')
end
local function row(name) for l in (plain() .. '\n'):gmatch('(.-)\n') do if l:find(name, 1, true) == 1 then return (l:gsub('%s+', ' '):gsub(' $', '')) end end return 'NO ROW' end
local function eq(what, got, want) if got == want then good = good + 1 else bad = bad + 1; print('FAIL ' .. what .. '\n  got  <' .. tostring(got) .. '>\n  want <' .. tostring(want) .. '>') end end
local function cmd(...) fire('addon command', ...) end
local function cols() local a = {} for l in (plain() .. '\n'):gmatch('(.-)\n') do a[#a + 1] = l end return a end

fire('load')
wait(1)
eq('nothing on screen with no songs', plain(), '')

-- 1. AoE songs that hit you too: exact time for everyone
sing(ME, 417, {ME, ALLY, WHM}); mine{{214, 330}}; party{[ALLY] = {214}, [WHM] = {214}}
wait(3)
sing(ME, 398, {ME, ALLY, WHM}); mine{{214, 327}, {198, 330}}; party{[ALLY] = {214, 198}, [WHM] = {214, 198}}
wait(3)
sing(ME, 397, {ME, ALLY, WHM}); mine{{214, 324}, {198, 327}, {198, 330}}; party{[ALLY] = {214, 198, 198}, [WHM] = {214, 198, 198}}
wait(10)
eq('you', row('Linktri'), 'Linktri 5:14 5:17 5:20')
eq('party member shares your exact time', row('Lacia'), 'Lacia 5:14 5:17 5:20')
eq('header names the songs', cols()[1]:gsub('%s+', ' ') .. cols()[2]:gsub('%s+', ' '), 'Songs March Minuet Minuet  Honor V IV ')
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
eq('ran out: hidden', plain(), '')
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

-- 11. the Songs button, the settings window, and dragging the display
local function click(x, y) fire('mouse', 0, x, y, 0, false); fire('mouse', 1, x, y, 0, false); return fire('mouse', 2, x, y, 0, false) end
local function press(id) click(window.window():center(id)) end
local function setting(label) for i = 1, 20 do local w = window.window():get('lbl' .. i); if w and w.text == label then return i end end error(label) end
eq('button at its place', require('linkui').dock.read()[1].name, 'Spoony')
mine{}; party{[ALLY] = {}, [WHM] = {}}; cmd('clear'); wait(10); eq('nothing to show', plain(), '')
click(SETTINGS.button.x + 5, SETTINGS.button.y + 5); wait(1)
eq('Songs button opens settings', window.is_open(), true)
eq('sample while settings are open', cols()[1]:gsub('%s+', ' '), 'Songs (sample) March Madrigal Minuet ')
cmd('party'); press('val' .. setting('On BRD, show')); eq('scope from settings', SETTINGS.scope, 'alliance')
press('val' .. setting('Show trusts')); eq('trusts off', SETTINGS.trusts, false); press('lbl' .. setting('Show trusts'))
press('plus' .. setting('Text size')); eq('size', SETTINGS.hud.size, 10)
press('minus' .. setting('Unknown bard\'s songs last')); eq('guess', SETTINGS.guess, 225)
press('val' .. setting('Font')); eq('font', SETTINGS.hud.font, 'Arial')
wait(1)
local x0, y0 = SETTINGS.pos.x, SETTINGS.pos.y
fire('mouse', 1, x0 + 5, y0 + 5, 0, false); fire('mouse', 0, x0 + 55, y0 + 25, 0, false); fire('mouse', 2, x0 + 55, y0 + 25, 0, false)
eq('drag the display by its text', SETTINGS.pos.x .. ',' .. SETTINGS.pos.y, (x0 + 50) .. ',' .. (y0 + 20))
eq('texts moved along', hud.layout()[1].item.t:pos(), x0 + 50)
press('val' .. setting('Display position')); eq('position reset', SETTINGS.pos.x, 400)
eq('clicks elsewhere pass through', click(5, 5) or false, false)
press('val' .. setting('Show songs on screen')); wait(1); eq('display off', plain(), ''); cmd('show')
press('close'); wait(1); eq('sample gone', plain(), '')
fire('mouse', 4, SETTINGS.button.x + 5, SETTINGS.button.y + 5, 0, false); eq('right-click button: next', SETTINGS.scope, 'all')
SETTINGS.show_button = false; cmd('button'); eq('//spoony button brings it back', SETTINGS.show_button and CHAT[#CHAT]:find('end of your button row', 1, true) ~= nil, true)
cmd('font', 'Trebuchet', 'MS'); eq('font with a space', SETTINGS.hud.font, 'Trebuchet MS')
cmd('size', '9'); cmd('guess', '300'); cmd('cap', '5'); cmd('help'); cmd('party'); cmd(); eq('//spoony', window.is_open(), true); cmd()
eq('settings', SETTINGS.hud.size .. ' ' .. SETTINGS.guess .. ' ' .. SETTINGS.cap .. ' ' .. SETTINGS.scope, '9 300 5 party')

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
eq('target on top', cols()[1]:gsub('%s+', '') .. '/' .. cols()[2]:gsub('%s+', ' '), 'Target/Ripapa Minuet V 5:26 ')
TARGET = ALLI; wait(1); eq('alliance target, party toggle', cols()[1]:find('Target') == nil, true)
cmd('alliance'); wait(1); eq('alliance target, alliance toggle', cols()[2]:gsub('%s+', ' '), 'Tanky no songs ')
TARGET = OUT; wait(1); eq('outsider, alliance toggle', cols()[1]:find('Target') == nil, true)
cmd('all'); wait(1); eq('outsider, all toggle', cols()[2]:gsub('%s+', ' '), 'Passerby none seen ')
sing(OUT, 418, {OUT}); wait(1); eq('outsider with a song', cols()[2]:gsub('%s+', ' '), 'Passerby Aria ~4:59 ')
TARGET = nil; cmd('party')

-- 14. any other job: only your own songs
local function own() local s = {} for i, l in ipairs(cols()) do if i > 1 then s[#s + 1] = l:gsub('%s+', ' '):gsub(' $', '') end end return table.concat(s, '\n') end
PLAYER.main_job = 'WAR'; mine{}; wait(20)
eq('hidden with no songs', plain(), '')
sing(BRD2, 417, {ME, WHM}); mine{{214, 330}}; wait(2)
sing(BRD2, 378, {ME, WHM}); mine{{214, 328}, {195, 120}}; wait(2)
eq('own songs, soonest first', own(), "Army's Paeon 1:58\nHonor March 5:26")
sing(BRD2, 398, {ME, WHM}); mine{{214, 326}, {198, 330}}; wait(2)
eq('overwritten is not LOST', own(), 'Honor March 5:24\nValor Minuet V 5:28')
print('\n' .. plain())
fire('action', {actor_id = 0x1001000, category = 4, param = 260, targets = {{id = ME, actions = {{message = 341, param = 198}}}}}); mine{{214, 324}}; wait(2)
eq('dispelled', own(), 'Valor Minuet V LOST\nHonor March 5:22')
wait(11); eq('LOST goes away', own(), 'Honor March 5:11')
MOBS[ME].status = 3; wait(1); eq('KO', own(), 'Honor March LOST')
mine{}; wait(12); eq('hidden after KO', plain(), ''); MOBS[ME].status = 0
sing(BRD2, 417, {ME}); mine{{214, 330}}; wait(330); mine{}; wait(3)
eq('ran out normally: no LOST', plain(), '')
cmd(); wait(1); eq('own sample', own(), 'Valor Minuet V LOST\nHonor March 0:42\nBlade Madrigal 4:51')
local mx, my, bx = SETTINGS.mine.x, SETTINGS.mine.y, SETTINGS.pos.x
fire('mouse', 1, mx + 5, my + 5, 0, false); fire('mouse', 0, mx + 35, my + 15, 0, false); fire('mouse', 2, mx + 35, my + 15, 0, false)
eq('own spot, BRD spot untouched', SETTINGS.mine.x - mx .. ',' .. SETTINGS.mine.y - my .. ',' .. SETTINGS.pos.x - bx, '30,10,0')
cmd(); wait(1); eq('hides again', plain(), '')
sing(BRD2, 417, {ME}); mine{{214, 330}}; wait(2); eq('back with a song', own(), 'Honor March 5:28')
PLAYER.status = 4; wait(1); eq('hidden in cutscenes', plain(), ''); PLAYER.status = 0
PLAYER.main_job = 'BRD'; wait(1); eq('back to BRD', cols()[1]:gsub('%s+', ' '), 'Songs March Minuet ')

-- 15. Odyssey: every floor is a loading screen, and buff timers stand still during those
cmd('clear'); cmd('guess', '240'); mine{}; party{[WHM] = {}}; wait(20)
local five = {417, 418, 398, 397, 396}
local sung, status = {}, {214, 213, 198, 198, 198}
for i, id in ipairs(five) do
  sing(ME, id, {ME, WHM}); sung[i] = CLOCK
  local l, p = {}, {}
  for k = 1, i do l[k] = {status[k], (k == 2 and 280 or 330) - (CLOCK - sung[k])}; p[k] = status[k] end
  mine(l); party{[WHM] = p}; wait(4)
end
wait(6)
local function names() return cols()[1]:gsub('%s+', ' ') .. '/' .. cols()[2]:gsub('%s+', ' ') end
local function now_left(pause) local l = {} for k = 1, 5 do l[k] = {status[k], (k == 2 and 280 or 330) + pause - (CLOCK - sung[k])} end return l end
local before = names()
eq('five songs', before, 'Songs March Aria Minuet Minuet Minuet / Honor V IV III ')
eq('five times', row('Linktri'), 'Linktri 5:04 4:18 5:12 5:16 5:20')
fire('incoming chunk', 0x00A, ''); mine{}; wait(2); mine(now_left(8)); wait(2)
eq('8s loading screen: same songs', names(), before)
eq('your times moved 8s', row('Linktri'), 'Linktri 5:08 4:22 5:16 5:20 5:24')
eq('party moved along, as estimates', row('Ripapa'), 'Ripapa ~5:08 ~4:22 ~5:16 ~5:20 ~5:24')
-- next floor, and Minuet V got dispelled during it
local l = now_left(19); table.remove(l, 3); mine(l); wait(2)
eq('second floor, V lost', row('Linktri'), 'Linktri 5:17 4:31 -- 5:29 5:33')
-- times drifting by fractions of a second at a time are followed too
for d = 1, 12 do l = now_left(19 + d * 0.4); table.remove(l, 3); mine(l); wait(2) end
eq('slow drift', names(), before)
eq('slow drift times', row('Linktri'), 'Linktri 4:58 4:12 -- 5:10 5:14')
-- an untimed song goes by the bard's longest recent one, not the last (short) one
sing(ME, 388, {WHM}); party{[WHM] = {214, 213, 198, 198, 196}}; wait(2)
eq('Ballad estimate', row('Ripapa'):match('(~%S+)$'), '~5:28')
print(('\n%d passed, %d failed'):format(good, bad))
if bad > 0 then os.exit(1) end
