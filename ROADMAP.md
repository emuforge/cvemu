# Roadmap

Where cvemu is going, in order. `docs/status.md` says where it is.

1. **OS7, for the games that still stop:** the routines and doors that are still RETs, the bytes of OS7
   that games read and that are not known yet, and the games that never turn their frame interrupt on
   ([OS7](docs/hw/os7.md#not-written-yet)).
2. **The first full sweep, and its results,** once the owner says so: the lab runs every game in its list,
   and the results go to the compatibility database.
3. **The app tested as a player sees it,** the C API, `--core` and the libretro core tried.
4. **The Super Action Controller and the Super Game Module,** with the AY-3-8910 in forge.
5. **A speed standard:** movies or test programs that are measured automatically, with limits, as the
   [commandments](https://github.com/emuforge/harness/blob/main/guides/commandments.md#the-standard-build) ask.
6. **The app measured in use,** from the core to the screen, on modest hardware.

It is complete when it keeps all of
[the commandments](https://github.com/emuforge/harness/blob/main/guides/commandments.md).
`docs/status.md` lists those it does not keep yet.
