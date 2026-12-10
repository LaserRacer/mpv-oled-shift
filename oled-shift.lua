-- oled-shift.lua
-- Slowly walks the video 1 pixel per step along each axis that has free
-- space (pillarbars horizontally, letterbars vertically), bouncing between
-- +/- range pixels from center, or the screen edge if that comes first
-- (range=0 means no limit: always bounce between the screen edges).
-- Spreads out the static bars/edges of non-native-aspect video on OLED
-- displays. Each axis starts at a random off-center position, heading
-- toward the center (first file only). Manual moves (Ctrl+drag,
-- Alt+Backspace) become the new position and the sweep restarts from
-- there, even if that position is beyond range.
--
-- Options (script-opts/oled-shift.conf):
--   enabled=yes   master switch
--   range=100     max distance from center in pixels, each direction
--                 (0 = no limit, bounce between the screen edges)
--   interval=30   seconds between 1-pixel steps

local options = require 'mp.options'

local opts = {
    enabled  = true,
    range    = 100,
    interval = 30,
}
options.read_options(opts, "oled-shift")

math.randomseed(os.time() + math.floor(mp.get_time() * 1000))

-- One entry per axis. m1/m2 are the osd-dimensions margins on each side.
local function new_axis(prop, m1, m2)
    return {
        prop = prop, m1 = m1, m2 = m2,
        dir = 1,                  -- set when the start position is chosen
        offset = 0,               -- current offset from center, in pixels
        start_pending = true,     -- true until the random start is chosen
        last_written = mp.get_property_number(prop, 0),
    }
end

local axes = {
    new_axis("video-align-x", "ml", "mr"),
    new_axis("video-align-y", "mt", "mb"),
}

-- Maximum distance from center for an axis whose free space has half-width
-- `half`: the configured range, or the screen edge if that comes first.
-- range <= 0 disables the limit, leaving only the screen edge.
local function range_limit(half)
    if opts.range <= 0 then return half end
    return math.min(opts.range, half)
end

-- Free space (in pixels) along an axis, as the video is actually drawn
-- (panscan, zoom and window size included). 0 if there is no room.
local function free_pixels(a)
    local d = mp.get_property_native("osd-dimensions")
    if not d or d.w <= 0 or d.h <= 0 then return 0 end
    return math.max(0, (d[a.m1] or 0) + (d[a.m2] or 0))
end

-- video-align is a -1..1 fraction of the free space, so the pixel offset
-- must be reconverted whenever the free space changes.
local function write_align(a, half)
    a.last_written = a.offset / half
    mp.set_property_number(a.prop, a.last_written)
end

local function apply_axis(a)
    local free = free_pixels(a)
    if free < 1 then return end

    local half = free / 2
    local limit = range_limit(half)

    -- One-time random start: any non-zero whole-pixel offset within the
    -- limit, moving toward the center first. If there is less than 1 px of
    -- room, wait until a later resize or file gives enough.
    if a.start_pending then
        local n = math.floor(limit)
        if n >= 1 then
            a.offset = math.random(n) * (math.random() < 0.5 and -1 or 1)
            a.dir = (a.offset > 0) and -1 or 1
            a.start_pending = false
        end
    end

    -- Only the screen edge clamps here; a manual position beyond `range`
    -- is allowed and walks back on its own.
    a.offset = math.max(-half, math.min(half, a.offset))
    write_align(a, half)
end

local function apply()
    if not opts.enabled then return end
    for _, a in ipairs(axes) do apply_axis(a) end
end

local function step_axis(a)
    local free = free_pixels(a)
    if free < 1 then return end

    -- Don't move until the random start has been chosen.
    if a.start_pending then
        apply_axis(a)
        return
    end

    local limit = range_limit(free / 2)

    -- Direction-aware bounce: a position beyond the limit that is heading
    -- toward the center keeps going until it reaches the opposite limit.
    a.offset = a.offset + a.dir
    if a.dir > 0 and a.offset >= limit then
        a.offset = limit
        a.dir = -1
    elseif a.dir < 0 and a.offset <= -limit then
        a.offset = -limit
        a.dir = 1
    end

    apply_axis(a)
end

-- Runs while paused too, since a frozen frame is the worst case for burn-in.
local timer = mp.add_periodic_timer(opts.interval, function()
    if not opts.enabled then return end
    for _, a in ipairs(axes) do step_axis(a) end
end)

-- An align value we didn't write is a manual move: adopt it as the new
-- offset, head toward the center (random direction if exactly centered),
-- and restart the interval so the first step comes a full interval later.
for _, a in ipairs(axes) do
    mp.observe_property(a.prop, "number", function(_, v)
        if not opts.enabled or v == nil then return end
        -- mpv stores video-align as a 32-bit float, so what we read back
        -- differs slightly from what we wrote. 1e-6 is far above that
        -- rounding error and far below a one-pixel manual move.
        if math.abs(v - a.last_written) < 1e-6 then return end
        a.last_written = v

        local free = free_pixels(a)
        if free < 1 then
            -- No room: align has no visible effect on this axis, so only
            -- honor a reset (Alt+Backspace); anything else keeps the
            -- stored offset.
            if v ~= 0 then return end
            a.offset = 0
        else
            local half = free / 2
            a.offset = math.max(-half, math.min(half, v * half))
        end
        a.start_pending = false

        if a.offset > 0 then
            a.dir = -1
        elseif a.offset < 0 then
            a.dir = 1
        else
            a.dir = (math.random() < 0.5) and -1 or 1
        end

        timer:kill()
        timer:resume()
    end)
end

-- Keep the same pixel offsets when the free space changes (window resize,
-- fullscreen, new file, panscan or zoom changes).
mp.observe_property("osd-dimensions", "native", apply)
mp.observe_property("video-params", "native", apply)
mp.observe_property("panscan", "number", apply)
