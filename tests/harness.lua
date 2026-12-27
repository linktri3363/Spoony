-- A small pretend Windower: enough to run the whole addon.
_addon = {}
CLOCK, EVENTS, CHAT = 1000, {}, {}
EPOCH = 1798000000 - 1000                 -- os.time() - os.clock()
os.clock = function() return CLOCK end
os.time = function() return EPOCH + math.floor(CLOCK) end
local function obj(t)
  local o = {_text = '', _shown = false, _pos = {0, 0}, _size = {0, 0}}
  function o:text(s) if s then self._text = s end return self._text end
  function o:pos(x, y) if x then self._pos = {x, y} end return self._pos[1], self._pos[2] end
  function o:show() self._shown = true end
  function o:hide() self._shown = false end
  function o:size(w, h) self._size = {w, h} end
  function o:extents() local w, n = 0, 0 for l in (self._text:gsub('\\cs%b()', ''):gsub('\\cr', '') .. '\n'):gmatch('(.-)\n') do n = n + 1; w = math.max(w, #l) end return w * 6, n * 14 end
  function o:hover(x, y) local w, h = self:extents() return self._shown and x >= self._pos[1] and x <= self._pos[1] + w and y >= self._pos[2] and y <= self._pos[2] + h end
  function o:color() end function o:alpha() end function o:destroy() self._dead = true end
  return o
end
package.preload.texts = function() return {new = function() return obj() end} end
package.preload.images = function() return {new = function() return obj() end} end
package.preload.config = function() return {load = function(d) d.save = function() SAVES = (SAVES or 0) + 1 end; SETTINGS = d; return d end} end
local spells = {}
for id, s in pairs({
  [378] = {"Army's Paeon", 195}, [379] = {"Army's Paeon II", 195}, [388] = {"Mage's Ballad III", 196}, [394] = {'Valor Minuet', 198}, [396] = {'Valor Minuet III', 198},
  [397] = {'Valor Minuet IV', 198}, [398] = {'Valor Minuet V', 198}, [400] = {'Blade Madrigal', 199}, [417] = {'Honor March', 214},
  [418] = {'Aria of Passion', 213}, [419] = {'Advancing March', 214}, [420] = {'Victory March', 214}, [450] = {'Lightning Carol II', 216}, [470] = {"Sentinel's Scherzo", 222},
  [463] = {'Foe Lullaby', 2}}) do spells[id] = {id = id, en = s[1], status = s[2], type = 'BardSong', duration = 120} end
package.preload.resources = function() return {spells = spells} end
-- Like Windower: a string method that doesn't exist is an error (string.unpack needs the pack library)
debug.setmetatable('', {__index = function(_, k) return string[k] or error(('"%s" is not defined for strings'):format(tostring(k)), 2) end})
function pack(n, v) local s = '' for _ = 1, n do s = s .. string.char(v % 256); v = math.floor(v / 256) end return s end

ME, ALLY, WHM, TRUST, ALLI, OUT, BRD2 = 101, 102, 103, 0x1000005, 201, 301, 202
MOBS = {}
local function mob(id, name) MOBS[id] = {id = id, name = name, status = 0, hpp = 100} return MOBS[id] end
mob(ME, 'Linktri'); mob(ALLY, 'Lacia'); mob(WHM, 'Ripapa'); mob(TRUST, 'Ulmia'); mob(ALLI, 'Tanky'); mob(OUT, 'Passerby'); mob(BRD2, 'Singsong')
PLAYER = {id = ME, name = 'Linktri', main_job = 'BRD', buffs = {}}
TARGET = nil
INFO = {logged_in = true, zone = 1}
local function pm(id) return {name = MOBS[id].name, mob = MOBS[id], zone = 1, hpp = 100} end
PARTY = {p0 = pm(ME), p1 = pm(ALLY), p2 = pm(WHM), p3 = pm(TRUST), a10 = pm(ALLI), a11 = pm(BRD2)}
windower = {addon_path = '/tmp/spoony_test/x/', packets = {last_incoming = function() end},
  ffxi = {get_player = function() return PLAYER end, get_info = function() return INFO end, get_party = function() return PARTY end,
    get_mob_by_target = function() return TARGET and MOBS[TARGET] end,
    get_mob_by_id = function(id) return MOBS[id] end},
  add_to_chat = function(_, s) CHAT[#CHAT + 1] = s end,
  get_windower_settings = function() return {ui_x_res = 1920, ui_y_res = 1080} end,
  register_event = function(...) local a = {...}; local f = table.remove(a); for _, n in ipairs(a) do EVENTS[n] = EVENTS[n] or {}; table.insert(EVENTS[n], f) end end}
function fire(n, ...) local r for _, f in ipairs(EVENTS[n] or {}) do r = f(...) or r end return r end
function wait(s) for _ = 1, s * 4 do CLOCK = CLOCK + 0.25; fire('prerender') end end
function server() return EPOCH + CLOCK - 1009810800 end

-- buffs = {{status, seconds left}, ...}
function mine(buffs)
  local ids, times = '', ''
  for i = 1, 32 do
    local b = buffs[i]
    ids = ids .. pack(2, b and b[1] or 255)
    times = times .. pack(4, b and math.floor((server() + b[2]) * 60) % 0x100000000 or 0)
  end
  fire('incoming chunk', 0x063, pack(4, 0) .. string.char(9, 0, 0xC4, 0) .. ids .. times)
end
-- lists = {[id] = {status, ...}}
function party(lists)
  local s, n = pack(4, 0), 0
  for id, l in pairs(lists) do
    n = n + 1
    local low, high = '', {0, 0, 0, 0, 0, 0, 0, 0}
    for i = 0, 31 do
      local b = l[i + 1] or 255
      low = low .. string.char(b % 256)
      high[math.floor(i / 4) + 1] = high[math.floor(i / 4) + 1] + math.floor(b / 256) * 4 ^ (i % 4)
    end
    s = s .. pack(4, id) .. pack(4, 0) .. string.char(unpack(high)) .. low
  end
  fire('incoming chunk', 0x076, s .. ('\0'):rep(48 * (5 - n)))
end
function sing(who, spell, targets)
  local t = {}
  for i, id in ipairs(targets) do t[i] = {id = id, actions = {{message = i == 1 and 230 or 266, param = spells[spell].status}}} end
  fire('action', {actor_id = who, category = 4, param = spell, targets = t})
end
function ability(who, id) fire('action', {actor_id = who, category = 6, param = id, targets = {{id = who, actions = {{message = 100, param = 0}}}}}) end
