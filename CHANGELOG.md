# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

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
