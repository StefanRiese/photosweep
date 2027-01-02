<div align="center">

<img src="Support/AppIcon.svg" width="160" alt="Photo Sweep icon">

# Photo Sweep

A Mac app that finds photo sequences in Apple Photos and lets you pick which shots to keep.
It also imports photos and videos without the ones you already have.

[![Build](https://github.com/StefanRiese/photosweep/actions/workflows/build.yml/badge.svg?branch=main)](https://github.com/StefanRiese/photosweep/actions/workflows/build.yml)
[![Release](https://img.shields.io/github/v/release/StefanRiese/photosweep)](https://github.com/StefanRiese/photosweep/releases/latest)
[![Last commit](https://img.shields.io/github/last-commit/StefanRiese/photosweep)](https://github.com/StefanRiese/photosweep/commits/main)
[![Open issues](https://img.shields.io/github/issues/StefanRiese/photosweep)](https://github.com/StefanRiese/photosweep/issues)
[![License](https://img.shields.io/github/license/StefanRiese/photosweep)](LICENSE)
![macOS 15 or newer](https://img.shields.io/badge/macOS-15%2B-blue?logo=apple)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/dark.webp">
  <img src="docs/light.webp" width="900" alt="Photo Sweep with a stack of seven similar photos, one marked to keep">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/clear-dark.webp">
  <img src="docs/clear-light.webp" width="700" alt="The window for clear stacks, with one photo to keep in each row and a button to confirm all of them">
</picture>

Clear stacks are confirmed together after a quick look.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/import-dark.webp">
  <img src="docs/import-light.webp" width="900" alt="The import page with new photos, photos that are larger than in the library, and photos that the library already has">
</picture>

Import only what is new, or better than what you have.

</div>

**Status: early version.** Cleaning up works on a real library. The import is new and was only
tested with generated pictures. Start with a few unimportant photos.

The app has two sections, with a switch at the top of the window:

- **[Clean Up](#clean-up):** Photos already finds identical copies. This is for the other case: ten shots of
  the same scene, of which you only need a few.
- **[Import](#import-without-duplicates):** adds photos and videos from files or folders, and leaves out
  what your library already has, also in another resolution.

No photo and no data about it leaves your Mac.

## Install

1. Download `PhotoSweep.zip` from the [latest release](https://github.com/StefanRiese/photosweep/releases/latest),
   open it, and move Photo Sweep to the Applications folder.
2. Open it. macOS blocks it the first time, because it is not signed with a paid Apple account.
3. Go to System Settings › Privacy & Security, scroll down and click *Open Anyway*.

The app looks for a new version once a day and installs it when you click *Install and Restart*.
You can also use *Check for Updates…* in the app menu, or choose in the settings whether the app
looks at every launch, once a day or never.

To build it yourself, on a Mac with Xcode:

    git clone https://github.com/StefanRiese/photosweep.git
    cd photosweep
    scripts/build-app.sh
    open "build/Photo Sweep.app"

## First start

macOS asks for access to Photos. It only offers full access, there is no read-only permission.
The app is in English and German and follows the language of the Mac. Light or dark appearance
can be set in the settings (⌘,).

To try it with generated pictures instead: `open "build/Photo Sweep.app" --args --demo`

## Clean Up

1. **Scan** the Photos library. Photos that were taken close together and show the same scene become a stack.
2. **Choose** in a strip which ones to keep and which to delete. Any number per stack, all or none included.
   The app marks the shots it thinks are worth keeping.
3. **Confirm** the stack. This only saves your choice and opens the next one.
4. **Finish** whenever you like: an overview shows everything marked in confirmed stacks, then it is deleted in one go.

The analysis and your choices are saved. You can quit, continue another day, and only new or changed
photos are analyzed.

The list on the left shows where each stack is:

- **To Review:** not decided yet.
- **Decided:** confirmed or skipped. You can still change it.
- **Cleaned:** confirmed stacks after *Finish*, if at least two photos are left.

What helps to get on faster:

- **Keep All, Delete All:** for the whole stack. This also confirms it.
- **Clear stacks:** the app tells how sure it is. Clear cases can be confirmed together after a quick look.
- **Clutter:** screenshots, and if you like receipts, documents and whiteboards, by month. Nothing is suggested
  for deletion here, you decide.
- **Filter:** only stacks with at least a number of photos you set, clear cases or close calls, one year, sort order.
- **Grouping:** how long a pause may be, and how different photos of one stack may look.

Select several photos to compare up to four side by side. To zoom, pinch, double-click, or
hold Command and scroll. Photos side by side zoom and move together, and the zoom stays when
you go to the next photo of the stack.

| Key | |
|---|---|
| ← → | previous or next photo, with Shift to select several |
| ↑ ↓ | previous or next stack |
| Space | switch between keep and delete |
| K, X | keep, delete |
| Shift K, Shift X | keep all, delete all photos and confirm the stack |
| S | skip the stack |
| Return | confirm the stack |
| + − 0 | zoom in, zoom out, whole photo |

All of these can be changed in the settings (⌘,) under *Keyboard*: click a key and press the new one, with or
without Shift.

## Import without duplicates

Drop files or folders on the *Import* page, for example an unpacked chat export from WhatsApp.
The app compares them with your library and shows up to four groups:

- **New:** selected for import.
- **Larger than in your library:** selected too. After the import, the app asks whether to delete the smaller copies.
  The new one is a favorite if the old one was, and takes over its date and place if the file has none.
  It is not added to the albums of the old one.
- **Already in your library:** the same picture in the same or a better resolution. Not selected.
- **Chosen more than once:** only the largest one is selected.

Click a picture to change the selection. The files themselves are never changed.

Messengers remove the date of a photo. Then the app uses the date in the file name, or that of the file.
Videos count as the same if they have the same length and show the same. Cropped or edited copies are not
recognized. Photos that have no preview on this Mac cannot be compared, the app tells how many.

The first import looks at the whole library once, which takes longer.

## What protects your photos

- Cleaning up deletes nothing before you click *Finish* and confirm the overview.
- Importing only adds what is selected. Smaller copies are deleted only if you say so afterwards.
- Favorites and edited photos start as "keep".
- Deleting goes through Photos: macOS asks again, and the photos stay in
  *Recently Deleted* for about 30 days.
- The library files are never touched directly, only through Apple's PhotoKit.
- The analysis and your choices are in `~/Library/Application Support/Photo Sweep`, nowhere else.

With iCloud Photos, a deleted photo disappears from all your devices.

What comes next is in the [plan](PLAN.md).

## Requirements

Apple Silicon Mac with macOS 15 or newer. Built with Swift, SwiftUI, PhotoKit and Vision.

## Development

- `Sources/SweepCore`: grouping, suggestions, marking and finding copies. No Mac dependencies, `swift test` runs on Linux too.
- `Sources/PhotoSweep`: the app.
- `Support/de.lproj`: the German texts. The build fails if one is missing.

### Publish a release

1. Raise both versions in `Support/Info.plist` and add a section for it to `CHANGELOG.md`.
2. Push a tag: `git tag v0.5.0 && git push origin v0.5.0`

GitHub builds, tests and signs the app. The app only accepts updates signed with the key of
`Support/signing-cert.pem`. The key is in the repo secrets `SIGNING_P12` and `SIGNING_PASSWORD`.

## License

[MIT](LICENSE)
