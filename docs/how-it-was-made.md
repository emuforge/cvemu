# How it was made

AI agents wrote cvemu together with a person, in December 2026. It is not a port of another emulator.
Its chips were there already: forge's Z80, TMS9918A and SN76489, written for sgemu, as the SG-1000 has
the same three. **What was new was the console's own program, OS7,** and that is most of this page. It is
for people who want to do the same for another console, or who want to check how it was done.

The general rules are in [the harness](https://github.com/emuforge/harness/blob/main/guides/from-scratch.md).
[The credits](../ATTRIBUTION.md) name the people whose research it rests on.

## What the person decided, and what agents did

| The person (an owner of emuforge) | Agents |
|---|---|
| to write it from scratch, under **MPL-2.0**, with forge's chips | the survey of what is known of the console and of OS7, and where each document comes from |
| **that OS7 is written from what games do,** as every document of OS7's calls that was found rests on Coleco's confidential guide or its listing | the tools that watch games call OS7, and the routines that they showed |
| later, **that agents may use what they know of OS7 from their training as a first guess,** which a game then has to bear out; never a listing, a disassembly, the ROM, or another emulator | wrote each guess down as one, and kept it only when a game showed it |
| our own font, in the same cells, and no title screen before a game | drew the font (`tools/font.py`) |
| which game to work on, with videos of games on a ColecoVision and savestates of what was wrong | compared pictures with the videos, and went on from the savestates |
| the logo, from drawings that agents made: `cv` in a rainbow, on the silver of a controller's knob | wrote all of the code, the tests and these pages |

The games are the person's own. They stay where they are, and are only read, in memory. A file of
Coleco's ROM that was in the same folder was never opened, and the tools leave it out. Nobody compared
anything with a real console, as there was none to compare with.

## Which sources, and why

| Used | Not used |
|---|---|
| TI's data sheets for the video and sound chips, through forge's crates and for what OS7 writes to them | any listing or disassembly of Coleco's ROM, and its bytes |
| Jay Tilton's page on the controller port | Coleco's programmer's guide and technical manuals, and documents that rest on them |
| what games do: what they call, pass and read in OS7, what they write to the chips, and what they show | another emulator's source, or its list of games |
| videos of games on a ColecoVision, from outside | |
| Coleco's OS7 from a developer's own console, watched where it meets the game | a trace of what runs inside it |

## How OS7 was found

### Watching games call it

`cvemu-dev os7` runs a game one instruction at a time and logs each entry into $0000-$1FFF from the
cartridge, with the caller, the registers and the memory that they point to, and each byte of OS7 that
the cartridge reads as data. Over the whole library, that gave the list of what OS7 has to do: a table of
33 entries at $1F61, and more addresses inside it than expected. Where the log was not enough, the
cartridge's own code around the call, disassembled, showed what it passes and what it does with what
comes back. **The cartridge is the game's code, and not Coleco's.**

### Arguments after the CALL

Donkey Kong showed its option screen, drew its first board for a few frames, and went back to its options,
with its stack 2 bytes higher at each call of $1FA3. A search over candidate routines was planned. The
cartridge's code at the call showed why first: words follow the CALL, and one of them ran as `POP BC`
after a RET. With those read as arguments, the board stayed up and the game ran its loop. Each table that
Donkey Kong hands OS7 then showed its layout in its own bytes: objects, sprites, the queue of writes to
video memory, songs. Nothing needed the search.

### Doors, data, and where code goes

Many games call addresses inside OS7, and not its table. Comparing what they pass with the table's
entries showed that almost each one is a routine that the table has too, so ours has a jump there, a
"door" ([OS7](hw/os7.md#doors-addresses-inside-os7-that-games-call)). Others read bytes of OS7 as data: the
video chip's port numbers, and a list that ends in $FF. And The Heist, which calls nothing that the log
shows, stopped when new code took the place of RETs at $0100. So every change to OS7 is run on many
games, with the OS7 of the commit before above and the new one below (`tools/os7-compare.sh`).

### Checked against the games, and against videos

A routine is done when a game does with it what it does on a ColecoVision: Donkey Kong's boards against
a video of the game, Aquattack's objects against another. Savestates from the person's play went
straight to what was wrong. Pictures of the whole library at the same frame, with a score of how much
each one draws (`tools/pictures.sh`), showed which change helped and which hurt.

### Watched against Coleco's OS7

Coleco's OS7, from a dump of a developer's own console, runs a game in `cvemu-dev compare`, and each call
is run again with ours from the same state ([the harness's rules](https://github.com/emuforge/harness/blob/main/guides/firmware.md)).
Only what crosses between the game and OS7 is compared, and values that could be OS7's own bytes are
hidden. Over the lab's games, it ranks the routines by how many games ours changes, and a routine rests
on it when its comment says "watched", with the command and how many calls agree.

## What it can show, and what it cannot

- **What a game does not show is not there.** A routine that no game calls, or one whose result no game
  looks at, can be wrong or missing, and nothing here finds it.
- **A guess that games agree with is still a guess,** and is marked so. Some come from what agents knew of
  OS7: the games bear them out, and the comment says which.
- **Games that use OS7's own bytes** see ours, and not Coleco's. Boulder Dash takes its random numbers from
  them, and so does other things than on a ColecoVision.
- Nobody has compared it with a real console, and nobody has played a game to its end on it. Routines
  are compared with Coleco's OS7 running in cvemu, which is not a real console.
