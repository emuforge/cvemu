//! The ColecoVision as a library.
//!
//! Every mode of the one binary (standalone, `--core`, the C API and libretro)
//! uses it through emuforge's own interface, and so do the lab and the tests.
//! The core has no window, sound device, gamepad, clock or file dialog: a mode
//! gives it input and shows what it makes. The same settings, game and input
//! give the same output on every machine.
//!
//! It is our own implementation from public documentation and tests (`ATTRIBUTION.md`). The chips
//! are crates that know no console: `forge-z80`, `forge-tms9918` and `forge-sn76489`. The
//! console's own program is ours too ([`os7`]): a game is all that a player needs.
#![forbid(unsafe_code)]

pub mod bus;
pub mod cartridge;
pub mod controller;
pub mod lab;
pub mod os7;

pub use forge_sn76489::Registers as PsgRegisters;
use forge_sn76489::{DIVIDER, Kind, Psg};
use forge_state::{StateIo, Stateful};
use forge_tms9918::{LINE, Picture, Vdp};
pub use forge_z80::Cpu;

pub use cartridge::{Board, Cartridge, Error};
pub use forge_tms9918::{Video, palette};

use crate::bus::{Bus, VDP_CLOCKS};

/// What has to be the same for two runs to be the same.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Settings {
    /// NTSC (TMS9928A) or PAL (TMS9929A).
    pub video: Video,
    /// What every byte of RAM holds when the console is turned on. No document read so far says
    /// (guess: 0).
    pub ram_fill: u8,
}

/// The VDP's crystal, which the Z80's and the sound chip's clock is a third of, in Hz (guess: the
/// NTSC colour carrier's three times, as on the SG-1000; `bus`).
pub const CRYSTAL: f64 = 10_738_635.0;

/// A console that is on, with a game.
///
/// The same game, settings and buttons always give the same pictures and sound.
#[derive(Clone, Debug)]
pub struct Console {
    cpu: Cpu,
    bus: Bus,
    settings: Settings,
}

impl Console {
    /// Samples of sound a second, for each side.
    pub const SOUND_RATE: f64 = CRYSTAL / VDP_CLOCKS as f64 / DIVIDER as f64;

    /// Turns the console on with a game's file.
    ///
    /// # Errors
    /// The file is no cartridge of this console.
    pub fn load(file: &[u8], settings: &Settings) -> Result<Self, Error> {
        Ok(Self::with_cartridge(Cartridge::load(file)?, settings))
    }

    /// Turns the console on with a cartridge that is loaded already.
    #[must_use]
    pub fn with_cartridge(cartridge: Cartridge, settings: &Settings) -> Self {
        let vdp = Vdp::new(settings.video);
        let bus = Bus::new(cartridge, vdp, Psg::new(Kind::Ti), settings.ram_fill);
        Self { cpu: Cpu::new(), bus, settings: *settings }
    }

    /// The cartridge.
    #[must_use]
    pub fn cartridge(&self) -> &Cartridge {
        &self.bus.cartridge
    }

    /// The settings it was turned on with.
    #[must_use]
    pub fn settings(&self) -> Settings {
        self.settings
    }

    /// Runs until the next picture is finished, at the start of V-blank. The buttons of both
    /// controllers are as in [`controller::button`]. The sound is what is made from now until
    /// then.
    pub fn run_frame(&mut self, held: [u32; 2]) {
        self.bus.psg.clear();
        self.bus.controllers.set(held);
        let until = self.bus.vdp.frame_end().div_ceil(VDP_CLOCKS);
        self.cpu.run(&mut self.bus, until);
        let now = self.cpu.cycles();
        self.bus.vdp.run_to(now * VDP_CLOCKS);
        self.bus.psg.run_to(now);
    }

    /// **For developers:** [`Console::run_frame`] one instruction at a time, which tells `seen` of
    /// every entry into OS7 from the cartridge, and of OS7's bytes that the cartridge reads as
    /// data. It is how what OS7 has to do is found from outside (`docs/hw/os7.md`). It gives the
    /// same frame as `run_frame` when `seen` always answers [`Seen::Go`].
    ///
    /// An entry is an instruction outside $0000 to $1FFF followed by one inside it, other than
    /// a return and the restarts and interrupts that OS7 passes on to the cartridge ($0008 to
    /// $0038 in steps of 8, and $0066).
    pub fn run_frame_traced(&mut self, held: [u32; 2], seen: &mut dyn FnMut(Trace<'_>) -> Seen) {
        self.bus.psg.clear();
        self.bus.controllers.set(held);
        {
            let trace = self.bus.trace_mut();
            trace.os7_reads = Some(Vec::new());
            trace.ram_writes.get_or_insert_with(|| Box::new([0; 0x400]));
            trace.ram_read_first.get_or_insert_with(|| Box::new([0; 0x400]));
            trace.controller_reads = Some(Vec::new());
        }
        let until = self.bus.vdp.frame_end().div_ceil(VDP_CLOCKS);
        while self.cpu.cycles() < until {
            let from = self.cpu.pc;
            self.cpu.step(&mut self.bus);
            let reads =
                self.bus.trace.as_deref_mut().and_then(|t| t.os7_reads.take()).unwrap_or_default();
            if from >= 0x2000 && !reads.is_empty() {
                seen(Trace::Read { pc: from, addresses: &reads, cpu: &self.cpu });
            }
            self.bus.trace_mut().os7_reads = Some(Vec::new());
            if let Some(reads) =
                self.bus.trace.as_deref_mut().and_then(|t| t.controller_reads.as_mut())
                && !reads.is_empty()
            {
                for (port, joystick) in std::mem::take(reads) {
                    seen(Trace::Controller { pc: from, port, joystick });
                }
            }
            let to = self.cpu.pc;
            if to == 0x66 && from != 0x65 {
                seen(Trace::Nmi { from });
            }
            if self.entered_os7(from) {
                // Read without choosing a bank.
                let stack = [0, 1, 2, 3].map(|at| self.bus.memory(self.cpu.sp.wrapping_add(at)));
                let near = |at: u16| {
                    let mut bytes = [0; 16];
                    for (i, byte) in bytes.iter_mut().enumerate() {
                        *byte = self.bus.memory(at.wrapping_add(i as u16));
                    }
                    bytes
                };
                let memory = [near(self.cpu.hl), near(self.cpu.de), near(self.cpu.ix)];
                if seen(Trace::Entry { from, cpu: &self.cpu, stack, memory }) == Seen::Return {
                    // As a RET: the address on the stack.
                    self.cpu.pc = u16::from_le_bytes([stack[0], stack[1]]);
                    self.cpu.sp = self.cpu.sp.wrapping_add(2);
                }
            }
        }
        if let Some(trace) = self.bus.trace.as_deref_mut() {
            trace.os7_reads = None;
            trace.controller_reads = None;
        }
        self.bus.prune_trace();
        let now = self.cpu.cycles();
        self.bus.vdp.run_to(now * VDP_CLOCKS);
        self.bus.psg.run_to(now);
    }

    /// **For developers:** whether the instruction at `from`, which just ran, went into OS7 from
    /// the cartridge: an instruction outside $0000 to $1FFF followed by one inside it, other than
    /// a return and the restarts and interrupts that OS7 passes on to the cartridge ($0008 to
    /// $0038 in steps of 8, and $0066).
    #[must_use]
    pub fn entered_os7(&self, from: u16) -> bool {
        let to = self.cpu.pc;
        let passed_on = to == 0x66 || (to <= 0x38 && to.is_multiple_of(8) && to != 0);
        // A return into OS7, as from an NMI that came while OS7 ran, is no entry: RET, RET cc,
        // RETI and RETN (Zilog's manual).
        let op = self.bus.memory(from);
        let returned = op == 0xC9
            || op & 0xC7 == 0xC0
            || (op == 0xED && matches!(self.bus.memory(from.wrapping_add(1)) & 0xC7, 0x45));
        from >= 0x2000 && to < 0x2000 && !passed_on && !returned
    }

    /// **For developers:** starts a frame that a tool then runs one instruction at a time with
    /// [`Console::step`], up to the cycle that this gives, and ends with [`Console::end_frame`].
    /// The three give the same frame as [`Console::run_frame`].
    pub fn begin_frame(&mut self, held: [u32; 2]) -> u64 {
        self.bus.psg.clear();
        self.bus.controllers.set(held);
        self.bus.vdp.frame_end().div_ceil(VDP_CLOCKS)
    }

    /// **For developers:** one instruction, or an interrupt's entry ([`Console::begin_frame`]).
    pub fn step(&mut self) {
        self.cpu.step(&mut self.bus);
    }

    /// **For developers:** catches the chips up after [`Console::step`]s.
    pub fn end_frame(&mut self) {
        let now = self.cpu.cycles();
        self.bus.vdp.run_to(now * VDP_CLOCKS);
        self.bus.psg.run_to(now);
    }

    /// **For developers:** the Z80's registers.
    #[must_use]
    pub fn cpu(&self) -> &Cpu {
        &self.cpu
    }

    /// **For developers:** the Z80's registers, to change. A tool that compares runs puts one
    /// run's values into another.
    pub fn cpu_mut(&mut self) -> &mut Cpu {
        &mut self.cpu
    }

    /// **For developers:** the console's 1 KB of RAM, to change.
    pub fn ram_mut(&mut self) -> &mut [u8] {
        &mut self.bus.ram
    }

    /// **For developers:** the VDP's 16 KB of video memory.
    #[must_use]
    pub fn vram(&self) -> &[u8] {
        self.bus.vdp.vram()
    }

    /// **For developers:** the sound chip's registers, as programs wrote them.
    #[must_use]
    pub fn psg_registers(&self) -> PsgRegisters {
        self.bus.psg.registers()
    }

    /// **For developers:** from now on, notes each address in $0000 to $1FFF that is read as
    /// data, and not fetched as code, until [`Console::take_os7_reads`].
    pub fn note_os7_reads(&mut self) {
        self.bus.trace_mut().os7_reads = Some(Vec::new());
    }

    /// **For developers:** what was noted since [`Console::note_os7_reads`], which stops noting.
    pub fn take_os7_reads(&mut self) -> Vec<u16> {
        let reads =
            self.bus.trace.as_deref_mut().and_then(|t| t.os7_reads.take()).unwrap_or_default();
        self.bus.prune_trace();
        reads
    }

    /// **For developers:** the VDP's 8 registers.
    #[must_use]
    pub fn vdp_registers(&self) -> [u8; 8] {
        self.bus.vdp.registers()
    }

    /// **For developers:** what the Z80 would read at `address`, without choosing a bank.
    #[must_use]
    pub fn peek(&self, address: u16) -> u8 {
        self.bus.memory(address)
    }

    /// **For developers:** runs this OS7 in place of ours, to try what a routine has to do
    /// (`cvemu-dev --patch`). No player's build calls it.
    pub fn set_os7(&mut self, os7: &'static [u8; 0x2000]) {
        self.bus.os7 = os7;
    }

    /// **For developers:** how often each byte of RAM was written in all the frames that
    /// [`Console::run_frame_traced`] ran, from $6000 (and the same again up to $7FFF).
    #[must_use]
    pub fn ram_writes(&self) -> Option<&[u32; 0x400]> {
        self.bus.trace.as_deref().and_then(|t| t.ram_writes.as_deref())
    }

    /// **For developers:** how often each byte of RAM was read before anything wrote it, in the
    /// frames that [`Console::run_frame_traced`] ran.
    #[must_use]
    pub fn ram_read_first(&self) -> Option<&[u32; 0x400]> {
        self.bus.trace.as_deref().and_then(|t| t.ram_read_first.as_deref())
    }

    /// The last picture, as colour numbers for [`palette`].
    #[must_use]
    pub fn picture(&self) -> Picture<'_> {
        self.bus.vdp.picture()
    }

    /// The console's 1 KB of RAM, for tools that compare runs.
    #[must_use]
    pub fn ram(&self) -> &[u8] {
        &self.bus.ram
    }

    /// The sound of the last frame: left and right in turn.
    #[must_use]
    pub fn sound(&self) -> &[i16] {
        self.bus.psg.samples()
    }

    /// Frames a second: the crystal over a frame's input clocks.
    #[must_use]
    pub fn frame_rate(&self) -> f64 {
        CRYSTAL / (LINE * self.bus.vdp.lines()) as f64
    }

    /// The reset button: the Z80's `/RESET` (guess: that it resets nothing else).
    pub fn reset(&mut self) {
        self.cpu.reset();
    }

    /// The whole state.
    pub fn save_state(&mut self) -> Vec<u8> {
        let mut io = StateIo::save();
        self.state(&mut io);
        io.into_bytes()
    }

    /// Goes on from a state of the same game. One that cannot be used changes nothing.
    ///
    /// # Errors
    /// Why it cannot be used.
    pub fn load_state(&mut self, state: &[u8]) -> Result<(), String> {
        if forge_state::check(state)? != [*b"CVCO"] {
            return Err("this is not a state of this console".into());
        }
        let mut loaded = self.clone();
        let mut io = StateIo::load(state.to_vec());
        loaded.state(&mut io);
        if let Some(why) = io.failed() {
            return Err(why.to_owned());
        }
        *self = loaded;
        Ok(())
    }
}

/// What [`Console::run_frame_traced`] saw.
#[derive(Debug)]
pub enum Trace<'a> {
    /// The cartridge's instruction at `from` went to `cpu.pc` in OS7. `stack` is the four bytes
    /// at SP then, where a `CALL` has put its return address.
    Entry {
        /// The instruction that went there.
        from: u16,
        /// The registers as OS7 gets them.
        cpu: &'a Cpu,
        /// The four bytes on the stack.
        stack: [u8; 4],
        /// The 16 bytes at HL, DE and IX then.
        memory: [[u8; 16]; 3],
    },
    /// The instruction at `pc` read a controller at `port`, the joystick half or the keypad's.
    Controller {
        /// The instruction.
        pc: u16,
        /// The port.
        port: u8,
        /// Whether the joystick half was chosen.
        joystick: bool,
    },
    /// An NMI was taken after the instruction at `from`.
    Nmi {
        /// Where the CPU was.
        from: u16,
    },
    /// The cartridge's instruction at `pc` read these bytes of OS7 as data.
    Read {
        /// The instruction.
        pc: u16,
        /// What it read, in order.
        addresses: &'a [u16],
        /// The registers after it.
        cpu: &'a Cpu,
    },
}

/// What [`Console::run_frame_traced`] does after an entry.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Seen {
    /// Run OS7 as it is.
    Go,
    /// Return at once, as a `RET` would, without running OS7.
    Return,
}

impl Stateful for Console {
    fn state(&mut self, io: &mut StateIo) {
        io.section(*b"CVCO", 1, |io, _| {
            self.cpu.state(io);
            self.bus.state(io);
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A cartridge whose program counts the NMIs in the first byte of RAM, as the VDP's frame
    /// interrupt makes them. Its start is at $8000 and its NMI handler at $8100: the bus is
    /// tested here, and not what OS7 passes on.
    fn counting() -> Console {
        let mut rom = vec![0; 0x8000];
        // LD A,$E0; OUT ($BF),A; LD A,$81; OUT ($BF),A: register 1 with the display and IE on.
        // Then HALT, and JR back to it.
        rom[..10].copy_from_slice(&[0x3E, 0xE0, 0xD3, 0xBF, 0x3E, 0x81, 0xD3, 0xBF, 0x76, 0x18]);
        rom[10] = 0xFD;
        // At $8100: PUSH AF; IN A,($BF); LD A,($6000); INC A; LD ($6000),A; POP AF; RETN.
        rom[0x100..0x10E].copy_from_slice(&[
            0xF5, 0xDB, 0xBF, 0x3A, 0x00, 0x60, 0x3C, 0x32, 0x00, 0x60, 0xF1, 0xED, 0x45, 0x00,
        ]);
        let mut console = Console::load(&rom, &Settings::default()).expect("a cartridge");
        console.cpu.pc = 0x8000;
        console.cpu.sp = 0x7400;
        console
    }

    #[test]
    fn each_frame_interrupt_is_one_nmi() {
        let mut cv = counting();
        // The handler is at $8100, and not at $0066, where OS7 is.
        cv.bus.os7 = Box::leak(Box::new({
            let mut os7 = [0; 0x2000];
            os7[0x66..0x69].copy_from_slice(&[0xC3, 0x00, 0x81]);
            os7
        }));
        for frame in 1..=10 {
            cv.run_frame([0; 2]);
            assert_eq!(cv.bus.ram[0], frame - 1, "frame {frame}: the last one's comes after");
        }
    }

    /// When this fails, what is in a state changed: give the section that changed (`CVCO`, or the
    /// bus's `CVBS`) a new version, and still read the one before. The chips' layouts are forge's,
    /// and are part of it.
    #[test]
    fn the_layout_of_a_state_is_cvco_1_with_cvbs_1() {
        let mut cv = counting();
        let mut io = StateIo::probe();
        cv.state(&mut io);
        assert_eq!(io.shape_hash(), 13637087035875511056, "{}", io.shape());
    }
}
