# Plan

What is done, what comes next, and ideas that are not decided. Finished work moves to the
[changelog](CHANGELOG.md).

## Next: try it on a real library

- [ ] First scan on the Mac: how long does it take, are photos missing or unreadable?
- [ ] Do the stacks match what belongs together? Tune the defaults (30 s pause, 0.5 difference).
- [ ] Is the suggested best shot (★) useful? Open eyes and faces were not tested with real photos yet.
- [ ] First import: are smaller and compressed copies found, are different photos kept apart?
- [ ] First cleanup with a handful of unimportant photos, then check *Recently Deleted*.

## Todo

- [ ] Put marked photos into an album instead of deleting them
- [ ] Remember stacks that were split or merged by hand after a restart
- [ ] Undo for the last decision
- [ ] When a deleted photo is in an album, put the kept one there (optional)

## Ideas

- Exact duplicates across the whole library, not only within a sequence
- Learn from your corrections which shots you like
- Say why a shot is suggested
- Import zip files, crops as copies, albums for imported photos
- Similar videos, blurry or dark photos
- Filter by album, person or place
- Copy favorites, albums and keywords from a deleted photo to the kept one
- Pick up new photos while the app is open
- Notarized release with a paid Apple account, so that macOS does not block the first start

## Decisions

- **Apple Photos only**, through PhotoKit. The library files are never touched directly.
- **Photos stay on the Mac.** Images are analyzed with Apple's Vision framework. The only
  connection of its own is the update check on GitHub.
- **Any number per stack** can be kept. The app only suggests.
- **Two steps:** confirming a stack only saves the choice, also over a restart.
  *Finish* deletes, after an overview and the question from macOS.
- **The analysis is saved** and used again. Only new and changed photos are analyzed. A new
  major macOS version starts over, because its fingerprints may not fit the old ones.
