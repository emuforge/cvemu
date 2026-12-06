# OS7: the console's own program, and ours

The ColecoVision runs an 8 KB program at $0000 to $1FFF, which Coleco called OS7. It starts the
cartridge, and games call it for video, controllers, timers, sound and the movement of objects.
Coleco's program is never used, read or listed here, and no document that rests on Coleco's own
listing or programmer's guide is used (every document of OS7's calls that was found does).

Ours rests on what games do: the calls that they make and the registers and memory that they
pass, the tables that they hand it, what they read of it as data, what they do next, and pictures
and a video of games on a ColecoVision. **An agent's general knowledge of OS7 may give the first
guess** (the owner's decision, 2026-12-05): what a routine is for, or where a variable is. A guess
is kept only when a game bears it out in our tools, and the comment says what the game shows.

It is Z80 assembly in `crates/cvemu-core/src/os7/`: `os7.s`, with `objects.s` and `helpers.s`
(from $0303), `video.s` and `pascal.s` (after os7.s's own, from $0900), `sound.s`, `enlarge.s`
(from $1480) and `font.s` included, assembled by `tools/os7.sh` (binutils for the Z80) to `os7.bin`, which is committed.
Our code goes between the doors below, and every other byte is a RET. `tools/font.py` makes its
font.

## How it is found

`cvemu-dev os7 GAME` runs a game one instruction at a time and logs every entry into OS7 from
the cartridge, with its caller, registers and the memory at HL, DE and IX at that moment; what the
cartridge reads of OS7 as data; the NMIs; who reads the controller ports; and which RAM is read
before it is written. `--calls N` prints them in order, `--patch ADDR=BYTES` tries other bytes in
OS7 (to try what a routine has to return), `--hold F-G:KEYS;H-I:KEYS` presses buttons, and
`cvemu-dev regs` shows the VDP's registers as they change. The cartridge's own code, disassembled
(`z80-unknown-coff-objdump -D -b binary -m z80 --adjust-vma=0x8000`), shows what it passes and
what it does with what comes back.

## OS7's variables

Games read and write some of OS7's variables themselves, at fixed places (a scan of the 157
retail cartridges for the addresses): $73C3 and $73C4, VDP registers 0 and 1 as last written
($73C4 in 39 games); $73C5, the VDP's status; $73C6, draw objects from the write queue; $73C7,
write sprites in the game's order; $73C8, the random numbers' state (40 games); $73EB and
$73EC, the spinners (only Pitstop and Bump 'n' Jump, which come with the steering wheel);
$73F2 to $73FB, the five tables' addresses. Ours has them there. The rest of $73B9 to $73FF is
ours, at places no game uses.

Some games keep their stack inside that RAM: Super Cobra at $73DD. A routine that such a game
calls may keep nothing of its own there, as its stack runs over it: ours of $1F6A, $1F6D and
$1F70 lost Super Cobra its picture while it kept its table and count at $73BA, and now keeps them
on the caller's stack.

## At power on

Coleco's OS7 shows a title screen before every game, and ours shows none (the owner's decision).
A game finds the VDP as that screen left it: Destructor never sets registers 2 to 6, and wrote its
option screen over its patterns at $0000 while they were 0. Ours sets the tables where $1F85 puts
them (names $1800, patterns $0000, colours $2000, sprite attributes $1B00, sprite patterns $3800)
with the display off; that the title leaves them there is a guess.

## Arguments after the CALL

The entries from $1F64 to $1FB5 take their arguments after the CALL: one word for each, the
address of its value, and the game goes on after the last word. A word $0000 stands before an
argument whose address is itself in memory, at the word after it. Only Donkey Kong and Smurf -
Rescue in Gargamel's Castle call them, and before these were written, a RET ran the words as
code (Donkey Kong's stack climbed 2 bytes at each $1FA3, whose word $70C1 is `POP BC`). Each
passes its arguments to the entry that takes the same in registers ($1F8B to $1FB8, $1FA6 to
$1FD9 ...).

## What games show, and what ours does

The table of entries is at $1F61 to $1FFD, 3 bytes each; an entry not written yet is a RET.

| Entry | What ours does | What it rests on |
|---|---|---|
| reset | silence the sound chip, clear $73B9-$73FF, $0033 at $73C8 (watched, as `$1FFD`), stack at $73B9, jump to the address at $800A if the cartridge starts with $AA55 or $55AA. No title screen (the owner's decision) | 199 of 200 cartridges start so; games that set their own stack put it under $73B9 |
| $0008-$0038, $0066 | jump to the cartridge's slots at $800C, $800F ... $801E (INT) and $8021 (NMI) | each slot holds a JP, RET or RETI in the cartridges |
| $006A, $006C | words pointing at the font's "A" and "0" | about 30 games read them and copy 26 or 10 characters from there |
| $158B-$15A2 | © ($1D), and ™ over two cells ($1E $1F) | 60 cartridges' own text has $1D before a year and $1E $1F after a title; Sewer Sam, Aquattack, Flipper Slipper, Sector Alpha and Super Cross Force copy them from $158B |
| $15A3-$18A2 | our font, ASCII $20-$7F, 8 bytes each; the small letters stand on row 5, with g, j, p, q and y below it | games copy digits from $1623, "A" from $16AB, space from $15A3; Activision Decathlon copies characters $23 to $79 back from video memory over its own variables, and runs only when row 6 of "w" and "x" is empty |
| $1FD9 | write C to VDP register B | values that fit each register |
| $1FDF, $1FE2 | copy BC bytes from HL to video memory at DE, and back, counted as Coleco's counts them: C, and B - 1 pages of 256 more when B and C are both not 0 (BC with C = 0 is B pages) | table addresses and lengths. **Watched**: Coleco's leaves HL $160 on after BC = $0260 (James Bond 007), $180 after $0280 (Q*bert), $8F8 after $09F8 (Moonsweeper), $280 after $0380 (Super Cobra), and the RAM after that as it was. James Bond lost a life at once and Q*bert stopped while ours moved all of BC; Popeye reads the font back with $02E0 into $715E, which with all of it ran over its stack, and now plays |
| $1F82 | fill DE bytes of video memory from HL with A | HL=0, DE=$4000, A=0 first in 111 games |
| $1FB8 | set where VDP table A is (0 sprite attributes, 1 sprite patterns, 2 names, 3 patterns, 4 colours) to HL | each number's addresses step as that table's do; Donkey Kong's $1F8B gives 0 to 4 with $1C00, $3800, $1800 ... |
| $1FBE, $1FBB | copy IY items of table A from number DE on, from HL, and back | Antarctic Adventure, Donkey Kong; items 4, 8, 1, 8 bytes, colours 8 in mode II |
| $1FDC | read the VDP status into A | Frogger, Decathlon, Gyruss take one NMI only without it |
| $1FFD | a random number: the word at $73C8 one bit to the left, bit 15 XOR bit 8 as the new bit 0; HL is the new word and A its low byte. The word is $0033 when the cartridge starts | **watched**: Coleco's OS7 does this in all 10,127 calls of 12 games whose values could be shown (`cvemu-dev compare --only 1FFD --watch 73C8`). Donkey Kong uses L; 40 games touch $73C8 |
| $1F79 | read controller H's half L: 0 the stick (H fire, L directions, E spinner), 1 the keypad (H the other button, L the key) | most callers pass HL=1 and compare L with $0F, "no key"; others HL=0 and test bit 6 of H; Destructor reads E |
| $1FEB | read both controllers into $73EE-$73F1 (as $1F76), then into the map at the header's $8008: a field is taken into the map only when it reads the same twice in a row, with a pair of bytes for each (what it read last, and 1 once taken) at $73D7 on, 2 a field and 10 a controller | games set $90/$9B/$9F for each controller and $0F in fields 6 and 11; 56 games answer the controller with it. **Watched**: Beamrider presses its fire button at frame 121, and Coleco's OS7 leaves $40 $00 at $73D7 and the map as it was, then $40 $01 and $40 in the map at the next call; the stick at $73D9 and the keypad at $73DF the same (`cvemu-dev compare --only 1FEB --watch 73D6`); over the lab, the games in which ours changes what comes next fell from 31 to 2 |
| $1F7C | the game option screen in graphics mode I: registers $00 $80 $06 $80 $00 $36 $07 $04, then $C0 in register 1 (display on, no frame interrupt); the font's characters as patterns at $0000, the 32 colours at $2000 all $F4 (white on dark blue), the names at $1800, the rest of video memory clear | its text is in no cartridge; a video of Donkey Kong on a ColecoVision shows its words and where they are. **Watched**: where Coleco's OS7 leaves the VDP (`cvemu-dev regs` and `vram` with `--firmware`, Donkey Kong at frame 800: only which parts of video memory are written and how). Venture keeps the patterns at $0000 and draws its empty space with character 0, and showed the $F4s that our screen in mode II left there; Mouse Trap and Carnival drew garbage the same way. Donkey Kong sets mode II and its tables itself when its game starts |
| $1FC7, $1FCD, $1FD0, $1FCA, $1FD3 | timers in the game's table, 3 bytes each: flags (bit 7 done, 6 repeats, 5 free, 4 the last slot so far, 3 long, 0-2 a long repeating timer's word in the second table), then the frames left and the frames, or for more than 255 frames the frames left as a word. Set up ($30 in the first slot; HL and DE come back swapped), start (the first free slot or one after the last; A and B its number, HL its slot), test (done: NZ and A = 1; done no more, and free if it does not repeat), free (bit 5 only), count down once a frame (every slot not free, done or not; at 0 done, and again from its frames if it repeats; a long one stays at 1) | **watched**: what Coleco's OS7 leaves in Carnival's table at $716E, Frenzy's at $7037 and Donkey Kong's at $7067 (`cvemu-dev compare --only 1FD3 --watch 716E`); over the lab, the games in which ours changes what comes next fell from 26 ($1FC7), 22 ($1FCD) and 18 ($1FD3) to 0, 1 and 2. Where a long repeating timer's word goes is a guess: no game of the lab starts one |
| $1FC1, $1FC4 | the sprite order 0 to A-1 at the header's $8004; write A sprites from the game's table at $8002 to video memory, in that order when $73C7 is set | headers: $8004 minus $8002 is 4 bytes a sprite (Beamrider 16, Pitstop 32); Donkey Kong 16 at $70D4 and its order of 16 at $70C4, A=$10 in its NMI |
| $1FE5, $1FE8 | the write queue (A entries of 3 bytes at HL); draw what is in it. With $73C6 set, $1FFA puts the object into it whole, of any kind. Its state is where Coleco's keeps it: $73CA the entries, $73CB the end's index, $73CC the start's, $73CD the end's address, $73CF the start's, $73D1 the queue's | Donkey Kong: 10 entries at $70A3, 30 bytes before its next variable, $1FE8 once in each NMI, $73C6 set. **Watched**: Carnival's queue of 15 at $7235 (`cvemu-dev compare --only 1FFA --watch 73C8`): each object queued, a group of 10 parts or a sprite, moves the end on 3 bytes and its index by 1, and the end goes back to the queue's start after the last; over the lab, the games in which ours changes what comes next fell from 14 to 0 ($1FE5) and 18 to 6 ($1FFA) |
| $1FF7, $1FFA | load an object's graphics (with carry); draw it at its status' frame, x and y | Donkey Kong's objects, below |
| $1F6A | mirror A's items DE on, BC of them, to HL on, each 8 x 8 item as it is | Donkey Kong, $27 characters from $1F to $7B, its characters facing the other way; Pitfall! mirrors its 16 x 16 sprites two items at a time and swaps their halves itself. **Watched**: the item goes through the game's work buffer (the address at $8006), read into its first 8 bytes and turned in the next 8, as Coleco's writes both (BC's Quest for Tires II, $7127 to $7136). It gives back DE past the items, BC 0 and F with Z and P/V as Coleco's shows; BC's Quest for Tires II mirrors 2 items at a time in a loop ($9D47) that ends when E reaches $70, and E moves only by what this gives back (a guess from the game's code, as Coleco's DE is not shown), so with DE as it was given it never ended and showed nothing |
| $1F6D, $1F70 | as $1F6A, each item upside down (in mode II its colours too), or turned a quarter clockwise | what they are came first from an agent's general knowledge of OS7; Chuck Norris - Superkicks draws its tree's trunk whole and even with them, and jagged without; which way the turn goes is a guess |
| $1F73 | each of BC items of table A from DE on, twice as wide and high, as four items from HL on: top left, bottom left, top right, bottom right | what it does came first from an agent's general knowledge of OS7; Montezuma's Revenge makes its letters A to Z large from $80 on, and its title is rows of those names in that order ("MONTEZUMA" is $B0 $B2 $B8 $BA ... over $B1 $B3 $B9 $BB ...) |
| $1F85 | graphics mode I, names $1800, patterns $0000, colours $2000, sprite attributes $1B00, sprite patterns $3800, display off | 72 games; after it James Bond 007 fills $10 bytes of colours at $2000 (mode I's table is 32), Evolution ends its sprites at $1B00, Pitfall! loads sprites and names through $1FBE |
| $1F7F | our font as characters $1D-$7F of the pattern table, at their ASCII codes (©, ™ at $1D-$1F) | 66 games; Pitfall II, in mode II, then reads its digits back from $0180 ($30 x 8), and draws its title in it. **Watched**: Coleco's writes characters $1D to $1F too (`cvemu-dev compare --only 1F7F` in Popeye: $20E8 to $20FB); what it writes is its own font, and ours is ours |
| $1F76 | both controllers into $73EE-$73F1: the sticks, then the keypads, as the port reads them, inverted (a bit is 1 while its line is low; bit 7 set, as the port reads it 0) | 37 games; Montezuma's Revenge compares $73F0 with $82, $88 and $83 for levels 1, 2 and 3, Chuck Norris - Superkicks with 2 and 8 for one and two players, Star Trek watches for 7 and $B; Pitfall! ANDs $73EE with $0F for its directions. These also showed that the keypad's line codes (cvemu-core's `controller::KEYPAD`) had two pairs of bits the other way round |
| $1F61, $1FD6, $1FEE, $1FF1, $1FF4 | songs, below | Donkey Kong's 13 songs; 85 to 128 games call these |
| $1F64-$1FB5 | the entries with arguments after the CALL, as above | Donkey Kong and Smurf |
| $1FA9, $1FAC | to video memory and back, with arguments after the CALL: the buffer (its address), the place in video memory, how many bytes | Zaxxon: $0000 and $8002 (its sprite table at $702B), $712B (holding $1B00), and $C3E1, the two bytes after the words, $0080; it goes on at the RET at $C3E0, and went back to its options while this was a RET |

## Doors: addresses inside OS7 that games call

Some games call addresses inside OS7, and not its table at $1F61: mostly third-party games, and a
few by the same hands (Aquattack, Sewer Sam and Blockade Runner share most of their code; so do
TOMARC the Barbarian and Word Feud). Each such address in ours is a door: a jump to the routine
that the game wants there. The registers that it passes and what it does next show which one,
mostly a routine that other games reach through the table. `os7::DOORS` lists them and tests them.

| Door | Goes to | What shows it |
|---|---|---|
| $003B | $1FFD, random numbers | Aquattack reads $73C8 after it and ANDs it with 7 and 3 |
| $01B1 | add A (signed) to the word at HL | Rocky - Super Action Boxing moves the pointer into its fighters' scripts at $7204 on by 1, 2, 3 or $FF; the fighters stood still as two small figures without it |
| $07E8, $08C0 | DE / 8, dots to characters (signed); DE = D x 32 + E, a row and a column to a place in the name table | Linking Logic turns an object's y and x into a row and a column with the first, and those into a place with the second; Rocky adds $18 to D after $08C0, for the name table at $1800 |
| $0213, $025E | $1FEE and $1FF1, songs | Aquattack: B = $0A, HL its song table; then B = a song, at its RST $20 |
| $023B | the sound off | five games call it first of all; a guess that harms none |
| $027F, $0300 | $1F61 and $1FF4, the songs once a frame | Aquattack takes no NMI and calls them in a loop until its song's area holds $FF, song over |
| $080B | B rows of C names from HL, at row D and column E (signed), only what is on the screen | Omega Race's option text, each line with its length and place before it; Destructor's 12 rows of 21; Aquattack's objects, 6 names wide, come in from the left with E = $F9 and were drawn a row lower on the right while ours wrapped (a longplay of it on a ColecoVision shows them so) |
| $114A | $1F76, both controllers into $73EE-$73F1 | Castelo reads (HL) = $73EE after it |
| $118B, $119D, $11AA | $1F79, the decoder; for controller H, the stick's half and the keypad's, A = the button | Strike It! takes L as the key; Castelo compares A with $40 |
| $18D4 | $1F82, fill video memory | HL = 0, DE = $4000, A = 0 first, in seven games |
| $18E9 | $1F85, mode I | Aquattack, Sewer Sam and Blockade Runner then put items into tables 1 to 4, which they never set up |
| $18F7 | mode II with mode I's tables, whole | TOMARC writes register 0 = 2 and calls it, and showed only the first third of its screen without it |
| $1968, $196B | wait 1,200 steps; wait HL steps of near 6,000 cycles | Aquattack moves its songs on once in a loop that waits 9 steps, so a step is near a tenth of a frame if its songs keep time (a guess); $1968 loads HL and goes on into $196B, and comes after a title or a message (2 seconds: a guess) |
| $1979 | $1F7C, the option screen | Cosmic Crisis, Meteoric Shower and Strike It! then wait for a key from 1 to 8 |
| $1B1D | $1FB8, where a table is | Blockade Runner: A = 4 with HL = $1000, A = 1 with HL = $2000 |
| $1C82 | $1FC4, write A sprites in the order at $8004 | Blockade Runner fills $7040 (its $8004) with 0 to 31, and calls it with A = $20 each frame |
| $1BA3, $1C27, $1C4F | $1FBB and $1FBE, items of a table | Sewer Sam copies the font with A = 3, DE = $1D, HL = $158B, IY = $A0 |
| $1CCA | $1FD9, a VDP register | B = 1 with C = $82, $C2, $C3 |
| $1D01, $1D3E | $1FDF and $1FE2, video memory | Strike It! reads a pattern into RAM and writes it back elsewhere |
| $1D57 | $1FDC, the VDP's status | Sewer Sam ANDs it with $80 |
| $1D5A, $1D60, $1D66 | $1F6A, $1F6D, $1F70 | the same registers; the order follows the table's (a guess) |

**$18A3 holds $FF, an empty list.** Antarctic Adventure, Cabbage Patch Kids, BC's Quest for Tires
II and The Dam Busters, after $1F7F, read a list there that ends with $FF and put the 8 bytes at
$14C3 + 8 x each entry into character $60 on. Coleco's list is not known; while ours was a RET's
$C9 they copied from far past our font and read on to $1FFF, and empty, the characters stay as
$1F7F left them. Their title screens look like Coleco's own, so the list may be the characters of
Coleco's logo (guess); those cells now show our small letters.

Two bytes are read as data: **$1D43 holds $BF and $1D47 $BE, the VDP's control and data ports.**
Subroc reads $1D43 into C and writes L, then $40 + H, with OUT (C), an address in video memory to
write to, and then its data to the port at $1D47. Buck Rogers, Star Trek, Pepper II, Spy Hunter,
Tarzan and Zaxxon read them too; while they were RETs ($C9, a controller port), none of them drew
anything (`os7::DATA`).

$07C1, $1105 and $1AE1 are still RETs: Boulder Dash jumps to $07C1 once, Blockade Runner calls
$1105 once at its start, and the ColecoVision Monitor Test calls $1AE1; what they want is not
known.

**Where our code goes matters too.** The Heist calls nothing in OS7 that the tracer sees, and yet it
stopped before its title when $1F73's code was put at $0070 to $0157: with $0100 to $0102 RETs
again, it goes on. So code goes after the songs ($1480 on), and the low addresses that no game is
known to need stay RETs. Before a routine is moved, its old and new places are compared on many
games (`tools/os7-compare.sh`).

**Boulder Dash takes its random numbers from OS7's own bytes:** each time, it adds the bytes at
two pointers that walk through $0000-$10FF ($925E). It uncovers each cave in a random order, in a
loop that takes no frames until a number fits, so what it does changes with any change to our
OS7, and only Coleco's bytes give what it does on a ColecoVision. With ours before the doors it
showed its first cave and then stopped at "PLAYER 01"; with the doors, the loop never ends and
the cave stays covered.

## Objects

An object in the cartridge is its graphics' address, then its status' address in RAM, then more
for some kinds. The graphics start with a byte whose low 4 bits are the kind; the status is the
frame (a byte), then x and y (words, y down from the top: Donkey Kong puts itself at y = $10, two
rows down, as the video has it). Donkey Kong has three kinds:

ACTIVATE ($1FF7) sets the status' frame to 0, and each part's in a group. Donkey Kong never sets
the frame of its board's objects before it draws them (it writes x and y only), and their status
RAM had other objects' frames on the board before: on the second board, the rivets' status at
$7114 had frame 2 from a barrel board object, and a rivet has two frames, so a frame past the end
was drawn as a jumble of names. Donkey Kong calls ACTIVATE only when it sets an object up.

- **0, characters:** the first character, how many, their patterns' address, then the frames'
  addresses: width and height in characters, then the names row by row. Ours loads the patterns
  in each third of the screen in mode II, and draws the names at x / 8, y / 8, the part that is
  on the screen. The high 4 bits ($F0 in all of Donkey Kong's) are not known yet.
- **3, a sprite:** its first pattern, the patterns' address, how many, and the frames' address,
  two bytes a frame (the colour, and the pattern from the first). The object has a fifth byte:
  which sprite it is. Ours writes y - 1, x, the pattern and the colour into the game's table.
- **4, a group:** the high 4 bits are how many parts, which the object lists after its status.
  For each frame two addresses: the parts' frames, and their places from the group's (x and y).
  Donkey Kong himself is one, 6 x 4 characters and a sprite.

## Songs

$1FEE gets B areas and HL, a table of 4-byte entries: a song's data and its area of 10 bytes in
RAM (Donkey Kong: 13 songs at $B6FF, 7 areas from $7235). $1FF1 starts song B, $1FF4 moves each
song on once a frame, and $1F61 sends each channel's sound to the chip; $1FD6 silences the chip and nothing else (Coleco's takes 212 cycles in every call and leaves RAM as it was: Popeye calls it before it has a song table, with its own bytes at $7020). $1F61, $1FF4 and $1FEB keep no registers, as Coleco's do not: Donkey Kong Junior's stack in its NMI reaches the 0 after its last area, and ours pushed it over
Each of Donkey Kong's 13 songs reads to its end with these rules, which an agent's general
knowledge first gave, and Coleco's OS7, watched, bears out (below):

- A note's first byte has the channel in bits 6-7 (0 noise, 1 to 3 the tones). Bit 5 set: a
  rest of the low 5 bits' frames. Bit 4: the end, and with bit 3 too, the song starts again.
- Otherwise the frequency (10 bits, low 8 first; the attenuation in the high 4 bits of the next
  byte), the length in frames, then with bit 0 a sweep of the frequency (frames a step, the
  step) and with bit 1 a sweep of the attenuation (step and count, frames a step): 4, 6, 6 or 8
  bytes. With a sweep of the frequency the length counts steps.
- Noise is laid out as a tone, with the noise's kind in the low 3 bits of the second byte, where
  a tone has its frequency's top bits (Pitfall!'s song 2).
- With a sweep of the frequency the length counts steps: Pitfall!'s song 1 has a length of 8,
  a step every 5 frames, and a sweep of the attenuation of 9 steps of 5 frames, which ends with
  the note so (40 frames).

All 12 of Pitfall!'s songs read to their end with these rules too.

### What Coleco's OS7 is seen to leave

These come from watching Coleco's OS7 run the games (`cvemu-dev compare`, the harness's
`guides/firmware.md`): at each call, ours runs the same call from the same state, and what each
leaves in the game's RAM is compared, and the RAM before the next call shows what Coleco's left.
Values that could be OS7's own bytes are never shown.

- **The state:** $7020 the song table, $7022 to $7029 a word for each channel (the noise, tones 1,
  2 and 3) with the area that it sounds, and $702A the noise's kind as last written ($FF after
  $1FEE). A channel that no area has holds $024C, which Coleco's leaves there; ours uses the same
  number to mean none, and never reads what is at that address. Ours keeps nothing else: the areas
  end with a 0 after the last (a guess: Coleco's keeps no count of them anywhere that can be seen).
  `--only 1FEE --watch 7020` in BurgerTime: after $1FEE, $7020 to $702A are the same on both sides.
- **The area** (10 bytes): 0 the song (low 6 bits) and its channel (high 2), $FF when it does not
  play; 1 and 2 where its next note is; 3 the frequency's low 8 bits; 4 the attenuation (high 4)
  and the frequency's top 2 bits; 5 the frames left (or steps, below); 6 and 7 a sweep of the
  frequency (its frames, its step); 8 a sweep of the attenuation (the step in the high 4 bits, a
  count in the low 4); 9 its frames, a step every so many (high 4) and how many are left (low 4).
- **$1FF1** gives the song's channel its area at once, and lets go of a channel that the area no
  longer has: BurgerTime starts song 15 on the noise in the area where song 9 had tone 3, and
  tone 3's word goes to none in the same call.
- **A channel keeps its area** while that area has it; when it stops, the channel goes to the first
  area that has it (a guess), or to none. The song started last is heard: BurgerTime starts song
  16 on the noise while song 15 has it, $7022 goes to song 16's area, and back to 15's when 16 ends.
- **A note's last frame** loads the next note, and the count stays 1; at the end of a song the area
  is $FF with everything else as it was (BurgerTime's songs 7 and 15).
- **A rest** leaves the attenuation $F0, and the frequency as it was.
- **A note without sweeps** sets the frequency's step and the attenuation's count to 0, and keeps
  bytes 6 and 9 (Zaxxon's song 15 keeps $11 at byte 6 from song 14's); a step of 0 is no sweep.
- **A sweep of the attenuation** runs once a frame, the note's last frame too: byte 9's low 4 bits
  count down, and at 0 come back to its high 4 bits with a step, which takes one from the count;
  the step that leaves the count 0 ends the sweep without a change (Donkey Kong's songs 4 and 6:
  its notes $82 $81 $22 $18 $1C $22 go up one in attenuation every 2 frames from the second
  frame on).
- **Noise with a sweep of the attenuation only** is 5 bytes: the first, the attenuation and kind,
  the length, the sweep; byte 3 keeps the first byte (Zaxxon's song 1, `$02 $77 $37 $00 $00`).
  Without sweeps it is laid out as a tone, 4 bytes (BurgerTime's songs 15 and 16,
  `$00 $00 $24 $05`).
- **An effect:** a note whose first byte has bit 2 set is followed by the address of a routine of
  the game's. The area becomes song $3E with the note's channel, and its bytes 1 and 2 that
  address. The routine is called with HL at the note after the effect and A the song, then the
  code 7 bytes after it with IX the area, in the same call and once each frame after; it sets the
  area's frequency and attenuation itself. Zaxxon's song 2 is one such note, `$C4 $25 $C6`, its
  engine: its routine at $C625 is `ld ($728B), hl; ld ($728D), a; ret`, and Coleco's leaves
  $C21B and 2 there; the code at $C62C sets the area's bytes 3, 4, 6 and 7 at once. Turbo,
  Destructor and The Dukes of Hazzard have such routines. How an effect ends is not known: these
  play until the game writes $FF over the area.

Over the 148 games of the lab, the games in which ours of $1FF1 changes what the game does next
fell from 89 to 4, of $1FF4 from 54 to 6 and of $1FEE from 84 to 2 (`tools/firmware.py rank`).
One call is still not understood: BurgerTime's $1FF1 of song 16 at frame 1409 leaves its area $FF
in Coleco's, where the same call later starts it.

Global state is at $7020-$702A: the games that play songs keep that free (Donkey Kong's work
buffer ends at $701F and its controller map starts at $702B, as do five others').

## Known differences

- **BC's Quest for Tires II** plays, and some of its cliff shows letters of our font where Coleco's
  shows the cliff: characters from $34 to $53 and from $68 differ, which the mirroring loop
  above reads and writes. What else it needs back from $1F6A is not known.

## Not written yet

- The kinds of objects that Donkey Kong does not have, $1F88, $1F8E, $1F97, and the three doors
  above that are still RETs.
