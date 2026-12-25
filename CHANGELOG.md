# Changelog

## 0.4.0 - 2026-12-25

- New in-game **Flightpath Doom Settings** window, opened with `/fpdoom settings` (alias `/fpdoom options`), a **...** button in the title bar, or **Settings** on the flight/pause card.
- Controls: mouse-look sensitivity slider (0.1–10.0, drag or mouse wheel), key layout (FPS/AZERTY/WoW), always-run.
- Audio: music and sound-effects toggles (volume follows WoW's Music/SFX sliders).
- Window & display: Auto/Custom window size, live game-width slider (400–1600), render detail, FPS readout, reset window position.
- Flights: auto-open on takeoff and auto-close on landing toggles.
- Data: two-click Reset run (clears this character's run and episode marks) and Reset to defaults (settings only, keeps saves).
- The panel pauses and releases the keyboard before opening, uses a modal blocker, and closes safely on landing (auto-close), combat, death, loading screens and closing the main window. Slash commands stay in sync while it is open.
- The panel scales responsively to the screen/UI scale; the flight and pause cards gain a Settings button.

## 0.3.0 - 2026-12-25

- Background music: Freedoom's 36 map tracks plus the intermission and finale themes are bundled as Ogg Vorbis in `music/` (~36 MB) and played with WoW's looping `PlayMusic` channel. Tracks follow the current level and switch for the level summary, finale and title; pause/landing/combat/loading stop the music and resume restarts the current track.
- New account-wide `/fpdoom music` toggle (default on); `/fpdoom status` reports it.
- Mouse-look sensitivity: default raised from 1.0 to **2.5**, range extended to 0.1–10, and the old 1.0 default in existing saves is migrated to 2.5 automatically (custom values are preserved).
- If `PlayMusic` fails, a single chat warning is shown and the game continues silently.
- Added Freedoom music credits (`FREEDOOM-CREDITS-MUSIC.txt`) and music/sensitivity tests.

## 0.2.0 - 2026-12-25

- New default FPS-style control layout (`fps`): WASD movement, hold right mouse to look, left mouse to fire, E/Space to use, mouse wheel or 1–7 to select weapons. Q/E turning is removed from the default layout.
- Mouse wheel now cycles owned weapons while playing; it still zooms the automap while the map is open.
- Responsive default window size: the 4:3 game view targets ~72% of the screen's UI height (about 1037 × 778 game units at 1080p UI scale), capped at 1600 UI units wide and recalculated on UI scale/display changes. Maximum manual width raised to 1600.
- New `auto` and `custom` size modes, the bottom-right `//` drag-to-resize grip, and `/fpdoom size auto`. Existing v0.1 saves using the old 640 default migrate to `auto`; deliberate custom sizes are preserved.
- The flight/pause card now scales its title, buttons and keyboard hints with the window.
- Legacy `/fpdoom keys qwerty` is accepted as an alias for `fps`.
- Tests added for FPS controls, mouse-wheel weapon switching, responsive sizing, resize grip, UI-scale changes and v0.1 settings migration.

## 0.1.0 - 2026-12-25

First release.

- Standalone addon for WoW Forever 1.60 (Interface 16001) based on Freedoom Arcade 0.3.0 (GPL-2.0-or-later) and Freedoom 0.13.0 assets (BSD).
- Paused flight card on takeoff (`Continue`, `New Game`, `Not now`) with click-to-capture keyboard controls.
- Landing, combat, loading screens, logout and death save where possible, release the keyboard, and close the window.
- Per-character auto-resume saves with checkpoints during play, when pausing, on landing, and when leaving the world. Level-summary and finale transitions are handled so completed levels are not lost.
- All 36 Freedoom maps in four load-on-demand episode addons.
- QWERTY, AZERTY and WoW-binding key layouts; configurable window size and position.
- Adaptive render detail (320 to 160 columns), FPS readout and `/fpdoom` commands, including `debug taxi` flight simulation.
- Renderer fix for increasing the column count at runtime on reused visplanes.
