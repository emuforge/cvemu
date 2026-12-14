# Features

What the emuforge base, ColecoVision hardware emulation, and optional extras cover today.

## The base

| Feature | State |
|---|---|
| Standalone app (`forge-app`), menu, 10 savestate slots, JPEG screenshots, audio, gamepads | Done (Linux, macOS, Windows, Android, iOS) |
| Dual-export Libretro and `forge-c` core (`apps/cvemu-libretro`) | Done |
| Zero-import WebAssembly core (`apps/cvemu-wasm`) | Done |
| Compatibility lab (`apps/cvemu-lab`) | Done |
| Developer CLI, OS7 tracer, and `forge-firmware` boundary watcher (`apps/cvemu-dev`) | Done |
| Fast forward | Done (`forge-app`) |
| Rewind | Planned (shared in `forge`) |
| System RAM exposure (`Console::system_ram`) | Done |
| Cartridge saves (EEPROM boards) | Planned (no retail cartridge has saves) |

## Console hardware

| Hardware | State |
|---|---|
| Headerless `.col`, `.rom`, and `.bin` cartridges (and inside `.zip`) | Done |
| NTSC (TMS9928A, 262 lines, 59.92 Hz) and PAL (TMS9929A, 313 lines, 50.16 Hz) | Done |
| Built-in OS7 replacement and original font (no Coleco BIOS dump required) | Done (active; see [OS7](hw/os7.md) for remaining edge cases) |
| Flat ROM cartridges up to 32 KB and 16 KB bank-switched MegaCarts up to 1 MB | Done |
| Two standard hand controllers (joystick, left/right fire buttons, 12-key keypad) | Done |
| Super Action Controller, steering wheel, and roller controller | Planned (menu option hooks present) |
| Super Game Module (extra RAM and AY-3-8910 via `forge-ym2149`) | Planned (menu option hook present) |
| Expansion-port modules (Atari 2600 adapter, ADAM) | Out of scope for now |

## Default-built extras

All extras live in the app layer (`apps/cvemu`, zero dependencies in `crates/cvemu-core`), are
enabled by default in published builds, and carry zero runtime overhead when off:

| Extra feature | Setting | Purpose |
|---|---|---|
| `keypad` (`forge-keypad`) | Keypad Opacity | Translucent `L2`-held 3x4 keypad overlay for Player 1 and Player 2 |
| `overscan` (`forge-extra-overscan`) | Overscan Crop | Crops outer TV overscan borders (`Off`, `Small`, `Medium`, `Large`) |
| `f18a` | Color Palette, F18A Enhanced VDP | Alternate `F18A Vivid` and `Warm CRT` 16-color palettes (active); F18A enhanced VDP toggle is a menu hook awaiting VDP support |
| `no_sprite_limit` | Remove 4-Sprite Limit | Menu hook awaiting sprite-limit override support in `forge-tms9918` |
