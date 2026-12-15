//! The cartridge: its ROM, and which board it is.
//!
//! The cartridge has $8000 to $FFFF, where every game's header and code are. Coleco's own
//! cartridges hold at most 32 KB (the largest file in the retail set), and so does any that has no
//! banks. A larger one has a board with banks ([`Board::MegaCart`]).

use std::fmt;

/// The boards there are.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Board {
    /// ROM only, at $8000. A smaller ROM is seen again above itself (guess: no document read so
    /// far says what a socket that has no chip gives).
    Rom,
    /// ROM in banks of 16 KB: the last one at $8000 to $BFFF, and the one that was chosen last at
    /// $C000 to $FFFF. Any access to $FFC0 to $FFFF chooses the bank of its low bits (guess: no
    /// retail game is larger than 32 KB, and no document of such boards was read).
    MegaCart,
}

/// Why a file cannot be a cartridge.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Error {
    /// It is empty.
    Empty,
    /// It is larger than a board with banks can have: 64 banks of 16 KB.
    TooBig(usize),
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Empty => write!(f, "the file is empty"),
            Self::TooBig(size) => write!(f, "{size} bytes is more than a cartridge can have"),
        }
    }
}

impl std::error::Error for Error {}

/// A bank of a [`Board::MegaCart`].
const BANK: usize = 0x4000;

/// Backing storage for a loaded cartridge.
#[derive(Clone, Debug)]
enum Mapping {
    /// Pre-mirrored flat 32 KiB image for [`Board::Rom`], eliminating runtime modulo and bounds
    /// checks on every `$8000..=$FFFF` read.
    Rom(Box<[u8; 0x8000]>),
    /// Power-of-two count of 16 KiB banks for [`Board::MegaCart`], with precomputed bank mask and
    /// byte offsets.
    MegaCart { rom: Vec<u8>, bank_mask: u8, fixed_base: usize, bank_base: usize },
}

/// A cartridge in the slot.
#[derive(Clone, Debug)]
pub struct Cartridge {
    mapping: Mapping,
    /// The bank at $C000 on a [`Board::MegaCart`].
    pub(crate) bank: u8,
    sha1: String,
}

impl Cartridge {
    /// A cartridge from a file's data: up to 32 KB is ROM only, and more has banks.
    ///
    /// # Errors
    /// The data cannot be a cartridge.
    pub fn load(data: &[u8]) -> Result<Self, Error> {
        if data.is_empty() {
            return Err(Error::Empty);
        }
        if data.len() > 64 * BANK {
            return Err(Error::TooBig(data.len()));
        }
        let sha1 = crate::lab::identify(data);
        let mapping = if data.len() > 0x8000 {
            // Whole banks, a power of two of them, so that the bank's bits can be masked.
            let banks = data.len().div_ceil(BANK).next_power_of_two();
            let mut rom = data.to_vec();
            rom.resize(banks * BANK, 0xFF);
            Mapping::MegaCart {
                rom,
                bank_mask: (banks - 1) as u8,
                fixed_base: (banks - 1) * BANK,
                bank_base: 0,
            }
        } else {
            let mut rom = Box::new([0u8; 0x8000]);
            let mut at = 0;
            while at < rom.len() {
                let take = (rom.len() - at).min(data.len());
                rom[at..at + take].copy_from_slice(&data[..take]);
                at += take;
            }
            Mapping::Rom(rom)
        };
        Ok(Self { mapping, bank: 0, sha1 })
    }

    /// Which board it is.
    #[must_use]
    pub fn board(&self) -> Board {
        match self.mapping {
            Mapping::Rom(_) => Board::Rom,
            Mapping::MegaCart { .. } => Board::MegaCart,
        }
    }

    /// The SHA-1 of its data, which identifies it.
    #[must_use]
    pub fn sha1(&self) -> &str {
        &self.sha1
    }

    /// The header's first two bytes, which say whether the console's own program starts it
    /// (`crate::os7`).
    #[must_use]
    pub fn signature(&self) -> u16 {
        u16::from_le_bytes([self.read(0x8000), self.read(0x8001)])
    }

    /// Recomputes the cached bank offset after loading `bank` from a savestate.
    pub(crate) fn sync_bank(&mut self) {
        if let Mapping::MegaCart { bank_mask, bank_base, .. } = &mut self.mapping {
            self.bank &= *bank_mask;
            *bank_base = usize::from(self.bank) * BANK;
        }
    }

    /// A read of $8000 to $FFFF, which can choose a bank.
    #[inline]
    pub(crate) fn access(&mut self, address: u16) -> u8 {
        let offset = usize::from(address & 0x7FFF);
        match &mut self.mapping {
            Mapping::Rom(rom) => rom[offset],
            Mapping::MegaCart { rom, bank_mask, fixed_base, bank_base } => {
                if address >= 0xFFC0 {
                    let bank = (address as u8) & *bank_mask;
                    self.bank = bank;
                    *bank_base = usize::from(bank) * BANK;
                }
                let base = if offset < BANK { *fixed_base } else { *bank_base };
                rom[base + (offset & (BANK - 1))]
            }
        }
    }

    /// A write to $8000 to $FFFF: only chooses a bank on a [`Board::MegaCart`].
    #[inline]
    pub(crate) fn write(&mut self, address: u16) {
        if let Mapping::MegaCart { bank_mask, bank_base, .. } = &mut self.mapping
            && address >= 0xFFC0
        {
            let bank = (address as u8) & *bank_mask;
            self.bank = bank;
            *bank_base = usize::from(bank) * BANK;
        }
    }

    /// What $8000 to $FFFF holds, without choosing a bank.
    #[inline]
    #[must_use]
    pub fn read(&self, address: u16) -> u8 {
        let offset = usize::from(address & 0x7FFF);
        match &self.mapping {
            Mapping::Rom(rom) => rom[offset],
            Mapping::MegaCart { rom, fixed_base, bank_base, .. } => {
                let base = if offset < BANK { *fixed_base } else { *bank_base };
                rom[base + (offset & (BANK - 1))]
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_small_rom_is_seen_again_above_itself() {
        let rom: Vec<u8> = (0..0x2000).map(|at| (at >> 8) as u8).collect();
        let cart = Cartridge::load(&rom).unwrap();
        assert_eq!(cart.board(), Board::Rom);
        assert_eq!((cart.read(0x8100), cart.read(0xA100), cart.read(0xFF00)), (1, 1, 0x1F));
    }

    #[test]
    fn a_megacart_has_its_last_bank_at_8000_and_chooses_the_one_at_c000() {
        let rom: Vec<u8> = (0..8 * BANK).map(|at| (at / BANK) as u8).collect();
        let mut cart = Cartridge::load(&rom).unwrap();
        assert_eq!(cart.board(), Board::MegaCart);
        assert_eq!(cart.read(0x8000), 7);
        assert_eq!(cart.read(0xC000), 0);
        cart.access(0xFFC3);
        assert_eq!((cart.read(0x8000), cart.read(0xC000)), (7, 3));
        cart.access(0xFFFD);
        assert_eq!(cart.read(0xC000), 5, "the bank's bits are masked to the ROM's size");
    }

    #[test]
    fn what_cannot_be_a_cartridge_is_an_error() {
        assert_eq!(Cartridge::load(&[]).unwrap_err(), Error::Empty);
        assert!(matches!(Cartridge::load(&vec![0; 65 * BANK]), Err(Error::TooBig(_))));
    }

    #[test]
    fn non_power_of_two_rom_mirrors_identically_to_modulo() {
        for size in [3usize, 0x3000, 0x6000, 0x8000] {
            let rom: Vec<u8> = (0..size).map(|i| ((i * 37 + 11) & 0xFF) as u8).collect();
            let mut cart = Cartridge::load(&rom).unwrap();
            assert_eq!(cart.board(), Board::Rom);
            for offset in 0..0x8000usize {
                let addr = 0x8000 + offset as u16;
                let expected = rom[offset % size];
                assert_eq!(cart.read(addr), expected, "size {size:#x} read {addr:#06x}");
                assert_eq!(cart.access(addr), expected, "size {size:#x} access {addr:#06x}");
            }
        }
    }

    #[test]
    fn megacart_write_and_sync_bank_update_cached_bank_base() {
        let rom: Vec<u8> = (0..8 * BANK).map(|at| ((at / BANK) as u8) ^ (at as u8)).collect();
        let mut cart = Cartridge::load(&rom).unwrap();
        assert_eq!(cart.board(), Board::MegaCart);
        cart.write(0xFFC4);
        assert_eq!(cart.bank, 4);
        assert_eq!(cart.read(0xC000), 4);
        assert_eq!(cart.read(0x8000), 7);
        // Simulate savestate load restoring an older bank.
        cart.bank = 2;
        cart.sync_bank();
        assert_eq!(cart.read(0xC000), 2);
        assert_eq!(cart.read(0xC123), 2 ^ 0x23);
        // Out-of-range bank value in a loaded state is masked to the ROM's bank count.
        cart.bank = 0xFF;
        cart.sync_bank();
        assert_eq!(cart.bank, 7);
        assert_eq!(cart.read(0xC000), 7);
    }
}
