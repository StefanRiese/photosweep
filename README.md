<div align="center">

<img src="Support/AppIcon.svg" width="160" alt="Photo Sweep icon">

# Photo Sweep

A Mac app that finds photo sequences in Apple Photos and lets you pick which shots to keep.

[![Build](https://github.com/StefanRiese/photosweep/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/StefanRiese/photosweep/actions/workflows/build.yml)
[![Last commit](https://img.shields.io/github/last-commit/StefanRiese/photosweep)](https://github.com/StefanRiese/photosweep/commits/main)
[![Open issues](https://img.shields.io/github/issues/StefanRiese/photosweep)](https://github.com/StefanRiese/photosweep/issues)
[![License](https://img.shields.io/github/license/StefanRiese/photosweep)](LICENSE)
![macOS 15 or newer](https://img.shields.io/badge/macOS-15%2B-blue?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)

</div>

**Status: prototype.** It builds and works with generated pictures, but has not been used
on a real library yet. Start with a few unimportant photos.

Photos already finds identical copies. Photo Sweep is for the other case: ten shots of
the same scene, of which you only need a few.

## Try it

On a Mac with Xcode:

    git clone https://github.com/StefanRiese/photosweep.git
    cd photosweep
    scripts/build-app.sh
    open "build/Photo Sweep.app"

macOS asks for access to Photos. It only offers full access, there is no read-only permission.

To try it with generated pictures instead: `open "build/Photo Sweep.app" --args --demo`

| Key | |
|---|---|
| ← → | previous or next photo, with Shift to select several |
| ↑ ↓ | previous or next stack |
| Space | switch between keep and delete |
| K, X | keep, delete |
| S | skip the stack |
| Return | confirm the stack |
| + − 0 | zoom in, zoom out, whole photo |

Select several photos to compare up to four side by side. To zoom, pinch, double-click, or
hold Command and scroll. Photos side by side zoom and move together, and the zoom stays when
you go to the next photo of the stack.

- **Filter:** only stacks with at least a number of photos you set, one year, sort order.
- **Grouping:** how long a pause may be, and how different photos of one stack may look.

## How it works

1. **Scan** the Photos library. Everything stays on the Mac.
2. **Group** photos that were taken close together and show the same scene into stacks.
3. **Choose** in a strip which ones to keep and which to delete. Any number per stack,
   all or none included. The app marks the shot it thinks is best.
4. **Finish** whenever you like: an overview shows everything marked in confirmed stacks,
   then it is deleted in one go.

The analysis and your choices are saved. You can quit, continue another day, and only new
or changed photos are analyzed. They are in `~/Library/Application Support/Photo Sweep`.

## What protects your photos

- Nothing is deleted before you click *Finish* and confirm the overview.
- Confirming a stack only saves the choice. It can be changed until then.
- Favorites and edited photos start as "keep".
- Deleting goes through Photos: macOS asks again, and the photos stay in
  *Recently Deleted* for about 30 days.
- The library files are never touched directly, only through Apple's PhotoKit.

With iCloud Photos, a deleted photo disappears from all your devices.

What comes next is in the [plan](PLAN.md).

## Requirements

Apple Silicon Mac with macOS 15 or newer. Built with Swift, SwiftUI, PhotoKit and Vision.

## Development

- `Sources/SweepCore`: grouping, suggestions and marking. No Mac dependencies, `swift test` runs on Linux too.
- `Sources/PhotoSweep`: the app.

## License

[MIT](LICENSE)
