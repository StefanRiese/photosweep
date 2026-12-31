# Plan

What is done, what comes next, and ideas that are not decided. Finished work moves to the
[changelog](CHANGELOG.md).

## Next: try it on a real library

- [ ] First scan on the Mac: how long does it take, are photos missing or unreadable?
- [ ] Do the stacks match what belongs together? Tune the defaults (30 s pause, 0.5 difference).
- [ ] Is the suggested best shot (★) useful?
- [ ] First cleanup with a handful of unimportant photos, then check *Recently Deleted*.

## Todo

- [ ] Better suggestions: open eyes, face quality, sharpness
- [ ] Synced zoom when comparing photos side by side
- [ ] Show how much space a cleanup frees
- [ ] Put marked photos into an album instead of deleting them
- [ ] Remember stacks that were split or merged by hand after a restart
- [ ] Undo for the last decision
- [ ] German translation

## Ideas

- Exact duplicates across the whole library, not only within a sequence
- Similar videos, screenshots, blurry or dark photos
- Filter by album, person or place
- Copy favorites, albums and keywords from a deleted photo to the kept one
- Pick up new photos while the app is open
- Signed and notarized release, so that no build on the own Mac is needed

## Decisions

- **Apple Photos only**, through PhotoKit. The library files are never touched directly.
- **Everything stays on the Mac.** Images are analyzed with Apple's Vision framework.
- **Any number per stack** can be kept. The app only suggests.
- **Two steps:** confirming a stack only saves the choice, also over a restart.
  *Finish* deletes, after an overview and the question from macOS.
- **The analysis is saved** and used again. Only new and changed photos are analyzed. A new
  major macOS version starts over, because its fingerprints may not fit the old ones.
