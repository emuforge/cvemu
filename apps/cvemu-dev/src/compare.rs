//! `compare`, only in a build with the `firmware` feature: Coleco's OS7, from a dump of the
//! developer's own console, against ours, call by call, watched only where it meets the game
//! (forge's `forge-firmware`, the harness's `guides/firmware.md`; `docs/development.md`, "Watching
//! the original"). This is what forge-firmware needs to know of the ColecoVision.

use std::borrow::Cow;

use cvemu_core::{CRYSTAL, Console};
use forge_firmware::{Call, Known, Memory, Register, Watched};

/// The dumps that this is known to work with.
pub const KNOWN: [Known; 1] =
    [Known { sha1: "45bedc4cbdeac66c7df59e9e599195c778d86a92", name: "ColecoVision BIOS (USA)" }];

/// The console, with the OS7 to put in place of the original's.
#[derive(Clone)]
pub struct Colecovision {
    /// The console, running the original.
    pub console: Console,
    /// Our OS7.
    pub ours: &'static [u8; 0x2000],
}

impl Watched for Colecovision {
    fn begin_frame(&mut self, input: u32) -> u64 {
        self.console.begin_frame([input, 0])
    }

    fn end_frame(&mut self) {
        self.console.end_frame();
    }

    fn step(&mut self) -> bool {
        let from = self.console.cpu().pc;
        self.console.step();
        // The NMI's entry: at $0066, and not from the instruction before it.
        self.console.cpu().pc == 0x66 && from != 0x65
    }

    fn cycles(&self) -> u64 {
        self.console.cpu().cycles()
    }

    fn frame_cycles(&self) -> u64 {
        (CRYSTAL / 3.0 / self.console.frame_rate()).round() as u64
    }

    fn pc(&self) -> u32 {
        self.console.cpu().pc.into()
    }

    fn sp(&self) -> u32 {
        self.console.cpu().sp.into()
    }

    fn in_firmware(&self, address: u32) -> bool {
        address < 0x2000
    }

    fn entered(&self, from: u32) -> Option<Call> {
        let from16 = from as u16;
        if !self.console.entered_os7(from16) {
            return None;
        }
        let op = self.console.peek(from16);
        // CALL and CALL cc put a return address on the stack; a JP does not.
        let call = op == 0xCD || op & 0xC7 == 0xC4;
        let cpu = self.console.cpu();
        Some(Call {
            entry: cpu.pc.into(),
            from,
            back: u32::from(cpu.sp) + if call { 2 } else { 0 },
        })
    }

    fn registers(&self) -> Vec<Register> {
        let cpu = self.console.cpu();
        let word =
            |name, value: u16| Register { name, value: value.into(), bytes: 2, compared: 0xFFFF };
        vec![
            Register { name: "A", value: cpu.a.into(), bytes: 1, compared: 0xFF },
            // Bits 3 and 5 are the undocumented ones.
            Register { name: "F", value: cpu.f.into(), bytes: 1, compared: 0xD7 },
            word("BC", cpu.bc),
            word("DE", cpu.de),
            word("HL", cpu.hl),
            word("IX", cpu.ix),
            word("IY", cpu.iy),
            Register { name: "IFF1", value: cpu.iff1.into(), bytes: 1, compared: 0xFF },
        ]
    }

    fn take_registers(&mut self, from: &Self) {
        let mine = *from.console.cpu();
        let theirs = self.console.cpu_mut();
        (theirs.a, theirs.f, theirs.bc, theirs.de, theirs.hl) =
            (mine.a, mine.f, mine.bc, mine.de, mine.hl);
        (theirs.ix, theirs.iy, theirs.af_alt, theirs.bc_alt) =
            (mine.ix, mine.iy, mine.af_alt, mine.bc_alt);
        (theirs.de_alt, theirs.hl_alt, theirs.iff1, theirs.iff2) =
            (mine.de_alt, mine.hl_alt, mine.iff1, mine.iff2);
    }

    fn memories(&self) -> Vec<Memory<'_>> {
        let psg = self.console.psg_registers();
        let mut sound = Vec::with_capacity(14);
        psg.tone.iter().for_each(|t| sound.extend(t.to_le_bytes()));
        sound.extend(psg.volume);
        sound.extend([psg.noise, psg.latched, psg.stereo]);
        sound.extend(psg.shift.to_le_bytes());
        vec![
            // 1 KB at $6000, seen again up to $7FFF: games use it as $7000-$73FF.
            Memory {
                name: "ram",
                base: 0x7000,
                bytes: Cow::Borrowed(self.console.ram()),
                stack: true,
                followed: true,
            },
            Memory {
                name: "vram",
                base: 0,
                bytes: Cow::Borrowed(self.console.vram()),
                stack: false,
                followed: false,
            },
            Memory {
                name: "vdp",
                base: 0,
                bytes: Cow::Owned(self.console.vdp_registers().to_vec()),
                stack: false,
                followed: false,
            },
            Memory {
                name: "psg",
                base: 0,
                bytes: Cow::Owned(sound),
                stack: false,
                followed: false,
            },
        ]
    }

    fn take_memory(&mut self, name: &str, from: &Self) {
        if name == "ram" {
            self.console.ram_mut().copy_from_slice(from.console.ram());
        }
    }

    fn note_reads(&mut self) {
        self.console.note_os7_reads();
    }

    fn take_reads(&mut self) -> Vec<u32> {
        self.console.take_os7_reads().into_iter().map(u32::from).collect()
    }

    fn firmware_byte(&self, address: u32) -> u8 {
        self.console.peek(address as u16)
    }

    fn use_ours(&mut self) {
        self.console.set_os7(self.ours);
    }
}
