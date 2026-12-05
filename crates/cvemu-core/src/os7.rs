//! Our own OS7: the program that the console runs from $0000 to $1FFF.
//!
//! The console's own ROM is Coleco's, and is never used. This one is written in Z80 assembly in
//! `os7/`, from what games need of it and from the documents that `ATTRIBUTION.md` names, and
//! `tools/os7.sh` assembles it to `os7/os7.bin`, which is committed so that building cvemu needs
//! no assembler. `docs/hw/os7.md` says what it does, and what it does not do yet.

/// The 8 KB that the console sees at $0000.
pub static OS7: [u8; 0x2000] = *include_bytes!("os7/os7.bin");
