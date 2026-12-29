# Screenshot set

`make_screenshots.sh` builds a Debug copy of Pápia and captures four states on an iPhone 6.9"
simulator, in light and dark mode. frames-cli then puts each capture in a device frame. The set covers
the iPhone app only: Pápia has no iPad version, and the Mac app is left out.

| State | File | Shows |
| --- | --- | --- |
| `empty` | `01-empty.png` | Start screen with six recent searches |
| `results` | `02-results.png` | Results for `?ai*` |
| `filter` | `03-filter.png` | The same search, Wordle words only |
| `detail` | `04-detail.png` | Definitions and synonyms of "tail" |

## Quick start

```bash
Scripts/screenshots/make_screenshots.sh
python3 Scripts/make_store_screenshots.py
```

A full run takes about two minutes after the build. The second script puts captions above the captures
at App Store size. Its captions are in one table at the top of the file. It uploads nothing.

```bash
# One state while iterating
Scripts/screenshots/make_screenshots.sh --state detail --skip-frames

# Reuse the last build
Scripts/screenshots/make_screenshots.sh --no-build
```

## Elements

`make_elements.sh` exports single parts of the app on a transparent background: the dictionary badges,
wildcard keys, filter buttons, a word row, a list and a stack of word cards, the definition card, the
tabs and the synonyms.

```bash
Scripts/screenshots/make_elements.sh             # about a minute
Scripts/screenshots/make_elements.sh --no-build  # reuse the last build
```

`Papia/Debug/ScreenshotElements.swift` lists the elements and the app draws them with its own views.
To add one, add a line to `elements`. PNGs are trimmed to the object and its shadow. Flat shapes also
get a PDF, which stays sharp at any size. The keys and filter buttons are glass, which only a real
window can draw, so they are captured on the plain system background and cut out. Files that look the
same in light and dark are in `Screenshots/elements/`, the others in `light/` and `dark/` below it.

## Options

These are for `make_screenshots.sh`; `make_elements.sh` only has `--no-build` and `--help`.

```
--state NAME     Limit to one state; repeatable.
--device NAME    Limit to one device; repeatable. iphone-6.9
--skip-frames    Do not run frames-cli.
--no-build       Reuse the app in SCREENSHOT_DERIVED.
-h, --help       Show the options.
```

| Variable | Default | Purpose |
| --- | --- | --- |
| `SCREENSHOT_OUT` | `./Screenshots` | Output root |
| `SCREENSHOT_DERIVED` | `$TMPDIR/papia-screenshots` | DerivedData and logs |
| `SCREENSHOT_TIME` | `2026-12-05 09:41` | Status bar date and time |

## Prerequisites

- Xcode with an iOS runtime that has the iPhone 18 Pro Max.
- Python 3 with Pillow: `python3 -m pip install --user Pillow`.
- frames-cli for the framed versions. Without it the script warns and skips them.
  `uv tool install "git+https://github.com/viticci/frames-cli.git"`, then `frames setup`.

The script makes its own simulator, `Assets iPhone 18 Pro Max`, and shuts it down if it started it.

## How the states are made

The app reads `PAPIA_SCREENSHOT_STATE` at launch. To open one state by hand:

```bash
SIMCTL_CHILD_PAPIA_SCREENSHOT_STATE=filter xcrun simctl launch --terminate-running-process booted com.stefkors.Pa-pia
```

`Papia/Debug/ScreenshotState.swift` holds the search, filters and answers for each state. The answers
take the place of the Datamuse API, so a run needs no network. The badges come from the app's own word
lists. All of it is inside `#if DEBUG`, so a Release build ignores the variable. In a screenshot state
the search history is neither read nor written.

To add a state, add a case to `ScreenshotState` and a line to `STATES` in the script.

## Output

```
Screenshots/
  app-icon-1024.png
  iphone-6.9/{light,dark}/01-empty.png ...
  frames/iphone-6.9/{light,dark}/01-empty_framed.png ...
  store/iphone-6.9/01-results.png ...
  elements/badges.png, elements/{light,dark}/word-list.png ...
```

The script stops with an error if the build fails, the app crashes, a capture has the wrong size or
is one flat colour, or a frame is missing.
