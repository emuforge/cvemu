# ColecoVision games

cvemu plays games for Coleco's ColecoVision from `.col`, `.rom`, and `.bin` cartridge files (or a
`.zip` containing one), on NTSC and PAL machines. **No BIOS dump is needed:** the console's own
program (OS7) and font are cvemu's own, so a game file is all that is required. See
[Status](status.md) and [How it was made](how-it-was-made.md).

## Where it comes from

cvemu is **our own implementation, written from public documentation, tests, and boundary
observations**, rather than a port of another emulator. Its chips are forge's Z80 (`forge-z80`),
TMS9918A/TMS9929A (`forge-tms9918`), and SN76489 (`forge-sn76489`), originally written for sgemu
from **Texas Instruments**' video and sound data sheets, **Zilog**'s Z80 manual, and the hardware
research of **Charles MacDonald**, **Sean Young**, **Karl Guttag**, **Patrik Rak**, **Maxim**, and
others. Controller wiring rests on **Jay Tilton**'s controller port documentation.
[The credits](../ATTRIBUTION.md) list each source, with our thanks.

## What we added

- **Built-in OS7 replacement (no BIOS needed):** written in Z80 assembly from what cartridges call
  and read, with our own font (`tools/font.py`), and verified call-by-call at the boundary against
  a developer's own console dump using `forge-firmware` without ever disassembling or copying
  Coleco's ROM. Songs, timers, controller polling, VDP write queues, game option screens, and
  VRAM/RAM copies match Coleco's boundary behavior ([OS7](hw/os7.md)).
- **Bus-cycle-exact console:** cycle-exact Z80 with edge-triggered `/NMI` wired to the VDP's
  `/INT`, dot-exact TMS9928A/TMS9929A rendering, SN76489 `/WAIT` bus stalls, and 16 KB bank-switched
  cartridge support up to 1 MB ([Architecture](architecture.md)).
- **Keypad accessibility and app extras:** direct keyboard number-row/numpad keys, gamepad button
  bindings, an `L2`-held 3x4 on-screen keypad overlay for both players, alternate TMS9918/F18A/Warm
  CRT palettes, and overscan crop ([Using cvemu](using.md)).
- **Cross-platform builds and cores:** standalone apps for Linux (x86-64/arm64, glibc/musl),
  universal macOS, Windows x86-64, Android arm64, and iOS arm64; dual-export libretro + `forge-c`
  core libraries; zero-import WebAssembly (`wasm32`); plus `cvemu-lab` and `cvemu-dev`
  ([Releasing](releasing.md)).
