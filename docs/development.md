# Development

You need the Rust toolchain that `rust-toolchain.toml` names.

```
cargo build --release
cargo test --workspace
tools/check.sh          # everything CI runs; before every push
tools/check.sh clippy   # only one of its parts: format, clippy, tests, licenses or markdown
```

`tools/check.sh` also needs two tools:

```
cargo install --locked cargo-deny
cargo install --locked --git https://github.com/emuforge/forge forge-docs
```

## Working on OS7

cvemu has its own OS7 (the console's program), written from what games do
([how](hw/os7.md)). The loop that found what Donkey Kong needs, one game at a time:

1. **Play it** in the app (`target/release/cvemu GAME.zip`), and save a state (a slot) where
   something is wrong. The app keeps them in `~/.local/share/cvemu/states/<the game's SHA-1>/`.
2. **Start there** with `cvemu-dev`, which runs the core without a window:

   ```
   tools/os7.sh                                          # assemble OS7 after changing os7/*.s
   cargo build --release -p cvemu-dev -p cvemu
   cvemu-dev shot GAME.zip --state SLOT.state --at 1,60 --out /tmp/s     # pictures
   cvemu-dev os7 GAME.zip --state SLOT.state --frames 120                # which OS7 calls, how often
   cvemu-dev os7 GAME.zip --frames 1400 --calls 2000000 --mem --watch 7114   # each call in order,
                                       # with memory at HL, DE, IX and at an address of RAM
   cvemu-dev wav GAME.zip --frames 1200 --hold "100-104:1;400-600:right" --out /tmp/g.wav
   ```

   `--hold` presses buttons in spans of frames (several with `;`), and `--patch` tries other
   bytes in OS7 without assembling. Let the game do again what went wrong when the state was
   saved (Mario dies, and the board is drawn again), so that the calls that did it are seen.
3. **Read the cartridge's own code** around the call, to see what it passes and what it does
   next: `z80-unknown-coff-objdump -D -b binary -m z80 --adjust-vma=0x8000 GAME.col` (binutils
   for the Z80, as `tools/os7.sh` uses). A table that a game passes shows its layout in its
   bytes: pointers into the cartridge, into RAM, counts.
4. **Write the routine**, with a comment that says what the game shows; check it against a
   picture or a video of the game on a ColecoVision (`ffmpeg` frames, `magick ... +append`), and
   that the game's earlier parts still do as before.
5. **Compare** with the OS7 before the change, in every game that calls what changed and some
   others: `tools/os7-compare.sh FOLDER OUT -- "Game (USA)" ...` puts each game's pictures with
   the earlier OS7 over those with the new one.
6. **Commit** each finding on its own, with `docs/hw/os7.md` up to date.

A game that calls an address inside OS7, and not its table at $1F61, mostly wants a routine that
the table has: compare the registers that it passes and what it does next with the table's
entries, and put a door there (`os7.s`, `os7::DOORS`). A routine keeps what it works with in
registers or on the caller's stack, and not in OS7's RAM above $73B9: some games keep their stack
there (Super Cobra at $73DD).

## The lab

`cvemu-lab` runs games without a window, each in its own process, as forge's lab of stepped consoles
does (`apps/cvemu-lab/README.md` says what a run is, and which games it runs). It only reads games, and
runs only those in its `games.tsv`.

```
cargo build --release -p cvemu-lab
target/release/cvemu-lab sweep FOLDER --jobs 8 --out DIR   # each game for 60 of the console's seconds
target/release/cvemu-lab summary --out DIR                 # how far they got, failures by cause
target/release/cvemu-lab notes --out DIR                   # the cartridges that OS7 does not start
target/release/cvemu-lab steady GAME --seconds 30          # the same each time, and from a savestate?
target/release/cvemu-lab identify FILE                     # what identifies a game, for games.tsv
```

The harness runs it the same way (`./harness library colecovision FOLDER`, then `./harness sweep
cvemu`). Every command is forge's (`forge-sweep`), and the lab says what it needs to know of the
console: Start is key 1 of the keypad, as the console has no Start button
([controllers](hw/controllers.md#in-the-app)). A run's folder has forge's `notes.json` beside its
record: the hash of the state at every second, the board, and the header's first two bytes.

For OS7 work, `tools/pictures.sh FOLDER OUT FRAMES` is quicker: each retail game in the folder for that
many frames with `cvemu-dev`'s scripted buttons, a picture of each, and how many draw something.

## This documentation

It is the Markdown in `docs/`, and emuforge.org makes the pages. The harness says
[how it is written](https://github.com/emuforge/harness/blob/main/guides/documentation.md).
