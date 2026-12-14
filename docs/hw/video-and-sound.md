# Video and sound

The ColecoVision uses Texas Instruments' TMS9928A (NTSC) / TMS9929A (PAL) video display processor
and SN76489 programmable sound generator - the same chips used in Sega's SG-1000. cvemu shares
forge's `forge-tms9918` and `forge-sn76489` crates (full chip references live in sgemu's
[VDP](https://emuforge.org/emulators/sgemu/docs/hw/vdp/) and
[PSG](https://emuforge.org/emulators/sgemu/docs/hw/psg/) documentation).

## Video: TMS9928A (NTSC) and TMS9929A (PAL)

- **Interface:** I/O block `$A0..$BF`, canonical ports `$BE` (VRAM data read/write, `A0 = 0`) and
  `$BF` (control/register write and status read, `A0 = 1`).
- **Memory and modes:** 16 KB dedicated VRAM (`$0000..$3FFF`), supporting Graphics I, Graphics II,
  Multicolor, Text, and undocumented hybrid modes, 32 hardware sprites with 4-sprites-per-line limit,
  5th-sprite status index, and sprite collision flag.
- **Timing:** `256x192` active resolution, dot-exact lazy catch-up at `3` VDP clocks per Z80
  T-state (`262` lines / ~59.92 Hz NTSC; `313` lines / ~50.16 Hz PAL).
- **Interrupt wiring:** VDP `/INT` drives the Z80's `/NMI` pin ([The console](console.md#nmi)).
- **Palettes:** Core emits 4-bit color indices (`0..15`). `apps/cvemu` maps them using TI's
  standard palette (`TMS9918 Standard`), or optional `F18A Vivid` and `Warm CRT` presets.

### Register summary (`$BF` write pair: value, then `$80 | reg`)

| Register | Purpose |
|---|---|
| `R0` | Mode bit `M3` (Graphics II), external video |
| `R1` | 16 KB VRAM select, blank/display enable (bit 6), frame interrupt enable `IE` (bit 5), `M1`/`M2`, sprite size (`16x16`), sprite magnification (`2x`) |
| `R2` | Name table base (`value * $0400`) |
| `R3` | Color table base (`value * $0040`, or bit 7 mask in Graphics II) |
| `R4` | Pattern generator table base (`value * $0800`, or bit 2 mask in Graphics II) |
| `R5` | Sprite attribute table base (`value * $0080`) |
| `R6` | Sprite pattern generator base (`value * $0800`) |
| `R7` | Text foreground color (bits 7..4) and backdrop/border color (bits 3..0) |

## Sound: TI SN76489

- **Interface:** I/O writes to `$E0..$FF` (canonical port `$FF`).
- **Channels:** 3 programmable 10-bit square-wave tone generators plus 1 periodic/white noise
  channel (15-bit LFSR on TI's SN76489), each with 4-bit logarithmic attenuation (`0` loudest to
  `15` silent).
- **Bus timing:** Writing a byte asserts SN76489 `READY` low for 32 clocks; `Bus::psg_write`
  returns `psg.write(value, at).saturating_sub(2)` `/WAIT` cycles to `forge-z80`.
- **OS7 integration:** Many cartridges pass song/SFX command tables to OS7, which drives the
  SN76489 during each frame's NMI update ([OS7 songs](os7.md#songs)).

## Step-by-step walkthrough: OS7 VDP write and song update

1. During the NMI handler, a cartridge calls OS7's VDP register/VRAM routines (`$1FD9`, `$1FDF`)
   or writes ports `$BF`/`$BE` directly.
2. Each port access catches `forge-tms9918` up to `at * 3` VDP clocks before applying the write,
   so VRAM timing and sprite flags match the exact beam position.
3. The cartridge calls OS7's sound update (`$1F61` / `$1FF4`), which steps active song channels and
   issues `OUT ($FF),A` bytes to `forge-sn76489`, catching audio synthesis up to cycle `at` and
   charging `/WAIT` cycles to the Z80.

## Sources

- **Texas Instruments**, *TMS9918A/TMS9928A/TMS9929A Video Display Processors Data Manual*.
- **Texas Instruments**, *SN76489AN Digital Complex Sound Generator Data Sheet*.
- Chip research credited in `forge`'s `forge-tms9918` and `forge-sn76489` crates.

## Known gaps and guesses

- SN76489 `READY` -> Z80 `/WAIT` wiring is marked as a guess matching SG-1000 timing.
- F18A enhanced VDP features, removing the 4-sprites-per-line hardware limit, and the Super Game
  Module's AY-3-8910 sound chip are not wired yet.
