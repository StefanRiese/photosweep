# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Choose your own keys for keep, delete and everything else, in the settings under *Keyboard*.

## [0.5.0] - 2027-01-02

### Added

- **Import** photos and videos from files or folders, for example from a messenger. What is already in the library
  is found also in another resolution and not imported again.
- A file that is larger than the copy in the library is imported. Then the app asks whether to delete the smaller copy.
- Two sections at the top of the window: *Clean Up* with everything there was so far, and *Import*.

### Changed

- Stacks that are cleaned up have their own list, *Cleaned*. *Decided* shows those that wait for *Finish*, and skipped ones.
  They replace *Done* and *All*.
- *Keep All* and *Delete All* also confirm the stack and move on to the next one. As before, nothing is deleted before *Finish*.

## [0.4.3] - 2027-01-01

### Fixed

- In a small window the list of stacks no longer shows through behind the button below it.

## [0.4.2] - 2026-12-31

### Added

- Buttons to keep or delete all photos of a stack, also with Shift K and Shift X. Nothing is deleted before *Finish*.

### Fixed

- The list of stacks scrolls along when the next stack is selected with the arrow keys or by confirming.

## [0.4.1] - 2026-12-31

### Added

- Choose when to check for updates: at every launch, once a day (as before) or never.

## [0.4.0] - 2026-12-31

### Added

- Clutter also has *other practical pictures*, such as a parking space or a serial number.

### Changed

- Receipts are recognized by their text: prices together with words such as "Total" or "Summe".
- Sharpness is measured on the person or thing in front, so a blurred background no longer counts against a portrait.
- The library is analyzed once more after this update. Your choices stay.

## [0.3.0] - 2026-12-31

### Added

- Every sequence is a *clear case* or a *close call*. Clear ones can be checked at a glance and confirmed together.
- Suggests up to three shots of a sequence if they are clearly different, for example another pose.
- *Clutter*: screenshots, receipts, documents and whiteboards by month. They all start as "keep".
  Receipts and documents are only looked for if you want, because this looks at every photo once.

### Changed

- Screenshots are no longer part of sequences.
- The library is analyzed once more after this update. Your choices stay.

## [0.2.1] - 2026-12-31

### Fixed

- After an update the app stayed at "Restarting…" and had to be forced to quit.
- The light or dark appearance also applies while only the Settings window is open.
- The news about an update are shown without formatting marks.

## [0.2.0] - 2026-12-31

### Added

- German translation. The app uses the language of the Mac.
- Settings window with light, dark or automatic appearance.
- Shows how much space the marked photos take: per stack, in the sidebar and before deleting.

### Changed

- Better suggestions: sharpness, open eyes and the quality of faces count, and whether everybody is in the picture.
  The library is analyzed once more for this. Your choices stay.

### Fixed

- The scroll bar of the strip had the wrong size.

## [0.1.0] - 2026-12-31

First release. It was tested with generated pictures, not on a real library yet.
Start with a few unimportant photos.

### Added

- Scans Apple Photos, puts photos of the same scene into stacks and suggests the best shot.
- Strip to mark any number of photos per stack as keep or delete, with keyboard control.
- Compare up to four photos side by side; split and merge stacks.
- Slider for the size of the photos in the strip.
- Zoom in the preview, together for all photos side by side.
- Filter by status, year and minimum number of photos; sort by date or size of the stack.
- The analysis and the choices are saved. The next start only analyzes new and changed photos.
- *Finish* shows everything marked in confirmed stacks and deletes it through Photos.
- Update function: checks once a day, installs with one click. Can be switched off.
- App icon.
- MIT license.
- Demo mode with generated pictures (`--demo`).
