-- oled-shift.lua
-- Slowly walks the video 1 pixel per step along each axis that has free
-- space (pillarbars horizontally, letterbars vertically), bouncing between
-- +/- range pixels from center, or the screen edge if that comes first.
-- Spreads out the static bars/edges of non-native-aspect video on OLED
-- displays. The timer only runs while there is room to move, so video with
-- a native aspect ratio costs nothing.
--
-- Options (script-opts/oled-shift.conf, or in mpv.conf as
-- script-opts-append=oled-shift-<name>=<value>):
--   range=100                    max distance from center in pixels, each
--                                direction (0 = no limit: change direction at screen edges)
--   interval=30                  seconds between 1-pixel steps
--                                (0 = no dynamic shifting, but new start
--                                position for every file)
--   start_centered=no            start at the center instead of a random
--                                position
--   start_random_direction=no    head in a random direction first instead
--                                of toward the center at the start

local options = require 'mp.options'

local opts = {
    range                  = 100,
    interval               = 30,
    start_centered         = false,
    start_random_direction = false,
}
options.read_options(opts, "oled-shift")

-- mpv stores video-align as a 32-bit float, so the value read back differs
-- slightly from the value we wrote. This is far above that rounding error
-- and far below a one-pixel manual move.
local ALIGN_EPSILON = 1e-6

math.randomseed(os.time() + math.floor(mp.get_time() * 1000))

local shifting = opts.interval > 0

-- One entry per axis. The margins are the osd-dimensions fields on each side.
local function new_axis(align_prop, margin1, margin2)
    return {
        align_prop = align_prop,
        margin1 = margin1,
        margin2 = margin2,
        offset = 0,              -- current offset from center, in pixels
        dir = 1,                 -- shift direction: -1 or 1
        start_pending = true,    -- true until the start position is chosen
        last_written = mp.get_property_number(align_prop, 0),
    }
end

local axes = {
    new_axis("video-align-x", "ml", "mr"),
    new_axis("video-align-y", "mt", "mb"),
}

local function random_sign()
    return (math.random() < 0.5) and -1 or 1
end

-- Limits x to the range -limit .. limit.
local function clamp(x, limit)
    return math.max(-limit, math.min(limit, x))
end

-- Room to move on an axis, as the video is actually drawn (panscan, zoom
-- and window size included). Returns half of the free space and the shift
-- limit, both in pixels, or nil if there is less than 1 px of free space.
local function axis_room(a)
    local d = mp.get_property_native("osd-dimensions")
    if not d or d.w <= 0 or d.h <= 0 then return nil end

    local free = (d[a.margin1] or 0) + (d[a.margin2] or 0)
    if free < 1 then return nil end

    local half = free / 2
    local limit = half
    if opts.range > 0 then limit = math.min(opts.range, half) end
    return half, limit
end

-- The direction a shift heads in when it starts from `offset`.
local function pick_direction(offset)
    if opts.start_random_direction or offset == 0 then
        return random_sign()
    end
    return (offset > 0) and -1 or 1  -- toward the center
end

-- The start offset for a new shift: the center, or a random non-zero
-- whole-pixel offset within `limit`. Returns nil if there is less than
-- 1 px to choose from, so the caller can wait for a later resize or file.
local function pick_start_offset(limit)
    if opts.start_centered then return 0 end

    local max_pixels = math.floor(limit)
    if max_pixels < 1 then return nil end
    return random_sign() * math.random(max_pixels)
end

-- Starts (or restarts) the shift of an axis from `offset`.
local function begin_shift(a, offset)
    a.offset = offset
    a.dir = pick_direction(offset)
    a.start_pending = false
end

---------------------------------------------------------------------------
-- Moving the video
--
-- The script never writes video-align without first checking whether the
-- value still matches what it wrote last. A difference means the user moved
-- the video (Ctrl+drag, Alt+Backspace), so the script adopts that position
-- and leaves the video alone instead of overwriting it.
---------------------------------------------------------------------------

-- Adopts a manual move, if there is one, as the new position of the axis.
-- Returns true if it did; the caller must then not touch the video.
local function adopt_manual_move(a, half)
    local v = mp.get_property_number(a.align_prop, 0)
    if math.abs(v - a.last_written) < ALIGN_EPSILON then return false end

    a.last_written = v
    begin_shift(a, clamp(v * half, half))
    return true
end

-- Writes the axis offset to mpv. video-align is a -1..1 fraction of the
-- free space, so the pixel offset is reconverted on every call, which also
-- keeps it correct when the window, aspect ratio, panscan or zoom changes.
local function write_axis(a, half, limit)
    if a.start_pending then
        local start_offset = pick_start_offset(limit)
        if start_offset then begin_shift(a, start_offset) end
    end

    -- Only the screen edge clamps here; a manual position beyond `range`
    -- is allowed and walks back on its own.
    a.offset = clamp(a.offset, half)
    a.last_written = a.offset / half
    mp.set_property_number(a.align_prop, a.last_written)
end

-- Moves one pixel, and turns around when the limit is reached. A position
-- beyond the limit that is heading toward the center keeps going until it
-- reaches the opposite limit.
local function advance(a, limit)
    a.offset = a.offset + a.dir

    local reached_limit = (a.dir > 0 and a.offset >= limit)
                       or (a.dir < 0 and a.offset <= -limit)
    if reached_limit then
        a.offset = a.dir * limit
        a.dir = -a.dir
    end
end

local function step_axis(a)
    local half, limit = axis_room(a)
    if not half then return end
    if adopt_manual_move(a, half) then return end

    if not a.start_pending then advance(a, limit) end
    write_axis(a, half, limit)
end

local function step()
    for _, a in ipairs(axes) do step_axis(a) end
end

---------------------------------------------------------------------------
-- Timer (the shifting runs while paused too, since a frozen frame is the
-- worst case for burn-in)
---------------------------------------------------------------------------

local timer = nil
local timer_running = false

if shifting then
    timer = mp.add_periodic_timer(opts.interval, step)
    timer:stop()  -- stays off until an axis has room to move
end

-- stop() keeps the elapsed time, so a brief loss of room (such as between
-- two files) doesn't reset the interval.
local function set_timer_running(running)
    if not timer or running == timer_running then return end

    timer_running = running
    if running then timer:resume() else timer:stop() end
end

local function any_axis_has_room()
    for _, a in ipairs(axes) do
        if axis_room(a) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Reacting to changes: window resize, fullscreen, new file, panscan, zoom,
-- or a manual move. The pixel offsets are kept, and the timer only runs
-- while there is room to move.
---------------------------------------------------------------------------

local function apply_axis(a)
    local half, limit = axis_room(a)
    if not half then return end
    if adopt_manual_move(a, half) then return end

    write_axis(a, half, limit)
end

local function apply()
    for _, a in ipairs(axes) do apply_axis(a) end
    set_timer_running(any_axis_has_room())
end

mp.observe_property("osd-dimensions", "native", apply)
mp.observe_property("video-params", "native", apply)
mp.observe_property("panscan", "number", apply)

-- With the dynamic shifting off (interval <= 0), every new file gets a fresh start
-- position: re-arm the start when a file begins, and pick it once the video
-- is configured, so the free space of the new video is known. A move made
-- during the previous file is forgotten rather than adopted.
if not shifting then
    mp.register_event("start-file", function()
        for _, a in ipairs(axes) do
            a.last_written = mp.get_property_number(a.align_prop, 0)
            a.start_pending = true
        end
    end)
    mp.register_event("video-reconfig", apply)
end
