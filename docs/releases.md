# Releases

Versioned release notes for cvemu. Per-game test results live in the
[compatibility database](https://emuforge.org/emulators/cvemu/compatibility/).

## 0.1.2

Shared `forge` runtime upgrade bringing the new standalone mini-frontend pause menu, cross-platform
savestate handling, Android performance hints, and `wasmemu` WebAssembly runtime integration.

- **Shared mini-frontend pause menu:** standalone builds on desktop and mobile now use `forge-app`'s
  in-game pause overlay with 16-language localization (matching OS locale automatically), DPI-aware
  landscape and portrait layouts, savestate slot cards with thumbnails, and mouse, keyboard,
  gamepad, and touch navigation.
- **Cross-platform savestates:** `forge-state` and `forge-app` now support section peek/skip and
  `EMUFORG` auto-unpack for seamless savestate sharing across standalone, `emuforge` frontend,
  `emuserver`, and `wasmemu`.
- **Android performance hints:** picks up `forge-app`'s Android ADPF `APerformanceHint` frame-pacing
  hints.
- **WebAssembly and `wasmemu`:** integrates `forge`'s shared `emuforge-worker.mjs` runtime, 180 ms
  audio ring-buffer latency cap, `soundRate` reporting on every audio packet, `wasmemu-ui.wasm`
  overlay support, and automatic publishing to `wasmemu.emuforge.org`'s `stable` channel.
- **Developer CLI and docs:** `cvemu-dev --help` now exits cleanly with status 0, `tools/check.sh`
  runs the `bins` verification step, and documentation covers the full emuforge ecosystem
  (`emuforge` frontend, `emuserver`, and `wasmemu`).

## 0.1.1

The same emulation as 0.1.0, with the newer shared app and core interface from `forge`.

- **Smaller downloads:** the Linux programs, libraries and AppImages have no debug information. CI keeps
  it apart, for reading crash reports.
- **Every button has a default key,** also one that a gamepad does not have.
- **For front ends:** core interface 0.3. A page is told the exact shape of the picture, so a game in a
  browser looks as it does in the app.
- **The app** looks at gamepads less often while there is none, which uses less of the processor.

## 0.1.0 - Alpha baseline

First alpha baseline release of cvemu, our pure-Rust ColecoVision emulator core and multi-platform
app suite under MPL-2.0.

### Supported console and formats

- **Console:** ColecoVision (NTSC TMS9928A at 59.92 Hz and PAL TMS9929A at 50.16 Hz).
- **File formats:** `.col`, `.rom`, and `.bin` headerless cartridge images, directly or inside
  `.zip` archives (up to 32 KB flat ROM and up to 1 MB 16 KB bank-switched MegaCarts).
- **No BIOS dump required:** cvemu includes our own Z80 assembly OS7 replacement and original
  character font (`crates/cvemu-core/src/os7/`), verified call-by-call at the boundary via
  `forge-firmware`.

### Published platforms and packages

- **Linux (`x86_64` and `aarch64`, both `glibc` 2.28+ and `musl`):** standalone `.AppImage` and
  `.tar.gz`, `cvemu-lab` tarball, and dual-export libretro + `forge-c` zip.
- **macOS (`universal` arm64 + x86-64):** `cvemu.app` zip and dual-export libretro + `forge-c`
  zip with RetroArch install script.
- **Windows (`x86_64`):** portable `cvemu.exe` zip (static MSVC CRT) and dual-export libretro +
  `forge-c` zip with RetroArch install script.
- **Android (`arm64`):** signed `.apk` and dual-export `cvemu_libretro_android.so` zip.
- **iOS (`arm64`):** unsigned/ad-hoc `.ipa` and `cvemu_core.framework` zip.
- **WebAssembly (`wasm32`):** zero-import `cvemu.wasm` bundle (`emuforge-wasm.mjs` and
  TypeScript definitions) with native ROM and `.zip` loading.

### Implemented hardware and firmware

- **Z80 CPU (`forge-z80`):** all documented and undocumented instructions, bus-cycle-exact, with
  edge-triggered `/NMI` wired to the VDP's `/INT`.
- **TMS9928A / TMS9929A VDP (`forge-tms9918`):** all video modes (including undocumented modes),
  16 KB VRAM, hardware sprite limits and flags, dot-exact lazy catch-up.
- **SN76489 PSG (`forge-sn76489`):** TI 3-tone + noise sound chip with READY `/WAIT` stalls on
  Z80 writes.
- **Built-in OS7 replacement:** jump table, doors, song/sound-effect player, timers, controller
  polling, VDP write queue, game option screen setup, and VRAM/RAM block transfers verified at the
  boundary without copying or disassembling Coleco's ROM.
- **Controllers:** two standard ColecoVision hand controllers (joystick, left/right fire buttons,
  and 12-key keypad multiplexed across the joystick and keypad halves).

### Core and app features

- Ten savestate slots per game with deterministic `forge-state` serialization, fast forward, JPEG
  screenshots, native file picker, and automatic NTSC/PAL region detection from filename tags.
- Full keyboard keypad support (number row and numpad), customizable gamepad bindings, and a
  default-built `L2`-held 3x4 on-screen keypad overlay for both players.
- Default-built app extras (zero overhead when `Off`): `Overscan Crop`, `Keypad Opacity`, and
  alternate 16-color palettes (`TMS9918 Standard`, `F18A Vivid`, `Warm CRT`).
- Dual-export `apps/cvemu-libretro` (`retro_*` + `forge-c` v0.2 `emuforge_*` ABI) with bundled
  ColecoVision controller SVG/layout assets.

### Known limitations

- Rewind is not yet available in `forge-app`.
- Some rarely called OS7 routines still return immediately, and cartridges that hash OS7 ROM bytes
  observe cvemu's bytes rather than Coleco's (details in [OS7](hw/os7.md)).
- Super Action Controller spinners/extra buttons, Driving Module wheel, Roller Controller, Super
  Game Module (extra RAM and AY-3-8910), F18A enhanced VDP registers, 4-sprite-limit override, and
  cartridge EEPROM boards are not yet implemented in the core (menu option hooks are in place for
  several of them).

### Links

- [Using cvemu](using.md)
- [Status](status.md)
- [Features](features.md)
- [Architecture](architecture.md)
- [Savestates](savestates.md)
- [Releasing](releasing.md)
- [Attribution](../ATTRIBUTION.md)
- [Compatibility database](https://emuforge.org/emulators/cvemu/compatibility/)

## 0.0.1

Initial tagged release introducing the dual-export `forge-c` v0.2 + libretro ABI, ColecoVision
controller layout assets, standard options and default-built extras, and multi-platform CI
packaging (Linux x86-64 glibc, universal macOS, Windows x86-64, Android arm64, and WebAssembly).
Linux arm64, Alpine musl, and iOS arm64 packages were added immediately afterward for `0.1.0`.
