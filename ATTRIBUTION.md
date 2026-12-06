# Attribution

**cvemu is our own implementation, written from public documentation and tests, and from what games
do,** and not a port of an emulator. This code is MPL-2.0 (`COPYING`). It is not called a clean room:
AI agents wrote it with a person, and what they learned in their training cannot be ruled out. The way
it is made is in [the harness](https://github.com/emuforge/harness/blob/main/guides/from-scratch.md),
and [How it was made](docs/how-it-was-made.md) says how it went here.

It rests on the research of many people. They have no part in cvemu: please report its problems here,
and not to them. Each chip crate's `README.md` in forge names what that chip rests on, in more detail.

## Not used

- The source of any other emulator of the ColecoVision, SG-1000, Master System or MSX, or of a Z80,
  TMS9918 or SN76489 inside one, in any language, HDL too.
- **Any listing or disassembly of Coleco's ROM (OS7),** and its bytes: none are in cvemu. It runs its
  own program in its place, and needs nothing but the game.
- Coleco's programmer's guide and technical manuals, which are confidential, and the documents of
  OS7's calls that rest on them: every such document that was found does.
- Lists of boards or game settings from other emulators.

## OS7

cvemu's OS7 (`crates/cvemu-core/src/os7/`) is written from what games do: which addresses they call,
with what in their registers and after the call, what they read of it as data, and what they then
show. Agents' knowledge of OS7 from their training was used only as a guess, which a game had to show
before it stayed. [OS7, the console's own program](docs/hw/os7.md) says what each routine does, and
which game shows it.

- **Coleco's OS7 watched while it runs,** from a developer's dump of their own console, only where it
  meets the game: what each call is given and gives back, and what it leaves in RAM, video
  memory and the chips (`cvemu-dev compare`, [development](docs/development.md#watching-the-original)).
  It was never disassembled, and no instruction inside it was logged. Values that could be its own
  bytes are hidden by the tool. The routines that rest on this say so in [OS7](docs/hw/os7.md).
- **Videos of games on a ColecoVision that the person gave** (Donkey Kong, Aquattack), to compare pictures
  and sound with, from outside.
- Its font is our own, drawn for cvemu (`tools/font.py`).

## Documents and measurements

- **Jay Tilton**, "ColecoVision Controller Port" (1998): the controller port's pins, and how the
  keypad's keys and the fire buttons reach them. The codes of the keypad's keys were then checked
  against what games compare them with ([controllers](docs/hw/controllers.md)).
- **Texas Instruments**: the TMS9918A/TMS9928A/TMS9929A data manual (the video chip, and the tables'
  addresses that OS7 sets), and the SN76489 data sheet (the sound chip, and the bytes that OS7
  writes to it).
- **Zilog**: the Z80 user manual, through forge's `forge-z80`.
- The chips themselves, the Z80, the TMS9918A and the SN76489, are forge's crates, written from scratch
  for sgemu. Their pages and READMEs credit Charles MacDonald, Sean Young, Karl Guttag, Patrik Rak,
  Maxim and the others whose work they rest on.

## Others

- This software is based in part on the work of the Independent JPEG Group (through the
  `jpeg-encoder` crate, which writes screenshots).
