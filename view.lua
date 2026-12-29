--[[
    Turns songs into what the HUD draws: a list of blocks, one under the other. Each block is a row of
    columns, each column a list of lines. (Columns are separate texts because EnemyBar2's font isn't
    fixed-width, so padding with spaces wouldn't line anything up.)
]]

local V = {}

-- EnemyBar2's colors
local LABEL, VALUE, DIM = '\\cs(200,220,255)', '\\cs(255,255,255)', '\\cs(150,160,180)'
local GOLD, BLUE, ORANGE, RED = '\\cs(255,215,120)', '\\cs(140,220,255)', '\\cs(255,165,0)', '\\cs(255,90,90)'
local END = '\\cr'
local MAX_COLS = 10

local function clock(s)
    s = math.max(0, math.floor(s + 0.5))
    return ('%d:%02d'):format(math.floor(s / 60), s % 60)
end

-- One song's time, colored
function V.cell(e)
    if e.lost then return RED .. 'LOST' .. END end
    if not e.left or (not e.exact and e.left <= 0) then return DIM .. '?' .. END end
    local color = e.doubt and DIM or e.left <= 30 and RED or e.left <= 60 and ORANGE or e.exact and VALUE or BLUE
    return color .. (e.exact and '' or '~') .. clock(e.left) .. (e.doubt and '?' or '') .. END
end

local function player(r)
    return (r.ko and RED or r.target and GOLD or r.away and DIM or LABEL) .. r.name .. END
end

local function none(r)
    if r.ko then return RED .. 'KO' .. END end
    return DIM .. (r.away and 'away' or r.unseen and 'none seen' or 'no songs') .. END
end

-- One line per player: name, then their songs
local function list_block(g)
    local names, songs = {GOLD .. g.title .. END}, {' '}
    for _, r in ipairs(g.rows) do
        local parts = {}
        for _, e in ipairs(r.songs) do
            parts[#parts + 1] = DIM .. e.kind .. (e.tier ~= '' and ' ' .. e.tier or '') .. END .. ' ' .. V.cell(e)
        end
        names[#names + 1] = player(r)
        songs[#songs + 1] = (#parts == 0 or r.ko) and none(r) or table.concat(parts, '   ')
    end
    return {{key = 'names', lines = names}, {key = 'list', lines = songs}}
end

-- group = {title, table = bool, rows = {{name, ko, away, target, unseen, songs = tracker view}}}
function V.block(g)
    local cols, by_key = {}, {}
    for _, r in ipairs(g.rows) do
        for _, e in ipairs(r.songs) do
            if not by_key[e.key] then
                by_key[e.key] = true
                cols[#cols + 1] = {key = e.key, status = e.status, kind = e.kind, tier = e.tier}
            end
        end
    end
    if g.table == false or #cols == 0 or #cols > MAX_COLS then return list_block(g) end
    table.sort(cols, function(a, b)
        if a.status ~= b.status then return a.status > b.status end
        return a.key > b.key
    end)

    local names = {GOLD .. g.title .. END, ' '}
    for _, r in ipairs(g.rows) do names[#names + 1] = player(r) end
    local out = {{key = 'names', lines = names}}
    for i, c in ipairs(cols) do
        local lines = {DIM .. c.kind .. END, c.tier ~= '' and DIM .. c.tier .. END or ' '}
        for _, r in ipairs(g.rows) do
            local text, n = nil, 0
            for _, e in ipairs(r.songs) do
                if e.key == c.key then n = n + 1; text = text or V.cell(e) end
            end
            if n > 1 then text = DIM .. 'x' .. n .. END .. ' ' .. text end      -- songs we never saw being sung
            if r.ko or (r.away and #r.songs == 0) then text = i == 1 and none(r) or ' ' end
            lines[#lines + 1] = text or RED .. '--' .. END
        end
        out[#out + 1] = {key = 'song' .. c.key, lines = lines}
    end
    return out
end

-- On BRD
function V.groups(groups)
    local out = {}
    for i, g in ipairs(groups) do out[i] = V.block(g) end
    return out
end

-- On any other job: your own songs, one per line
function V.mine(songs)
    if #songs == 0 then return {} end
    local names, times = {GOLD .. 'Songs' .. END}, {' '}
    for _, e in ipairs(songs) do
        names[#names + 1] = (e.lost and RED or LABEL) .. e.name .. END
        times[#times + 1] = V.cell(e)
    end
    return {{{key = 'names', lines = names}, {key = 'times', lines = times}}}
end

return V
