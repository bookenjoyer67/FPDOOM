# Notice, provenance and changes

Flightpath Doom is a derivative work of **Freedoom Arcade** and includes Freedoom assets. It is licensed under the GNU General Public License, version 2 or later (GPL-2.0-or-later). The full licence text is in `LICENSE.txt`.

## Upstream

- **Freedoom Arcade 0.3.0** by petllama (https://github.com/petllama/FreedoomArcade), tag `v0.3.0`, commit `5f183e3f3a4ed5d421fb1dab52f3122d55c854f0`, released 2026-10-03.
  - The Lua engine and the converted game assets were taken from the upstream release zip `FreedoomArcade-v0.3.0.zip`.
  - Freedoom Arcade is a Lua port of id Software's `linuxdoom-1.10` source, which is licensed under the GNU GPL, version 2 or later. Freedoom Arcade is distributed under GPL-2.0-or-later.
  - Files copied: the engine modules (`src/*.lua` except the upstream `main.lua` and `minimap.lua`), generated tables (`data/info.lua`, `data/assets.lua`), textures (`tex/*.tga`), sounds (`snd/*.ogg`), and the four episode map packs (now `FlightpathDoom_E1` to `FlightpathDoom_E4`).
- **Freedoom 0.13.0** (https://freedoom.github.io/), the source of the levels, art and sounds in the converted assets. Freedoom is distributed under the BSD licence; see `FREEDOOM-COPYING.txt` and `FREEDOOM-CREDITS.txt`.
- The offline test mock and rasterizer in `tests/mock_wow.lua` are adapted from Freedoom Arcade's `tools/mock_wow.lua` (upstream `main` branch, accessed 2026-12-25), with test-only additions for events, keyboard capture, character identity, bindings and timing.

No original id Software WAD, maps, art, sounds or other original Doom game assets are included.

## Changes made for Flightpath Doom (2026-12-25)

The vendored engine, data and map Lua files carry a modification notice as their first line. In summary:

- **Namespace and paths.** The global engine namespace `FreedoomArcade` was renamed to `FPDEngine` in every engine module, generated data table and episode map. Addon paths, the saved-variable name (`FlightpathDoomDB`), the addon title and the map-pack addon names (`FlightpathDoom_E1` to `FlightpathDoom_E4`) were changed so this addon can coexist with Freedoom Arcade and cannot collide with it.
- **New user interface and automation (`src/main.lua`).** The upstream window, input loop, slash commands, minimap button and aggro handler were replaced. Upstream `main.lua` and `minimap.lua` are not shipped. The new layer adds:
  - a continuous flight detector using `UnitOnTaxi("player")` with a two-sample start debounce, immediate stop handling, and `PLAYER_CONTROL_GAINED`/`PLAYER_CONTROL_LOST` support;
  - a paused flight card (`Continue`, `New Game`, `Not now`) and pause card, gated keyboard capture using `EnableKeyboard` and `SetPropagateKeyboardInput`, and release on pause, landing, combat, loading screens, logout and death;
  - per-character saves with account-wide settings, a dedicated auto-resume checkpoint, intermission/finale handling, periodic in-memory checkpoints and `/fpdoom` commands;
  - adaptive render detail, FPS readout and automatic pause on combat or loading screens.
- **Engine path and labels (`src/core.lua`).** `D.ADDON_PATH` points at `Interface\AddOns\FlightpathDoom\`; chat output is labelled `Flightpath Doom`.
- **Map-pack loading (`src/level.lua`).** `D.EpisodeAddon` returns the renamed `FlightpathDoom_E<n>` addons; a comment was updated.
- **Renderer resize fix (`src/render.lua`, `NewPlane`).** Visplane band arrays are now allocated for the widest supported view (320 columns) rather than the current width. Upstream allocated them for the current `RW`, so switching 160 to 320 columns with reused visplanes left `top[161..320]` unset and caused a render error. This was needed for the automatic detail upgrade.
- **Documentation and tests.** `README.md`, this notice, `LICENSE.txt`, `FREEDOOM-COPYING.txt`, `FREEDOOM-CREDITS.txt` and the offline tests under `tests/` were added. The game-engine behaviour itself (movement, AI, levels, weapons, automap, save format) is unchanged from upstream apart from the changes listed above.
- **Version 0.2.0 (2026-12-25).** `src/main.lua` only: the default key layout became FPS-style (`fps`: WASD, hold right mouse to look, left mouse fire, E/Space use; no letter turn keys), mouse-wheel weapon cycling was added, and the responsive window sizing, drag-resize grip, card scaling and `auto`/`custom` size modes were added. No engine, data, asset or map files changed in this version.
- **Version 0.3.0 (2026-12-25).** `src/main.lua` gained looping background music through WoW's `PlayMusic`/`StopMusic` API, a `/fpdoom music` setting, and a higher default mouse-look sensitivity (2.5, with migration from the old 1.0 default; max raised to 10). No engine, data, level or texture/sound-effect files changed in this version.
- **Music assets (`music/*.ogg`, added in 0.3.0).** 38 tracks (D_E1M1–D_E4M9, D_INTER, D_VICTOR) were extracted from the music lumps of Freedoom 0.13.0's `freedoom1.wad`, rendered with FluidSynth 2 and the FluidR3_GM SoundFont (MIT licence, Copyright (c) 2000–2002, 2008 Frank Wen), and encoded with ffmpeg/libvorbis at roughly 48 kbps stereo, 44.1 kHz. Freedoom's music is part of the Freedoom assets under its BSD licence; track authors are listed in `FREEDOOM-CREDITS-MUSIC.txt`. The intermediate MIDI/WAV files and the SoundFont are not shipped; only the encoded Ogg files are.
- **Version 0.4.0 (2026-12-25).** `src/main.lua` only: added the in-game Settings window (modal panel opened from `/fpdoom settings`, the title-bar `...` button, or the Settings button on the flight/pause cards) with controls for sensitivity, key layout, always-run, music/SFX toggles, window size auto/custom and live width slider, render detail, FPS readout, window-position reset, auto-open/auto-close, reset run and reset settings to defaults. No engine, data, level, texture, sound-effect or music files changed in this version. No original Doom assets are included.

## Corresponding source

The addon packages its complete Lua source in `FlightpathDoom/src`, `FlightpathDoom/data`, and the four `FlightpathDoom_E*` map packs, together with the GPL licence text. If you redistribute a modified version, keep these files, this notice and the licence with it, and make the corresponding source available to recipients as required by GPL section 3. The corresponding source of the upstream project is at https://github.com/petllama/FreedoomArcade (tag `v0.3.0`).

## Names and trademarks

Doom is a trademark of its respective owner. Freedoom is a separate free project. Flightpath Doom is not affiliated with or endorsed by id Software, Bethesda, ZeniMax, Blizzard Entertainment or the Freedoom project.
