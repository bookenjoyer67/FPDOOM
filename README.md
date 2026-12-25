# Flightpath Doom

Play a full Doom-engine FPS (Freedoom) during taxi flights in **World of Warcraft: Forever 1.60**. This repository contains everything needed to install, test and package the addon.

## Repository layout

| Path | Purpose |
| --- | --- |
| `FlightpathDoom/` | Main addon: engine, UI, textures, sounds, Ogg soundtrack, licence/credits and the full user guide (`FlightpathDoom/README.md`) |
| `FlightpathDoom_E1/` … `FlightpathDoom_E4/` | Load-on-demand map packs (9 Freedoom maps each; 36 maps total) |
| `tests/` | Offline LuaJIT test suite, WoW UI mock, packaging script |
| `dist/` | Generated release zips (not committed) |

## Install from a clone

1. Copy these five folders into `World of Warcraft/_forever_/Interface/AddOns/`:
   - `FlightpathDoom`
   - `FlightpathDoom_E1`
   - `FlightpathDoom_E2`
   - `FlightpathDoom_E3`
   - `FlightpathDoom_E4`
2. Enable all five in the in-game AddOns list (the `_E*` map packs load on demand).
3. Fully restart the client on first install so WoW registers the music files.
4. Take a taxi, or type `/fpdoom`.

For controls, settings, saving, music and commands, see [`FlightpathDoom/README.md`](FlightpathDoom/README.md).

## Build and test

Requirements: `luajit`, `luac5.1`, `python3`, `zip`/`unzip`.

```bash
# from the repository root
./tests/run.sh        # syntax + manifest checks + all offline tests
./tests/package.sh    # builds dist/FlightpathDoom-<version>.zip
```

The package zip contains only the five runtime addon folders. Tests and generated `dist/` files are not committed.

## Licence and credits

- Addon and engine code: **GPL-2.0-or-later** (`FlightpathDoom/LICENSE.txt`, `FlightpathDoom/NOTICE.md`).
- Freedoom levels, textures, sounds and music: **BSD 3-Clause** (`FlightpathDoom/FREEDOOM-COPYING.txt`, credits files alongside).
- Built on Freedoom Arcade 0.3.0 by petllama, a Lua port of id Software's linuxdoom-1.10.
- No original DOOM.WAD or original id Software soundtrack is included. Not affiliated with or endorsed by id Software, Bethesda, ZeniMax, Blizzard Entertainment or the Freedoom project.
