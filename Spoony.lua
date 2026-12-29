_addon.name = 'Spoony'
_addon.author = 'Linktri @ Asura'
_addon.version = '1.2.1'
_addon.commands = {'spoony', 'songs'}

-- Who has which bard songs, and for how long. Only reads what the game already sends; it never
-- sends anything to the server.

local config = require('config')
local res = require('resources')
local ui = require('linkui')
local tracker = require('tracker')
local view = require('view')
local hud = require('hud')             -- the display, in EnemyBar2's look
local window = require('config_ui')    -- the settings window (LinkUI)

local settings = config.load({
    pos = {x = 400, y = 300},           -- the display on BRD
    mine = {x = 400, y = 300},          -- the display on any other job
    window = {x = 500, y = 250},        -- the settings window
    hud = {font = 'Grammara', size = 9},
    show_button = true,
    target = true,                      -- your target on its own line (BRD)
    button = {x = -9999, y = -9999},    -- -9999 = end of your button row
    open = true,
    scope = 'party',                    -- party, alliance, all
    trusts = true,
    guess = 240,                        -- seconds: a song from a bard whose songs never landed on you
    cap = 4,                            -- songs per bard on alliance members / outsiders (+1 with Clarion Call)
})

local T = tracker.new(res.spells, settings)
local SCOPES = {party = 'Party', alliance = 'Alliance', all = 'All players'}
local NEXT = {party = 'alliance', alliance = 'all', all = 'party'}
local PC_MAX_ID = 0x01000000
local VANA_EPOCH = 1009810800           -- 2002-01-01 in Japan: the server counts from here
local WRAP = 0x100000000 / 60           -- buff timers count 60ths of a second and wrap every 2.27 years

local function say(text) windower.add_to_chat(207, 'Spoony: ' .. text) end
local function save() settings:save() end

--------------------------------------------------------------------------------------------------
-- Time: your PC's clock (with fractions). Packet 0x037's "Timestamp" is no use: it's the homepoint
-- countdown, 66 minutes ahead of the real time while you're alive.
--------------------------------------------------------------------------------------------------
local start = os.time() - os.clock()
local function now() return start + os.clock() end

--------------------------------------------------------------------------------------------------
-- Who's who
--------------------------------------------------------------------------------------------------
local ids = {}              -- player name -> id, for people too far away to see
local roster = {}           -- id -> true: you, your party, your alliance and their trusts
local bard = false          -- on BRD main right now
local parties = {}          -- {{id, name, trust, ko, away}, ...} x3
local down = {}             -- id -> when their HP was first seen at 0

local function is_dead(mob) return mob.status == 2 or mob.status == 3 end

local function update_roster(t)
    local info, me = windower.ffxi.get_info(), windower.ffxi.get_player()
    if not info or not info.logged_in or not me then return false end
    T.me = me.id
    bard = me.main_job == 'BRD'
    ids[me.name] = me.id
    local party = windower.ffxi.get_party() or {}
    local mine, complete = {}, true
    roster, parties = {[me.id] = true}, {{}, {}, {}}
    for p, prefix in ipairs({'p', 'a1', 'a2'}) do
        for i = 0, 5 do
            local pm = party[prefix .. i]
            if type(pm) == 'table' and pm.name then
                local mob = pm.mob
                if mob and mob.id then ids[pm.name] = mob.id end
                local id = ids[pm.name]
                local here = not pm.zone or pm.zone == info.zone
                local row = {id = id, name = pm.name, trust = id ~= nil and id >= PC_MAX_ID, away = not here or not id}
                if p == 1 and not id then complete = false end
                if id then
                    roster[id] = true
                    if p == 1 then mine[id] = true end
                    -- out of sight, 0 HP has to last a few seconds: it also reads 0 for a moment while zoning
                    if mob then
                        down[id] = nil
                        row.ko = is_dead(mob)
                    elseif here and pm.hpp == 0 then
                        down[id] = down[id] or t
                        row.ko = t - down[id] > 3
                    else
                        down[id] = nil
                    end
                    local m = T.members[id]
                    if m then m.away = row.away end
                    if m and row.ko and not m.ko then T:knocked_out(m, t) end
                    if m and not row.ko then m.ko = false end
                end
                table.insert(parties[p], row)
            end
        end
    end
    for id, m in pairs(T.members) do
        if complete and m.list and not mine[id] and id ~= me.id then T:unlist(m) end
        if id >= PC_MAX_ID and not roster[id] then T.members[id] = nil end
    end
    return true
end

-- Other players, and your group's trusts
local function wanted(id) return id > 0 and (id < PC_MAX_ID or roster[id] == true) end
local function name_of(id) local m = windower.ffxi.get_mob_by_id(id); return m and m.name end

--------------------------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------------------------
local function groups(t)
    local out = {}
    local scope = settings.scope
    local titles = scope ~= 'party'
    local target = windower.ffxi.get_mob_by_target('t')
    local target_id = target and target.id
    local picked                        -- the player you're targeting, if the toggle covers them
    for p = 1, scope == 'party' and 1 or 3 do
        local g = {title = not titles and 'Songs' or p == 1 and 'Your party' or 'Party ' .. p, rows = {}}
        local any = false
        for _, r in ipairs(parties[p]) do
            if settings.trusts or not r.trust then
                r.songs = r.id and T:view(r.id, t) or {}
                any = any or #r.songs > 0
                g.rows[#g.rows + 1] = r
                if r.id and r.id == target_id then r.target, picked = true, r end
            end
        end
        if any then out[#out + 1] = g end
    end
    if scope == 'all' then
        local g = {title = 'Others', table = false, rows = {}}
        for id, m in pairs(T.members) do
            if not roster[id] and #m.entries > 0 then
                local r = {name = m.name or '?', songs = T:view(id, t)}
                g.rows[#g.rows + 1] = r
                if id == target_id then r.target, picked = true, r end
            end
        end
        table.sort(g.rows, function(a, b) return a.name < b.name end)
        if #g.rows > 0 then out[#out + 1] = g end
        if target and not picked and target_id > 0 and target_id < PC_MAX_ID and not roster[target_id] then
            picked = {name = target.name or '?', songs = {}, target = true, ko = is_dead(target), unseen = true}
        end
    end
    if picked and settings.target and (#out > 0 or #picked.songs > 0) then
        table.insert(out, 1, {title = 'Target', table = false, rows = {picked}})
    end
    return out
end

-- Shown while the settings window is open and there's nothing real to show, so you can place the display
local function sample()
    local function s(kind, tier, status, key, left) return {kind = kind, tier = tier, status = status, key = key, left = left, exact = true} end
    if not bard then
        return view.mine{{name = 'Valor Minuet V', lost = true}, {name = 'Honor March', left = 42, exact = true}, {name = 'Blade Madrigal', left = 291, exact = true}}
    end
    local a, b, c = s('March', 'Honor', 214, 417, 291), s('Minuet', 'V', 198, 398, 294), s('Madrigal', 'Blade', 199, 400, 42)
    return view.groups{{title = 'Songs (sample)', rows = {{name = 'Linktri', songs = {a, b, c}}, {name = 'Tarutaru', songs = {a, c}}, {name = 'Galka', songs = {}, ko = true}}}}
end

local ready = false             -- logged in, and not in a cutscene

local function redraw()
    if not ready or not settings.open then return hud.hide() end
    local t = now()
    local blocks = bard and view.groups(groups(t)) or not bard and view.mine(T:mine(t))
    if #blocks == 0 and window.is_open() then blocks = sample() end
    hud.draw(blocks)
end

local function show(on)
    settings.open = on
    save()
    redraw()
end

local function set_scope(scope)
    settings.scope = scope
    save()
    redraw()
    window.refresh()
end

local function next_scope()
    set_scope(NEXT[settings.scope])
    say('Showing: ' .. SCOPES[settings.scope] .. (bard and '' or '. That\'s for BRD; on other jobs you see your own songs.'))
end

hud.init{
    font = function() return settings.hud.font, settings.hud.size end,
    pos = function() return bard and settings.pos or settings.mine end,
    save = save,
}

local button = ui.launcher{
    name = 'Spoony', label = 'Songs', default_x = 710,
    pos = function() return settings.button end,
    set_pos = function(p) settings.button = p end,
    enabled = function() return settings.show_button end,
    on_click = function() window.toggle(); redraw() end,
    on_right = next_scope,
    save = save,
}

window.init{
    settings = function() return settings end, save = save, show = show, set_scope = set_scope,
    restyle = function() hud.reset(); redraw() end,
    reset_pos = function() local p = bard and settings.pos or settings.mine; p.x, p.y = 400, 300; save(); redraw() end,
    button = function() button:refresh() end,
    status = function()
        return bard and 'You\'re on BRD: showing ' .. SCOPES[settings.scope] .. '. Drag the display by its text.'
            or 'You\'re not on BRD: showing your own songs. Drag the display by its text.'
    end,
}

--------------------------------------------------------------------------------------------------
-- What the game sends
--------------------------------------------------------------------------------------------------
-- Little-endian numbers out of a packet
local function u16(data, at)
    local a, b = data:byte(at, at + 1)
    return a + b * 0x100
end
local function u32(data, at)
    local a, b, c, d = data:byte(at, at + 3)
    return a + b * 0x100 + c * 0x10000 + d * 0x1000000
end

local last_timers               -- for //spoony debug
local blank_next = false        -- the first buff list after zoning is empty

local function my_buffs(data)
    if #data < 0xC8 or data:byte(5) ~= 9 then return false end
    if blank_next then
        blank_next = false
        if not data:sub(0x49, 0xC8):find('[^%z]') then return true end
    end
    local me = windower.ffxi.get_player()
    if not me then return false end
    T.me = me.id
    local t, list = now(), {}
    for i = 1, 32 do
        local id = u16(data, i * 2 + 7)
        if id ~= 0 and id ~= 255 then
            local ends = u32(data, i * 4 + 0x45) / 60 + VANA_EPOCH
            list[#list + 1] = {id = id, expires = t + (ends - t + WRAP / 2) % WRAP - WRAP / 2}
        end
    end
    T:set_list(me.id, list, t)
    last_timers = {at = t, list = list}
    return true
end

local function party_buffs(data)
    if #data < 5 * 48 + 4 then return end
    local info = windower.ffxi.get_info()
    local t = now()
    for k = 0, 4 do
        local at = k * 48 + 5
        local id = u32(data, at)
        if id ~= 0 then
            local list = {}
            for i = 0, 31 do
                local high = math.floor(data:byte(at + 8 + math.floor(i / 4)) / 4 ^ (i % 4)) % 4
                local buff = data:byte(at + 16 + i) + 256 * high
                if buff ~= 255 and buff ~= 0 then list[#list + 1] = {id = buff} end
            end
            -- someone in another zone can show up with no buffs at all; they still have their songs
            local away = false
            for _, r in ipairs(parties[1] or {}) do if r.id == id then away = r.away end end
            if #list > 0 or not away then T:set_list(id, list, t) end
        end
    end
end

windower.register_event('incoming chunk', function(id, data)
    if id == 0x063 then
        my_buffs(data)
    elseif id == 0x076 then
        party_buffs(data)
    elseif id == 0x0DD and #data > 0x29 then
        local name = data:sub(0x29):match('^%a+')
        if name and #name >= 3 then ids[name] = u32(data, 5) end
    elseif id == 0x00A then
        blank_next = true
    end
end)

windower.register_event('action', function(act) T:action(act, now(), wanted, name_of) end)

windower.register_event('action message', function(_, target, _, _, message, param)
    T:message(target, message, param, now())
end)

windower.register_event('zone change', function()
    for id in pairs(T.members) do
        if id >= PC_MAX_ID or not roster[id] then T.members[id] = nil end
    end
end)

local next_tick = 0
windower.register_event('prerender', function()
    local c = os.clock()
    if c < next_tick then return end
    next_tick = c + 0.25
    local t = now()
    local was = bard
    local ok = update_roster(t)
    local me = windower.ffxi.get_player()
    ready = ok and me ~= nil and me.status ~= 4
    if ok then T:tick(t) end
    redraw()
    if was ~= bard then window.refresh() end
end)

windower.register_event('mouse', function(kind, x, y, delta, blocked)
    if blocked then return end
    if button:mouse(kind, x, y, delta) then return true end
    if window.mouse(kind, x, y, delta) then return true end
    if hud.mouse(kind, x, y) then return true end
end)

local function begin()
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in then return end
    if not SCOPES[settings.scope] then settings.scope = 'party' end
    button:refresh()
    update_roster(now())
end

windower.register_event('login', begin)

windower.register_event('load', function()
    begin()
    local me = windower.ffxi.get_player()
    if not me then return end
    -- pick up what's already running
    local data = windower.packets.last_incoming(0x076)
    if data then party_buffs(data) end
    data = windower.packets.last_incoming(0x063)
    if not (data and my_buffs(data)) then
        local list = {}
        for _, b in pairs(me.buffs or {}) do list[#list + 1] = {id = b} end
        T:set_list(me.id, list, now())
    end
end)

windower.register_event('logout', function()
    T:reset()
    roster, parties, ids, down = {}, {}, {}, {}
    ready = false
    hud.hide()
    window.close()
end)

--------------------------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------------------------
local HELP = {
    'Commands (//spoony or //songs):',
    '  //spoony - Settings (same as the Songs button)',
    '  show | hide - The display; drag it by its text',
    '  party | alliance | all - On BRD: who to show; next - switch to the next one',
    '  trusts - Show or hide trusts',
    '  size <6-20> - Text size;  font <name> - Font (Grammara is EnemyBar2\'s)',
    '  guess <seconds> - Assumed duration for a bard whose songs never landed on you (now %d)',
    '  cap <2-5> - Song limit per bard outside your party (now %d)',
    '  clear - Forget everything outside your party;  button - Bring the Songs button back to your row',
    '  debug - Print the raw song timers, for bug reports',
}

local function number(key, value, low, high, label)
    value = tonumber(value)
    if not value then say(label .. ' is ' .. settings[key] .. '.'); return end
    settings[key] = math.max(low, math.min(high, math.floor(value)))
    save()
    say(label .. ': ' .. settings[key])
end

windower.register_event('addon command', function(command, value, ...)
    command = (command or 'config'):lower()
    if command == 'config' then window.toggle(); redraw()
    elseif command == 'show' then show(true)
    elseif command == 'hide' then show(false)
    elseif command == 'next' then next_scope()
    elseif SCOPES[command] then
        set_scope(command)
        say('On BRD, showing: ' .. SCOPES[command])
    elseif command == 'trusts' then
        settings.trusts = not settings.trusts
        save(); redraw()
        say('Trusts ' .. (settings.trusts and 'shown.' or 'hidden.'))
    elseif command == 'size' then
        if tonumber(value) then settings.hud.size = math.max(6, math.min(20, math.floor(tonumber(value)))); save(); hud.reset(); redraw() end
        say('Text size: ' .. settings.hud.size)
    elseif command == 'font' then
        if value then settings.hud.font = table.concat({value, ...}, ' '); save(); hud.reset(); redraw() end
        say('Font: ' .. settings.hud.font)
    elseif command == 'guess' then number('guess', value, 120, 900, 'Assumed duration')
    elseif command == 'cap' then number('cap', value, 2, 5, 'Song limit')
    elseif command == 'clear' then
        for id, m in pairs(T.members) do if not m.list then T.members[id] = nil end end
        say('Cleared.')
    elseif command == 'button' then
        settings.show_button = true
        button:refresh()
        button:reset()
        say(('The Songs button is at the end of your button row (%d, %d). Drag it anywhere.'):format(settings.button.x, settings.button.y))
    elseif command == 'debug' then
        local t = now()
        say(('v%s  %s  PC clock %s'):format(_addon.version, bard and 'BRD' or 'not BRD', os.date('%Y-%m-%d %H:%M:%S')))
        if not last_timers then say('No buff timers received yet.') return end
        say(('Buff timers received %ds ago:'):format(math.floor(t - last_timers.at)))
        for _, b in ipairs(last_timers.list) do
            if tracker.KIND[b.id] then say(('  %s: %ds left'):format(tracker.KIND[b.id], math.floor(b.expires - t + 0.5))) end
        end
    else
        for _, line in ipairs(HELP) do windower.add_to_chat(207, (line:gsub('%%d', function() return line:find('guess') and settings.guess or settings.cap end))) end
    end
    window.refresh()
end)
