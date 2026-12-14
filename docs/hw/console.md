# The console

The ColecoVision pairs a Zilog Z80 CPU, TI's TMS9928A (NTSC) or TMS9929A (PAL) video display
processor with 16 KB of VRAM, TI's SN76489 sound generator, 1 KB of static RAM, an 8 KB console
ROM (OS7), two controller ports, a cartridge slot, and an expansion port. Because the CPU, video
chip, and sound chip match Sega's SG-1000, cvemu shares `forge-z80`, `forge-tms9918`, and
`forge-sn76489`.

## Clocks

| Domain | Rate | Relationship | Notes |
|---|---|---|---|
| VDP master crystal | 10.738635 MHz | Master (guess: matches SG-1000) | 3 VDP input clocks per Z80 T-state |
| Z80 CPU | 3.579545 MHz | Master / 3 | Bus-cycle-exact via `forge-z80` |
| SN76489 PSG | 3.579545 MHz | Master / 3 | Ready `/WAIT` stalls Z80 writes |
| NTSC frame (TMS9928A) | ~59.92 Hz | 262 lines x 228 Z80 cycles = 59,736 cycles | 192 active lines, `256x192` |
| PAL frame (TMS9929A) | ~50.16 Hz | 313 lines x 228 Z80 cycles = 71,364 cycles | 192 active lines, `256x192` |

## Memory map (`crates/cvemu-core/src/bus.rs`)

Decoded by the top 3 address bits (`address >> 13`, 8 KB blocks):

| Address range | Target | Notes |
|---|---|---|
| `$0000..$1FFF` | OS7 ROM (8 KB) | Built-in replacement ([OS7](os7.md)); writes ignored |
| `$2000..$5FFF` | Expansion port | Unpopulated here; reads return `$FF` (`OPEN_BUS`, guess) |
| `$6000..$7FFF` | Main RAM (1 KB) | Mirrored across all eight 1 KB slices (`address & $03FF`, guess outside `$7000..$73FF`); cartridges keep variables at `$7000..$73FF` and stack below `$7400`; power-on fill `0x00` (guess) |
| `$8000..$FFFF` | Cartridge slot (32 KB) | Starts with cartridge header at `$8000` ([Cartridges](cartridges.md)); reads and writes trigger MegaCart bank switching on ROMs > 32 KB |

## I/O port map

Decoded by address bits `A7..A5` (`port >> 5`), so each device answers across its 32-port block
(guess):

| Port range | Write | Read | Canonical ports used by games |
|---|---|---|---|
| `$00..$7F` | Ignored | `$FF` (`OPEN_BUS`) | Unused |
| `$80..$9F` | Select keypad + right-fire half on both controllers | `$FF` | `$80` |
| `$A0..$BF` | VDP: `A0 = 0` VRAM data, `A0 = 1` control/register | VDP: `A0 = 0` VRAM data, `A0 = 1` status | `$BE` (data), `$BF` (control/status) |
| `$C0..$DF` | Select joystick + left-fire half on both controllers | `$FF` | `$C0` |
| `$E0..$FF` | SN76489 PSG (returns `/WAIT` cycles) | Controller port: `A1 = 0` Player 1, `A1 = 1` Player 2 | `$FF` (PSG write), `$FC` (P1 read), `$FF` (P2 read) |

## `/NMI`

The VDP's `/INT` output is wired directly to the Z80's edge-triggered `/NMI` pin (nothing drives
the Z80's maskable `/INT` pin).

1. When the VDP enters vertical blank (line 192) and register 1 bit 5 (`IE`) is set, `/INT` pulls
   low.
2. `Bus::watch_nmi(at)` runs before and after every VDP status read (`$BF`) and control write
   (`$BF`), and whenever `forge-z80` checks `Bus::nmi(at)`.
3. A high-to-low transition (`low && !nmi_low`) latches `nmi_fell = true`. Even if an instruction
   reads VDP status on the exact cycle `/INT` falls (clearing the flag in the same access), calling
   `watch_nmi` before the read ensures the edge is never lost.
4. `Bus::nmi` consumes and clears `nmi_fell`, vectoring the Z80 to `$0066` (which in OS7 jumps to
   the cartridge's NMI slot at `$8021`). Once the game reads VDP status, `nmi_low` clears so the
   next frame's edge will fire cleanly.

## Reset button

Pressing Reset calls `Cpu::reset()`, resetting the Z80 program counter to `$0000` so OS7 restarts
the cartridge (guess: other hardware registers are left as they were, rather than power-cycled).

## Sources

- **Zilog**, *Z80 CPU User Manual* (via `forge-z80`).
- **Texas Instruments**, *TMS9918A/TMS9928A/TMS9929A Data Manual* and *SN76489 Data Sheet*.
- Empirical cartridge behavior (memory/port usage observed across ColecoVision cartridges).

## Known gaps and guesses

- Master clock frequency (10.738635 MHz), power-on RAM contents (`0x00`), open-bus byte (`$FF`),
  full 32-port I/O block mirrors, Z80-only hardware reset, and SN76489 `/WAIT` wiring are marked as
  guesses in `crates/cvemu-core/src/bus.rs`.
- Expansion port hardware (Super Game Module RAM/AY-3-8910, Atari 2600 adapter, ADAM) is not
  implemented.
