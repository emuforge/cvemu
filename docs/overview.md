# ColecoVision games

cvemu plays games for Coleco's ColecoVision, from their `.col`, `.rom` and `.bin` files or a `.zip`
with one in it, on NTSC and PAL machines. **A game is all that it needs:** the console's own program,
OS7, is cvemu's own, so no file of Coleco's is needed. [Status](status.md) says how far along it is.

## Where it comes from

cvemu is **our own implementation, written from public documentation and tests, and from what games
do,** and not a port of another emulator. Its chips are forge's Z80, TMS9918A and SN76489, written for
sgemu from **Texas Instruments**' data sheets for the video and sound chips, **Zilog**'s Z80 manual, and
the research of **Charles MacDonald**, **Sean Young**, **Karl Guttag**, **Patrik Rak**, **Maxim** and
others. The controllers rest on **Jay Tilton**'s page on the controller port. [The
credits](../ATTRIBUTION.md) say what each did, and [How it was made](how-it-was-made.md) says how.

## What we added

- **Its own OS7.** Every document of OS7's calls that was found rests on Coleco's confidential guide
  or its listing, so none was used. cvemu's OS7 was written in Z80 assembly from what games do: which
  of its addresses they call, with what, what they read of it, and what they then show. Then
  Coleco's OS7, run from a dump of the developer's own console, was **watched where it meets the
  game, and never read**: at each call the same call runs with ours from the same state, and what
  each leaves is compared. Its songs, timers, controllers, write queue, option screen and video
  memory copies now leave what Coleco's leaves ([OS7](hw/os7.md)).
- **Tools that find what a console's program has to do from outside:** a tracer of every call into
  OS7 and every byte of it that a game reads, pictures of a whole library with a score, a
  comparison of two versions of OS7 on the same games, and `cvemu-dev compare`, which watches
  Coleco's at its boundary with forge's `forge-firmware` ([Development](development.md#working-on-os7)).
- **An exact console:** the Z80 is exact to each bus cycle, the video chip is drawn to the dot, and the
  video chip's frame interrupt reaches the Z80's `/NMI` as an edge, when it falls
  ([Architecture](architecture.md)).
- **The chips are crates of their own** in forge, shared with sgemu and msemu. forge's Z80 learned the
  `/NMI` line for cvemu.
