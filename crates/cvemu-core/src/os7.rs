//! Our own OS7: the program that the console runs from $0000 to $1FFF.
//!
//! The console's own ROM is Coleco's, and is never used. This one is written in Z80 assembly in
//! `os7/`, from what games need of it and from the documents that `ATTRIBUTION.md` names, and
//! `tools/os7.sh` assembles it to `os7/os7.bin`, which is committed so that building cvemu needs
//! no assembler. `docs/hw/os7.md` says what it does, and what it does not do yet.

/// The 8 KB that the console sees at $0000.
pub static OS7: [u8; 0x2000] = *include_bytes!("os7/os7.bin");

/// Addresses inside OS7 that games call directly, and not through its table of entries
/// (cvemu-dev os7, over the 157 retail cartridges). Until we know what each does, each is a RET.
pub const CALLED_DIRECTLY: [u16; 19] = [
    0x0213, 0x023B, 0x025E, 0x080B, 0x1105, 0x114A, 0x119D, 0x11AA, 0x18D4, 0x18E9, 0x18F7, 0x1968,
    0x196B, 0x1AE1, 0x1C27, 0x1C4F, 0x1CCA, 0x1D01, 0x1D3E,
];

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_games_call_directly_returns_until_it_is_written() {
        for at in CALLED_DIRECTLY {
            assert_eq!(OS7[usize::from(at)], 0xC9, "${at:04X}");
        }
    }
}
