--[[
    Spoony's settings window (LinkUI), opened by the Songs button. Changes apply right away.
      On/off: click it.  Numbers: - and +.  Choices: click for the next, right-click for the previous.
]]

local ui = require('linkui')

local P = {}
local W, PAD, GAP, ROW_H, TITLE_H, CTRL_W, HELP_H = 400, 8, 3, 20, 22, 150, 34
local LABEL_W = W - 2 * PAD - CTRL_W - 6
local C = ui.palette({on = {255, 52, 96, 64}, off = {255, 46, 50, 60}, section = {255, 24, 30, 42}})
local WHITE, DIM, GOLD, GREEN, RED = ui.WHITE, ui.DIM, ui.GOLD, ui.GREEN, ui.RED
local FONTS = {'Grammara', 'Arial', 'Consolas', 'Tahoma', 'Verdana', 'Trebuchet MS', 'Segoe UI'}

local LEGEND = {
    '4:51 exact    ~4:51 estimate    ? time not known',
    '4:51?  lost one of these, can\'t tell which',
    '--  missing: someone else in that party has it',
}
local LEGEND_H = #LEGEND * 17 + 8

local ROWS, win, o

local function height() return TITLE_H + 6 + #ROWS * (ROW_H + GAP) + LEGEND_H + GAP + HELP_H + PAD end

local function value(row)
    local v = row.get and row.get()
    if row.t == 'bool' then return v and GREEN .. 'ON' or DIM .. 'OFF' end
    if row.t == 'button' then return GOLD .. row.text end
    return WHITE .. ui.short(tostring(row.names and row.names[v] or v), 18) .. (row.suffix or '')
end

local function render()
    if not win:is_open() then return end
    for i, row in ipairs(ROWS) do
        local val = win:get('val' .. i)
        if val then
            win:set_text('val' .. i, value(row))
            local base = C.slot
            if row.t == 'bool' then base = row.get() and C.on or C.off elseif row.t ~= 'num' then base = C.button end
            win:set_color(val, row.t == 'num' and base or win:hover_color(val, base))
        end
        for _, part in ipairs({'minus', 'plus', 'lbl'}) do
            local w = win:get(part .. i)
            if w then win:set_color(w, win:hover_color(w, part == 'lbl' and C.entry or C.button)) end
        end
    end
    win:set_color(win:get('close'), win:hover_color(win:get('close')))
    local h = win.hovered and win:get(win.hovered)
    local row = h and h.data and ROWS[h.data]
    win:set_text('help', ui.wrap(row and WHITE .. row.help or DIM .. o.status(), ui.chars(W - 2 * PAD, 10), 2))
    win:apply_visibility()
end

local function index_of(list, v) for i, x in ipairs(list) do if x == v then return i end end end

local function step(row, dir)
    if row.t == 'bool' then row.set(not row.get())
    elseif row.t == 'button' then row.set()
    elseif row.t == 'num' then row.set(math.max(row.min, math.min(row.max, row.get() + dir * row.step)))
    else
        local i = index_of(row.opts, row.get()) or 1
        row.set(row.opts[(i - 1 + dir) % #row.opts + 1])
    end
    render()
end

local function build()
    win:clear()
    win:add('bg', 0, 0, W, height(), {color = C.window, label = false})
    win:add('title', 0, 0, W, TITLE_H, {color = C.bar, text = GOLD .. 'Spoony' .. DIM .. '   drag this bar to move'})
    win:add('close', W - 24, 2, 22, TITLE_H - 4, {text = 'X', center = true, on_click = function() P.close() end})
    local y = TITLE_H + 6
    for i, row in ipairs(ROWS) do
        local next_ = function() step(row, 1) end
        local prev = function() step(row, -1) end
        if row.t == 'header' then
            win:add('hdr' .. i, PAD, y, W - 2 * PAD, ROW_H, {color = C.section, text = GOLD .. row.label})
        else
            local x = PAD + LABEL_W + 6
            win:add('lbl' .. i, PAD, y, LABEL_W, ROW_H, {color = C.entry, text = row.label, data = i,
                on_click = row.t == 'bool' and next_ or function() end})
            if row.t == 'num' then
                win:add('minus' .. i, x, y, 26, ROW_H, {text = '-', center = true, data = i, on_click = prev})
                win:add('val' .. i, x + 29, y, CTRL_W - 58, ROW_H, {color = C.slot, data = i, on_click = function() end})
                win:add('plus' .. i, x + CTRL_W - 26, y, 26, ROW_H, {text = '+', center = true, data = i, on_click = next_})
            else
                win:add('val' .. i, x, y, CTRL_W, ROW_H, {data = i, on_click = next_, on_right = row.t == 'choice' and prev or nil})
            end
        end
        y = y + ROW_H + GAP
    end
    win:add('legend', PAD, y, W - 2 * PAD, LEGEND_H, {color = C.entry, text = DIM .. table.concat(LEGEND, '\n')})
    win:add('help', PAD, y + LEGEND_H + GAP, W - 2 * PAD, HELP_H, {color = C.help})
end

-- opts: settings() , save(), show(on), set_scope(s), restyle(), reset_pos(), button(), status()
function P.init(opts)
    o = opts
    local s = o.settings
    local function put(key, after) return function(v) s()[key] = v; o.save(); if after then after() end end end
    ROWS = {
        {t = 'header', label = 'Display'},
        {t = 'bool', label = 'Show songs on screen', get = function() return s().open end, set = o.show,
            help = 'On BRD: everyone below. On any other job: your own songs. It hides when there are none.'},
        {t = 'choice', label = 'On BRD, show', opts = {'party', 'alliance', 'all'},
            names = {party = 'Party', alliance = 'Alliance', all = 'All players'},
            get = function() return s().scope end, set = o.set_scope,
            help = 'Right-clicking the Songs button switches this too.'},
        {t = 'bool', label = 'Show trusts', get = function() return s().trusts end, set = put('trusts'),
            help = 'Trusts in the BRD view. Their songs are worked out from what happens nearby.'},
        {t = 'bool', label = 'Show my target on top', get = function() return s().target end, set = put('target'),
            help = 'On BRD: the player you target gets their own line, if the choice above covers them.'},
        {t = 'choice', label = 'Font', opts = FONTS, get = function() return s().hud.font end,
            set = function(v) s().hud.font = v; o.save(); o.restyle() end,
            help = 'Font of the display. Grammara is EnemyBar2\'s.'},
        {t = 'num', label = 'Text size', min = 6, max = 20, step = 1, get = function() return s().hud.size end,
            set = function(v) s().hud.size = v; o.save(); o.restyle() end, help = 'Text size of the display.'},
        {t = 'button', label = 'Display position', text = 'Reset', set = o.reset_pos,
            help = 'Drag the display by its text to move it. BRD and other jobs each keep their own spot. This resets the current one.'},
        {t = 'header', label = 'Estimates (~)'},
        {t = 'num', label = 'Unknown bard\'s songs last', min = 120, max = 900, step = 15, suffix = 's',
            get = function() return s().guess end, set = put('guess'),
            help = 'Used until one of that bard\'s songs has landed on you.'},
        {t = 'num', label = 'Songs per bard outside party', min = 2, max = 5, step = 1,
            get = function() return s().cap end, set = put('cap'),
            help = 'One more than this and the oldest is taken off. Clarion Call adds one.'},
        {t = 'header', label = 'Songs button'},
        {t = 'bool', label = 'Show the Songs button', get = function() return s().show_button end, set = put('show_button', o.button),
            help = 'Click it for this window, right-click to switch who shows on BRD. //spoony works without it.'},
    }
    win = ui.window{
        pos = function() return s().window end, save = o.save, width = W, height = height, title_h = TITLE_H,
        font = function() return 'Consolas', 10 end, render = render,
    }
end

function P.open() if not win:is_open() then build(); win:open(); render() end end
function P.close() win:close(); win:clear() end
function P.toggle() if win:is_open() then P.close() else P.open() end end
function P.is_open() return win:is_open() end
P.refresh = render
function P.mouse(...) return win:mouse(...) end
function P.window() return win end

return P
