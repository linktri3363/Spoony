--[[
    Spoony's song tracker: who has which songs, and for how long. No drawing here.

    What the game tells us, best first:
      0x063 (you)      every buff you have, each with its exact end time
      0x076 (party)    which buffs each party member has, but no times. Trusts aren't included.
      actions          who sang what, and who it landed on (anyone in range)
      messages         wear-offs, dispels and KOs (anyone in range)

    One cast has one duration for everybody it lands on. So every target of a cast shares the same
    `cast` table, and when you were hit too, your exact end time becomes theirs.

    All times are in seconds on the server's clock.
]]

local M = {}
M.__index = M

local BASE = 120            -- every party song lasts this long before gear
local SETTLE = 1            -- wait this long after news before comparing notes (packets arrive in any order)
local LIST_WAIT = 5         -- a buff list older than a song gets this long to be replaced by a newer one
local SAME_NEWS = 1.5       -- a list this close behind a song may still be from just before it
local JUST_SUNG = 8         -- a song that vanishes this soon after another was sung was overwritten by it
local SHOW_LOST = 10        -- how long a song you lost early is reported as lost
local KEEP_LOST = 15        -- remember removed songs this long, in case the list was only blank for a moment
local MAX_SHIFT = 180         -- the longest pause (loading screen) we'll believe
local LEARN_AGE = 1200        -- a bard's durations older than this say little about the gear they use now
local TRUST_CAP = 2
local PC_MAX_ID = 0x01000000

local TROUBADOUR, CLARION = 348, 499            -- buffs
local JA_BUFF = {[164] = TROUBADOUR, [332] = CLARION}
local JA_TIME = {[TROUBADOUR] = 60, [CLARION] = 180}

local function set(...) local t = {} for _, v in ipairs({...}) do t[v] = true end return t end

-- message ids (Windower res/action_messages.lua)
local GAIN = set(186, 194, 205, 230, 236, 237, 242, 243, 266, 267, 268, 269, 270, 271, 272, 277, 278, 279, 280)
local WEAR = set(64, 204, 206, 350, 531)
local LOSE = set(83, 123, 159, 321, 322, 341, 342, 343, 344, 378, 453, 647, 805, 806)
local KO   = set(6, 20, 97, 113, 406, 605, 646)

--------------------------------------------------------------------------------------------------
-- Songs: status id -> kind of song; spell id -> {id, status, kind, tier}
--------------------------------------------------------------------------------------------------
M.KIND = {[195] = 'Paeon', [196] = 'Ballad', [197] = 'Minne', [198] = 'Minuet', [199] = 'Madrigal', [200] = 'Prelude',
    [201] = 'Mambo', [202] = 'Aubade', [203] = 'Pastoral', [204] = 'Hum', [205] = 'Fantasia', [206] = 'Operetta',
    [207] = 'Capriccio', [208] = 'Serenade', [209] = 'Round', [210] = 'Gavotte', [211] = 'Fugue', [212] = 'Rhapsody',
    [213] = 'Aria', [214] = 'March', [215] = 'Etude', [216] = 'Carol', [218] = 'Hymnus', [219] = 'Mazurka',
    [220] = 'Sirvente', [221] = 'Dirge', [222] = 'Scherzo'}
local NUMBERED = set(195, 196, 197, 198)                        -- told apart by number: Minuet V
local NAMED = set(199, 200, 201, 206, 214, 215, 216, 219)       -- told apart by first word: Victory March

function M.load_songs(spells)
    local songs = {}
    for id, s in pairs(spells) do
        if type(s) == 'table' and s.type == 'BardSong' and M.KIND[s.status] then
            local en = s.en or s.english or s.name
            local roman = en:match(' ([IVX]+)$')
            local tier = ''
            if NUMBERED[s.status] then tier = roman or 'I'
            elseif NAMED[s.status] then
                tier = en:match('^(%a+)')
                if tier == 'Advancing' then tier = 'Advance' end
                if tier == 'Lightning' then tier = 'Ltng.' end
                if roman then tier = tier .. ' ' .. roman end
            end
            songs[id] = {id = id, status = s.status, name = en, kind = M.KIND[s.status], tier = tier}
        end
    end
    return songs
end

--------------------------------------------------------------------------------------------------
function M.new(spells, opts)
    return setmetatable({songs = M.load_songs(spells), opts = opts or {}, members = {}, casters = {}, me = nil}, M)
end

function M:reset() self.members, self.casters = {}, {} end

function M:member(id, name)
    local m = self.members[id]
    if not m then
        m = {id = id, entries = {}, lost = {}, gone = {}, keep = {}, hit = {}, buffs = {}}
        self.members[id] = m
    end
    if name then m.name = name end
    return m
end

function M:caster(id)
    local c = self.casters[id]
    if not c then c = {learned = {}, ja = {}}; self.casters[id] = c end
    return c
end

-- When an entry ends, and whether that's exact. nil = no idea.
function M.ends(e)
    if e.expires then return e.expires, not e.approx end
    if e.cast then return e.cast.expires, e.cast.exact end
    return nil, false
end

local function left(e, now) local x = M.ends(e); return x and x - now end

-- Soonest to end first; unknown times last; ties by age
local function by_time(list)
    table.sort(list, function(a, b)
        local x, y = M.ends(a) or math.huge, M.ends(b) or math.huge
        if x ~= y then return x < y end
        return a.n < b.n
    end)
    return list
end

local serial = 0
local function add(m, e)
    serial = serial + 1
    e.n = serial
    m.entries[#m.entries + 1] = e
end

-- Another song just landed and nobody dispelled this one
local function overwritten(m, e, now)
    if m.hit[e.status] and now - m.hit[e.status] <= JUST_SUNG then return false end
    for _, x in ipairs(m.entries) do
        if x ~= e and x.cast and now - x.gained <= JUST_SUNG then return true end
    end
    return false
end

local function drop(m, e, now)
    for i, x in ipairs(m.entries) do
        if x == e then
            table.remove(m.entries, i)
            if now then
                e.lost_at, e.doubt = now, nil
                m.lost[#m.lost + 1] = e
                local l = left(e, now)
                if (not l or l > 3) and not overwritten(m, e, now) then m.gone[#m.gone + 1] = {e = e, at = now} end
            end
            return
        end
    end
end

local function of_status(m, status)
    local t = {}
    for _, e in ipairs(m.entries) do if e.status == status then t[#t + 1] = e end end
    return t
end

local function news(m, now) m.settle = now + SETTLE end

--------------------------------------------------------------------------------------------------
-- How long will a cast last, when it didn't land on you?
--------------------------------------------------------------------------------------------------
function M:has_buff(id, buff, now)
    local m = self.members[id]
    if m and m.list then return m.buffs[buff] == true end
    local t = self:caster(id).ja[buff]
    return t ~= nil and now - t <= JA_TIME[buff]
end

function M:learn(cast, duration)
    local c = self:caster(cast.caster)
    -- stored as if without Troubadour, which doubles everything
    local d = cast.troubadour and duration / 2 or duration
    c.learned[cast.song.id] = {d = d, at = cast.t}
end

function M:estimate(caster, song, troubadour, now)
    local l = self:caster(caster).learned
    local d = l[song.id] and l[song.id].d
    if not d then
        -- a song of theirs we haven't timed: go by their longest recent one, since dummy songs are short on purpose
        for _, x in pairs(l) do
            if now - x.at <= LEARN_AGE and x.d > BASE * 1.1 then d = math.max(d or 0, x.d) end
        end
    end
    d = d or (caster >= PC_MAX_ID and BASE or self.opts.guess or 240)
    return troubadour and d * 2 or d
end

--------------------------------------------------------------------------------------------------
-- News from the game
--------------------------------------------------------------------------------------------------
-- wanted(id): true for everyone worth tracking (players, and the trusts in your group)
function M:action(act, now, wanted, name_of)
    if act.category == 6 then
        local buff = JA_BUFF[act.param]
        if buff then self:caster(act.actor_id).ja[buff] = now end
    end
    local song = act.category == 4 and self.songs[act.param]
    local cast
    for _, target in pairs(act.targets or {}) do
        for _, a in pairs(target.actions or {}) do
            local msg = a.message
            if song and GAIN[msg] and a.param == song.status then
                if wanted(target.id) then
                    if not cast then
                        local troubadour = self:has_buff(act.actor_id, TROUBADOUR, now)
                        cast = {song = song, caster = act.actor_id, t = now, troubadour = troubadour,
                            clarion = self:has_buff(act.actor_id, CLARION, now),
                            expires = now + self:estimate(act.actor_id, song, troubadour, now), exact = false}
                    end
                    self:gain(self:member(target.id, name_of(target.id)), cast, now)
                end
            else
                self:message(target.id, msg, a.param, now)
            end
            if a.has_add_effect and a.add_effect_message == 168 then self:message(target.id, 341, a.add_effect_param, now) end
        end
    end
end

function M:gain(m, cast, now)
    local replaced
    for _, e in ipairs(m.entries) do if e.song == cast.song then replaced = e end end
    if replaced then drop(m, replaced) end
    local st = cast.song.status
    add(m, {song = cast.song, status = st, cast = cast, gained = now})
    m.ko = false
    news(m, now)
    if m.list then return end      -- the game's own list sorts out what got overwritten

    if m.keep[st] then
        if not replaced then m.keep[st] = m.keep[st] + 1 end
        self:reduce(m, st, m.keep[st], now)
    end
    -- over that bard's song limit: the one with the least time left goes
    local mine, extra = {}, 0
    for _, e in ipairs(m.entries) do
        if e.cast and e.cast.caster == cast.caster then
            mine[#mine + 1] = e
            if e.cast.clarion then extra = 1 end
        end
    end
    local cap = cast.caster >= PC_MAX_ID and TRUST_CAP or (self.opts.cap or 4) + extra
    by_time(mine)
    local over = #mine - cap
    for _, e in ipairs(mine) do
        if over > 0 and e.cast ~= cast then drop(m, e); over = over - 1 end
    end
end

function M:message(id, msg, param, now)
    local m = self.members[id]
    if not m then return end
    if KO[msg] then return self:knocked_out(m, now) end
    if not (WEAR[msg] or LOSE[msg]) or not M.KIND[param] then return end
    if LOSE[msg] then m.hit[param] = now end
    if m.list then return end
    local list = by_time(of_status(m, param))
    if #list == 0 then return end
    local keep = (m.keep[param] or #list) - 1
    if WEAR[msg] and not m.keep[param] then drop(m, list[1])      -- wore off: the one with the least time left
    else self:reduce(m, param, keep, now) end
end

function M:knocked_out(m, now)
    for _, e in ipairs(m.entries) do m.gone[#m.gone + 1] = {e = e, at = now} end
    m.entries, m.lost, m.keep, m.ko = {}, {}, {}, true
    if m.list then m.list, m.list_at, m.buffs = {}, now, {} end    -- the old list is history
end

-- The game's buff list for you or a party member. buffs: list of {id, expires or nil}
function M:set_list(id, buffs, now)
    local m = self:member(id)
    m.list, m.list_at, m.buffs, m.timed = {}, now, {}, false
    for _, b in ipairs(buffs) do
        m.buffs[b.id] = true
        if M.KIND[b.id] then
            m.list[#m.list + 1] = b
            if b.expires then m.timed = true end
        end
    end
    if id == self.me then m.timed = m.timed or #m.list == 0 end
    news(m, now)
    return m
end

--------------------------------------------------------------------------------------------------
-- Comparing what we saw with what the game says
--------------------------------------------------------------------------------------------------
-- Only `keep` songs of this status are left. Work out which; if that's impossible, mark them doubtful.
function M:reduce(m, status, keep, now)
    local list = by_time(of_status(m, status))
    local n = #list
    local function cut(test)
        local rest = {}
        for _, e in ipairs(list) do
            if n > keep and test(e) then n = n - 1; drop(m, e, now) else rest[#rest + 1] = e end
        end
        list = rest
    end
    if keep <= 0 then cut(function() return true end) end
    -- its time was up anyway
    cut(function(e) local x, exact = M.ends(e); return x and x - now <= (exact and 3 or 30) end)
    -- the others are certain, so it was one of the doubtful ones
    local sure = 0
    for _, e in ipairs(list) do if not e.doubt then sure = sure + 1 end end
    if sure >= keep then cut(function(e) return e.doubt end) end
    -- a song was just sung: it replaced one we never saw being sung, or the one with the least time left
    local newest
    for _, e in ipairs(list) do if not newest or e.n > newest.n then newest = e end end
    local dispelled = m.hit[status] and now - m.hit[status] <= JUST_SUNG
    if newest and newest.gained and now - newest.gained <= JUST_SUNG and not dispelled then
        cut(function(e) return e ~= newest and not e.song end)
        cut(function(e) return e ~= newest end)
    end
    if n > keep then
        for _, e in ipairs(list) do e.doubt = true end
        m.keep[status] = keep
    else
        for _, e in ipairs(list) do e.doubt = nil end
        m.keep[status] = nil
    end
end

-- A song on the list that we don't know: one we dropped a moment ago, or one sung before we were watching
local function unknown(m, status, expires)
    for i = #m.lost, 1, -1 do
        local e = m.lost[i]
        local x, exact = M.ends(e)
        if e.status == status and (not expires or not exact or math.abs(x - expires) < 1) then
            table.remove(m.lost, i)
            if expires then e.expires, e.approx = expires, nil end
            m.entries[#m.entries + 1] = e
            return
        end
    end
    add(m, {status = status, expires = expires})
end

function M:reconcile(m, now)
    local again = false
    local want = {}
    for _, b in ipairs(m.list) do want[b.id] = want[b.id] or {}; table.insert(want[b.id], b) end
    for _, e in ipairs(m.entries) do want[e.status] = want[e.status] or {} end

    if m.timed then self:follow_shift(m, now) end
    for status, real in pairs(want) do
        local list = of_status(m, status)
        -- a song newer than the list: give the next list a moment to arrive
        local waiting = false
        for _, e in ipairs(list) do
            if e.gained and e.gained > m.list_at + 0.01 and now - e.gained <= LIST_WAIT then waiting = true end
        end
        if m.timed then
            again = self:match_times(m, status, list, real, now) or again
        elseif #list < #real then
            for _ = 1, #real - #list do unknown(m, status) end
            for _, e in ipairs(of_status(m, status)) do e.doubt = nil end
            m.keep[status] = nil
        elseif waiting and #list > #real then
            again = true
        else
            self:reduce(m, status, #real, now)
        end
    end
    m.settle = again and now + 0.5 or nil
end

-- Buff timers stand still during loading screens (each floor in Odyssey, for one), which moves all your
-- end times by the same amount. Find the move that makes the most songs fit, and move our times along.
function M:follow_shift(m, now)
    local known, new = {}, {}
    for _, e in ipairs(m.entries) do
        local x, exact = M.ends(e)
        if exact then known[#known + 1] = {e = e, x = x}
        elseif e.cast and now - e.gained <= JUST_SUNG then new[#new + 1] = e end
    end
    local function fits(shift)
        local used, n, newest = {}, 0, nil
        for _, k in ipairs(known) do
            for i, b in ipairs(m.list) do
                if not used[i] and b.id == k.e.status and math.abs(b.expires - k.x - shift) < 0.5 then
                    used[i] = true
                    n = n + 1
                    if k.e.gained then newest = math.max(newest or 0, k.e.gained) end
                    break
                end
            end
        end
        -- a song just sung accounts for a new time too; without this, singing over one of several evenly
        -- spaced songs would look like a pause
        for _, e in ipairs(new) do
            for i, b in ipairs(m.list) do
                if not used[i] and b.id == e.status and b.expires - e.gained >= BASE * 0.9 then used[i] = true; n = n + 1; break end
            end
        end
        return n, newest
    end
    local best, best_n, newest = 0, fits(0)
    for _, k in ipairs(known) do
        for _, b in ipairs(m.list) do
            local shift = b.expires - k.x
            if b.id == k.e.status and math.abs(shift) <= MAX_SHIFT then
                local n, last = fits(shift)
                if n > best_n or (n == best_n and n > 0 and math.abs(shift) < math.abs(best)) then
                    best, best_n, newest = shift, n, last
                end
            end
        end
    end
    if best == 0 then return end
    for _, k in ipairs(known) do k.e.expires = k.x + best end
    -- your party went through the same loading screen, give or take a few seconds
    for _, other in pairs(self.members) do
        if other ~= m and other.list and not other.away then
            for _, e in ipairs(other.entries) do
                local x, exact = M.ends(e)
                if x and e.gained and newest and e.gained <= newest + 1 then
                    e.expires = x + best
                    e.approx = not exact or math.abs(best) > 2 or nil
                end
            end
        end
    end
end

-- You: every song's end time is known, so each one can be told apart
function M:match_times(m, status, list, real, now)
    local times = {}
    for _, b in ipairs(real) do times[#times + 1] = b.expires end
    table.sort(times)
    local open = {}
    -- already matched ones first
    for _, e in ipairs(list) do
        local x, exact = M.ends(e)
        local best
        if exact then
            for i, t in ipairs(times) do
                if math.abs(t - x) < 1 and (not best or math.abs(t - x) < math.abs(times[best] - x)) then best = i end
            end
        end
        if best then table.remove(times, best) else open[#open + 1] = e end
    end
    -- newly sung ones: the newest has the most time left
    table.sort(open, function(a, b) return a.n > b.n end)
    local again = false
    for _, e in ipairs(open) do
        local fresh = e.cast and now - e.gained <= JUST_SUNG
        local t = times[#times]
        local _, exact = M.ends(e)
        -- under the base duration can't be this cast: it's the old timer, and a newer list is on its way
        local fits = t and e.cast and t - e.gained >= BASE * 0.9
        if t and not (exact and not fresh) and (fits or not fresh) then
            table.remove(times)
            if fits and fresh then
                e.cast.expires, e.cast.exact = t, true
                self:learn(e.cast, t - e.cast.t)
            else
                e.expires, e.approx = t, nil
            end
        elseif fresh and m.list_at < e.gained + SAME_NEWS and now - e.gained <= LIST_WAIT then
            again = true
        else
            drop(m, e, now)
        end
    end
    if not again then for _, t in ipairs(times) do unknown(m, status, t) end end
    return again
end

-- Call a few times a second
function M:tick(now)
    for id, m in pairs(self.members) do
        for i = #m.lost, 1, -1 do if now - m.lost[i].lost_at > KEEP_LOST then table.remove(m.lost, i) end end
        for i = #m.gone, 1, -1 do if now - m.gone[i].at > SHOW_LOST then table.remove(m.gone, i) end end
        if m.list then
            if m.settle and now >= m.settle then self:reconcile(m, now) end
        else
            for i = #m.entries, 1, -1 do
                local e = m.entries[i]
                local x, exact = M.ends(e)
                -- a guessed time running out proves nothing, so those stay a while longer (shown as "?")
                local grace = exact and 3 or math.max(60, (x and e.gained) and (x - e.gained) / 2 or 60)
                if (x and now - x > grace) or (not x and now - (e.gained or now) > 1200) then table.remove(m.entries, i) end
            end
            for status, keep in pairs(m.keep) do
                local list = of_status(m, status)
                if #list <= keep then
                    for _, e in ipairs(list) do e.doubt = nil end
                    m.keep[status] = nil
                end
            end
            if #m.entries == 0 and id ~= self.me then self.members[id] = nil end
        end
    end
end

-- They left your party: the game no longer reports on them
function M:unlist(m) m.list, m.settle, m.buffs = nil, nil, {} end

-- For drawing: {song or nil, kind, tier, left, exact, doubt}, in a steady order
function M:view(id, now)
    local out = {}
    local m = self.members[id]
    for _, e in ipairs(m and m.entries or {}) do
        local x, exact = M.ends(e)
        out[#out + 1] = {song = e.song, status = e.status, kind = M.KIND[e.status], tier = e.song and e.song.tier or '?',
            key = e.song and e.song.id or e.status, left = x and x - now, exact = exact or false, doubt = e.doubt or false}
    end
    table.sort(out, function(a, b)
        if a.status ~= b.status then return a.status > b.status end
        if a.key ~= b.key then return a.key > b.key end
        return (a.left or 0) > (b.left or 0)
    end)
    return out
end

-- Your own songs: the ones you just lost first, then soonest to end first
function M:mine(now)
    local out, have = {}, {}
    local m = self.members[self.me]
    if not m then return out end
    for _, e in ipairs(m.entries) do
        have[e] = true
        if e.song then have[e.song] = true end
        local x, exact = M.ends(e)
        out[#out + 1] = {name = e.song and e.song.name or M.KIND[e.status], left = x and x - now, exact = exact or false,
            doubt = e.doubt or false, n = e.n}
    end
    table.sort(out, function(a, b)
        local x, y = a.left or math.huge, b.left or math.huge
        if x ~= y then return x < y end
        return a.n < b.n
    end)
    local k = 0
    for _, g in ipairs(m.gone) do
        if not have[g.e] and not (g.e.song and have[g.e.song]) then
            k = k + 1
            table.insert(out, k, {name = g.e.song and g.e.song.name or M.KIND[g.e.status], lost = true})
        end
    end
    return out
end

return M
