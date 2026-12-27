--[[
    The on-screen display, in EnemyBar2's look: bold outlined text, no box. Draws the blocks from
    view.lua as columns of text and lets you drag the whole thing by any of its text.
]]

local texts = require('texts')

local H = {}
local STROKE = {width = 2, alpha = 180, red = 50, green = 50, blue = 50}
local GAP, BLOCK_GAP = 12, 8                -- pixels between columns, and between blocks

local o                                     -- options: font() -> name, size;  pos() -> {x, y};  save()
local pool = {}                             -- {t = text object, str, key, lines, shown}
local wide, line_h = {}, nil                -- measured column widths and line height
local layout = {}                           -- {{item, x, y}, ...} relative to pos
local drag

local function make()
    local font, size = o.font()
    return {t = texts.new('', {
        pos = {x = 0, y = 0},
        text = {font = font, size = size, red = 255, green = 255, blue = 255, stroke = STROKE},
        flags = {bold = true, draggable = false, italic = false},
        bg = {visible = false},
    }), str = '', shown = false}
end

local function plain_len(s) return #(s:gsub('\\cs%b()', ''):gsub('\\cr', '')) end

-- Windower knows a text's real size once it has been on screen, so sizes come from the last draw
local function measure()
    for _, i in ipairs(pool) do
        if i.shown and i.lines then
            local w, h = i.t:extents()
            if w and w > 0 and h and h > 0 then
                line_h = h / i.lines
                -- names change rarely: use their real width. Times change every second: keep the widest,
                -- or the columns would wobble.
                wide[i.key] = i.names and w or math.max(wide[i.key] or 0, w)
            end
        end
    end
end

local function place()
    local p = o.pos()
    for _, l in ipairs(layout) do l.item.t:pos(p.x + l.x, p.y + l.y) end
end

function H.draw(blocks)
    measure()
    local _, size = o.font()
    local n, y = 0, 0
    layout = {}
    for b, block in ipairs(blocks) do
        local x, rows = 0, 0
        for _, col in ipairs(block) do
            n = n + 1
            local item = pool[n] or make()
            pool[n] = item
            local str = table.concat(col.lines, '\n')
            local key = b .. col.key
            if item.str ~= str then item.t:text(str); item.str = str end
            item.key, item.lines, item.names = key, #col.lines, col.key == 'names'
            layout[n] = {item = item, x = x, y = y}
            local w = wide[key]
            if not w then
                w = 0
                for _, line in ipairs(col.lines) do w = math.max(w, plain_len(line)) end
                w = w * size * 0.8
            end
            x = x + math.ceil(w) + GAP
            rows = math.max(rows, #col.lines)
        end
        y = y + math.ceil(rows * (line_h or size * 1.6)) + BLOCK_GAP
    end
    place()
    for i, item in ipairs(pool) do
        local show = i <= n
        if show ~= item.shown then
            if show then item.t:show() else item.t:hide() end
            item.shown = show
        end
    end
end

function H.hide() if #layout > 0 then H.draw({}) end end
function H.is_up() return #layout > 0 end

-- After the font or size changed
function H.reset()
    for _, i in ipairs(pool) do i.t:destroy() end
    pool, layout, wide, line_h, drag = {}, {}, {}, nil, nil
end

function H.mouse(kind, x, y)
    if kind == 1 then
        for _, l in ipairs(layout) do
            if l.item.t:hover(x, y) then
                local p = o.pos()
                drag = {dx = x - p.x, dy = y - p.y}
                return true
            end
        end
    elseif kind == 0 and drag then
        local p = o.pos()
        p.x, p.y = x - drag.dx, y - drag.dy
        place()
        return true
    elseif kind == 2 and drag then
        drag = nil
        o.save()
        return true
    end
    return false
end

function H.init(opts) o = opts end
function H.layout() return layout end      -- for tests

return H
