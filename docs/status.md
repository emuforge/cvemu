# Status

What is implemented today and what is not. [Roadmap](../ROADMAP.md) describes upcoming work.
Per-game test results belong strictly in the
[compatibility database](https://emuforge.org/emulators/cvemu/compatibility/), never here.

## The console

| Subsystem | Crate | State |
|---|---|---|
| Z80 CPU | `forge-z80` | Implemented: all documented and undocumented instructions, bus-cycle-exact, with edge-triggered `/NMI` driven by the VDP ([The console](hw/console.md)) |
| Video chip (TMS9928A / TMS9929A) | `forge-tms9918` | Implemented: all modes (including undocumented modes), 16 KB VRAM, sprites with limits and flags, NTSC (262 lines, 59.92 Hz) and PAL (313 lines, 50.16 Hz), dot-exact lazy catch-up ([Video and sound](hw/video-and-sound.md)) |
| Sound chip (SN76489) | `forge-sn76489` | Implemented: TI SN76489 3 tone channels + noise, batch-rendered, READY `/WAIT` cycle stall on Z80 writes ([Video and sound](hw/video-and-sound.md)) |
| Memory and I/O ports | `crates/cvemu-core` | Implemented: 8 KB OS7 ROM (`$0000..$1FFF`), 1 KB main RAM mirrored across `$6000..$7FFF`, cartridge at `$8000..$FFFF`, VDP/PSG/controller I/O decoding ([The console](hw/console.md)) |
| Cartridges | `crates/cvemu-core` | Implemented: headerless `.col`/`.rom`/`.bin` up to 32 KB flat ROM plus 16 KB bank-switched boards up to 1 MB (`$FFC0..$FFFF`) ([Cartridges](hw/cartridges.md)) |
| Controllers | `crates/cvemu-core` | Implemented: two standard hand controllers (joystick, left/right fire buttons, 12-key keypad multiplexed across two halves) ([Controllers](hw/controllers.md)) |
| Built-in OS7 replacement | `crates/cvemu-core` | Implemented: our own Z80 assembly OS7 (`src/os7/`) and original font, verified call-by-call at the boundary via `forge-firmware`; unimplemented routines and known differences are listed in [OS7](hw/os7.md#known-differences) |
| Savestates | `crates/cvemu-core` | Implemented: full console state in `forge-state` (`CVCO` v1, `Z80 ` v1, `CVBS` v1, `VDP ` v1, `SN76` v1) ([Savestates](savestates.md)) |

## The app

| App | Crate | State |
|---|---|---|
| Standalone app | `apps/cvemu` | Implemented on `forge-app`: Linux (x86-64/arm64, glibc/musl), universal macOS, Windows x86-64, Android arm64, iOS arm64; keyboard and gamepad keypad support, 10 savestate slots, fast forward, default-built extras (`keypad`, `overscan`, `f18a` palettes) |
| Libretro and `forge-c` core | `apps/cvemu-libretro` | Implemented: dual-export dynamic library (`retro_*` + `forge-c` C ABI `emuforge_*`) with bundled ColecoVision controller SVG/layout assets |
| WebAssembly core | `apps/cvemu-wasm` | Implemented: zero-import `wasm32-unknown-unknown` core via `forge-wasm` |
| Compatibility lab | `apps/cvemu-lab` | Implemented on `forge-sweep`: unattended sweeps, `summary`, `notes`, `steady` determinism check, and result packing |
| Developer CLI | `apps/cvemu-dev` | Implemented: `run`, `shot`, `wav`, `regs`, `vram`, `verify`, `core`, `reload`, `os7`, plus opt-in `--features firmware` (`compare`, `--firmware`) |

## Commandments not kept yet

Against [emuforge's ten commandments](https://github.com/emuforge/harness/blob/main/guides/commandments.md):

| | Missing |
|---|---|
| 1. The interface | Settings and controller mappings live in `apps/cvemu/src/lib.rs` over `cvemu-core`; `Region` and `Super Game Module` apply on reset |
| 2. One binary | Standalone binaries and dual-export libretro/`forge-c` libraries are packaged separately by forge's release scripts |
| 4. Controls | Full gamepad remapping and controller extras have not yet been end-to-end tested with physical hardware by a player |
| 5. The base | Rewind is not yet implemented in `forge-app` |
| 8. Standard build and speed | No automated CI speed benchmark gate yet, and whole-app performance has not been measured on modest hardware |
| 9. Tested in every mode | CI has no ROM files, so `cvemu-lab`, `--core`, and libretro/Wasm gameplay checks run locally rather than in CI |

## Known gaps and guesses

Each guess is marked `"guess"` in the code with what it rests on:

- **OS7:** Some rarely called OS7 routines still return immediately (`RET`), and a subset of
  routines remain marked as guesses agreed on by tested games ([OS7](hw/os7.md#not-written-yet)).
  Games that checksum or hash OS7 ROM bytes for randomness (for example *Boulder Dash*) observe
  different byte values than on Coleco's original ROM.
- **Console wiring guesses:** Master crystal frequency (10.738635 MHz, matching SG-1000), power-on
  RAM fill (`0x00`), open-bus value (`0xFF`), 32-port I/O block decoding, SN76489 `/WAIT` cycles,
  and the hardware reset button resetting only the Z80 ([The console](hw/console.md)).
- **Controller bit guesses:** Up vs Down assignment on bits 0 and 2, and idle state of bits 4 and 5
  ([Controllers](hw/controllers.md)).
- **MegaCart bank-switching:** 16 KB bank-switching at `$FFC0..$FFFF` for ROMs larger than 32 KB
  is implemented from public descriptions rather than a hardware manual.
- **Unimplemented peripherals and menu hooks:** Super Action Controller speed roller and extra
  buttons, Driving Module steering wheel, Roller Controller trackball, Super Game Module (extra
  RAM and AY-3-8910), F18A enhanced VDP registers, TMS9918 4-sprite-per-line limit override,
  cartridge EEPROM saves, and expansion-port modules (Atari 2600 adapter, ADAM). Menu hooks for
  `Controller Type`, `Spinner Sensitivity`, `F18A Enhanced VDP`, `Remove 4-Sprite Limit`, and
  `Super Game Module` are declared in `apps/cvemu` ahead of core wiring.
