# Architecture

How cvemu is put together, and how its parts run and talk to each other. [The hardware](hw/README.md)
has a page for each part.

## The parts

| Crate | What it is |
|---|---|
| `forge-z80` | The Zilog Z80, exact to each bus cycle. It knows no console. |
| `forge-tms9918` | TI's TMS9918A video display processor (TMS9929A for PAL), drawn late and exact to the dot. |
| `forge-sn76489` | The SN76489 sound chip, made in batches. |
| `cvemu-core` | The ColecoVision: the bus, the cartridge and its board, the controllers, our OS7 (`src/os7/`, Z80 assembly, with `os7.bin` committed), and the frame. |
| `apps/cvemu` | The app: forge's `forge-app`, told what the ColecoVision is. It is also the core that a front end of several cores takes. |
| `apps/cvemu-libretro` | The libretro core: forge's adapter over the same core, with nothing of cvemu's own. |
| `apps/cvemu-dev`, `apps/cvemu-lab` | Tools without a window: pictures, sound, the OS7 tracer, and the compatibility lab ([Development](development.md)). |

The chip crates are forge's, written for sgemu, whose SG-1000 has the same three chips. `cvemu-core` has
no window, sound device, clock or file. It takes the buttons for a frame, and gives the picture, the
sound and its state. The same game, settings and buttons give the same output on every machine.

## Time

One crystal drives the video chip, and a third of it drives the Z80 and the sound chip (guess: as on
the SG-1000, 10.738635 MHz; no ColecoVision document read so far says). So all time is in whole numbers
of the crystal's clocks: a Z80 cycle is 3 of them, and a line of the video chip 684, or 228 Z80 cycles.
A frame is 262 lines on NTSC and 313 on PAL, 59.92 and 50.16 a second. The core counts time in Z80
cycles from power on; the video chip counts its own clocks, three for each.

## A frame

`Console::run_frame` runs from where the last frame ended to the end of the picture, where the video
chip's frame flag rises. In order:

1. The sound of the last frame is cleared, and the controllers' buttons are set for this frame. They do
   not change within it.
2. **The Z80 runs whole instructions** until its cycle count reaches the frame's end. Each access names
   the T-state that it is in, and the bus answers it (below).
3. The video chip is caught up to the Z80's last cycle, which finishes the picture, and so is the sound
   chip.
4. The front end takes the picture (256 × 192 colour numbers and the palette) and the sound.

## How the parts talk

- **The Z80 and memory:** OS7 at $0000 to $1FFF, 1 KB of RAM at $6000 to $7FFF, the cartridge at $8000
  to $FFFF. An access to the cartridge can choose a bank, on a board that has them
  ([the console](hw/console.md), [cartridges](hw/cartridges.md)).
- **The Z80 and the video chip:** two ports, data and control, and video memory only through them. Before
  each access, the video chip is caught up to that cycle.
- **The video chip and the Z80's `/NMI`:** the video chip's `/INT` is wired to `/NMI`, which takes an
  edge. The bus looks at `/INT` before and after each access that can move it, and a fall is latched,
  so that a read of the status register that clears the flag in the same instruction does not lose it.
  forge's Z80 asks the bus only when a fall can next come (`Bus::next_nmi`), and a halted Z80 skips to it.
  Nothing drives the Z80's `/INT`.
- **The Z80 and the sound chip:** a write to its port. The chip's READY holds the Z80 on `/WAIT`, as on the
  SG-1000 (guess).
- **The Z80 and the controllers:** a write chooses which half of both controllers answers, the joystick or
  the keypad, and two ports read them ([controllers](hw/controllers.md)).

## What runs late

The video chip and the sound chip run only when the Z80 reaches them, or at the end of the frame. They
then catch up to the cycle of that access, so what the Z80 sees is what it would see if they had run
with it. Nothing else runs on its own.

## Pictures, sound and savestates

- The picture is the video chip's colour numbers, with the palette that forge's crate gives.
- The sound is the sound chip's samples for the frame.
- A savestate is all of the console, in forge's `forge-state`: the core's section `CVCO`, the bus's
  `CVBS`, and the chips' own. A test fails when their layout changes, so that the version of a changed
  section goes up. A state saved at any frame goes on the same as the run it came from.
- **OS7 is part of the console, and not of the state:** it is in the binary. A state from a build with
  another OS7 loads, and goes on with this build's.
