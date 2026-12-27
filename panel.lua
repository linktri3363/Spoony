--[[
    Spoony's window (LinkUI). One table per party: players down the side, songs across the top,
    time left in the middle. Groups with a lot of different songs get one line per player instead.
]]

local ui = require('linkui')

local P = {}
local WHITE, DIM, GOLD, GREEN, RED, BLUE = ui.WHITE, ui.DIM, ui.GOLD, ui.GREEN, ui.RED, ui.BLUE
local ORANGE = '\\cs(255,175,90)'
local TITLE_H, PAD, MIN_W, MAX_COLS = 22, 8, 318, 8
local SCOPES = {{'party', 'Party', 50}, {'alliance', 'Alliance', 74}, {'all', 'All', 36}}

local LEGEND = table.concat({
    DIM .. '4:51   time left (exact)',
    DIM .. '~4:51  time left (estimate)',
    DIM .. '4:51?  lost one of these, can\'t tell which',
    DIM .. '?      time not known',
    RED .. '--' .. DIM .. '     missing: someone else in the party has it',
}, '\n')

local o, win                    -- options from Spoony.lua, the LinkUI window
local body, help, shown = '', false, nil
local w, h = MIN_W, 80

local function clock(s)
    s = math.max(0, math.floor(s + 0.5))
    return ('%d:%02d'):format(math.floor(s / 60), s % 60)
end

-- One song's time: text and color
function P.cell(e)
    if not e.left or (not e.exact and e.left <= 0) then return '?', DIM end
    local t = (e.exact and '' or '~') .. clock(e.left) .. (e.doubt and '?' or '')
    if e.doubt then return t, DIM end
    if e.left <= 30 then return t, RED end
    if e.left <= 60 then return t, ORANGE end
    return t, e.exact and GREEN or BLUE
end

local function fit(s, n) return s .. (' '):rep(n - #s) end

local function name_text(row)
    if row.ko then return RED end
    if row.target then return GOLD end
    if row.away then return DIM end
    return WHITE
end

-- group = {title, table = bool, rows = {{name, ko, away, songs = tracker view}}}
function P.group_lines(group)
    local out = {}
    if group.title then out[1] = GOLD .. group.title end
    local name_w = 6
    local cols, by_key = {}, {}
    for _, r in ipairs(group.rows) do
        name_w = math.max(name_w, #r.name)
        for _, e in ipairs(r.songs) do
            local c = by_key[e.key]
            if not c then
                c = {key = e.key, status = e.status, kind = e.kind, tier = e.tier, w = math.max(#e.kind, #e.tier, 5)}
                by_key[e.key] = c
                cols[#cols + 1] = c
            end
            c.w = math.max(c.w, #P.cell(e))
        end
    end
    name_w = name_w + 2
    if #cols == 0 then
        for _, r in ipairs(group.rows) do
            out[#out + 1] = name_text(r) .. fit(r.name, name_w) .. (r.ko and 'KO' or DIM .. (r.unseen and 'none seen' or 'no songs'))
        end
        return out
    end

    if group.table == false or #cols > MAX_COLS then
        for _, r in ipairs(group.rows) do
            local s = name_text(r) .. fit(r.name, name_w)
            if r.ko then s = s .. 'KO' elseif #r.songs == 0 then s = s .. DIM .. 'no songs' end
            for _, e in ipairs(r.songs) do
                local t, color = P.cell(e)
                s = s .. DIM .. e.kind .. (e.tier ~= '' and ' ' .. e.tier or '') .. ' ' .. color .. t .. '  '
            end
            out[#out + 1] = s
        end
        return out
    end

    table.sort(cols, function(a, b)
        if a.status ~= b.status then return a.status > b.status end
        return a.key > b.key
    end)
    local top, sub = DIM .. fit('', name_w), DIM .. fit('', name_w)
    for _, c in ipairs(cols) do top = top .. fit(c.kind, c.w + 2); sub = sub .. fit(c.tier, c.w + 2) end
    out[#out + 1], out[#out + 2] = top, sub
    for _, r in ipairs(group.rows) do
        local s = name_text(r) .. fit(r.name, name_w)
        if r.ko then
            s = s .. 'KO'
        elseif #r.songs == 0 and r.away then
            s = s .. DIM .. 'away'
        else
            for _, c in ipairs(cols) do
                local text, color = '--', RED
                local n = 0
                for _, e in ipairs(r.songs) do
                    if e.key == c.key then
                        n = n + 1
                        if n == 1 then text, color = P.cell(e) end
                    end
                end
                if n > 1 then text = 'x' .. n .. ' ' .. text end    -- songs we never saw being sung
                s = s .. color .. fit(text, c.w + 2)
            end
        end
        out[#out + 1] = s
    end
    return out
end

function P.build(groups)
    local lines = {}
    for i, g in ipairs(groups) do
        if i > 1 then lines[#lines + 1] = ' ' end
        for _, l in ipairs(P.group_lines(g)) do lines[#lines + 1] = l end
    end
    if #lines == 0 then lines[1] = DIM .. 'No songs' end
    return table.concat(lines, '\n')
end

--------------------------------------------------------------------------------------------------
-- Window size for a text; `drawn`: Windower has already drawn exactly this text, so its real size is known
function P.measure(win, body, drawn, min_w, title_h, pad)
    local _, size = win:font()
    local rows, longest = 0, 0
    for line in (body .. '\n'):gmatch('(.-)\n') do
        rows = rows + 1
        longest = math.max(longest, ui.visible_len(line))
    end
    local tw, th = longest * size * ui.CHAR_W, rows * size * 1.6
    local label = win:get('body') and win:get('body').label
    if label and label.extents then
        local rw, rh = label:extents()
        if rw and rw > 0 and rh and rh > 0 and drawn then tw, th = rw, rh end
    end
    return math.max(min_w, math.ceil(tw) + 2 * pad), title_h + math.ceil(th) + 2 * pad
end

local function render()
    if not win or not win:is_open() then return end
    if shown ~= body then win:set_text('body', body) end
    local nw, nh = P.measure(win, body, shown == body, MIN_W, TITLE_H, PAD)
    shown = body
    if nw ~= w or nh ~= h then
        w, h = nw, nh
        win:resize(win:get('bg'), w, h)
        win:resize(win:get('title'), w, TITLE_H)
        local x = w - 24
        win:move(win:get('close'), x, 2)
        win:move(win:get('help'), x - 24, 2)
    end
    for _, s in ipairs(SCOPES) do
        local b = win:get(s[1])
        local on = o.settings().scope == s[1]
        win:set_color(b, win:hover_color(b, on and ui.C.active or ui.C.button))
    end
    for _, id in ipairs({'close', 'help'}) do win:set_color(win:get(id), win:hover_color(win:get(id))) end
    win:apply_visibility()
end

local function build()
    win:clear()
    shown = nil
    win:add('bg', 0, 0, w, h, {color = ui.C.window, label = false})
    win:add('title', 0, 0, w, TITLE_H, {color = ui.C.bar, text = GOLD .. 'Songs', size = 10})
    local x = 64
    for _, s in ipairs(SCOPES) do
        win:add(s[1], x, 2, s[3], 18, {text = s[2], center = true, size = 10, on_click = function() o.on_scope(s[1]) end})
        x = x + s[3] + 4
    end
    win:add('help', w - 48, 2, 22, 18, {text = '?', center = true, size = 10, on_click = function() help = not help; o.redraw() end})
    win:add('close', w - 24, 2, 22, 18, {text = 'X', center = true, size = 10, on_click = function() o.on_close() end})
    win:add_text('body', PAD, TITLE_H + PAD, {text = ''})
end

function P.init(opts)
    o = opts
    win = ui.window{
        pos = function() return o.settings().pos end,
        save = function() o.save() end,
        width = function() return w end,
        height = function() return h end,
        title_h = TITLE_H,
        opacity = function() return o.settings().opacity end,
        font = function() return 'Consolas', o.settings().font_size end,
        render = render,
    }
end

function P.open() if not win:is_open() then build(); win:open(); o.redraw() end end
function P.close() win:close(); win:clear() end
function P.is_open() return win:is_open() end
function P.reload() if win:is_open() then P.close(); P.open() end end

function P.draw(groups)
    if not win:is_open() then return end
    body = P.build(groups)
    if help then body = body .. '\n \n' .. LEGEND end
    render()
end

function P.mouse(...) return win:mouse(...) end
function P.text() return body end
function P.window() return win end

return P
