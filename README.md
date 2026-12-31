# Photo Sweep

A Mac app that finds photo sequences in Apple Photos and lets you pick which shots to keep.

**Status: planning. There is no app to download yet.**

Photos already finds identical copies. Photo Sweep is for the other case: ten shots of
the same scene, of which you only need a few.

## How it will work

1. **Scan** the Photos library. Everything stays on the Mac.
2. **Group** photos that were taken close together and show the same scene.
3. **Choose** in a strip which ones to keep and which to delete. Any number per group,
   all or none included. The app marks the shot it thinks is best.
4. **Clean up** in one go, after an overview of everything marked.

## What will protect your photos

- Nothing is deleted without your review.
- Confirming a group only saves the choice. It can be changed until the final cleanup.
- Favorites and edited photos start as "keep".
- Deleting goes through Photos: macOS asks first, and the photos stay in
  *Recently Deleted* for about 30 days.
- The library files are never touched directly, only through Apple's PhotoKit.

With iCloud Photos, a deleted photo disappears from all your devices.

## Roadmap

- [ ] **Prototype, read-only:** scan, groups and the strip, no delete function
- [ ] **Ranking:** sharpness, faces, open eyes; saved choices and fast rescans
- [ ] **Cleanup:** move to an album, then delete
- [ ] **Extras:** exact duplicates, similar videos, screenshots, blurry photos

## Requirements

Apple Silicon Mac with the latest macOS. Built with Swift, SwiftUI, PhotoKit and Vision.
