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

/// A cartridge in the slot.
#[derive(Clone, Debug)]
pub struct Cartridge {
    rom: Vec<u8>,
    board: Board,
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
        let board = if data.len() > 0x8000 { Board::MegaCart } else { Board::Rom };
        let mut rom = data.to_vec();
        if board == Board::MegaCart {
            // Whole banks, a power of two of them, so that the bank's bits can be masked.
            let banks = data.len().div_ceil(BANK).next_power_of_two();
            rom.resize(banks * BANK, 0xFF);
        }
        Ok(Self { rom, board, bank: 0, sha1: crate::lab::identify(data) })
    }

    /// Which board it is.
    #[must_use]
    pub fn board(&self) -> Board {
        self.board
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

    /// A read of $8000 to $FFFF, which can choose a bank.
    pub(crate) fn access(&mut self, address: u16) -> u8 {
        if self.board == Board::MegaCart && address >= 0xFFC0 {
            let banks = self.rom.len() / BANK;
            self.bank = (usize::from(address) & (banks - 1)) as u8;
        }
        self.read(address)
    }

    /// What $8000 to $FFFF holds, without choosing a bank.
    #[must_use]
    pub fn read(&self, address: u16) -> u8 {
        let offset = usize::from(address & 0x7FFF);
        match self.board {
            Board::Rom => self.rom[offset % self.rom.len()],
            Board::MegaCart => {
                let banks = self.rom.len() / BANK;
                let bank = if offset < BANK { banks - 1 } else { usize::from(self.bank) };
                self.rom[bank * BANK + offset % BANK]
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
}
