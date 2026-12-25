# Flightpath Doom

Play a full Doom-engine game while your gryphon flies you across Azeroth.

Flightpath Doom is a standalone addon for **WoW Forever 1.60** (Interface 16001). It bundles **Freedoom: Phase 1** (36 maps, four episodes) and a Lua port of id Software's Doom engine, drawn with WoW's own UI textures. Take a taxi, click Continue or New Game on the card, and play until you land.

This is the real Doom engine and Freedoom's freely licensed levels, art and sounds. It is not the original DOS executable or the original DOOM.WAD.

## Install

1. Close the game.
2. Copy these five folders into `World of Warcraft/_forever_/Interface/AddOns/`:
   - `FlightpathDoom`
   - `FlightpathDoom_E1`
   - `FlightpathDoom_E2`
   - `FlightpathDoom_E3`
   - `FlightpathDoom_E4`
3. Start the game and make sure all five are enabled in the AddOns list. The four `_E*` folders are load-on-demand map packs; the addon loads each episode's maps only when you need them.
4. Log in. The addon needs no setup. Take a flight, or type `/fpdoom`.

An installable zip is produced in `dist/FlightpathDoom-<version>.zip`.

## Flying

- When a taxi flight starts, the **Flightpath Doom** card opens. It starts paused and does not take your keyboard.
- **Continue** resumes your saved run for this character. **New Game** opens the episode and difficulty menus. **Not now** closes the card for the rest of that flight; type `/fpdoom` if you change your mind.
- After you click Continue, New Game, or Resume, the game captures the keyboard while you play. **Esc**, **Enter**, or **P** pauses the game, releases the keyboard, and shows the pause card.
- When you land, progress is saved, the keyboard is released, and the window closes.
- Entering combat, entering a loading screen, logging out or reloading also saves where possible, releases the keyboard, and closes the window.
- Your mouse is never blocked outside the game window. A click on a button, a drag of the title bar or a drag of the bottom-right resize grip works normally. While you are actively playing, keys go to Doom instead of your character; release them with Esc, Enter or P.
- The window opens at a responsive size: the game view is about 72% of the screen's UI height, keeping Doom's 4:3 viewport. At a standard 1080p UI scale that is roughly a 1037 × 778 game area in a 1045 × 810 window. Use the bottom-right **//** grip to resize by dragging, or `/fpdoom size <400-1600>` for an exact width. `/fpdoom size auto` returns to the responsive size, and `auto` is recalculated when UI scale or resolution changes.

Clicking **Not now** or the window's X while a flight is in progress keeps it closed for the rest of that flight. On the next flight the card opens again (unless `/fpdoom autoopen off` is set).

## Controls

The default **fps** layout is the usual WASD shooter setup adapted to what a WoW addon can do:

| Action | Keys / mouse |
| --- | --- |
| Move forward / back | W / S |
| Strafe left / right | A / D |
| Look / turn | **Hold the right mouse button and move the mouse** |
| Fire | Left mouse button (hold to repeat); Left Ctrl also works |
| Use, open doors, press switches | E or Space (F also works) |
| Weapons | 1 to 7, or mouse wheel to cycle owned weapons |
| Walk instead of run | Hold Shift (always-run is on by default) |
| Automap | Tab or M |
| Automap zoom | + / -, or mouse wheel while the map is open |
| Pause and release the keyboard | Esc, Enter, P or Pause/Break |
| Continue from level stats or the episode ending | Use, Fire, or Enter |
| Menus | W / S or Up / Down to move, Enter / Space / Left Ctrl to choose, Esc or Backspace to go back |

The arrow keys (move and turn), Alt + Left/Right strafing, Ctrl fire and Space use remain available as fallback bindings if you prefer the older style. Q/E no longer turn in the default layout, so E can be Use.

**Why hold right mouse to look?** WoW addons cannot lock, hide or recentre the mouse cursor; `SetCursorPosition` is restricted. Holding the right mouse button is WoW's own camera gesture and the closest a normal addon can get to mouselook. Left mouse and right mouse work together, so you can turn while firing. Mouse-look sensitivity defaults to **2.5** (raised from the sluggish 1.0 in earlier versions); tune it with `/fpdoom sens <0.1-10>`.

If you play on AZERTY or have rebound your movement keys, use `/fpdoom keys azerty` or `/fpdoom keys wow`; the latter reads your character's current WoW movement binds and action-button keys. `/fpdoom keys qwerty` is still accepted as an alias for `/fpdoom keys fps`.

## Settings window

Open **Flightpath Doom Settings** from the **...** button in the title bar, the **Settings** button on the flight/pause card, or:

```text
/fpdoom settings
```

(`/fpdoom options` is an alias. Running the command again, or clicking the X, closes the panel.)

If the game is running when you open Settings, it first pauses, saves, releases the keyboard and stops music; closing Settings leaves you on the pause card so you can Resume deliberately. The panel is modal and never captures the keyboard itself.

| Section | Controls |
| --- | --- |
| Controls | **Mouse look sensitivity** slider (0.1–10.0, step 0.1; drag or use the mouse wheel over the track), **Key layout** (FPS / AZERTY / WoW), **Always run** |
| Audio | **Music** on/off, **Sound effects** on/off. Volume follows WoW's own Music and SFX volume sliders; an addon cannot set per-sound volume. |
| Window & display | **Window size** Auto/Custom, **Game width** slider (400–1600, 10-unit steps; dragging switches to Custom and resizes live), **Render detail** (Auto / High / Low), **FPS readout**, **Reset to centre** |
| Flights & gameplay | **Auto-open card on takeoff**, **Auto-close on landing** |
| Data | **Reset run** (click once to arm, again to confirm; clears this character's run and episode marks), **Reset to defaults** (account settings only; saved runs are kept) |

Every control applies immediately and is saved with your settings. Slash commands made while the panel is open are reflected in it, and controls in the panel behave the same as their slash-command equivalents. Landing with auto-close on or entering combat closes the panel safely along with the game window.

## Saving

- Progress is saved separately for each character (name and realm). Settings such as window size, key layout, detail, sound and auto-open/auto-close are account-wide.
- A run is checkpointed in memory about every two seconds while you are alive in a level, and whenever you pause, close the window, land, enter combat, leave the world, log out or reload.
- WoW writes SavedVariables to disk when you log out or reload. A game crash or forced disconnect can lose progress made since your last logout/reload.
- Landing on the level-summary screen advances past the stats and checkpoints the start of the next level, so finishing a level is not lost. Landing on the final episode screen marks that episode as cleared and clears the active run save.
- Progress is refused while the Doom player is dead; the previous checkpoint is kept.
- `/fpdoom reset` asks for confirmation (`/fpdoom reset confirm`) and then clears this character's run and episode marks.

## Commands

All commands accept `/fpdoom` (alias `/fpd`).

| Command | Effect |
| --- | --- |
| `/fpdoom` | Open the card, or save and close the window (closes Settings if it is open) |
| `/fpdoom settings` | Open or close the Settings window (`options` is an alias) |
| `/fpdoom help` | List commands |
| `/fpdoom autoopen on\|off` | Open the card automatically when a flight starts (default on) |
| `/fpdoom autoclose on\|off` | Save, release keys and close on landing (default on). When off, landing leaves a paused card open |
| `/fpdoom keys fps\|azerty\|wow` | Choose the keyboard layout (`qwerty` is an alias for `fps`) |
| `/fpdoom size auto` | Return to the responsive default size (about 72% of screen UI height) |
| `/fpdoom size <400-1600>` | Set a custom window width; height keeps a 4:3 game viewport |
| `/fpdoom detail auto\|high\|low` | Render detail: auto, 320 columns or 160 columns |
| `/fpdoom fps` | Toggle the frame-rate and column-count readout in the title bar |
| `/fpdoom sound` | Toggle sound effects |
| `/fpdoom music` | Toggle the Freedoom soundtrack (default on) |
| `/fpdoom sens <0.1-10>` | Set mouse-look sensitivity (right mouse held; default 2.5) |
| `/fpdoom run` | Toggle always-run (hold Shift to walk) |
| `/fpdoom save` | Checkpoint right now when there is something to save |
| `/fpdoom reset [confirm]` | Clear this character's run and cleared-episode marks |
| `/fpdoom resetpos` | Put the window back in the centre of the screen |
| `/fpdoom status` | Show current phase, flight state, save and settings |
| `/fpdoom debug taxi on\|off\|auto` | Simulate a flight starting or ending, to test the automation without waiting for a taxi |

With `wow` keys, an action WoW leaves unbound (or binds only with a modifier) keeps its QWERTY key, and action-button keys select weapons 1 to 7. E and F use doors and switches unless a WoW movement or action binding already owns that key; Space always uses.

The bottom-right **//** grip resizes the window live by dragging. A drag switches to a custom width (400 to 1600 UI units); a plain click does not change the size. The card's title, buttons and hints scale with the window so they stay proportionate. Moving the window still uses the title bar, and `/fpdoom resetpos` re-centres it.

Existing settings are migrated automatically: the old fixed 640 width becomes `auto`, the old `qwerty` layout becomes `fps`, the old 1.0 mouse-look sensitivity becomes the new 2.5 default, and explicitly chosen custom sizes, custom sensitivities and other preferences are kept.

## Performance and detail

The renderer draws walls, floors, sprites and the HUD as WoW textures in a window. By default detail is **auto**: the addon starts at 320 render columns. If rendering costs more than about 15 ms per frame for two seconds, it drops to 160 columns for the rest of the session. A fresh session that starts at low (because a previous session was slow) tries high again once frames have stayed under 6 ms for eight seconds; if it drops back, it stays low for that session. You can override this with `/fpdoom detail high` or `/fpdoom detail low`.

`/fpdoom fps` shows the measured game frame rate and current column count, which is useful when tuning size and detail.

## Sound and music

Sound effects use Freedoom's effects through `PlaySoundFile`. Per-sound distance volume is not available; distant sounds are skipped.

The soundtrack is Freedoom's own music: 36 map tracks plus the intermission and finale pieces, rendered to Ogg Vorbis and bundled in `music/` (about 36 MB). Each level plays its matching track, the level-summary screen plays the intermission track, and the episode ending plays the victory track.

- Music starts when a level begins and stops on pause, landing, combat, loading screens, closing the window or leaving the world.
- `PlayMusic` loops the track for as long as it is active. Pausing stops it, so resuming restarts the current track from the beginning rather than from the paused position.
- `/fpdoom music` toggles the soundtrack; the choice is saved account-wide.
- Playback uses WoW's **Music** channel, so it follows your in-game Music volume slider and plays through the Music output device. Sound effects use the SFX channel.
- WoW registers addon music files when the client starts. After installing or updating to a version that adds music, **fully restart the client**; `/reload` alone may not make the new tracks audible.
- If the client cannot start a track, the addon reports it once in chat and keeps running without music.

## Limitations

- Targets WoW Forever 1.60 only. The TOC interface is 16001.
- There is no minimap button or optional dependency; `/fpdoom` and the flight card are the entry points.
- The original DOOM.WAD and original Doom art, levels and sounds are not supported or included.
- The window is not integrated with flight timers from other addons. It detects real flights with `UnitOnTaxi` and a short debounce.
- WoW addon Lua runs on the UI thread. On very slow machines, use a smaller window or `/fpdoom detail low`.
- The cursor cannot be locked or hidden by an addon, so mouse-look requires holding the right mouse button. Free cursor motion over the game can hit the screen edge and is therefore not used as the look control.
- Music cannot be paused mid-track by the WoW API; pausing/stopping the game stops the track and resuming restarts it from the beginning. Track loudness is controlled by WoW's Music volume, not a per-track volume.
- The bundled soundtrack adds about 36 MB to the addon; the rest of the addon is unchanged.

## Credits and licence

Flightpath Doom is built on **Freedoom Arcade 0.3.0** by petllama (https://github.com/petllama/FreedoomArcade), a Lua port of id Software's linuxdoom-1.10 with a WoW texture renderer. Freedoom Arcade is licensed under the GNU GPL, version 2 or later. Freedoom's levels, art, sounds and music are by the Freedoom project and its contributors (https://freedoom.github.io/) under the BSD licence.

The bundled soundtrack is Freedoom 0.13.0's D_* map/intermission/victory music, rendered from its MIDI data with FluidSynth and the FluidR3_GM SoundFont (MIT licence, Frank Wen) and encoded as Ogg Vorbis. Track authors are listed in `FREEDOOM-CREDITS-MUSIC.txt`.

The engine and this addon are distributed under the **GNU GPL, version 2 or later**; see `LICENSE.txt`. Freedoom's licence and credits are in `FREEDOOM-COPYING.txt`, `FREEDOOM-CREDITS.txt` and `FREEDOOM-CREDITS-MUSIC.txt`. Details of what changed from upstream, and corresponding-source information, are in `NOTICE.md`. The addon ships its complete Lua source alongside the assets.

Flightpath Doom is not affiliated with or endorsed by id Software, Bethesda, ZeniMax, Blizzard Entertainment or the Freedoom project.
