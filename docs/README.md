# cvemu

cvemu is a ColecoVision emulator core written in pure Rust. A cartridge file is all it needs: the
console's own BIOS program (OS7) and font are cvemu's own, so no Coleco ROM dump is required.

These pages are built from the `docs/` folder of [the repository](https://github.com/emuforge/cvemu)
at `main`. Per-game test results live in the
[compatibility database](https://emuforge.org/emulators/cvemu/compatibility/), never in these pages.

## Ecosystem

cvemu runs standalone and across the broader [emuforge](https://emuforge.org) ecosystem:

- **[emuforge frontend](https://emuforge.org/frontend/):** one multi-system app for Linux, macOS,
  Windows, Android, and iOS that downloads verified `forge-c` cores on demand and shares battery
  saves and savestates with standalone builds.
- **[emuserver](https://emuforge.org/server/):** self-hosted server for your own game library with
  in-browser play, server streaming, cross-device save sync, and pairing with the emuforge app.
- **[wasmemu](https://emuforge.org/web/):** embeddable WebAssembly player and static packager
  serving cvemu's `stable` and `nightly` browser cores at `wasmemu.emuforge.org`.

## Using and building

- **[Using cvemu](using.md)**: running games, keyboard and gamepad keypad controls, menu settings, extras, savestates, and platform notes.
- **[Status](status.md)**: what subsystems and apps are implemented, commandments remaining, and known gaps.
- **[Features](features.md)**: emuforge base features, ColecoVision hardware coverage, and optional extras.
- **[Development](development.md)**: building, `tools/check.sh`, `cvemu-dev`, OS7 development and boundary watching, and `cvemu-lab`.
- **[Releasing](releasing.md)**: CI workflows, published artifacts for each platform, and local release builds.
- **[Releases](releases.md)**: versioned release notes starting from the `0.1.0` alpha baseline.

## Design

- **[Architecture](architecture.md)**: crates, clocks, memory/port maps, subsystem interactions, `/NMI` edge handling, and walkthroughs.
- **[Performance](performance.md)**: bit-exact optimization rounds, invariant proofs, verification, and measured frame times.
- **[Savestates](savestates.md)**: `forge-state` file envelope, ordered section table (`CVCO`, `Z80 `, `CVBS`, `VDP `, `SN76`), and compatibility rules.
- **[How it was made](how-it-was-made.md)**: owner decisions, agent work, how our OS7 was constructed and boundary-verified, and caveats.

## Hardware and formats

- **[The hardware](hw/README.md)**: system map linking [The console](hw/console.md),
  [Cartridges](hw/cartridges.md), [Video and sound](hw/video-and-sound.md),
  [Controllers](hw/controllers.md), and [OS7, the console's own program](hw/os7.md).

cvemu is our own implementation written from public hardware documentation, tests, and boundary
observations under the Mozilla Public License 2.0 (`MPL-2.0`). Full credits are in
[Attribution](../ATTRIBUTION.md). No game or Coleco ROM data is included.
