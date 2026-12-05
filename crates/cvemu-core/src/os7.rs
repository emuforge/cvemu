//! Our own OS7: the program that the console runs from $0000 to $1FFF.
//!
//! The console's own ROM is Coleco's, and is never used. This one is written in Z80 assembly in
//! `os7/`, from what games need of it and from the documents that `ATTRIBUTION.md` names, and
//! `tools/os7.sh` assembles it to `os7/os7.bin`, which is committed so that building cvemu needs
//! no assembler. `docs/hw/os7.md` says what it does, and what it does not do yet.

/// The 8 KB that the console sees at $0000.
pub static OS7: [u8; 0x2000] = *include_bytes!("os7/os7.bin");

/// Addresses inside OS7 that games call directly, and not through its table of entries
/// (cvemu-dev os7, and the games' own code), where ours has a door: a jump to the routine that
/// the game wants there (`os7.s` says what shows each). $1968 loads HL and goes on into $196B.
pub const DOORS: [u16; 32] = [
    0x003B, 0x01B1, 0x0213, 0x023B, 0x025E, 0x027F, 0x0300, 0x07E8, 0x080B, 0x08C0, 0x114A, 0x118B,
    0x119D, 0x11AA, 0x18D4, 0x18E9, 0x18F7, 0x1968, 0x196B, 0x1979, 0x1B1D, 0x1BA3, 0x1C27, 0x1C4F,
    0x1C82, 0x1CCA, 0x1D01, 0x1D3E, 0x1D57, 0x1D5A, 0x1D60, 0x1D66,
];

/// Addresses that games call directly whose routine is not known yet: each is a RET, so that the
/// game goes on.
pub const UNKNOWN: [u16; 3] = [0x07C1, 0x1105, 0x1AE1];

/// Bytes of OS7 that games read as data, and what they hold: the end of an empty list of
/// characters, and the VDP's control and data ports, which Subroc, Spy Hunter, Tarzan and others
/// read before their OUT (C) (`os7.s`).
pub const DATA: [(u16, u8); 3] = [(0x18A3, 0xFF), (0x1D43, 0xBF), (0x1D47, 0xBE)];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_games_read_is_there() {
        for (at, value) in DATA {
            assert_eq!(OS7[usize::from(at)], value, "${at:04X}");
        }
    }

    #[test]
    fn each_door_jumps_or_loads_hl() {
        for at in DOORS {
            let op = OS7[usize::from(at)];
            // JP, LD HL ($1968), or LD L ($119D and $11AA, the decoder's two halves).
            assert!(matches!(op, 0xC3 | 0x21 | 0x2E), "${at:04X} holds ${op:02X}");
        }
    }

    #[test]
    fn what_games_call_directly_returns_until_it_is_written() {
        for at in UNKNOWN {
            assert_eq!(OS7[usize::from(at)], 0xC9, "${at:04X}");
        }
    }
}
