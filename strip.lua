--[[
    The small window for everyone who isn't on BRD: your own songs, one per line, soonest to end first.
    It hides itself when you have none. A song you lose early stays up in red for a few seconds.
]]

local ui = require('linkui')
local panel = require('panel')

local S = {}
local TITLE_H, PAD, MIN_W = 20, 8, 150
local PEEK = 10                 -- seconds it stays up while empty after you open it, so you can place it

local o, win
local body, shown = '', nil
local w, h = MIN_W, 60
local on, peek = false, 0

function S.build(songs)
    local width = 0
    for _, e in ipairs(songs) do width = math.max(width, #e.name) end
    local lines = {}
    for _, e in ipairs(songs) do
        local text, color, name = nil, nil, ui.WHITE
        if e.lost then text, color, name = 'LOST', ui.RED, ui.RED else text, color = panel.cell(e) end
        lines[#lines + 1] = name .. e.name .. (' '):rep(width - #e.name + 2) .. color .. text
    end
    return #lines > 0 and table.concat(lines, '\n') or ui.DIM .. 'No songs'
end

local function render()
    if not win:is_open() then return end
    if shown ~= body then win:set_text('body', body) end
    local nw, nh = panel.measure(win, body, shown == body, MIN_W, TITLE_H, PAD)
    shown = body
    if nw ~= w or nh ~= h then
        w, h = nw, nh
        win:resize(win:get('bg'), w, h)
        win:resize(win:get('title'), w, TITLE_H)
        win:move(win:get('close'), w - 22, 1)
    end
    win:set_color(win:get('close'), win:hover_color(win:get('close')))
    win:apply_visibility()
end

function S.init(opts)
    o = opts
    win = ui.window{
        pos = function() return o.settings().mine end,
        save = function() o.save() end,
        width = function() return w end,
        height = function() return h end,
        title_h = TITLE_H,
        opacity = function() return o.settings().opacity end,
        font = function() return 'Consolas', o.settings().font_size end,
        render = render,
    }
end

local function up()
    shown = nil
    win:add('bg', 0, 0, w, h, {color = ui.C.window, label = false})
    win:add('title', 0, 0, w, TITLE_H, {color = ui.C.bar, text = ui.GOLD .. 'Songs', size = 10, text_dy = 2})
    win:add('close', w - 22, 1, 20, 18, {text = 'X', center = true, size = 10, on_click = function() o.on_close() end})
    win:add_text('body', PAD, TITLE_H + PAD, {text = ''})
    win:open()
end

local function away() win:close(); win:clear() end

-- on = you want it; whether it's up also depends on having songs
function S.open(now, placing) on = true; if placing then peek = now + PEEK end end
function S.close() on = false; if win:is_open() then away() end end
function S.is_on() return on end
function S.is_up() return win:is_open() end
function S.reload() if win:is_open() then away() end end

function S.draw(songs, now)
    if not on then return end
    local want = #songs > 0 or now < peek or win.drag ~= nil
    if not want then if win:is_open() then away() end return end
    body = S.build(songs)
    if not win:is_open() then up() end
    render()
end

function S.mouse(...) return win:mouse(...) end
function S.text() return win:is_open() and body or '' end
function S.window() return win end

return S
