//! The cvemu compatibility lab: forge's lab of stepped consoles, with what it needs to know of the
//! ColecoVision. See `README.md`.
#![forbid(unsafe_code)]

use std::path::Path;
use std::process::ExitCode;

use cvemu_core::controller::button;
use cvemu_core::{Console as Cv, Settings, palette};
use forge_app::files;
use forge_sweep::serde_json::json;
use forge_sweep::{Buttons, Lab, Machine, NotStarted, Notes, Picture};

/// The ends of the names of games' files.
const GAMES: &[&str] = &["col", "rom", "bin"];

static LAB: Lab = Lab {
    emulator: "cvemu",
    system: "colecovision",
    commit: env!("LAB_COMMIT"),
    games: include_str!("../games.tsv"),
    kinds: GAMES,
    identify,
    start,
};

fn identify(path: &Path) -> Result<String, String> {
    Ok(cvemu_core::lab::identify(&files::read_game(path, GAMES)?))
}

fn start(path: &Path) -> Result<Box<dyn Machine>, NotStarted> {
    let game = files::read_game(path, GAMES).map_err(|_| NotStarted::File)?;
    let console =
        Cv::load(&game, &Settings::default()).map_err(|e| NotStarted::Game(e.to_string()))?;
    Ok(Box::new(Console { console, colours: palette() }))
}

struct Console {
    console: Cv,
    colours: [[u8; 3]; 16],
}

/// Which buttons of the controller those are. The console has no Start: a game is chosen and
/// started on the keypad, and 1 is the first choice of nearly all of them (one player, the easiest
/// game), so Start is key 1. Button 1 is the left fire button and 2 the right one.
fn held(held: Buttons) -> u32 {
    let Buttons { start, yes, no, right, left, up, down } = held;
    [
        (start, button::key(1)),
        (yes, button::LEFT_FIRE),
        (no, button::RIGHT_FIRE),
        (right, button::RIGHT),
        (left, button::LEFT),
        (up, button::UP),
        (down, button::DOWN),
    ]
    .into_iter()
    .fold(0, |all, (on, bit)| if on { all | bit } else { all })
}

impl Machine for Console {
    fn rate(&self) -> f64 {
        self.console.frame_rate()
    }

    fn run_frame(&mut self, buttons: Buttons) -> Result<(), String> {
        self.console.run_frame([held(buttons), 0]);
        Ok(())
    }

    fn picture(&self) -> Picture {
        let picture = self.console.picture();
        Picture {
            width: picture.width,
            height: picture.height,
            rgb: picture
                .pixels
                .iter()
                .take(picture.width * picture.height)
                .flat_map(|&colour| self.colours[usize::from(colour & 0x0F)])
                .collect(),
        }
    }

    fn save_state(&mut self) -> Vec<u8> {
        self.console.save_state()
    }

    fn load_state(&mut self, state: &[u8]) -> Result<(), String> {
        self.console.load_state(state)
    }

    /// The board, and the header's first two bytes: a cartridge without $AA55 or $55AA there is
    /// not started by OS7, and is worth a look.
    fn notes(&self) -> Option<Notes> {
        let cartridge = self.console.cartridge();
        let signature = cartridge.signature();
        let what = json!({
            "board": format!("{:?}", cartridge.board()),
            "signature": format!("{signature:04X}"),
        });
        Some(Notes { look: !matches!(signature, 0xAA55 | 0x55AA), what })
    }
}

fn main() -> ExitCode {
    forge_sweep::main(&LAB)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_list_of_games_is_as_it_should_be() {
        forge_sweep::games::check(LAB.games).unwrap();
    }

    #[test]
    fn each_button_is_its_own() {
        let press = |change: fn(&mut Buttons)| {
            let mut buttons = Buttons::default();
            change(&mut buttons);
            held(buttons)
        };
        let all = [
            press(|b| b.start = true),
            press(|b| b.yes = true),
            press(|b| b.no = true),
            press(|b| b.right = true),
            press(|b| b.left = true),
            press(|b| b.up = true),
            press(|b| b.down = true),
        ];
        assert_eq!(all.map(u32::count_ones), [1; 7]);
        assert_eq!(all.into_iter().fold(0, |all, bit| all | bit).count_ones(), 7);
        assert_eq!(held(Buttons::default()), 0);
    }

    /// A folder of this test's own.
    fn folder(test: &str) -> std::path::PathBuf {
        let folder = std::env::temp_dir().join(format!("cvemu-lab-{test}-{}", std::process::id()));
        std::fs::create_dir_all(&folder).unwrap();
        folder
    }

    /// A game of our own, which OS7 starts at once ($55 $AA, and where to start at $800A): it counts
    /// in RAM. `ld hl,$7000; loop: inc (hl); jr loop`
    const COUNTS: &[u8] =
        &[0x55, 0xAA, 0, 0, 0, 0, 0, 0, 0, 0, 0x0C, 0x80, 0x21, 0x00, 0x70, 0x34, 0x18, 0xFD];

    #[test]
    fn a_game_is_known_by_its_data() {
        let folder = folder("known");
        let col = folder.join("made.col");
        std::fs::write(&col, COUNTS).unwrap();
        assert_eq!(identify(&col), Ok(files::game_id(COUNTS)));
        assert!(start(&folder.join("none.col")).is_err());
        std::fs::write(&col, []).unwrap();
        assert!(matches!(start(&col), Err(NotStarted::Game(_))));
        let _ = std::fs::remove_dir_all(folder);
    }

    #[test]
    fn a_game_runs_and_goes_on_the_same_from_its_state() {
        let folder = folder("runs");
        let game = folder.join("made.col");
        std::fs::write(&game, COUNTS).unwrap();
        let mut console = start(&game).unwrap_or_else(|_| panic!("it does not start"));
        assert!((59.0..61.0).contains(&console.rate()));
        console.run_frame(Buttons { start: true, ..Buttons::default() }).unwrap();
        let picture = console.picture();
        assert_eq!(picture.rgb.len(), picture.width * picture.height * 3);
        let state = console.save_state();
        console.run_frame(Buttons::default()).unwrap();
        let after = console.save_state();
        assert!(after != state);
        console.load_state(&state).unwrap();
        assert!(console.save_state() == state);
        console.run_frame(Buttons::default()).unwrap();
        assert!(console.save_state() == after);
        assert!(console.load_state(&state[..4]).is_err());
        let _ = std::fs::remove_dir_all(folder);
    }

    #[test]
    fn a_cartridge_that_os7_does_not_start_is_worth_a_look() {
        let mut console = Console {
            console: Cv::load(COUNTS, &Settings::default()).unwrap(),
            colours: palette(),
        };
        console.run_frame(Buttons::default()).unwrap();
        let notes = console.notes().unwrap();
        assert_eq!(notes.what["board"], "Rom");
        assert_eq!(notes.what["signature"], "AA55");
        assert!(!notes.look);
        let other = Console {
            console: Cv::load(&[0x00, 0x00, 0x18, 0xFE], &Settings::default()).unwrap(),
            colours: palette(),
        };
        assert!(other.notes().unwrap().look);
    }

    #[test]
    fn a_game_of_our_own_does_the_same_each_time_and_from_its_state() {
        let folder = folder("steady");
        let game = folder.join("made.col");
        std::fs::write(&game, COUNTS).unwrap();
        let start = || start(&game).map_err(|why| format!("{why:?}"));
        let found = forge_sweep::steady(&start, 4).unwrap();
        assert!(found.is_steady(), "{found}");
        let _ = std::fs::remove_dir_all(folder);
    }
}
