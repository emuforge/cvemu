# OS7: the console's own program, and ours

The ColecoVision runs an 8 KB program at $0000 to $1FFF, which Coleco called OS7. It starts the
cartridge, and games call it for video, controllers, timers, sound and the movement of objects.
Coleco's program is never used, read or listed here. **Ours is written only from what games do**
(the owner's decision, 2026-12-05): the calls that they make and the registers and memory that they
pass, what they read of it as data, what they do next, and pictures and a video of games on a
ColecoVision. No document of OS7's calls is used: every one that was found rests on Coleco's own
listing or programmer's guide.

It is Z80 assembly in `crates/cvemu-core/src/os7/os7.s`, assembled by `tools/os7.sh` (binutils
for the Z80) to `os7.bin`, which is committed. `tools/font.py` makes its font.

## How it is found

`cvemu-dev os7 GAME` runs a game one instruction at a time and logs every entry into OS7 from
the cartridge, with its caller, registers and the memory at HL, DE and IX at that moment; what the
cartridge reads of OS7 as data; the NMIs; who reads the controller ports; and which RAM is read
before it is written. `--calls N` prints them in order, `--patch ADDR=BYTES` tries other bytes in
OS7 (to try what a routine has to return), `--hold F-G:KEYS` presses buttons, and `cvemu-dev regs`
shows the VDP's registers as they change.

## What games show, and what ours does

The table of entries is at $1F61 to $1FFD, 3 bytes each; an entry not written yet is a RET.

| Entry | What ours does | What it rests on |
|---|---|---|
| reset | silence the sound chip, clear $73B9-$73FF, stack at $73B9, jump to the address at $800A if the cartridge starts with $AA55 or $55AA. No title screen (the owner's decision) | 199 of 200 cartridges start so; games that set their own stack put it under $73B9 |
| $0008-$0038, $0066 | jump to the cartridge's slots at $800C, $800F ... $801E (INT) and $8021 (NMI) | each slot holds a JP, RET or RETI in the cartridges |
| $006A, $006C | words pointing at the font's "A" and "0" | about 30 games read them and copy 26 or 10 characters from there |
| $15A3-$18A2 | our font, ASCII $20-$7F, 8 bytes each | games copy digits from $1623, "A" from $16AB, space from $15A3 |
| $1FD9 | write C to VDP register B | values that fit each register |
| $1FDF | copy BC bytes from HL to VRAM at DE | table addresses and lengths |
| $1F82 | fill DE bytes of VRAM from HL with A | HL=0, DE=$4000, A=0 first in 111 games |
| $1FB8 | set where VDP table A is (0 sprite attributes, 1 sprite patterns, 2 names, 3 patterns, 4 colours) to HL | each number's addresses step as that table's do |
| $1FBE | copy IY items of table A from number DE on, from HL | Antarctic Adventure, Donkey Kong; items 4, 8, 1, 8 bytes, colours 8 in mode II |
| $1FDC | read the VDP status into A | Frogger, Decathlon, Gyruss take one NMI only without it |
| $1F79 | a random number in HL and A (our own LFSR) | different games use L, H or A, and loop until they get one they want |
| $1FEB | read both controllers into the map at the header's $8008 | games set $90/$9B/$9F for each controller and $0F in fields 6 and 11; 56 games answer the controller with it |
| $1F7C | the game option screen, in graphics mode II, patterns at $2000 and colours at $0000, display on, no frame interrupt | its text is in no cartridge; a video of Donkey Kong on a ColecoVision shows it; Donkey Kong keeps that mode and those tables |
| $1F9A | turn the frame interrupt on (guess) | Donkey Kong calls it, with nothing of its own, right after turning the display on |
| $1FC7, $1FCD, $1FD0, $1FCA, $1FD3 | timers: set up in the game's tables, start (HL frames, A repeats), test, free, count down once a frame | what 20 games pass; Carnival asks again every 35 to 40 frames |

## Not written yet

- **Sound:** $1FEE (HL a table of 4-byte entries: song data and its RAM), $1FF1 (start a song),
  $1F61 and $1FF4 (once a frame, nothing passed); Donkey Kong's $1FB2 looks like $1FEE.
- **Sprites:** $1FC4 and $1FE8, once a frame in Donkey Kong's NMI with HL an order list that
  changes each frame (the header's $8004 pointer), DE its sprite table in RAM and A=$10.
- **Objects:** $1FF7 and $1FFA in pairs over 6-byte definitions in the cartridge (a pointer to
  graphics, a pointer to RAM, $FF $BF); $1FA3, called in a loop with DE a table of the game's own
  handlers (Donkey Kong's stack climbs 2 bytes each time it calls it, so it takes or leaves a word
  on the stack); $1F64, $1F67, $1F8B, $1F91, $1F94, $1FA0, $1FA6, $1FAF, $1FB5 (Donkey Kong passes
  HL=$73C6, inside OS7's own RAM, so the real OS7's variables have places that games know).
- $1F85, $1F7F (called before games load mode II graphics without writing register 0), $1FD6,
  $1FE2, $1FFD, $1F76, and the addresses that a few games call directly (`os7::CALLED_DIRECTLY`):
  Omega Race calls $080B 19 times.
