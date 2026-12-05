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

## This documentation

It is the Markdown in `docs/`, and emuforge.org makes the pages. The harness says
[how it is written](https://github.com/emuforge/harness/blob/main/guides/documentation.md).
