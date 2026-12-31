# Using cvemu

How to run ColecoVision games, use the hand-controller keypad on keyboard or gamepad, configure
settings, manage savestates, and run cvemu across supported platforms.

## Starting a game

cvemu opens ColecoVision cartridge images in `.col`, `.rom`, or `.bin` format, directly or inside
`.zip` archives. No BIOS file is required: cvemu includes its own built-in OS7 replacement and
character font.

- **Graphical picker:** start `cvemu` with no arguments (from your desktop menu, Finder/Dock on
  macOS, or the app icon on Android/iOS) to open a native file picker.
- **Command line:**

```sh
cvemu path/to/game.col [options]
```

Common command-line options (shared across `forge-app` emulators):

| Option | Effect |
|---|---|
| `--data-dir DIR` | Override the data folder (settings, controls, states, screenshots) |
| `--fullscreen` | Start in fullscreen and save the setting |
| `--volume N` | Set output volume (`0` to `100`) for this run |
| `--state N\|FILE` | Start directly from savestate slot `0`..`9` or a `.state` file |
| `--log LEVEL` | Log verbosity: `off`, `error`, `warn`, `info` (default), `debug`, `trace` |
| `--frames N` | Exit after `N` frames (for automated runs) |
| `--screenshot-at N` | Save a screenshot at frame `N` |
| `--screenshot-dir DIR` | Directory for screenshots (default: `screenshots/` in the data folder) |
| `--control[=PATH]` | Open a local Unix control socket alongside the window |
| `--core` | Run front-end core mode over stdin/stdout |
| `--install-desktop` | Install the Linux desktop entry and icon in `~/.local/share` |
| `--install-libretro DIR` | Copy the bundled libretro core and `.info` file into `DIR` |
| `--version`, `--help` | Print build version/commit or command-line help |

## Controls

Up to two ColecoVision hand controllers are supported through `forge-app`, with keyboard support
for port 1. All bindings can be customized in the menu's **Controls** page and are saved to
`controls.txt`.

### Emulator hotkeys

| Key / Input | Action |
|---|---|
| `F1`, `Escape`, or gamepad Guide button | Open or close the menu (pauses the game) |
| `F2` / `F4` | Save / load state in the current slot |
| `F6` / `F7` | Previous / next savestate slot (`0` to `9`) |
| `Tab` (hold) | Fast forward |
| `F11`, `Alt+Enter`, or double-click | Toggle fullscreen |
| `F12` | Save a JPEG screenshot |

**Reset game** in the menu presses the ColecoVision hardware reset button (resetting the Z80 so
OS7 starts the cartridge again).

### Default hand-controller mapping

| Gamepad (by position) | Keyboard (Port 1) | ColecoVision control |
|---|---|---|
| D-pad / Left stick | Arrow keys or `W A S D` | Joystick (`up`, `down`, `left`, `right`) |
| South / East | `Z` / `X` | Left fire / Right fire |
| West / North | `1` / `2` (top row or numpad) | Keypad `1` / `2` |
| `L1` / `R1` | `3` / `4` | Keypad `3` / `4` |
| `R2` / `L3` / `R3` | `6` / `7` / `0` | Keypad `6` / `7` / `0` |
| Unbound by default (use keyboard or overlay) | `5`, `8`, `9` | Keypad `5`, `8`, `9` |
| Select / Start | `-` or Numpad `.` / `=` or Numpad `Enter` | Keypad `*` (`star`) / `#` (`hash`) |
| `L2` (hold) | (bindable) | On-screen 3x4 keypad overlay (`keypad`) |

### On-screen keypad overlay

Hold `L2` (left trigger) on either player's gamepad to display a translucent 3x4 keypad overlay
(`1`..`9`, `*`, `0`, `#`). Move the highlight with the D-pad or left stick and press South
(`left_fire`) to press the selected key. Select (`*`) and Start (`#`) remain directly active while
the overlay is open.

## Settings

Press `F1`, `Escape`, or the gamepad Guide button in standalone mode to open the shared
`forge-app` mini-frontend pause menu. It supports gamepad, keyboard, mouse, and touch navigation
across 16 languages (matching the OS locale automatically), with DPI-aware landscape and portrait
layouts, ten savestate slot cards with thumbnails, and categorized display, audio, core, controls,
and touch settings.

The menu contains shared `forge-app` settings (Fullscreen, Aspect, VSync, Show FPS, Volume) plus
the ColecoVision and extra settings below (defined in `apps/cvemu/src/lib.rs`):

| Setting | Values (default first) | Applies | Notes |
|---|---|---|---|
| Region | `Auto`, `NTSC`, `PAL` | On reset | `Auto` reads region tags from the filename and defaults to NTSC (TMS9928A, 59.92 Hz) |
| Controller Type | `Standard`, `Super Action`, `Wheel`, `Roller Controller` | Immediately | Menu option hook; core currently emulates standard hand controllers |
| Spinner Sensitivity | `1` to `10` (default `5`) | Immediately | Menu option hook for future spinner/wheel support |
| Overscan Crop | `Off`, `Small`, `Medium`, `Large` (`overscan` extra) | Immediately | Crops outer TV overscan borders |
| Keypad Opacity | `Low`, `Medium` (default), `High`, `Opaque` (`keypad` extra) | Immediately | Transparency of the `L2`-held 3x4 keypad overlay |
| Color Palette | `TMS9918 Standard`, `F18A Vivid`, `Warm CRT` (`f18a` extra) | Immediately | Selects the 16-color VDP RGBA palette |
| F18A Enhanced VDP | `Off`, `On` (`f18a` extra) | Immediately | Menu option hook; extended F18A VDP registers are not yet wired in `forge-tms9918` |
| Remove 4-Sprite Limit | `Off`, `On` (`no_sprite_limit` extra) | Immediately | Menu option hook; sprite-limit override is not yet wired in `forge-tms9918` |
| Super Game Module | `Auto`, `On`, `Off` | On reset | Menu option hook; SGM extra RAM and AY-3-8910 are planned |

When `Overscan Crop` is `Off` and neither keypad overlay is open, cvemu writes RGBA pixels
directly from the 16-color palette table into screen memory with zero intermediate copies.

## Data directory and savestates

Default location: `$XDG_DATA_HOME/cvemu` (or `~/.local/share/cvemu`) on Linux, standard app data
paths on macOS and Windows, and app-private storage on Android and iOS.

| Path | Contents |
|---|---|
| `settings.txt`, `controls.txt` | Saved menu settings and controller bindings (`name = value`) |
| `screenshots/` | JPEG screenshots captured with `F12` |
| `states/<game id>/` | Ten savestate slots (`slot0.state`..`slot9.state`) and thumbnail images |

See [Savestates](savestates.md) for the exact `forge-state` envelope and section layout.

## Platform notes and the emuforge ecosystem

- **Linux (x86-64 and arm64, glibc and musl):** Portable `.AppImage` and `.tar.gz` packages.
- **macOS (universal arm64 + x86-64):** Unpack `cvemu.app` from the `.zip`. Pre-releases are
  ad-hoc signed; allow once in Privacy & Security or remove `com.apple.quarantine`.
- **Windows (x86-64):** Portable `.zip` with `cvemu.exe` (static MSVC CRT).
- **Android (arm64):** Signed `.apk` and `cvemu_libretro_android.so` zip for RetroArch.
- **iOS (arm64):** Unsigned/ad-hoc `.ipa` and `cvemu_core.framework` zip.
- **WebAssembly (`wasm32`) and [wasmemu](https://emuforge.org/web/):** Zero-import `cvemu.wasm`
  module paired with `forge`'s shared `emuforge-worker.mjs` runtime and `wasmemu-ui.wasm`
  in-game overlay. Published automatically to the `stable` and `nightly` channels at
  `wasmemu.emuforge.org` for embedding with `<emuforge-player>` or bundling with `wasmemu-pack`.
- **[emuforge frontend](https://emuforge.org/frontend/):** Multi-system desktop and mobile app
  that fetches cvemu's SHA-256-verified `forge-c` core on demand and shares saves and savestates
  with standalone builds.
- **[emuserver](https://emuforge.org/server/):** Self-hosted library server that plays your games
  in any browser via WebAssembly or streams them from the server, pairs with the emuforge app for
  native playback, and syncs saves and savestates across devices.
- **Libretro and `forge-c` (`apps/cvemu-libretro`):** Dual-export dynamic library
  (`cvemu_libretro.so`, `.dylib`, `.dll`, or `_android.so`) exporting both the libretro ABI
  (`retro_*`) and emuforge's native `forge-c` C ABI (`emuforge_*`), bundled with
  `cvemu_libretro.info` and platform RetroArch install scripts.
