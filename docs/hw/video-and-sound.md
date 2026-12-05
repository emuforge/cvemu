# Video and sound

The ColecoVision has the same video and sound chips as Sega's SG-1000, and cvemu uses forge's crates
for them, which were written for sgemu. Their pages in sgemu say what each does and where its facts are
from: [the video chip](https://emuforge.org/emulators/sgemu/docs/hw/vdp/) and
[the sound chip](https://emuforge.org/emulators/sgemu/docs/hw/psg/). The crates' READMEs in
[forge](https://github.com/emuforge/forge) credit the research that they rest on.

## The video chip

TI's TMS9928A on NTSC machines and the TMS9929A on PAL, with 16 KB of its own memory: all of its
modes, the undocumented ones too, sprites with their limits and flags, and its colours, drawn to the dot.
Its `/INT` is the Z80's `/NMI` ([the console](console.md#nmi)). The two ports are $BE (data) and $BF
(control).

OS7 sets the chip up for each game: the modes, and where its five tables are in video memory (sprite
attributes, sprite patterns, names, patterns and colours). Many games ask OS7 to do that, to fill and
copy video memory, and to write its registers ([OS7](os7.md)).

## The sound chip

TI's SN76489: three tones, noise and four volumes, written at port $FF. Its READY holds the Z80 on
`/WAIT` while it takes a byte, as on the SG-1000 (guess: the console's wiring is not in what was read).
OS7 plays the games' songs on it, from tables that the games hand it ([OS7](os7.md#songs)).

Not there: the Super Game Module's AY-3-8910.
