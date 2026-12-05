# The console

A Z80, TI's TMS9918A video chip with 16 KB of its own memory, TI's SN76489 sound chip, 1 KB of RAM, an
8 KB ROM with the console's program (OS7), two controller ports, the cartridge slot and an expansion
port. The video and sound chips are those of Sega's SG-1000, and cvemu uses sgemu's crates for them and
for the Z80.

**Where the facts are from.** No document of the console's wiring was used. What is here is what games
show: where they keep their variables and their stack, which ports they write and read, and where they
end each frame's work. Each guess is marked so in `crates/cvemu-core/src/bus.rs`.

## Clocks

The Z80 and the sound chip at 3.579545 MHz, and the video chip's crystal at three times that (guess: as
on the SG-1000; no ColecoVision document read so far says). NTSC machines have the TMS9928A (262 lines,
59.92 frames a second), PAL machines the TMS9929A (313 lines, 50.16).

## Memory

| Address | What | What shows it |
|---|---|---|
| $0000-$1FFF | OS7, ours ([OS7](os7.md)) | games call it, and read some of its bytes |
| $2000-$5FFF | the expansion port: nothing here, which reads $FF (guess) | |
| $6000-$7FFF | 1 KB of RAM, seen again in each 1 KB (guess for all but $7000-$73FF) | games keep their variables at $7000 to $73FF, and their stack below $7400 |
| $8000-$FFFF | the cartridge ([cartridges](cartridges.md)) | every cartridge starts with its header at $8000 |

The RAM holds 0 at power on (guess).

## Ports

Told apart by the address's bits 7 to 5, so that each port answers in its whole block of 32 (guess):

| Ports | Write | Read |
|---|---|---|
| $80-$9F | both controllers' keypad half answers | $FF |
| $A0-$BF | the video chip: data on even ports, control on odd ($BE, $BF) | the same: data, and the status |
| $C0-$DF | both controllers' joystick half answers | $FF |
| $E0-$FF | the sound chip ($FF) | a controller: the first on even ports ($FC), the second on odd ($FF) |

Games write the video chip at $BE and $BF, the sound chip at $FF, and read the controllers at $FC and
$FF after a write to $80 or $C0. Some read the video chip's port numbers from OS7 itself first
([OS7](os7.md)).

## `/NMI`

**The video chip's `/INT` is the Z80's `/NMI`,** and `/INT` of the Z80 has nothing on it. Games end
each frame's work in their NMI routine, which the cartridge's header points to, after they turn the
video chip's frame interrupt on. `/NMI` takes an edge: the frame's interrupt comes once, when `/INT`
falls, and a game that reads the status register in its NMI routine lets it rise again for the next
frame. The bus looks at `/INT` before and after each access that can move it, so that a fall is not
lost when the same instruction reads the status and clears it ([Architecture](../architecture.md)).

## The reset button

It resets the Z80 (guess: that it resets nothing else). OS7 then starts the cartridge again.
