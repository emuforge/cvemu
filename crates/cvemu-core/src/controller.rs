//! The hand controllers: a joystick with a fire button on each side, and a keypad of 12 keys.
//!
//! **Two halves, one port.** The console reads each controller through one port, and a write
//! chooses which half answers: the joystick with the left fire button, or the keypad with the
//! right one. The choice is one line, shared by both controllers. Each line is pulled low while
//! its button is held (Jay Tilton, "ColecoVision Controller Port", 1998: its pins 1 to 4 are
//! north, south, west and east in one half and the keypad's lines in the other, and pin 6 the
//! fire button of each half).
//!
//! **Which pin is which bit** is not in what was read. Atari's Galaxian, which reads the port
//! itself, moves right with bit 1 low and left with bit 3 low (`cvemu-dev --hold`), so pin 4 (east)
//! is bit 1 and pin 3 (west) bit 3; pin 1 (north) as bit 0 and pin 2 (south) as bit 2 are the rest
//! (guess for which of the two is which).
//!
//! **The keypad's codes are from games,** and not from the joystick's pins: Tilton's table with
//! them gave codes with bits 0 and 1, and 2 and 3, the other way round. Montezuma's Revenge asks
//! for level 1, 2 or 3 and compares what OS7's $1F76 leaves at $73F0, the port's lines inverted,
//! with $82, $88 and $83; Chuck Norris - Superkicks takes 2 for one player and 8 for two; so keys
//! 1, 2 and 3 pull lines $2, $8 and $3 low, codes $D, $7 and $C. Video Hustler, which reads the
//! port itself, compares it with $D, $7 and $9 (1, 2 and *). With the same swap, Tilton's other
//! keys give the codes below, which are also those that an agent's general knowledge has.
//!
//! **Bit 7 reads 0:** Sewer Sam ANDs the four reads together and compares them with $7F for
//! nothing held (at $81AD), and Montezuma's $82 has bit 7 set after OS7 inverts the port.

use forge_state::{StateIo, Stateful};

/// The buttons of one controller, as bits of the `u32` that [`crate::Console::run_frame`] takes.
pub mod button {
    /// Up.
    pub const UP: u32 = 1 << 0;
    /// Down.
    pub const DOWN: u32 = 1 << 1;
    /// Left.
    pub const LEFT: u32 = 1 << 2;
    /// Right.
    pub const RIGHT: u32 = 1 << 3;
    /// The fire button on the left side, read with the joystick.
    pub const LEFT_FIRE: u32 = 1 << 4;
    /// The fire button on the right side, read with the keypad.
    pub const RIGHT_FIRE: u32 = 1 << 5;
    /// Keypad 0. Keys 1 to 9 follow it, each a bit higher: `KEY_0 << n` is key `n`.
    pub const KEY_0: u32 = 1 << 6;
    /// Keypad `*`.
    pub const STAR: u32 = 1 << 16;
    /// Keypad `#`.
    pub const HASH: u32 = 1 << 17;
    /// All of them.
    pub const ALL: u32 = (1 << 18) - 1;

    /// Keypad key `n`, 0 to 9.
    #[must_use]
    pub const fn key(n: u32) -> u32 {
        KEY_0 << n
    }
}

/// Which half of both controllers the port reads.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Half {
    /// The keypad and the right fire button.
    #[default]
    Keypad,
    /// The joystick and the left fire button.
    Joystick,
}

/// What a key of the keypad puts on bits 3 to 0, for keys 0 to 9, then `*` and `#` (above). No key
/// held reads $F.
pub const KEYPAD: [u8; 12] =
    [0x0A, 0x0D, 0x07, 0x0C, 0x02, 0x03, 0x0E, 0x05, 0x01, 0x0B, 0x09, 0x06];

/// The two controllers and the half that is chosen.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Controllers {
    /// What each holds now: input, and not state.
    held: [u32; 2],
    /// The half that the last write chose.
    half: Half,
}

impl Controllers {
    /// The buttons now held.
    pub fn set(&mut self, held: [u32; 2]) {
        self.held = held;
    }

    /// Chooses which half the port reads.
    pub fn choose(&mut self, half: Half) {
        self.half = half;
    }

    /// The half that is chosen.
    #[must_use]
    pub fn half(&self) -> Half {
        self.half
    }

    /// What controller `which` (0 or 1) gives on the port now.
    ///
    /// Bits 4 and 5 have nothing on them, and read 1 (guess: no document read so far says what
    /// they are); bit 7 reads 0 (above).
    #[must_use]
    pub fn read(&self, which: usize) -> u8 {
        let held = self.held[which];
        let on = |bit: u32| held & bit != 0;
        match self.half {
            Half::Joystick => {
                // Bit 0 up, 1 right, 2 down, 3 left (above), 6 the left fire button (pin 6 is the
                // fifth line read, after pins 1 to 4 and 5, which the joystick leaves high: guess).
                let low = u8::from(on(button::UP))
                    | u8::from(on(button::RIGHT)) << 1
                    | u8::from(on(button::DOWN)) << 2
                    | u8::from(on(button::LEFT)) << 3
                    | u8::from(on(button::LEFT_FIRE)) << 6;
                !low & 0x7F
            }
            Half::Keypad => {
                // Keys held together pull all of their lines low: "mashing buttons 1 and 2 on the
                // keypad produces the same result as mashing button 7" (Tilton).
                let code = (0..12)
                    .filter(|&at| held & (button::KEY_0 << at) != 0)
                    .fold(0x0F, |code, at| code & KEYPAD[at]);
                let fire = u8::from(on(button::RIGHT_FIRE)) << 6;
                0x70 & !fire | code
            }
        }
    }
}

impl Stateful for Controllers {
    fn state(&mut self, io: &mut StateIo) {
        let mut joystick = self.half == Half::Joystick;
        joystick.state(io);
        self.half = if joystick { Half::Joystick } else { Half::Keypad };
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nothing_held_reads_all_ones_but_the_keypad_s_code() {
        let mut pads = Controllers::default();
        assert_eq!(pads.read(0), 0x7F, "the keypad's no key is $F, and bit 7 is 0");
        pads.choose(Half::Joystick);
        assert_eq!(pads.read(1), 0x7F);
    }

    #[test]
    fn each_half_reads_its_own_buttons() {
        let mut pads = Controllers::default();
        pads.set([button::UP | button::LEFT_FIRE | button::key(5) | button::RIGHT_FIRE, 0]);
        assert_eq!(pads.read(0), 0x33, "keypad 5 and the right fire button");
        pads.choose(Half::Joystick);
        assert_eq!(pads.read(0), !0x41 & 0x7F, "up and the left fire button");
        assert_eq!(pads.read(1), 0x7F);
    }

    #[test]
    fn keys_held_together_pull_all_of_their_lines_low() {
        let mut pads = Controllers::default();
        pads.set([button::key(1) | button::key(2), 0]);
        assert_eq!(pads.read(0) & 0x0F, KEYPAD[7], "1 and 2 together read as 7 (Tilton)");
    }

    #[test]
    fn every_key_has_its_own_code() {
        let mut codes: Vec<u8> = KEYPAD.to_vec();
        codes.sort_unstable();
        codes.dedup();
        assert_eq!(codes.len(), 12);
        assert!(!codes.contains(&0x0F));
    }
}
