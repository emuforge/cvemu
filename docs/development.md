# Development

How to build, check, run headless tools, work on OS7, and run the compatibility lab locally.

## Prerequisites and checks

cvemu targets the Rust toolchain in `rust-toolchain.toml` (Rust `1.90`, edition 2024).

```sh
cargo build --release
cargo test --workspace
./tools/check.sh          # everything CI runs; run before every push
./tools/check.sh clippy   # single stages: format, clippy, tests, bins, licenses, markdown
```

`tools/check.sh` requires `cargo-deny` and `forge-docs`:

```sh
cargo install --locked cargo-deny
cargo install --locked --git https://github.com/emuforge/forge forge-docs
```

To build Rustdoc locally:

```sh
cargo doc --workspace --no-deps --open
```

## Building and running apps

- **Standalone app (`apps/cvemu`):**

```sh
cargo run --release -p cvemu -- path/to/game.col
```

- **Dual-export Libretro and `forge-c` library (`apps/cvemu-libretro`):**

```sh
cargo build --release -p cvemu-libretro
```

- **WebAssembly core (`apps/cvemu-wasm`):**

```sh
rustup target add wasm32-unknown-unknown
cargo build --release --target wasm32-unknown-unknown -p cvemu-wasm
```

## Working on OS7

cvemu has its own OS7 (the console's program), written in Z80 assembly from what cartridges call
and read ([OS7](hw/os7.md)). Typical workflow for debugging a routine:

1. **Play it** in the standalone app (`target/release/cvemu GAME.zip`) and save a state slot where
   something goes wrong (`~/.local/share/cvemu/states/<game SHA-1>/`).
2. **Trace and inspect** with `cvemu-dev`:

```sh
tools/os7.sh                                          # assemble OS7 after changing os7/*.s
cargo build --release -p cvemu-dev -p cvemu
cvemu-dev shot GAME.zip --state SLOT.state --at 1,60 --out /tmp/s
cvemu-dev os7 GAME.zip --state SLOT.state --frames 120
cvemu-dev os7 GAME.zip --frames 1400 --calls 2000000 --mem --watch 7114
cvemu-dev wav GAME.zip --frames 1200 --hold "100-104:1;400-600:right" --out /tmp/g.wav
```

`--hold` presses buttons across frame spans (semicolon-separated), and `--patch A=HEX` patches
bytes into an in-memory copy of our OS7 without reassembling.

3. **Inspect cartridge code** around the call to see what the game passes and expects back:
   `z80-unknown-coff-objdump -D -b binary -m z80 --adjust-vma=0x8000 GAME.col` (Z80 binutils, also
   used by `tools/os7.sh`).
4. **Implement and compare** across games using `tools/os7-compare.sh FOLDER OUT -- "Game" ...`
   and update `docs/hw/os7.md` in the same commit.

Other `cvemu-dev` commands used for benchmarking, determinism, and `forge/tools/builds.py`
([Performance](performance.md)):

```sh
cvemu-dev run GAME.zip --frames 600
cvemu-dev verify GAME.zip --frames 600 --out /tmp/v.bin
cvemu-dev core GAME.zip --frames 600 --out /tmp/c.bin
cvemu-dev reload GAME.zip --frames 600
cvemu-dev regs GAME.zip --frames 600
cvemu-dev vram GAME.zip --frames 600 --out /tmp/vram.bin
```

## Watching the original

With a dump of **your own** console's OS7, Coleco's program can run in place of ours and be
watched strictly where it meets the game
([guides/firmware.md](https://github.com/emuforge/harness/blob/main/guides/firmware.md)). This
lives behind `cvemu-dev`'s off-by-default `firmware` Cargo feature and is never included in
published builds or measured runs (`run` refuses `--firmware`):

```sh
cargo build --release -p cvemu-dev --features firmware
cvemu-dev compare GAME.zip --firmware OS7.ROM --frames 2400 --plays
cvemu-dev compare GAME.zip --firmware OS7.ROM --frames 2400 --plays --calls 2000 --only 1FFD --watch 73C8
```

Coleco's OS7 runs the game; on each call from the cartridge into OS7, `cvemu-dev compare` clones
the console and runs the same call with our OS7 from the identical state, reporting any
differences in registers, return address, RAM, VRAM, VDP registers, and PSG state. For the first
three differing calls per address, it also follows both states forward for 60 frames to tell
whether the difference changes what the game does.

No instruction inside OS7 is logged. Any byte that could have come from OS7's own ROM is redacted
as `rom`, and bulk copies of 64+ ROM bytes report only destination and length. Batch runs across a
local folder use `forge/tools/firmware.py`:

```sh
python3 ../forge/tools/builds.py cases /tmp/cases.json --games GAMES --end .zip -- --frames 2400 --plays
python3 ../forge/tools/firmware.py run target/release/cvemu-dev /tmp/cases.json /tmp/fw --firmware OS7.ROM --jobs 16
python3 ../forge/tools/firmware.py rank /tmp/fw --before /tmp/fw-before
```

`cvemu-dev regs` and `cvemu-dev vram` also accept `--firmware` to compare whole-run VDP register
and VRAM state locally (any dump produced with `--firmware` stays strictly on the developer's
machine and is never committed or published).

## The lab (`cvemu-lab`)

`cvemu-lab` runs unattended sweeps via `forge-sweep` (`apps/cvemu-lab/README.md`). It only reads
games listed in `games.tsv`:

```sh
cargo build --release -p cvemu-lab
target/release/cvemu-lab sweep FOLDER --jobs 8 --out DIR
target/release/cvemu-lab summary --out DIR
target/release/cvemu-lab notes --out DIR
target/release/cvemu-lab steady GAME --seconds 30
target/release/cvemu-lab identify FILE
```

The lab maps `start` to keypad key `1`, `yes` to left fire, and `no` to right fire. For quick
local OS7 visual iteration, `tools/pictures.sh FOLDER OUT FRAMES` renders scripted-input frames.
