# mpv-oled-shift

A mpv lua script that shifts the video around to reduce the risk of pillarbox or letterbox burn-in on OLED displays.

When watching 16:9 videos on a "21:9" ultrawide monitor, 21:9 on a 16:9, or 4:3 on both (or any arbitrary mismatched aspect ratios) the video is surrounded by black bars,
this script moves the video 1 pixel at a time so the edges of the black bars don't stay in one place and create burn-in.

(This script does nothing if you're watching a video with the same aspect ratio as your monitor, like 16:9 videos on a 16:9 screen.)

[There's also oled-shift-userscript for watching Youtube videos in a browser.](https://github.com/LaserRacer/oled-shift-userscript)

## Features

- Shifts horizontally (pillarbox) or vertically (letterbox).
- Works with panscan and zoom.
- Works with autocrop.
- Keeps running while paused.
- Remembers position across videos in a playlist, so there are no dramatic jumps between episodes.
- Works when switching between fullscreen, maximized, and windowed (Disabled when the window has the same aspect ratio as the video.)
- Moves by a single pixel at a time at a fixed pace, so a 4:3 and a 16:9 video drift by the same amount.
- Starts at a random position, heading toward the center (can be disabled), passes it, then bounces between `-range` and `+range`.
- Never moves the video off-screen. If the black bars are narrower than `range`, it bounces at the screen edge instead. (Set `range=0` to always bounce between the screen edges.)
- Manual moves are respected. Does not interfere with Ctrl+drag or Alt+Backspace (Alt+arrow keys change `video-pan-x/y`, which this script doesn't track.)

## Install

Copy `oled-shift.lua` into your mpv scripts folder:

| OS | Folder |
|----|--------|
| Linux / macOS | `~/.config/mpv/scripts/` |
| Windows | `%APPDATA%\mpv\scripts\` |

## Configuration

(Optional) Create `mpv/script-opts/oled-shift.conf` in the same mpv config folder:

```
# Maximum distance from center in pixels, never goes off-screen if range is too big.
# Use range=0 to change direction at screen edge instead.
range=100

# In seconds, test with 0.1 when adjusting range.
# interval=0 disables dynamic shifting and picks a new random offset at the start of every file.
interval=30

# Starting position of the first file, subsequent files in a playlist keep the offset of the previous file.
# Accepts yes/no, don't use yes with interval=0.
start_centered=no

# Don't shift towards the center first, pick a random direction instead, even if it's near the edge of range.
# The video might stick around on one side for a long time if range or interval is too high.
# yes might have more even wear of oled pixels at the edge of the video within the set range.
# no might have have a smoother gradient of wear, theoretically, and is less annoying to use imo.
# Always picks a random direction if start_centered=yes.
start_random_direction=no
```
Or add `script-opts-append=oled-shift-range=100` for example to your `mpv.conf` if you only want to change one thing.

One full sweep of the range takes `2 x range x interval` seconds.
With the defaults that is 100 minutes, around the average length of a movie.

To test how it works, run: `mpv --script-opts=oled-shift-interval=0.1 video.mkv`
(you can use `--idle` instead  of `video.mkv` to drag and drop a file instead)

## How it works

mpv's `video-align-x` / `video-align-y` properties position the video inside the bars as a fraction of the free space. The script keeps its position in pixels, reads the real free space from `osd-dimensions` (the left+right and top+bottom margins), and converts between the two whenever the window, aspect ratio, panscan or zoom changes. This is the same property mpv's own Ctrl+drag uses, so manual moves can be detected and adopted.

## Disclaimer


I've only tested it on Linux with a 3440x1440 monitor horizontally and a 1440p monitor vertically.

I'm not a developer, this all mostly vibe coded for personal use, since no one else has made something similar AFAIK.
I decided to share it in case other OLED users find it useful, at least it's better than nothing.
