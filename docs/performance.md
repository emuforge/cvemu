# Performance

How `cvemu-core` was profiled and optimized without changing a single bit of emulated video,
audio, memory, or savestate output.

## Methodology

Every optimization round follows the emuforge optimization loop:

1. Compare every frame of the new build against the baseline build with
   `forge/tools/builds.py compare --headless` (hashing RAM, colour-index picture, stereo PSG
   audio, full savestate, and headless observable state on every frame) plus `builds.py reload`
   (mid-run savestate reload).
2. Time both builds on an idle CPU with `builds.py times --quiet` (3 alternating rounds, pinned
   with `taskset -c 4`), checking a copy of a build against itself first to measure the noise
   floor (`1.001x`, range `0.997x` to `1.008x`), and cross-check retired user instructions with
   `perf stat -e instructions:u`.

Reproduce locally against a folder of your own `.zip` cartridges:

```sh
python3 ../forge/tools/builds.py cases /tmp/cvemu-cases.json --games ROM_DIR --end .zip -- --frames 2400 --plays
python3 ../forge/tools/builds.py compare /path/to/base /path/to/new /tmp/cvemu-cases.json --out /tmp/compare.jsonl --headless
python3 ../forge/tools/builds.py reload /path/to/new /tmp/cvemu-cases.json
python3 ../forge/tools/builds.py times /path/to/base /path/to/new /tmp/cvemu-cases.json --rounds 3 --quiet
```

## Optimizations (all verified bit-exact)

| Commit | Change | Why output cannot change |
|---|---|---|
| `171a1bd` | **Pre-mirrored `Board::Rom` and cached `MegaCart` offsets** (`crates/cvemu-core/src/{cartridge.rs,bus.rs}`): pre-mirror ROMs `<= 32 KiB` into a flat `Box<[u8; 0x8000]>` at load time (eliminating runtime `% self.rom.len()` and bounds checks on every `$8000..=$FFFF` fetch/read), cache `bank_mask`, `fixed_base`, and `bank_base` for `Board::MegaCart`, fuse `access`/`read` and add a read-free `write` path, and resync `bank_base` after savestate load (`sync_bank`) without changing the `CVBS` v1 wire format. | For every offset `0..0x8000`, `mirrored[offset] == data[offset % data.len()]` regardless of whether `data.len()` is a power of two (such as 12 KB, 20 KB, or 24 KB); `MegaCart` bank counts are padded to a power of two at load so `(address as u8) & bank_mask` and `bank * 0x4000 + (offset & 0x3FFF)` are algebraically identical to division/modulo; `sync_bank()` restores `bank_base` on savestate load. |
| `61ece71` | **Single `address >> 13` decode and out-of-line developer tracing** (`crates/cvemu-core/src/{bus.rs,lib.rs}`): decode `address >> 13` once in `Bus::fetch`, `Bus::read`, and `Bus::write` (instead of range-checking and re-decoding in `Bus::memory`), mask OS7 reads with `& 0x1FFF` to elide bounds checks, and group developer-only tracing buffers (`os7_reads`, `ram_writes`, `ram_read_first`, `controller_reads`) behind a single `Option<Box<TraceState>>` with `#[cold] #[inline(never)]` helpers. | Memory map routing and `MegaCart` bank-switch triggers are identical for every 16-bit address; tracing behavior is preserved whenever `run_frame_traced` or `note_os7_reads` enables it, and `trace` is `None` in every normal run. |

## Verification

- **Unit and invariant tests** (`cargo test --workspace --locked`):
  - `cartridge::tests::non_power_of_two_rom_mirrors_identically_to_modulo`: exhaustively checks every address `$8000..=$FFFF` for sizes 3 B, 12 KiB, 24 KiB, and 32 KiB against `rom[offset % size]`.
  - `cartridge::tests::megacart_write_and_sync_bank_update_cached_bank_base`: verifies bank switches on `write` and `sync_bank()` restoration (including masking out-of-range bank indices).
  - `bus::tests::bus_tracing_records_os7_ram_and_controller_accesses_and_prunes_cleanly`: verifies OS7 data reads vs opcode fetches, RAM read-before-write tracking across mirrors, controller read logs, and `trace` pruning back to `None`.
  - `tests::the_layout_of_a_state_is_cvco_1_with_cvbs_1`: confirms unchanged `CVCO` v1 / `CVBS` v1 savestate shape hash (`13637087035875511056`).
- **Frame-by-frame A/B equivalence**:
  - `12/12` titles spanning 8 KB, 12 KB, 16 KB, 20 KB, 24 KB, and 32 KB ROMs x `2,400` frames (`builds.py compare --headless` + `reload`, `--plays`): `0` diffs across memory, picture, sound, state, and reload.
  - `14/14` sampled titles x `900` frames (`--plays`): `0` diffs across all parts and reload.

## Measured results

Measured on **2026-12-15** on Linux x86-64 (**AMD Ryzen 9 5950X**, release build `cvemu-dev`,
`taskset -c 4`, 3 alternating rounds, `--quiet`, `3,600` frames per title with `--plays`).
Baseline `0ac678b` vs optimized `61ece71`:

| Title | ROM size | Baseline (us/frame) | Optimized (us/frame) | Speedup | Time ratio |
|---|---:|---:|---:|---:|---:|
| Dance Fantasy | 8 KB | 136.3 | 117.2 | 1.16x | 0.860x |
| Frogger | 12 KB | 146.3 | 135.0 | 1.08x | 0.923x |
| Montezuma's Revenge | 12 KB | 124.4 | 103.7 | 1.20x | 0.834x |
| Donkey Kong | 16 KB | 142.6 | 124.4 | 1.15x | 0.872x |
| Lady Bug | 16 KB | 114.8 | 93.3 | 1.23x | 0.813x |
| River Raid | 16 KB | 129.4 | 112.9 | 1.15x | 0.872x |
| Frenzy | 20 KB | 243.3 | 228.9 | 1.06x | 0.941x |
| Zaxxon | 24 KB | 161.4 | 144.2 | 1.12x | 0.893x |
| Buck Rogers | 24 KB | 146.7 | 128.2 | 1.14x | 0.874x |
| Defender | 24 KB | 208.4 | 192.8 | 1.08x | 0.925x |
| 2010: The Graphic Action Game | 32 KB | 157.1 | 139.2 | 1.13x | 0.886x |
| The Dam Busters | 32 KB | 125.9 | 109.8 | 1.15x | 0.872x |
| **Geometric mean (12 titles)** | - | - | - | **1.14x** | **0.880x (-12.1%)** |

- **Range:** min `1.06x` (Frenzy), median `1.15x`, max `1.23x` (Lady Bug), zero regressions.
- **Hardware counters (`perf stat -e instructions:u`):** `-8.4%` geometric mean retired user
  instructions across the suite.
- **Distribution:** universal win across all ROM sizes (8 KB to 32 KB, including non-power-of-two
  12 KB, 20 KB, and 24 KB cartridges), cutting frame time by 5.9% to 18.8% on every tested title.

## What these numbers do not show

- These figures measure the headless core (`cvemu-dev run`) on a single desktop x86-64 CPU; they
  do not include windowing, OpenGL presentation, audio resampling, or optional extras in the
  standalone app (`apps/cvemu`).
- The timed suite covers standard retail `Board::Rom` sizes (8 KB to 32 KB); `Board::MegaCart`
  bank caching and savestate resync were verified by unit tests rather than timed separately.
- Scripted `--plays` input exercises startup and active gameplay loops deterministically, not full
  human playthroughs to game completion.
