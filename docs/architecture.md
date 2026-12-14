# Architecture

How cvemu emulates the ColecoVision in pure Rust (`crates/cvemu-core`), how its shared `forge`
chips stay synchronized, and how the front ends and tools wrap it. [The hardware](hw/README.md)
documents each subsystem in detail.

## Crates and apps

Dependencies flow strictly downward from `apps/` into `crates/cvemu-core` and shared `forge` chip
crates. `crates/cvemu-core` has `#![forbid(unsafe_code)]` and zero dependencies on front ends,
extras, threads, host clocks, or files.

| Layer | Crate / App | Owns |
|---|---|---|
| Shared chips (`forge`) | `forge-z80` | Bus-cycle-exact Zilog Z80 (all documented and undocumented opcodes, `/NMI` edge support, `/WAIT` states) |
| Shared chips (`forge`) | `forge-tms9918` | TI TMS9928A (NTSC) / TMS9929A (PAL) VDP, 16 KB VRAM, dot-exact lazy catch-up |
| Shared chips (`forge`) | `forge-sn76489` | TI SN76489 3-tone + noise PSG with READY `/WAIT` timing |
| Core | `crates/cvemu-core` | ColecoVision bus (`bus.rs`), cartridges and bank switching (`cartridge.rs`), hand controllers (`controller.rs`), built-in OS7 (`src/os7/`), `Console` API, `forge-state` savestates, and `lab::identify` |
| Standalone app | `apps/cvemu` | `forge-app` wrapper: region auto-detection, keyboard/gamepad keypad mapping, menu settings, default-built extras (`keypad`, `overscan`, `f18a` palettes), `--core` / `--control` modes |
| Core library | `apps/cvemu-libretro` | Dual-export `cdylib` (`forge-libretro` + `forge-c` v0.2 ABI) over `cvemu::CORE` with ColecoVision controller assets |
| WebAssembly | `apps/cvemu-wasm` | Zero-import `wasm32-unknown-unknown` core via `forge-wasm` over `cvemu::CORE` |
| Compatibility lab | `apps/cvemu-lab` | Unattended sweeps, `summary`, `notes`, `steady` determinism check, and result packing via `forge-sweep` |
| Developer CLI | `apps/cvemu-dev` | `run`, `shot`, `wav`, `regs`, `vram`, `verify`, `core`, `reload`, `os7` tracer, and opt-in `--features firmware` (`compare`) |

## Clocks and timing

One master crystal drives the VDP, and one third of it drives the Z80 and SN76489 (guess:
10.738635 MHz, matching Sega's SG-1000 which uses the same three chips). All timing uses exact
integer ratios (`VDP_CLOCKS = 3` per Z80 T-state):

| Domain | NTSC (TMS9928A) | PAL (TMS9929A) | Notes |
|---|---|---|---|
| Master / VDP crystal | 10.738635 MHz | 10.738635 MHz | 3 VDP input clocks per Z80 T-state |
| Z80 CPU & SN76489 | 3.579545 MHz | 3.579545 MHz | Exact cycle counter from power-on |
| Scanline | 228 Z80 cycles (684 VDP clocks) | 228 Z80 cycles (684 VDP clocks) | Dot-exact inside `forge-tms9918` |
| Frame | 262 lines (59,736 Z80 cycles, ~59.92 Hz) | 313 lines (71,364 Z80 cycles, ~50.16 Hz) | `256x192` active picture (plus border via VDP) |
| Audio sample rate | `Cv::SOUND_RATE` (PSG batch rate) | `Cv::SOUND_RATE` | Synchronized to Z80 cycle count |

## Subsystem interactions

| Pair | Interface | Who can hold up whom |
|---|---|---|
| Z80 <-> Memory | `$0000..$1FFF` OS7 ROM, `$2000..$5FFF` open bus (`$FF`), `$6000..$7FFF` 1 KB RAM mirrored 8x, `$8000..$FFFF` cartridge | Neither stalls; cartridge accesses at `$FFC0..$FFFF` switch 16 KB banks on ROMs > 32 KB |
| Z80 <-> VDP | I/O block `$A0..$BF` (even = data `$BE`, odd = control/status `$BF`) | VDP catches up to `at * 3` before every port access; no `/WAIT` stall |
| VDP <-> Z80 `/NMI` | VDP `/INT` wired directly to Z80 `/NMI` (edge-triggered) | `Bus::watch_nmi` runs before and after every control write / status read; `Bus::next_nmi` lets a halted Z80 skip straight to the next falling edge |
| Z80 <-> SN76489 | I/O writes to `$E0..$FF` (`$FF`) | SN76489 `READY` holds Z80 `/WAIT` for `psg.write(val, at).saturating_sub(2)` cycles (30 cycles on a fresh write) |
| Z80 <-> Controllers | Writes to `$80..$9F` select keypad half, `$C0..$DF` select joystick half; reads at `$E0..$FF` (`A1=0` P1 `$FC`, `A1=1` P2 `$FF`) | Immediate read; active-low lines with multiplexed keypad codes |

## Order of a frame

`Console::run_frame` advances from the end of the previous frame to the next VDP frame boundary:

1. Clear the previous frame's audio buffer and latch the new frame's controller inputs for both
   players.
2. Step the Z80 whole instructions until its cycle count reaches the frame end. Each memory and
   I/O access passes its exact T-state `at` to `Bus`.
3. Catch both the VDP and SN76489 up to the frame's final Z80 cycle so the rendered `256x192`
   picture and audio samples are complete.
4. Return the palette-indexed picture (`0..15`) and audio samples to the front end.

## What runs late and why nothing can see it

Both `forge-tms9918` (VDP) and `forge-sn76489` (PSG) run lazily: they advance only when the Z80
reads/writes their ports, polls `next_nmi`, finishes a frame, or saves state. Because `Bus`
catches the target chip up to the exact access cycle `at` before servicing any read or write, and
computes the exact future cycle of the next `/INT` falling edge (`next_nmi`), the Z80 observes the
exact same register values, wait states, and NMI timing as if every chip stepped on every T-state.

## Step-by-step walkthroughs

### 1. VDP frame interrupt to Z80 `/NMI`

1. A cartridge enables VDP frame interrupts (writing register 1 bit 5 to port `$BF`) and executes
   `HALT` or runs its main loop.
2. `forge-z80` queries `Bus::next_nmi(at)`, which asks `vdp.next_int(at * 3)` and converts the
   predicted VDP clock up via `div_ceil(3)`. A halted Z80 jumps directly to that cycle.
3. At the frame boundary, `Bus::nmi(at)` calls `watch_nmi(at)`. Because `/INT` transitioned from
   high to low, `nmi_fell` latches `true` and the Z80 pushes `PC` and jumps to `$0066` in OS7.
4. OS7's `$0066` jumps straight to the cartridge's NMI slot (`$8021`). The game's NMI handler
   reads VDP status (`IN A,($BF)`): `Bus::input` calls `watch_nmi` *before* reading status (in
   case `/INT` had just fallen), reads and clears the VDP frame flag, then calls `watch_nmi`
   *after* so `nmi_low` returns to `false`, re-arming edge detection for the next frame.

### 2. SN76489 write and Z80 `/WAIT`

1. The game (or OS7's song engine) executes `OUT ($FF),A`.
2. `Bus::output` decodes `port >> 5 == 7` and calls `psg_write(value, at)`.
3. `forge-sn76489` catches audio synthesis up to cycle `at`, latches the PSG command byte, and
   returns the number of cycles `READY` stays low (32 clocks). `Bus::psg_write` subtracts 2 cycles
   (the Z80 samples `/WAIT` 1.5 clocks into the I/O cycle) and returns those wait states to
   `forge-z80`, advancing the Z80's cycle counter accordingly.

## Savestates

Full `forge-state` envelope details, ordered section table (`CVCO`, `Z80 `, `CVBS`, `VDP `,
`SN76`), and OS7 versioning behavior are documented in [Savestates](savestates.md).
