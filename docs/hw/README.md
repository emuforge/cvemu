# The hardware

How the ColecoVision's hardware, cartridge formats, and OS7 firmware work, and how cvemu emulates
them in pure Rust. Each page documents its register or memory layout, public sources, walkthroughs,
and every known gap or guess. [Architecture](../architecture.md) explains how the parts run
together.

## Hardware map

```text
  +-------------------------------------------------------------------+
  |  Zilog Z80 CPU (3.579545 MHz)         Built-in OS7 ($0000-$1FFF)  |
  |  [forge-z80 / console.md]             [os7.md]                    |
  +----------+-------------+-----------------------+------------------+
             |             |                       |
   +---------+---+   +-----+-------+        +------+------------------+
   | 1 KB RAM    |   | Cartridges  |        | Expansion ($2000-$5FFF) |
   | $6000-$7FFF |   | $8000-$FFFF |        | open bus ($FF)          |
   | [console.md]|   | [cartridges]|        +-------------------------+
   +-------------+   +-------------+
             |
   +---------+----------------------------------------+---------------+
   | I/O Bus (A7..A5 block decode)                    |               |
   |  $A0-$BF: TMS9928A/9929A VDP (/INT -> Z80 /NMI)  | [video-and-   |
   |  $E0-$FF write: SN76489 PSG (READY -> Z80 /WAIT) |  sound.md]    |
   |  $80-$9F / $C0-$DF write + $E0-$FF read:         | [controllers] |
   |    2x Hand controllers (joystick + 12-key pad)   |               |
   +--------------------------------------------------+---------------+
```

## Subsystems

- **[The console](console.md):** master crystal, clocks, memory map, I/O port blocks, `/NMI` edge
  wiring, and reset behavior.
- **[Cartridges](cartridges.md):** `.col`/`.rom`/`.bin` files, `$8000` cartridge header, flat ROMs
  up to 32 KB, and 16 KB bank-switched MegaCarts up to 1 MB.
- **[Video and sound](video-and-sound.md):** TI TMS9928A/TMS9929A VDP (`forge-tms9918`) and TI
  SN76489 PSG (`forge-sn76489`).
- **[Controllers](controllers.md):** two hand controllers (joystick, left/right fire buttons,
  12-key keypad) multiplexed across two halves on one I/O port per player.
- **[OS7, the console's own program](os7.md):** our own Z80 assembly OS7 replacement, jump table,
  doors, song/timer/VDP/controller ABI, and boundary observations.
