# mpv-oled-shift

A mpv lua script that shifts the video around to reduce the risk of pillarbox or letterbox burn-in on OLED displays.

When watching 16:9 videos on a "21:9" ultrawide monitor, 21:9 on a 16:9, or 4:3 on both (or any arbitrary mismatched aspect ratios) the video is surrounded by black bars, this script moves the video 1 pixel at a time so the edges of the black bars don't stay in one place and create burn-in.

(This script does nothing if you're watching a video with the same aspect ratio as your monitor, like 16:9 videos on a 16:9 screen.)

## Features

- Shifts horizontally (pillarbox) or vertically (letterbox).
- Works with panscan and zoom.
- Works with autocrop.
- Keeps running while paused.
- Remembers position across videos in a playlist, so there are no dramatic jumps between episodes.
- Works when switching between fullscreen, maximized, and windowed (Disabled when the window has the same aspect ratio as the video.)
- Moves by a single pixel at a time at a fixed pace, so a 4:3 and a 16:9 video drift by the same amount.
- Starts at a random position, heading toward the center, passes it, then bounces between `-range` and `+range`.
- Never moves the video off-screen. If the black bars are narrower than `range`, it bounces at the screen edge instead. (Set `range=0` to always bounce between the screen edges.)
- Manual moves are respected. Does not interfere with Ctrl+drag or Alt+Backspace (Alt+arrow keys change `video-pan-x/y`, which this script doesn't track.)

## Install

Copy `oled-shift.lua` into your mpv scripts folder:

| OS | Folder |
|----|--------|
| Linux / macOS | `~/.config/mpv/scripts/` |
| Windows | `%APPDATA%\mpv\scripts\` |

## Configuration

(Optional) Create `script-opts/oled-shift.conf` in the same mpv config folder:

```
range=100 # Maximum distance from center, in pixels, range=0 removes the limit.
interval=30 # Seconds
```
Or add `script-opts-append=oled-shift-range=100` for example to your `mpv.conf`.

One full sweep takes `2 x range x interval` seconds. With the defaults that is 100 minutes, around the average length of a movie.

To test how it works at an increased speed, run: `mpv --script-opts=oled-shift-interval=0.1 video.mkv` (you can use `--idle` instead to drag and drop a file)

## How it works

mpv's `video-align-x` / `video-align-y` properties position the video inside the bars as a fraction of the free space. The script keeps its position in pixels, reads the real free space from `osd-dimensions` (the left+right and top+bottom margins), and converts between the two whenever the window, aspect ratio, panscan or zoom changes. This is the same property mpv's own Ctrl+drag uses, so manual moves can be detected and adopted.

## Disclaimer

I'm not a developer, this all mostly vibe coded, i've only tested it on linux with a 3440x1440 monitor and gone through several iterations of the script to cover some edge cases.
