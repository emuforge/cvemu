//! What the Z80 sees: memory, the ports, and the `/NMI` line.
//!
//! Every access comes with the Z80 cycle it is in, and the chip that it reaches is caught up to
//! that cycle first (`docs/architecture.md`, "Time"). The VDP counts three of its input clocks for
//! each Z80 cycle, and the sound chip one (guess: the Z80 and the sound chip at 3.579545 MHz and the
//! VDP's crystal at three times that, as on the SG-1000, which has the same three chips; no
//! ColecoVision document read so far says).
//!
//! **The memory map,** from what games do: the console's own program (OS7, [`crate::os7`]) at
//! $0000 to $1FFF, where they call it, the expansion port at $2000 to $5FFF (nothing on it here),
//! 1 KB of RAM at $6000 seen again up to $7FFF (games keep their variables at $7000 to $73FF, and
//! their stack at $73FF and below), and the cartridge at $8000 to $FFFF, which starts with its
//! header. That the RAM is seen again in all of $6000 to $7FFF is a guess.
//!
//! **The ports,** from what games do (each writes the VDP at $BE and $BF, the sound chip at $FF,
//! and reads the controllers at $FC and $FF after a write to $80 or $C0), told apart by A7 to A5
//! (guess: that each port answers in its whole block of 32): a write to $80 to $9F chooses the controllers'
//! keypad half and one to $C0 to $DF their joystick half; $A0 to $BF is the VDP (A0 low data, high
//! control); a write to $E0 to $FF goes to the sound chip, and a read there gives a controller (A1
//! low the first, high the second).
//!
//! **The VDP's `/INT` is the Z80's `/NMI`,** an edge: games end each frame's work in their NMI
//! routine, which the cartridge's header points to, after they turn the VDP's frame interrupt on.

use forge_sn76489::Psg;
use forge_state::{StateIo, Stateful};
use forge_tms9918::Vdp;

use crate::cartridge::Cartridge;
use crate::controller::{Controllers, Half};

/// VDP input clocks in a Z80 cycle.
pub const VDP_CLOCKS: u64 = 3;

/// What nothing answers with (guess: the pull-ups' $FF; no document read so far says).
const OPEN_BUS: u8 = 0xFF;

/// Developer-only tracing buffers, kept out of line so normal runs check a single pointer.
#[derive(Clone, Debug, Default)]
pub(crate) struct TraceState {
    /// Addresses in OS7 read as data (not fetched as code) since this was last emptied.
    pub(crate) os7_reads: Option<Vec<u16>>,
    /// How often each byte of RAM was written while tracing.
    pub(crate) ram_writes: Option<Box<[u32; 0x400]>>,
    /// Which bytes of RAM were read before they were first written, while tracing.
    pub(crate) ram_read_first: Option<Box<[u32; 0x400]>>,
    /// Controller reads since this was last emptied, and whether the joystick half was selected.
    pub(crate) controller_reads: Option<Vec<(u8, bool)>>,
}

impl TraceState {
    fn is_empty(&self) -> bool {
        self.os7_reads.is_none()
            && self.ram_writes.is_none()
            && self.ram_read_first.is_none()
            && self.controller_reads.is_none()
    }
}

/// The console without its CPU.
#[derive(Clone, Debug)]
pub struct Bus {
    pub(crate) os7: &'static [u8; 0x2000],
    pub(crate) cartridge: Cartridge,
    /// The console's 1 KB of RAM.
    pub(crate) ram: [u8; 0x400],
    pub(crate) vdp: Vdp,
    pub(crate) psg: Psg,
    pub(crate) controllers: Controllers,
    /// Whether the VDP's `/INT` was low when it was last looked at.
    nmi_low: bool,
    /// Whether it fell since the CPU last asked ([`forge_z80::Bus::nmi`]).
    nmi_fell: bool,
    /// For developers ([`crate::Console::run_frame_traced`]): `None` in every normal run.
    pub(crate) trace: Option<Box<TraceState>>,
}

impl Bus {
    /// The console's parts at power on.
    pub fn new(cartridge: Cartridge, vdp: Vdp, psg: Psg, ram_fill: u8) -> Self {
        Self {
            os7: &crate::os7::OS7,
            cartridge,
            ram: [ram_fill; 0x400],
            vdp,
            psg,
            controllers: Controllers::default(),
            nmi_low: false,
            nmi_fell: false,
            trace: None,
        }
    }

    pub(crate) fn trace_mut(&mut self) -> &mut TraceState {
        self.trace.get_or_insert_with(|| Box::new(TraceState::default()))
    }

    pub(crate) fn prune_trace(&mut self) {
        if self.trace.as_deref().is_some_and(TraceState::is_empty) {
            self.trace = None;
        }
    }

    #[cold]
    #[inline(never)]
    fn trace_os7_read(&mut self, address: u16) {
        if let Some(reads) = self.trace.as_deref_mut().and_then(|t| t.os7_reads.as_mut()) {
            reads.push(address);
        }
    }

    #[cold]
    #[inline(never)]
    fn trace_ram_read(&mut self, at: usize) {
        if let Some(trace) = self.trace.as_deref_mut()
            && let (Some(first), Some(writes)) = (&mut trace.ram_read_first, &trace.ram_writes)
            && writes[at] == 0
        {
            first[at] += 1;
        }
    }

    #[cold]
    #[inline(never)]
    fn trace_ram_write(&mut self, at: usize) {
        if let Some(writes) = self.trace.as_deref_mut().and_then(|t| t.ram_writes.as_mut()) {
            writes[at] += 1;
        }
    }

    #[cold]
    #[inline(never)]
    fn trace_controller_read(&mut self, port: u8) {
        let joystick = self.controllers.half() == Half::Joystick;
        if let Some(reads) = self.trace.as_deref_mut().and_then(|t| t.controller_reads.as_mut()) {
            reads.push((port, joystick));
        }
    }

    /// Looks at the VDP's `/INT` at `at`, and notes a fall. Called before and after each access
    /// that can move it, so that a fall that an access undoes is not lost.
    fn watch_nmi(&mut self, at: u64) {
        let low = self.vdp.int(at * VDP_CLOCKS);
        self.nmi_fell |= low && !self.nmi_low;
        self.nmi_low = low;
    }

    pub(crate) fn memory(&self, address: u16) -> u8 {
        match address >> 13 {
            0 => self.os7[usize::from(address & 0x1FFF)],
            1..=2 => OPEN_BUS,
            3 => self.ram[usize::from(address) & 0x3FF],
            _ => self.cartridge.read(address),
        }
    }

    /// `/WAIT` is the sound chip's READY, as on the SG-1000 (guess: the console's wiring is not in
    /// what was read). READY is low for 32 clocks from the write (`Psg::write`), and the Z80
    /// samples `/WAIT` from 1.5 clocks after it, so it adds two fewer wait states than that.
    fn psg_write(&mut self, value: u8, at: u64) -> u32 {
        self.psg.write(value, at).saturating_sub(2)
    }
}

impl forge_z80::Bus for Bus {
    #[inline]
    fn fetch(&mut self, address: u16, _at: u64) -> u8 {
        match address >> 13 {
            4.. => self.cartridge.access(address),
            0 => self.os7[usize::from(address & 0x1FFF)],
            3 => self.ram[usize::from(address) & 0x3FF],
            _ => OPEN_BUS,
        }
    }

    #[inline]
    fn read(&mut self, address: u16, _at: u64) -> u8 {
        match address >> 13 {
            4.. => self.cartridge.access(address),
            3 => {
                let at = usize::from(address) & 0x3FF;
                if self.trace.is_some() {
                    self.trace_ram_read(at);
                }
                self.ram[at]
            }
            0 => {
                if self.trace.is_some() {
                    self.trace_os7_read(address);
                }
                self.os7[usize::from(address & 0x1FFF)]
            }
            _ => OPEN_BUS,
        }
    }

    #[inline]
    fn write(&mut self, address: u16, value: u8, _at: u64) {
        match address >> 13 {
            3 => {
                let at = usize::from(address) & 0x3FF;
                self.ram[at] = value;
                if self.trace.is_some() {
                    self.trace_ram_write(at);
                }
            }
            4.. => {
                self.cartridge.write(address);
            }
            _ => {}
        }
    }

    fn input(&mut self, port: u16, at: u64) -> u8 {
        let port = port as u8;
        match port >> 5 {
            5 if port & 1 == 0 => self.vdp.read_data(at * VDP_CLOCKS),
            5 => {
                self.watch_nmi(at);
                let status = self.vdp.read_status(at * VDP_CLOCKS);
                self.watch_nmi(at);
                status
            }
            7 => {
                if self.trace.is_some() {
                    self.trace_controller_read(port);
                }
                self.controllers.read(usize::from(port >> 1 & 1))
            }
            _ => OPEN_BUS,
        }
    }

    fn output(&mut self, port: u16, value: u8, at: u64) -> u32 {
        let port = port as u8;
        match port >> 5 {
            4 => self.controllers.choose(Half::Keypad),
            5 if port & 1 == 0 => self.vdp.write_data(value, at * VDP_CLOCKS),
            5 => {
                self.watch_nmi(at);
                self.vdp.write_control(value, at * VDP_CLOCKS);
                self.watch_nmi(at);
            }
            6 => self.controllers.choose(Half::Joystick),
            7 => return self.psg_write(value, at),
            _ => {}
        }
        0
    }

    /// Nothing on the console itself drives `/INT` (guess: no document read so far says).
    fn int(&mut self, _at: u64) -> bool {
        false
    }

    fn next_interrupt(&mut self, _at: u64) -> u64 {
        u64::MAX
    }

    fn nmi(&mut self, at: u64) -> bool {
        self.watch_nmi(at);
        std::mem::take(&mut self.nmi_fell)
    }

    fn next_nmi(&mut self, at: u64) -> u64 {
        if self.nmi_fell {
            at
        } else if self.nmi_low {
            // It has to go high first, and only an access can do that.
            u64::MAX
        } else {
            let next = self.vdp.next_int(at * VDP_CLOCKS);
            if next == u64::MAX { next } else { next.div_ceil(VDP_CLOCKS) }
        }
    }
}

impl Stateful for Bus {
    fn state(&mut self, io: &mut StateIo) {
        io.section(*b"CVBS", 1, |io, _| {
            self.ram.state(io);
            self.cartridge.bank.state(io);
            self.cartridge.sync_bank();
            self.vdp.state(io);
            self.psg.state(io);
            self.controllers.state(io);
            self.nmi_low.state(io);
            self.nmi_fell.state(io);
        });
    }
}

#[cfg(test)]
mod tests {
    use forge_sn76489::Kind;
    use forge_tms9918::Video;
    use forge_z80::Bus as _;

    use super::*;
    use crate::controller::button;

    fn bus() -> Bus {
        let cartridge = Cartridge::load(&[0x55; 0x8000]).expect("a ROM");
        Bus::new(cartridge, Vdp::new(Video::Ntsc), Psg::new(Kind::Ti), 0)
    }

    #[test]
    fn ram_is_1_kb_seen_again_from_6000_to_7fff() {
        let mut bus = bus();
        bus.write(0x6000, 0x12, 0);
        bus.write(0x73FF, 0x34, 0);
        assert_eq!((bus.read(0x7C00, 0), bus.read(0x63FF, 0)), (0x12, 0x34));
        assert_eq!(bus.read(0x2000, 0), OPEN_BUS);
        assert_eq!(bus.read(0x8000, 0), 0x55);
    }

    #[test]
    fn a_write_chooses_the_half_and_a1_the_controller() {
        let mut bus = bus();
        bus.controllers.set([button::RIGHT, button::key(0)]);
        bus.output(0xC0, 0, 0);
        assert_eq!((bus.input(0xFC, 0), bus.input(0xFF, 0)), (!0x02 & 0x7F, 0x7F));
        bus.output(0x80, 0, 0);
        assert_eq!((bus.input(0xFC, 0), bus.input(0xFF, 0)), (0x7F, 0x7A));
    }

    #[test]
    fn the_frame_interrupt_is_one_fall_of_nmi() {
        let mut bus = bus();
        // Register 1: display and IE on.
        bus.output(0xBF, 0x60, 0);
        bus.output(0xBF, 0x81, 0);
        let next = bus.next_nmi(0);
        assert!(next > 0 && next < u64::MAX);
        assert!(!bus.nmi(next - 1));
        assert!(bus.nmi(next + 10));
        assert!(!bus.nmi(next + 20), "reported once");
        assert_eq!(bus.next_nmi(next + 20), u64::MAX, "low until the status is read");
        bus.input(0xBF, next + 30);
        assert!(bus.next_nmi(next + 40) > next + 40);
    }

    #[test]
    fn a_fall_that_a_status_read_undoes_is_still_reported() {
        let mut bus = bus();
        bus.output(0xBF, 0x60, 0);
        bus.output(0xBF, 0x81, 0);
        let next = bus.next_nmi(0);
        bus.input(0xBF, next + 10);
        assert!(bus.nmi(next + 20));
    }

    #[test]
    fn bus_tracing_records_os7_ram_and_controller_accesses_and_prunes_cleanly() {
        let mut bus = bus();
        assert!(bus.trace.is_none());
        {
            let trace = bus.trace_mut();
            trace.os7_reads = Some(Vec::new());
            trace.ram_writes = Some(Box::new([0; 0x400]));
            trace.ram_read_first = Some(Box::new([0; 0x400]));
            trace.controller_reads = Some(Vec::new());
        }
        // Fetch of OS7 does not log as a data read; read does.
        let _ = bus.fetch(0x0010, 0);
        let _ = bus.read(0x0020, 0);
        // Read RAM $6005 before write, then write $7005 (same mirrored byte), then read $6005.
        let _ = bus.read(0x6005, 0);
        bus.write(0x7005, 0xAB, 0);
        let _ = bus.read(0x6005, 0);
        // Controller read logs port and selected half.
        bus.output(0xC0, 0, 0);
        let _ = bus.input(0xFC, 0);

        let trace = bus.trace.as_deref().unwrap();
        assert_eq!(trace.os7_reads.as_deref(), Some(&[0x0020][..]));
        assert_eq!(trace.ram_read_first.as_deref().unwrap()[5], 1);
        assert_eq!(trace.ram_writes.as_deref().unwrap()[5], 1);
        assert_eq!(trace.controller_reads.as_deref(), Some(&[(0xFC, true)][..]));

        let trace = bus.trace.as_deref_mut().unwrap();
        trace.os7_reads = None;
        trace.ram_writes = None;
        trace.ram_read_first = None;
        trace.controller_reads = None;
        bus.prune_trace();
        assert!(bus.trace.is_none());
    }
}
