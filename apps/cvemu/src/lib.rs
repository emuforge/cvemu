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
#[cfg(feature = "overscan")]
use forge_extra_overscan::{OverscanPreset, STANDARD_CHOICES, crop_rgba};
#[cfg(feature = "keypad")]
use forge_keypad::{COLECO_3X4, KeypadConfig, KeypadOverlay, OPACITY_CHOICES, Opacity};

const fn button(name: &'static str, pad: &'static str) -> Button {
    Button { name, pad }
}

const fn setting(
    name: &'static str,
    label: &'static str,
    values: Values,
    default: i32,
    at_reset: bool,
    on_controls: bool,
) -> Setting {
    Setting { name, label, values, default, at_reset, on_controls, excludes: "", per_game: false }
}

/// The controller: the stick, a fire button on each side, the keypad, and the `l2` on-screen
/// keypad trigger. The fire buttons are where they are on the controller, left and right; the
/// keypad's 1 to 4, `*` and `#` are on the gamepad's other buttons, and all of it on the number
/// keys too ([`KEYS`]).
static BUTTONS: [Button; 19] = [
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
    button("5", "none"),
    button("6", "r2"),
    button("7", "l3"),
    button("8", "none"),
    button("9", "none"),
    button("star", "select"),
    button("hash", "start"),
    button("keypad", "l2"),
];

/// What each core button is for the core, in the same order as the first 18 entries of [`BUTTONS`].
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

#[cfg(feature = "keypad")]
const KEYPAD_TRIGGER_BIT: u32 = 18;
#[cfg(feature = "keypad")]
const KEYPAD_CONFIRM_BIT: u32 = 4;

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

static SETTINGS: &[Setting] = &[
    setting("region", "Region", Values::Choice(&["Auto", "NTSC", "PAL"]), 0, true, false),
    setting(
        "spinners",
        "Controller Type",
        Values::Choice(&["Standard", "Super Action", "Wheel", "Roller Controller"]),
        0,
        false,
        true,
    ),
    setting(
        "spinner_sensitivity",
        "Spinner Sensitivity",
        Values::Range(1, 10, 1, ""),
        5,
        false,
        true,
    ),
    #[cfg(feature = "overscan")]
    setting("overscan", "Overscan Crop", Values::Choice(STANDARD_CHOICES), 0, false, false),
    #[cfg(feature = "keypad")]
    setting("keypad_opacity", "Keypad Opacity", Values::Choice(&OPACITY_CHOICES), 1, false, false),
    #[cfg(feature = "f18a")]
    setting(
        "f18a_palette",
        "Color Palette",
        Values::Choice(&["TMS9918 Standard", "F18A Vivid", "Warm CRT"]),
        0,
        false,
        false,
    ),
    #[cfg(feature = "f18a")]
    setting("f18a_enhanced", "F18A Enhanced VDP", Values::Toggle, 0, false, false),
    #[cfg(feature = "no_sprite_limit")]
    setting("no_sprite_limit", "Remove 4-Sprite Limit", Values::Toggle, 0, false, false),
    setting("sgm", "Super Game Module", Values::Choice(&["Auto", "On", "Off"]), 0, true, false),
];

/// Looks up the initial value of a named setting from `Start`, falling back to its default.
fn setting_value(start: &Start, name: &str) -> i32 {
    SETTINGS
        .iter()
        .position(|s| s.name == name)
        .and_then(|idx| start.settings().get(idx).copied())
        .unwrap_or_else(|| SETTINGS.iter().find(|s| s.name == name).map_or(0, |s| s.default))
}

/// Best-effort TV standard from parenthesized or bracketed region tags in the filename.
fn region_from_name(name: &str) -> Option<Video> {
    let mut saw_ntsc = false;
    let mut saw_pal = false;
    let mut rest = name;
    while let Some(open_at) = rest.find(['(', '[']) {
        let close = if rest.as_bytes()[open_at] == b'(' { ')' } else { ']' };
        let after = &rest[open_at + 1..];
        let Some(close_at) = after.find(close) else {
            break;
        };
        for raw in after[..close_at].split([',', ';', '+', '/']) {
            match raw.trim().to_ascii_lowercase().as_str() {
                "usa" | "us" | "u" | "ue" | "canada" | "ca" | "japan" | "jp" | "ntsc" | "world"
                | "w" => saw_ntsc = true,
                "europe" | "eur" | "eu" | "e" | "france" | "germany" | "uk" | "pal"
                | "australia" => saw_pal = true,
                _ => {}
            }
        }
        rest = &after[close_at + 1..];
    }
    if saw_ntsc {
        Some(Video::Ntsc)
    } else if saw_pal {
        Some(Video::Pal)
    } else {
        None
    }
}

/// Builds the 16-color RGBA8 palette for the active palette mode.
fn build_palette_rgba(preset: i32) -> [[u8; 4]; 16] {
    let base = palette();
    #[cfg(not(feature = "f18a"))]
    let _ = preset;
    #[cfg(feature = "f18a")]
    match preset {
        1 => {
            // F18A Vivid: crisp digital 12-bit-stepped RGB palette with higher contrast.
            let mut out = [[0u8; 4]; 16];
            for (i, &[r, g, b]) in base.iter().enumerate() {
                if i <= 1 {
                    out[i] = [0, 0, 0, 0xFF];
                    continue;
                }
                // Boost saturation slightly around luma and quantize to 4-bit DAC steps.
                let rf = f64::from(r) / 255.0;
                let gf = f64::from(g) / 255.0;
                let bf = f64::from(b) / 255.0;
                let luma = 0.299 * rf + 0.587 * gf + 0.114 * bf;
                let boost = |c: f64| -> u8 {
                    let v = (luma + (c - luma) * 1.18).clamp(0.0, 1.0);
                    let step = (v * 15.0).round() as u8;
                    step * 17
                };
                out[i] = [boost(rf), boost(gf), boost(bf), 0xFF];
            }
            return out;
        }
        2 => {
            // Warm CRT: gentle warm phosphor white-point shift on TI voltages.
            let mut out = [[0u8; 4]; 16];
            for (i, &[r, g, b]) in base.iter().enumerate() {
                let nr = (f64::from(r) * 1.04).clamp(0.0, 255.0).round() as u8;
                let ng = (f64::from(g) * 1.00).clamp(0.0, 255.0).round() as u8;
                let nb = (f64::from(b) * 0.92).clamp(0.0, 255.0).round() as u8;
                out[i] = [nr, ng, nb, 0xFF];
            }
            return out;
        }
        _ => {}
    }
    base.map(|[r, g, b]| [r, g, b, 0xFF])
}

/// Maps a [`COLECO_3X4`] cell code (`0..=11`) to its [`cvemu_core::controller::button`] bit.
#[cfg(feature = "keypad")]
const fn coleco_keypad_bit(code: u16) -> u32 {
    match code {
        0..=8 => pad::key((code as u32) + 1),
        9 => pad::STAR,
        10 => pad::key(0),
        11 => pad::HASH,
        _ => 0,
    }
}

/// What forge-app runs.
pub static EMULATOR: Emulator = Emulator {
    name: "cvemu",
    version: env!("CARGO_PKG_VERSION"),
    commit: option_env!("EMUFORGE_BUILD_COMMIT"),
    files: &["col", "rom", "bin"],
    buttons: &BUTTONS,
    own_screen: false,
    settings: SETTINGS,
    help: "\
Keys: arrows or W A S D, Z (left fire), X (right fire)
Keypad: the number keys, - or the number pad's . (*), = or the number pad's Enter (#)
On-screen keypad: hold L2 (left trigger), move with D-pad/left stick, press south (left fire)
Gamepad: D-pad or left stick, bottom button (left fire), right (right fire), left (1),
  top (2), shoulders (3 4), right trigger (6), stick buttons (7 0), select (*), start (#)",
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
    /// Controller mode (`0` = Standard, `1` = Super Action, `2` = Wheel, `3` = Roller Controller).
    #[allow(dead_code)]
    spinners: i32,
    /// Spinner sensitivity (`1..=10`).
    #[allow(dead_code)]
    spinner_sensitivity: i32,
    /// Super Game Module preference (`0` = Auto, `1` = On, `2` = Off).
    #[allow(dead_code)]
    sgm: i32,
    #[cfg(feature = "no_sprite_limit")]
    #[allow(dead_code)]
    no_sprite_limit: bool,
    #[cfg(feature = "f18a")]
    #[allow(dead_code)]
    f18a_enhanced: bool,
    #[cfg(feature = "overscan")]
    overscan: OverscanPreset,
    #[cfg(feature = "overscan")]
    crop_rgba: Vec<u8>,
    #[cfg(feature = "keypad")]
    keypad_ui: [KeypadOverlay; 2],
    #[cfg(feature = "keypad")]
    keypad_opacity: Opacity,
    #[cfg(any(feature = "overscan", feature = "keypad"))]
    frame_rgba: Vec<u8>,
}

impl Game {
    fn load(game: &[u8], start: &Start) -> Result<Self, String> {
        let video = match setting_value(start, "region") {
            1 => Video::Ntsc,
            2 => Video::Pal,
            _ => start.game_name().and_then(region_from_name).unwrap_or(Video::Ntsc),
        };
        let settings = Settings { video, ..Settings::default() };
        let console = Cv::load(game, &settings).map_err(|e| e.to_string())?;
        #[cfg(feature = "f18a")]
        let palette_preset = setting_value(start, "f18a_palette");
        #[cfg(not(feature = "f18a"))]
        let palette_preset = 0;
        let colours = build_palette_rgba(palette_preset);
        Ok(Self {
            console,
            keys: 0,
            data: game.to_vec(),
            colours,
            spinners: setting_value(start, "spinners"),
            spinner_sensitivity: setting_value(start, "spinner_sensitivity").clamp(1, 10),
            sgm: setting_value(start, "sgm"),
            #[cfg(feature = "no_sprite_limit")]
            no_sprite_limit: setting_value(start, "no_sprite_limit") != 0,
            #[cfg(feature = "f18a")]
            f18a_enhanced: setting_value(start, "f18a_enhanced") != 0,
            #[cfg(feature = "overscan")]
            overscan: OverscanPreset::from_standard_index(setting_value(start, "overscan") as usize),
            #[cfg(feature = "overscan")]
            crop_rgba: Vec::new(),
            #[cfg(feature = "keypad")]
            keypad_ui: [
                KeypadOverlay::new(KeypadConfig::with_buttons(
                    KEYPAD_TRIGGER_BIT,
                    KEYPAD_CONFIRM_BIT,
                )),
                KeypadOverlay::new(KeypadConfig::with_buttons(
                    KEYPAD_TRIGGER_BIT,
                    KEYPAD_CONFIRM_BIT,
                )),
            ],
            #[cfg(feature = "keypad")]
            keypad_opacity: Opacity::from_index(setting_value(start, "keypad_opacity") as usize),
            #[cfg(any(feature = "overscan", feature = "keypad"))]
            frame_rgba: Vec::new(),
        })
    }

    fn has_post_processing(&self) -> bool {
        #[cfg(feature = "overscan")]
        if !self.overscan.is_off() {
            return true;
        }
        #[cfg(feature = "keypad")]
        if self.keypad_ui[0].is_active() || self.keypad_ui[1].is_active() {
            return true;
        }
        false
    }

    #[cfg(feature = "keypad")]
    fn player_buttons(input: &Input, extra_keys: u32, overlay: &mut KeypadOverlay) -> u32 {
        let (open, code) = overlay.update(input.buttons, input.axes[0], input.axes[1], &COLECO_3X4);
        if open {
            let mut out = extra_keys | code.map_or(0, coleco_keypad_bit);
            // Keep * (select, bit 16) and # (start, bit 17) directly usable while open.
            if (input.buttons & (1 << 16)) != 0 {
                out |= pad::STAR;
            }
            if (input.buttons & (1 << 17)) != 0 {
                out |= pad::HASH;
            }
            return out;
        }
        held_buttons(input.buttons) | extra_keys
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
        #[cfg(feature = "keypad")]
        let (one, two) = (
            Self::player_buttons(&input[0], self.keys, &mut self.keypad_ui[0]),
            Self::player_buttons(&input[1], 0, &mut self.keypad_ui[1]),
        );
        #[cfg(not(feature = "keypad"))]
        let (one, two) =
            (held_buttons(input[0].buttons) | self.keys, held_buttons(input[1].buttons));
        self.console.run_frame([one, two]);
        Ok(())
    }

    /// The console's reset button.
    fn reset(&mut self) -> bool {
        self.console.reset();
        #[cfg(feature = "keypad")]
        for ui in &mut self.keypad_ui {
            ui.reset();
        }
        true
    }

    fn present(&mut self, screen: &mut Screen<'_>) -> Result<(), String> {
        let picture = self.console.picture();
        let w = picture.width;
        let h = picture.height;

        if !self.has_post_processing() {
            // Strict zero-cost fast path: write each dot once directly into screen memory.
            let into = screen.pixels(w as u32, h as u32);
            for (&colour, out) in picture.pixels.iter().zip(into.as_chunks_mut::<4>().0) {
                *out = self.colours[usize::from(colour & 0x0F)];
            }
            return Ok(());
        }

        #[cfg(any(feature = "overscan", feature = "keypad"))]
        {
            let needed = w * h * 4;
            if self.frame_rgba.len() != needed {
                self.frame_rgba.resize(needed, 0);
            }
            for (&colour, out) in picture.pixels.iter().zip(self.frame_rgba.as_chunks_mut::<4>().0)
            {
                *out = self.colours[usize::from(colour & 0x0F)];
            }

            #[cfg(feature = "overscan")]
            let (out_w, out_h, use_crop) = {
                let crop = self.overscan.crop_for_dimensions(w, h);
                if crop.is_empty() {
                    (w, h, false)
                } else {
                    let (cw, ch) = crop_rgba(&self.frame_rgba, w, h, crop, &mut self.crop_rgba);
                    (cw, ch, true)
                }
            };
            #[cfg(not(feature = "overscan"))]
            let (out_w, out_h, use_crop) = (w, h, false);

            #[cfg(feature = "overscan")]
            let target_buf: &mut [u8] =
                if use_crop { &mut self.crop_rgba } else { &mut self.frame_rgba };
            #[cfg(not(feature = "overscan"))]
            let target_buf: &mut [u8] = {
                let _ = use_crop;
                &mut self.frame_rgba
            };

            #[cfg(feature = "keypad")]
            {
                self.keypad_ui[0].draw_rgba(
                    target_buf,
                    out_w,
                    out_h,
                    &COLECO_3X4,
                    true,
                    self.keypad_opacity,
                );
                self.keypad_ui[1].draw_rgba(
                    target_buf,
                    out_w,
                    out_h,
                    &COLECO_3X4,
                    false,
                    self.keypad_opacity,
                );
            }

            let into = screen.pixels(out_w as u32, out_h as u32);
            into.copy_from_slice(target_buf);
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

    fn set(&mut self, setting: usize, value: i32) {
        let Some(def) = SETTINGS.get(setting) else {
            return;
        };
        match def.name {
            "spinners" => self.spinners = value,
            "spinner_sensitivity" => self.spinner_sensitivity = value.clamp(1, 10),
            #[cfg(feature = "overscan")]
            "overscan" => {
                self.overscan = OverscanPreset::from_standard_index(value as usize);
            }
            #[cfg(feature = "keypad")]
            "keypad_opacity" => {
                self.keypad_opacity = Opacity::from_index(value as usize);
            }
            #[cfg(feature = "f18a")]
            "f18a_palette" => {
                self.colours = build_palette_rgba(value);
            }
            #[cfg(feature = "f18a")]
            "f18a_enhanced" => {
                self.f18a_enhanced = value != 0;
            }
            #[cfg(feature = "no_sprite_limit")]
            "no_sprite_limit" => {
                self.no_sprite_limit = value != 0;
            }
            _ => {}
        }
    }

    fn save_state(&mut self) -> Vec<u8> {
        self.console.save_state()
    }

    fn load_state(&mut self, state: &[u8]) -> Result<(), String> {
        self.console.load_state(state)?;
        #[cfg(feature = "keypad")]
        for ui in &mut self.keypad_ui {
            ui.reset();
        }
        Ok(())
    }

    fn battery(&self) -> Option<&[u8]> {
        None
    }

    fn system_ram(&mut self) -> Option<&mut [u8]> {
        Some(self.console.ram_mut())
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

    fn default_settings_vec() -> Vec<i32> {
        SETTINGS.iter().map(|s| s.default).collect()
    }

    #[test]
    fn each_button_is_its_own_on_the_controller() {
        let all = (0..BITS.len()).fold(0, |all, at| {
            let bit = held_buttons(1 << at);
            assert!(bit.is_power_of_two() && all & bit == 0, "{}", BUTTONS[at].name);
            all | bit
        });
        assert_eq!(all, pad::ALL);
    }

    #[test]
    fn default_extras_are_off_and_zero_cost() {
        for name in ["overscan", "f18a_palette", "f18a_enhanced", "no_sprite_limit"] {
            if let Some(s) = SETTINGS.iter().find(|s| s.name == name) {
                assert_eq!(s.default, 0, "{name} must default to 0 (Off)");
            }
        }

        let rom = vec![0u8; 0x8000];
        let defs = default_settings_vec();
        let mut game = Game::load(&rom, &Start::for_tests(&defs)).unwrap();
        assert!(!game.has_post_processing());
        assert_eq!(game.system_ram().unwrap().len(), 1024);

        let idle = [Input::default(); PLAYERS];
        game.step(&idle).unwrap();
        let (mut memory, mut scratch) = (Vec::new(), Vec::new());
        let mut screen = Screen::in_memory(&mut memory, &mut scratch);
        game.present(&mut screen).unwrap();
        assert_eq!(screen.pixels_put(), Some((256, 192)));

        #[cfg(any(feature = "overscan", feature = "keypad"))]
        assert_eq!(game.frame_rgba.capacity(), 0);
    }

    #[test]
    fn auto_region_detects_pal_and_ntsc() {
        let rom = vec![0u8; 0x8000];
        let defs = default_settings_vec();
        let pal = Start::for_tests(&defs).with_game_name("Smurf (Europe).col");
        let ntsc = Start::for_tests(&defs).with_game_name("Donkey Kong (USA).col");
        assert_eq!(Game::load(&rom, &pal).unwrap().console.settings().video, Video::Pal);
        assert_eq!(Game::load(&rom, &ntsc).unwrap().console.settings().video, Video::Ntsc);
    }

    #[cfg(feature = "keypad")]
    #[test]
    fn coleco_keypad_maps_all_12_keys_and_captures_input() {
        let mut seen = 0u32;
        for cell in COLECO_3X4.cells {
            let bit = coleco_keypad_bit(cell.code);
            assert!(bit.is_power_of_two() && (seen & bit) == 0, "cell {}", cell.label);
            seen |= bit;
        }

        let mut ui =
            KeypadOverlay::new(KeypadConfig::with_buttons(KEYPAD_TRIGGER_BIT, KEYPAD_CONFIRM_BIT));
        let l2 = 1u32 << KEYPAD_TRIGGER_BIT;
        let south = 1u32 << KEYPAD_CONFIRM_BIT;
        let right = 1u32 << 3;

        // Open on '1' (0, 0) without firing or steering.
        let b0 = Game::player_buttons(&Input { buttons: l2, ..Input::default() }, 0, &mut ui);
        assert!(ui.is_active());
        assert_eq!(b0, 0);

        // Move right to '2' (0, 1) and press south -> presses keypad '2' only.
        let _ =
            Game::player_buttons(&Input { buttons: l2 | right, ..Input::default() }, 0, &mut ui);
        let b2 =
            Game::player_buttons(&Input { buttons: l2 | south, ..Input::default() }, 0, &mut ui);
        assert_eq!(b2, pad::key(2));
        assert_eq!(b2 & (pad::LEFT_FIRE | pad::RIGHT), 0);
    }
}
