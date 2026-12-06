//! `compare`, only in a build with the `firmware` feature: Coleco's OS7, from a dump of the
//! developer's own console, against ours, call by call, watched only where it meets the game
//! (the harness's `guides/firmware.md`; `docs/development.md`, "Watching the original").
//!
//! Coleco's OS7 runs the game. At each entry into OS7 from the cartridge, the console is copied:
//! the call runs to its return with Coleco's, and the copy runs the same call with ours. Both start
//! from the same state, the original's own, so one call of ours is tested at a time. What is
//! compared is what crosses the boundary: the registers, where it returns to and when, the RAM,
//! the video memory and registers, and the sound chip's registers.
//!
//! **What is never shown:** no instruction inside OS7 is logged or printed. A value that the call
//! could have taken from OS7's own bytes (one that equals a byte it read of $0000 to $1FFF as
//! data) is shown as `rom`, and only whether each side wrote there is compared. A call that read
//! 64 or more of OS7's own bytes copies its content (a font, a picture, a tune): for it, only where
//! each side wrote, and how much, is told. The stack below where the game left it is not compared:
//! it holds the routines' own return addresses. Limits: a value that OS7 changed after reading it,
//! or put into RAM in an earlier call, is not recognised.

use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write as _;

use cvemu_core::{Console, Cpu, PsgRegisters};

/// The dumps that this is known to work with: SHA-1 and name. A hash is a fact about the file.
pub const KNOWN: [(&str, &str); 1] =
    [("45bedc4cbdeac66c7df59e9e599195c778d86a92", "ColecoVision BIOS (USA)")];

/// How long a call may take, in Z80 cycles: about four frames.
const BUDGET: u64 = 4 * 59_736;

/// A call that read this many of OS7's own bytes copies content: its values are never shown.
const BULK: usize = 64;

/// What the game and the hardware see.
struct Seen {
    cpu: Cpu,
    ram: Vec<u8>,
    vram: Vec<u8>,
    vdp: [u8; 8],
    psg: PsgRegisters,
}

impl Seen {
    fn of(console: &Console) -> Self {
        Self {
            cpu: *console.cpu(),
            ram: console.ram().to_vec(),
            vram: console.vram().to_vec(),
            vdp: console.vdp_registers(),
            psg: console.psg_registers(),
        }
    }
}

/// How one side's call went.
struct Ran {
    returned: bool,
    cycles: u64,
    nmis: u32,
    lowest_sp: u16,
}

/// Runs the call that has just entered OS7 until the game has its place again: the CPU outside
/// OS7, with SP at `back` or above (a CALL's return address taken off the stack).
fn run_call(console: &mut Console, back: u16) -> Ran {
    let start = console.cpu().cycles();
    let (mut nmis, mut lowest_sp) = (0, console.cpu().sp);
    loop {
        let from = console.cpu().pc;
        console.step();
        let cpu = console.cpu();
        lowest_sp = lowest_sp.min(cpu.sp);
        if cpu.pc == 0x66 && from != 0x65 {
            nmis += 1;
        }
        let cycles = cpu.cycles() - start;
        if cpu.pc >= 0x2000 && cpu.sp >= back {
            return Ran { returned: true, cycles, nmis, lowest_sp };
        }
        if cycles > BUDGET {
            return Ran { returned: false, cycles, nmis, lowest_sp };
        }
    }
}

/// What is said of each address of OS7 that games call.
#[derive(Default)]
struct Stats {
    calls: usize,
    same: usize,
    real_cycles: u64,
    our_cycles: u64,
    kinds: BTreeMap<&'static str, usize>,
    first: Option<String>,
    /// Calls that differed in more than the registers.
    visible: usize,
    /// Of the calls that differed and were followed: after which the game went on the same, and
    /// after which it did not.
    harmless: usize,
    diverged: usize,
}

/// How long the game is followed after a call that differed, in Z80 cycles: 60 frames.
const FOLLOW: u64 = 60 * 59_736;

/// Puts what our call left into Coleco's state after its call, the time and the rest being the
/// same: our registers (but R, which counts instructions), and with `ram` our RAM too. Then
/// follows both for [`FOLLOW`] cycles, and says how many bytes of RAM and video memory differ.
/// Only counts: no value is shown.
fn follow(real: &Console, ours: &Console, ram: bool) -> (usize, usize) {
    let (mut a, mut b) = (real.clone(), real.clone());
    let (theirs, mine) = (b.cpu_mut(), ours.cpu());
    (theirs.a, theirs.f, theirs.bc, theirs.de, theirs.hl) =
        (mine.a, mine.f, mine.bc, mine.de, mine.hl);
    (theirs.ix, theirs.iy, theirs.af_alt, theirs.bc_alt) =
        (mine.ix, mine.iy, mine.af_alt, mine.bc_alt);
    (theirs.de_alt, theirs.hl_alt, theirs.iff1, theirs.iff2) =
        (mine.de_alt, mine.hl_alt, mine.iff1, mine.iff2);
    if ram {
        b.ram_mut().copy_from_slice(ours.ram());
    }
    let end = a.cpu().cycles() + FOLLOW;
    for side in [&mut a, &mut b] {
        while side.cpu().cycles() < end {
            side.step();
        }
        side.end_frame();
    }
    let count = |x: &[u8], y: &[u8]| x.iter().zip(y).filter(|(p, q)| p != q).count();
    (count(a.ram(), b.ram()), count(a.vram(), b.vram()))
}

/// Whether a value could be one of OS7's own bytes, so that it is not shown.
struct Mask {
    bulk: bool,
    values: BTreeSet<u8>,
}

impl Mask {
    fn hides(&self, value: u8) -> bool {
        self.bulk || self.values.contains(&value)
    }
    fn show(&self, value: u8) -> String {
        if self.hides(value) { "rom".into() } else { format!("{value:02X}") }
    }
    fn show16(&self, value: u16) -> String {
        let [low, high] = value.to_le_bytes();
        if self.hides(low) || self.hides(high) { "rom".into() } else { format!("{value:04X}") }
    }
}

/// A byte where the two sides differ: its offset, both values when they may be shown, and
/// whether each side wrote it.
type Differs = (usize, Option<(u8, u8)>, (bool, bool));

/// Bytes at which the two sides differ, as the mask allows: a pair of values, or, where a value
/// is hidden, only whether each side wrote there.
fn bytes_differ(
    before: &[u8],
    real: &[u8],
    ours: &[u8],
    mask: &Mask,
    skip: &dyn Fn(usize) -> bool,
) -> Vec<Differs> {
    let mut out = Vec::new();
    for at in 0..real.len() {
        if skip(at) || real[at] == ours[at] {
            continue;
        }
        let wrote = (real[at] != before[at], ours[at] != before[at]);
        if mask.hides(real[at]) {
            if wrote.0 != wrote.1 {
                out.push((at, None, wrote));
            }
        } else {
            out.push((at, Some((real[at], ours[at])), wrote));
        }
    }
    out
}

/// Ranges of addresses, as text.
fn ranges(base: usize, addresses: impl Iterator<Item = usize>) -> String {
    let mut spans: Vec<(usize, usize)> = Vec::new();
    for at in addresses {
        match spans.last_mut() {
            Some((_, end)) if *end + 1 == at => *end = at,
            _ => spans.push((at, at)),
        }
    }
    let text: Vec<String> = spans
        .iter()
        .take(8)
        .map(|&(a, b)| {
            if a == b {
                format!("{:04X}", base + a)
            } else {
                format!("{:04X}-{:04X}", base + a, base + b)
            }
        })
        .collect();
    let more =
        if spans.len() > 8 { format!(" and {} more", spans.len() - 8) } else { String::new() };
    format!("{}{more}", text.join(","))
}

/// The differences of one call, each with its kind.
fn differences(
    before: &Seen,
    real: (&Seen, &Ran),
    ours: (&Seen, &Ran),
    mask: &Mask,
    back: u16,
) -> Vec<(&'static str, String)> {
    let ((real, real_ran), (ours, our_ran)) = (real, ours);
    let mut out: Vec<(&'static str, String)> = Vec::new();
    if !real_ran.returned && !our_ran.returned {
        // Both are still inside, as in a routine that waits for a key: nothing to compare yet.
        out.push(("long", format!("neither returned within {BUDGET} cycles")));
        return out;
    }
    if real_ran.returned != our_ran.returned {
        let who = if real_ran.returned { "ours" } else { "Coleco's" };
        out.push(("return", format!("{who} did not return within {BUDGET} cycles")));
    } else if real.cpu.pc != ours.cpu.pc || real.cpu.sp != ours.cpu.sp {
        out.push((
            "place",
            format!(
                "back at {:04X} SP {:04X}, ours {:04X} SP {:04X}",
                real.cpu.pc, real.cpu.sp, ours.cpu.pc, ours.cpu.sp
            ),
        ));
    }
    if real_ran.nmis != our_ran.nmis {
        out.push(("nmi", format!("NMIs during it: {} and ours {}", real_ran.nmis, our_ran.nmis)));
    }
    let mut regs = Vec::new();
    let (r, o) = (&real.cpu, &ours.cpu);
    if r.a != o.a {
        regs.push(format!("A {} ours {:02X}", mask.show(r.a), o.a));
    }
    // Bits 3 and 5 are the undocumented ones.
    if r.f & 0xD7 != o.f & 0xD7 {
        regs.push(format!("F {:08b} ours {:08b}", r.f & 0xD7, o.f & 0xD7));
    }
    for (name, a, b) in [
        ("BC", r.bc, o.bc),
        ("DE", r.de, o.de),
        ("HL", r.hl, o.hl),
        ("IX", r.ix, o.ix),
        ("IY", r.iy, o.iy),
    ] {
        if a != b {
            regs.push(format!("{name} {} ours {b:04X}", mask.show16(a)));
        }
    }
    if r.iff1 != o.iff1 {
        regs.push(format!("IFF1 {} ours {}", r.iff1, o.iff1));
    }
    if !regs.is_empty() {
        out.push(("regs", regs.join(", ")));
    }
    // The stack that the routines used, below where the game's SP is again.
    let low = usize::from(real_ran.lowest_sp.min(our_ran.lowest_sp));
    let dead = |at: usize| {
        let address = 0x7000 + at;
        address >= low && address < usize::from(back)
    };
    let ram = bytes_differ(&before.ram, &real.ram, &ours.ram, mask, &dead);
    if !ram.is_empty() {
        let shown: Vec<String> = ram
            .iter()
            .take(12)
            .map(|(at, values, wrote)| match values {
                Some((a, b)) => format!("{:04X} {a:02X}/{b:02X}", 0x7000 + at),
                None => format!(
                    "{:04X} written by {}",
                    0x7000 + at,
                    if wrote.0 { "Coleco's" } else { "ours" }
                ),
            })
            .collect();
        let more = if ram.len() > 12 { format!(" (+{})", ram.len() - 12) } else { String::new() };
        out.push(("ram", format!("{}{more}", shown.join(" "))));
    }
    let vram = bytes_differ(&before.vram, &real.vram, &ours.vram, mask, &|_| false);
    if !vram.is_empty() {
        let small = vram.len() <= 8 && vram.iter().all(|(_, v, _)| v.is_some());
        let text = if small {
            vram.iter()
                .map(|(at, v, _)| {
                    let (a, b) = v.unwrap_or_default();
                    format!("{at:04X} {a:02X}/{b:02X}")
                })
                .collect::<Vec<_>>()
                .join(" ")
        } else {
            let only = |real_side: bool| {
                vram.iter()
                    .filter(|(_, _, w)| if real_side { w.0 && !w.1 } else { w.1 && !w.0 })
                    .count()
            };
            format!(
                "{} bytes at {} ({} written only by Coleco's, {} only by ours)",
                vram.len(),
                ranges(0, vram.iter().map(|(at, _, _)| *at)),
                only(true),
                only(false)
            )
        };
        out.push(("vram", text));
    }
    let vdp: Vec<String> = (0..8)
        .filter(|&i| real.vdp[i] != ours.vdp[i])
        .map(|i| format!("R{i} {} ours {:02X}", mask.show(real.vdp[i]), ours.vdp[i]))
        .collect();
    if !vdp.is_empty() {
        out.push(("vdp", vdp.join(", ")));
    }
    if real.psg != ours.psg {
        let text = if mask.bulk || !mask.values.is_empty() {
            "the sound chip's registers differ".into()
        } else {
            format!("{:?} ours {:?}", real.psg, ours.psg)
        };
        out.push(("psg", text));
    }
    out
}

fn registers(cpu: &Cpu) -> String {
    format!(
        "A={:02X} F={:02X} BC={:04X} DE={:04X} HL={:04X} IX={:04X} IY={:04X} SP={:04X}",
        cpu.a, cpu.f, cpu.bc, cpu.de, cpu.hl, cpu.ix, cpu.iy, cpu.sp
    )
}

/// Runs `frames` frames with Coleco's OS7 in `console`, and compares each call with ours. Prints a
/// line for each address that games call, and with `detail` the first `detail` calls that
/// differed, in order.
pub fn compare(
    console: &mut Console,
    ours: &'static [u8; 0x2000],
    frames: usize,
    input: &dyn Fn(usize) -> u32,
    mut detail: usize,
    only: Option<u16>,
    watch: Option<u16>,
) {
    let mut stats: BTreeMap<u16, Stats> = BTreeMap::new();
    let mut frame = 1;
    let mut until = console.begin_frame([input(frame), 0]);
    let mut first_entry = None;
    'run: loop {
        while console.cpu().cycles() >= until {
            console.end_frame();
            frame += 1;
            if frame > frames {
                break 'run;
            }
            until = console.begin_frame([input(frame), 0]);
        }
        let from = console.cpu().pc;
        console.step();
        if !console.entered_os7(from) {
            continue;
        }
        first_entry.get_or_insert(frame);
        let entry = console.cpu().pc;
        let op = console.peek(from);
        let call = op == 0xCD || op & 0xC7 == 0xC4;
        let back = console.cpu().sp.wrapping_add(if call { 2 } else { 0 });
        let given = registers(console.cpu());
        let before = Seen::of(console);
        let mut other = console.clone();
        other.set_os7(ours);
        console.note_os7_reads();
        let real_ran = run_call(console, back);
        let reads = console.take_os7_reads();
        let our_ran = run_call(&mut other, back);
        let read: BTreeSet<u16> = reads.into_iter().collect();
        let mask = Mask {
            bulk: read.len() >= BULK,
            values: read.iter().map(|&at| console.peek(at)).collect(),
        };
        let found = differences(
            &before,
            (&Seen::of(console), &real_ran),
            (&Seen::of(&other), &our_ran),
            &mask,
            back,
        );
        let stat = stats.entry(entry).or_default();
        stat.calls += 1;
        stat.real_cycles += real_ran.cycles;
        stat.our_cycles += our_ran.cycles;
        if found.is_empty() {
            stat.same += 1;
            continue;
        }
        let mut text = format!("frame {frame} from {from:04X} {given}");
        if mask.bulk {
            let _ = write!(text, " [copies its own content: {} bytes read]", read.len());
        } else if !read.is_empty() {
            let _ = write!(text, " [read {} of its own bytes]", read.len());
        }
        if let Some(at) = watch {
            let show = |ram: &[u8], hide: bool| -> String {
                (0..8u16)
                    .map(|i| {
                        let value = ram[usize::from(at.wrapping_add(i)) & 0x3FF];
                        if hide { mask.show(value) } else { format!("{value:02X}") }
                    })
                    .collect::<Vec<_>>()
                    .join(" ")
            };
            let _ = write!(
                text,
                "\n      at {at:04X}: before {}, after {}, ours {}",
                show(&before.ram, false),
                show(console.ram(), true),
                show(other.ram(), false)
            );
        }
        for (kind, what) in &found {
            *stat.kinds.entry(kind).or_default() += 1;
            let _ = write!(text, "\n      {kind}: {what}");
        }
        if found.iter().any(|(kind, _)| !matches!(*kind, "regs" | "nmi")) {
            stat.visible += 1;
        }
        let long = found.iter().any(|(kind, _)| *kind == "long");
        let followable = found.iter().all(|(kind, _)| matches!(*kind, "regs" | "ram" | "nmi"));
        if !long && followable && stat.harmless + stat.diverged < 3 {
            let regs = follow(console, &other, false);
            let all = follow(console, &other, true);
            let say = |(ram, vram): (usize, usize)| {
                if ram == 0 && vram == 0 {
                    "the same".to_string()
                } else {
                    format!("{ram} bytes of RAM and {vram} of video memory differ")
                }
            };
            if all == (0, 0) {
                stat.harmless += 1;
            } else {
                stat.diverged += 1;
            }
            let _ = write!(
                text,
                "\n      after 60 frames with our registers: {}; with our RAM too: {}",
                say(regs),
                say(all)
            );
        }
        if detail > 0 && only.is_none_or(|only| only == entry) {
            detail -= 1;
            println!("differs {entry:04X} {text}");
        }
        stat.first.get_or_insert(text);
    }
    let total: usize = stats.values().map(|s| s.calls).sum();
    let same: usize = stats.values().map(|s| s.same).sum();
    println!(
        "calls {total} same {same} differ {} first-entry-frame {}",
        total - same,
        first_entry.map_or_else(|| "none".into(), |f: usize| f.to_string())
    );
    for (entry, stat) in &stats {
        let kinds: Vec<String> = stat.kinds.iter().map(|(k, n)| format!("{k} {n}")).collect();
        println!(
            "os7 {entry:04X} calls {} same {} visible {} followed harmless {} diverged {} cycles {} ours {} {}",
            stat.calls,
            stat.same,
            stat.visible,
            stat.harmless,
            stat.diverged,
            stat.real_cycles / stat.calls as u64,
            stat.our_cycles / stat.calls as u64,
            kinds.join(", ")
        );
        if let Some(first) = &stat.first {
            println!("    first: {first}");
        }
    }
}
