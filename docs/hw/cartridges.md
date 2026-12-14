# Cartridges

Implemented in `crates/cvemu-core/src/cartridge.rs`.

## File formats and identity

Cartridge images are raw, headerless ROM dumps in `.col`, `.rom`, or `.bin` format, directly or
inside `.zip` archives. `cvemu_core::lab::identify` and `apps/cvemu-libretro` identify every game
by the lowercase SHA-1 hash of its ROM bytes.

## Cartridge header (`$8000..$8023`)

Retail ColecoVision cartridges start at `$8000` with a header read by OS7 at boot ([OS7](os7.md)):

| Address | Purpose |
|---|---|
| `$8000..$8001` | Magic signature: `$AA $55` (normal boot with title screen on original OS7) or `$55 $AA` (skip title screen); cvemu's OS7 boots straight into the cartridge for both |
| `$8002..$8009` | Cartridge pointers (sprite/object tables and initial RAM pointers used by OS7 routines) |
| `$800A..$800B` | Game start address (`JP` target after OS7 boot initialization) |
| `$800C..$8020` | Restart jump slots (`RST $08` through `RST $38`, 3 bytes each: `JP`, `RET`, or `RETI`) |
| `$8021..$8023` | NMI vector slot (OS7 `$0066` jumps here on every VDP frame interrupt) |

Cartridges lacking either `$AA $55` or `$55 $AA` at `$8000` are not started by OS7 (flagged in
`cvemu-lab notes`).

## Boards and memory mapping

| Board | Size | Mapping across `$8000..$FFFF` | Bank switching |
|---|---|---|---|
| Flat ROM | Up to 32 KB | Mapped at `$8000`; ROMs smaller than 32 KB mirror to fill `$8000..$FFFF` (guess) | None (covers all retail cartridges) |
| MegaCart (banked) | > 32 KB up to 1 MB (16 KB banks) | Last 16 KB bank fixed at `$8000..$BFFF`; active switchable 16 KB bank at `$C000..$FFFF` | Any read, fetch, or write to `$FFC0..$FFFF` selects bank `address & (bank_count - 1)` (guess) |

## Step-by-step walkthrough: MegaCart bank switch

1. A cartridge larger than 32 KB boots from its fixed last 16 KB bank mapped at `$8000..$BFFF`,
   where the `$8000` header resides.
2. When the Z80 reads or accesses an address in `$FFC0..$FFFF` (for example `LD A,($FFC2)`),
   `Bus::read` / `Bus::fetch` / `Bus::write` routes the access through `Cartridge::access(address)`.
3. `Cartridge::access` latches `bank = (address & 0x3F) % num_banks` and returns the byte from
   the newly selected 16 KB bank at `$C000..$FFFF`. `bank` is saved inside the `CVBS` savestate
   section.

## Sources

- Cartridge header layout observed across ColecoVision cartridges and OS7 boundary checks.
- Public descriptions of homebrew MegaCart 16 KB `$FFC0..$FFFF` bank switching.

## Known gaps and guesses

- Mirroring of ROMs smaller than 32 KB and MegaCart bank switching are marked as guesses in
  `crates/cvemu-core/src/cartridge.rs`.
- Cartridge EEPROM save boards (used by some modern homebrew cartridges) and Super Game Module
  banked RAM are not implemented yet.
