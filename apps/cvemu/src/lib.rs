//! cvemu's standalone mode. The app is forge's: this says what the ColecoVision is, and joins its
//! core to it.
//!
//! It is a library so that Android, and a front end with several cores in it, can load it: the
//! desktop's `main` (`main.rs`) and Android's `android_main` both start forge-app with
//! [`EMULATOR`], and a front end takes the core as [`CORE`].
#![deny(unsafe_code)]

use cvemu_core::controller::button as pad;
use cvemu_core::{Console as Cv, Settings, Video, palette};
use forge_app::screen::Screen;
use forge_app::standalone::{
    Button, Console, Core, Emulator, Input, Opens, PLAYERS, Setting, Start, Values,
};

const fn button(name: &'static str, pad: &'static str) -> Button {
    Button { name, pad }
}

/// The controller: the stick, a fire button on each side, and the keypad. The fire buttons are
/// where they are on the controller, left and right; the keypad's 1 to 4, `*` and `#` are on the
/// gamepad's other buttons, and all of it on the number keys too ([`KEYS`]).
static BUTTONS: [Button; 18] = [
    button("up", "up"),
    button("down", "down"),
    button("left", "left"),
    button("right", "right"),
    button("left_fire", "south"),
    button("right_fire", "east"),
    button("0", "r3"),
    button("1", "west"),
    button("2", "north"),
    button("3", "l1"),
    button("4", "r1"),
    button("5", "l2"),
    button("6", "r2"),
    button("7", "l3"),
    button("8", "none"),
    button("9", "none"),
    button("star", "select"),
    button("hash", "start"),
];

/// What each of them is for the core, in the same order.
const BITS: [u32; 18] = [
    pad::UP,
    pad::DOWN,
    pad::LEFT,
    pad::RIGHT,
    pad::LEFT_FIRE,
    pad::RIGHT_FIRE,
    pad::key(0),
    pad::key(1),
    pad::key(2),
    pad::key(3),
    pad::key(4),
    pad::key(5),
    pad::key(6),
    pad::key(7),
    pad::key(8),
    pad::key(9),
    pad::STAR,
    pad::HASH,
];

/// Player 1's keypad on the keyboard: the digits on both rows of number keys, `*` on minus and
/// the number pad's `.`, and `#` on equals and the number pad's Enter.
const KEYS: [(&str, u32); 24] = [
    ("Digit0", pad::key(0)),
    ("Digit1", pad::key(1)),
    ("Digit2", pad::key(2)),
    ("Digit3", pad::key(3)),
    ("Digit4", pad::key(4)),
    ("Digit5", pad::key(5)),
    ("Digit6", pad::key(6)),
    ("Digit7", pad::key(7)),
    ("Digit8", pad::key(8)),
    ("Digit9", pad::key(9)),
    ("Numpad0", pad::key(0)),
    ("Numpad1", pad::key(1)),
    ("Numpad2", pad::key(2)),
    ("Numpad3", pad::key(3)),
    ("Numpad4", pad::key(4)),
    ("Numpad5", pad::key(5)),
    ("Numpad6", pad::key(6)),
    ("Numpad7", pad::key(7)),
    ("Numpad8", pad::key(8)),
    ("Numpad9", pad::key(9)),
    ("Minus", pad::STAR),
    ("NumpadDecimal", pad::STAR),
    ("Equal", pad::HASH),
    ("NumpadEnter", pad::HASH),
];

/// The host's side of [`KEYS`], as forge-app asks for it.
static HOST_KEYS: [&str; KEYS.len()] = {
    let mut names = [""; KEYS.len()];
    let mut at = 0;
    while at < names.len() {
        names[at] = KEYS[at].0;
        at += 1;
    }
    names
};

static SETTINGS: [Setting; 1] = [Setting {
    name: "region",
    label: "Region",
    values: Values::Choice(&["NTSC", "PAL"]),
    default: 0,
    at_reset: true,
    on_controls: false,
    excludes: "",
    per_game: false,
}];

/// What forge-app runs.
pub static EMULATOR: Emulator = Emulator {
    name: "cvemu",
    version: env!("CARGO_PKG_VERSION"),
    commit: option_env!("EMUFORGE_BUILD_COMMIT"),
    files: &["col", "rom", "bin"],
    buttons: &BUTTONS,
    own_screen: false,
    settings: &SETTINGS,
    help: "\
Keys: arrows or W A S D, Z (left fire), X (right fire)
Keypad: the number keys, - or the number pad's . (*), = or the number pad's Enter (#)
Gamepad: D-pad or left stick, bottom button (left fire), right (right fire), left (1),
  top (2), shoulders (3 4), triggers (5 6), stick buttons (7 0), select (*), start (#)",
    load: |game, start| Ok(Box::new(Game::load(game, start)?)),
};

/// The core's buttons for the app's bits.
fn held_buttons(held: u32) -> u32 {
    BITS.iter()
        .enumerate()
        .fold(0, |all, (at, bit)| if held & 1 << at != 0 { all | bit } else { all })
}

struct Game {
    console: Cv,
    /// The keypad keys that player 1 holds on the keyboard.
    keys: u32,
    /// The game's file, which its id is made from.
    data: Vec<u8>,
    /// RGBA for each colour number.
    colours: [[u8; 4]; 16],
}

impl Game {
    fn load(game: &[u8], start: &Start) -> Result<Self, String> {
        let video = if start.settings()[0] == 1 { Video::Pal } else { Video::Ntsc };
        let settings = Settings { video, ..Settings::default() };
        let console = Cv::load(game, &settings).map_err(|e| e.to_string())?;
        let colours = palette().map(|[r, g, b]| [r, g, b, 0xFF]);
        Ok(Self { console, keys: 0, data: game.to_vec(), colours })
    }
}

impl Console for Game {
    fn data(&self) -> Vec<u8> {
        self.data.clone()
    }

    fn about(&self) -> (&'static str, String) {
        let region = match self.console.settings().video {
            Video::Ntsc => "NTSC",
            Video::Pal => "PAL",
        };
        ("Region", region.into())
    }

    fn keys(&self) -> &'static [&'static str] {
        &HOST_KEYS
    }

    fn set_keys(&mut self, held: u128) {
        self.keys =
            (0..KEYS.len()).filter(|&at| held >> at & 1 != 0).fold(0, |all, at| all | KEYS[at].1);
    }

    fn step(&mut self, input: &[Input; PLAYERS]) -> Result<(), String> {
        let one = held_buttons(input[0].buttons) | self.keys;
        self.console.run_frame([one, held_buttons(input[1].buttons)]);
        Ok(())
    }

    /// The console's reset button.
    fn reset(&mut self) -> bool {
        self.console.reset();
        true
    }

    fn present(&mut self, screen: &mut Screen<'_>) -> Result<(), String> {
        let picture = self.console.picture();
        // Each dot is written once, where the screen wants it.
        let into = screen.pixels(picture.width as u32, picture.height as u32);
        for (&colour, out) in picture.pixels.iter().zip(into.as_chunks_mut().0) {
            *out = self.colours[usize::from(colour & 0x0F)];
        }
        Ok(())
    }

    fn square(&self) -> f64 {
        let picture = self.console.picture();
        picture.width as f64 / picture.height as f64
    }

    fn sound(&self) -> &[i16] {
        self.console.sound()
    }

    fn sound_rate(&self) -> f64 {
        Cv::SOUND_RATE
    }

    fn frame_rate(&self) -> f64 {
        self.console.frame_rate()
    }

    fn set(&mut self, _setting: usize, _value: i32) {}

    fn save_state(&mut self) -> Vec<u8> {
        self.console.save_state()
    }

    fn load_state(&mut self, state: &[u8]) -> Result<(), String> {
        self.console.load_state(state)
    }

    fn battery(&self) -> Option<&[u8]> {
        None
    }
}

/// The core as a front end takes it: a game is a file that is read whole.
pub static CORE: Core = Core { emulator: &EMULATOR, opens: Opens::Files };

/// What the desktop knows the app by: its id, its icon and its desktop entry (forge-app's
/// `desktop`). A front end can show the icon too.
pub const DESKTOP: forge_app::desktop::App = forge_app::desktop::App {
    id: "cvemu",
    icon: Some(include_bytes!("../../../packaging/linux/cvemu.png")),
    entry: Some(include_str!("../../../packaging/linux/cvemu.desktop")),
};

/// Does all that the desktop app does.
#[cfg(not(target_os = "android"))]
pub fn main() -> std::process::ExitCode {
    forge_app::desktop::set(DESKTOP);
    forge_app::standalone::main(&EMULATOR)
}

/// Where Android starts the app (forge-app's NativeActivity). A front end with several cores in
/// one library has its own, and turns this one off (the `activity` feature).
#[cfg(all(target_os = "android", feature = "activity"))]
#[allow(unsafe_code, reason = "the activity finds the app by this name")]
#[unsafe(no_mangle)]
fn android_main(app: forge_app::standalone::AndroidApp) {
    forge_app::standalone::android_main(&EMULATOR, app);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn each_button_is_its_own_on_the_controller() {
        let all = (0..BUTTONS.len()).fold(0, |all, at| {
            let bit = held_buttons(1 << at);
            assert!(bit.is_power_of_two() && all & bit == 0, "{}", BUTTONS[at].name);
            all | bit
        });
        assert_eq!(all, pad::ALL);
    }
}
