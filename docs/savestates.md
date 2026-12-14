# Savestates

cvemu supports full-machine savestates at any frame boundary through `Console::save_state` and
`Console::load_state` (`crates/cvemu-core/src/lib.rs`). The standalone app provides ten slots per
game (`F2` save, `F4` load, `F6`/`F7` select slot) with thumbnail pictures and `--state N|FILE`
startup loading.

## File envelope and encoding

All state serialization uses forge's `forge-state` crate (`StateIo` and `Stateful`): values are
little-endian and unpadded, sequences carry their length, and every section carries a 4-byte ASCII
tag, a version number, and a byte length.

- **Raw core state (`Console::save_state` / libretro / Wasm):** returns the uncompressed
  `StateIo` section stream directly.
- **Standalone `.state` slot files (`forge-app`):** wrapped by `forge_state::pack` with the
  8-byte magic `EMUFORG\x01`, followed by a `FILE` (v1) header section naming `"cvemu"`, the
  game's SHA-1 ID, and a 64-bit FNV-1a checksum of the core payload. `forge_state::unpack` rejects
  states belonging to another emulator, another game, or damaged bytes before passing the payload
  to `Console::load_state`.

## Ordered sections

Sections are nested inside the top-level `CVCO` container in a fixed order:

| Order | Tag | Version | Owning crate | Contents |
|---|---|---|---|---|
| 0 | `CVCO` | 1 | `cvemu-core` | Outer container for the ColecoVision console |
| 1 | `Z80 ` | 1 | `forge-z80` | All Z80 registers (main and shadow sets, `IX`, `IY`, `SP`, `PC`, `I`, `R`, `IFF1`/`IFF2`, `IM`, `WZ`), halt state, and cycle counter |
| 2 | `CVBS` | 1 | `cvemu-core` | Machine bus container: 1 KB main RAM (`$6000..$7FFF`), active cartridge bank, child `VDP ` and `SN76` sections, controller selected half (joystick vs keypad), and `/NMI` edge latches (`nmi_low`, `nmi_fell`) |
| 3 | `VDP ` | 1 | `forge-tms9918` | Nested inside `CVBS`: video standard flag (NTSC vs PAL; mismatched standard is rejected on load), 16 KB VRAM, VDP registers, status flags (`frame_flag`, `fifth_flag`, `collision`, `fifth_number`), address latch/read buffer, scanline/dot timing, and active picture buffer |
| 4 | `SN76` | 1 | `forge-sn76489` | Nested inside `CVBS`: tone periods/counters, noise LFSR, attenuations, latched channel register, and cycle clock |

Not stored in a savestate: our built-in OS7 ROM (`crates/cvemu-core/src/os7/`), cartridge ROM
bytes, host gamepad bindings, and app-level post-processing settings (`Overscan Crop`,
`Color Palette`, `Keypad Opacity`). Because OS7 lives in the binary rather than in the state, a
state saved on an earlier build loads and continues with the current build's OS7.

## Save and load protocol

1. **Flush pending VDP writes:** Before writing `VDP `, `forge-tms9918` catches up any queued
   delayed VRAM writes so the saved VRAM and timing state are exact.
2. **Pre-validation and transactional load:** `Console::load_state` first verifies the top-level
   framing (`forge_state::check(state)? == [*b"CVCO"]`), clones the live `Console`, decodes into
   the clone, and checks `io.failed()`. Only on complete success does the clone replace live state;
   a mismatched video standard (NTSC vs PAL), truncated file, or bad tag leaves the running game
   untouched.
3. **App overlay reset:** After a successful load in `apps/cvemu`, both players' on-screen keypad
   overlays reset cleanly.

## Versioning and layout tests

- Unit test `the_layout_of_a_state_is_cvco_1_with_cvbs_1` (`crates/cvemu-core/src/lib.rs`) pins
  `io.shape_hash()` across `CVCO` and `CVBS` so CI fails immediately if any serialized field
  changes without bumping the section version and preserving compatibility with earlier versions.
- `cvemu-dev reload GAME --frames N` and `cvemu-lab steady GAME --seconds 30` verify bit-for-bit
  determinism across mid-run save and reload cycles.

## Limitations

- An NTSC savestate cannot be loaded into a PAL machine (and vice versa): `VDP ` rejects video
  standard mismatches cleanly.
- If a future OS7 update changes internal RAM addresses or code entry offsets while a game is
  actively executing inside `$0000..$1FFF`, an older state saved mid-OS7-call may behave
  differently on resume (states saved at frame boundaries in cartridge code are unaffected).
