//! Runs the core without a window, for developers: to time it, and to see its pictures. It only
//! reads games (`docs/development.md`).
#![forbid(unsafe_code)]

#[cfg(feature = "firmware")]
mod compare;

use std::path::Path;
use std::process::ExitCode;
use std::time::Instant;

use cvemu_core::controller::button;
use std::collections::BTreeMap;

use cvemu_core::{Console, Cpu, Seen, Settings, Trace, Video, palette};
use forge_app::files;

const USAGE: &str = "\
usage: cvemu-dev COMMAND GAME [options]

  run      runs the frames, and says how long they took and what the last picture's hash is,
           with us, the CPU time of a frame in microseconds, and ram, a hash of the RAM
  shot     pictures after the frames --at (with commas), to --out-N.ppm
  wav      the sound of the frames, to the WAV file --out
  regs     the VDP's registers after each frame that they changed in
  vram     the video memory after the frames, 16 KB, to the file --out (with --firmware, it
           holds what Coleco's OS7 wrote: it stays on your machine)
  verify   hashes of each frame's memory, picture, sound and state, 8 bytes each, to --out
  core     a hash of each frame's memory and state, 8 bytes, to --out
  reload   fails unless the game goes on the same after states are loaded in the middle
  os7      what the game asks of OS7: each address in $0000-$1FFF that it calls or jumps to,
           how often, from where and with which registers, and what it reads there as data.
           OS7 runs as it is, but an address outside its table of entries that has nothing
           there yet returns at once (as a RET), so the game goes on (docs/hw/os7.md).
           --calls N first prints the first N entries in the order that they came, and with
           --mem the 16 bytes at HL, DE and IX for each when it was called, and with --watch
           ADDR (hex) those at ADDR at the frame's start
  compare  only in a build with the `firmware` feature, and with --firmware: runs the game with
           the dump's OS7, and at each call from the game runs the same call with ours from the
           same state, and says where they differ: registers, return, RAM, video memory and
           registers, sound chip. Values that could be OS7's own bytes are never shown. --calls N
           prints the first N calls that differed (--only ADDR: of that address), and --watch
           ADDR the 8 bytes of RAM there before each, and after it on each side

forge's tools/builds.py uses run, verify, core and reload to compare two builds.

  --frames N      N frames (default 600)
  --at A,B,...    `shot`: after which frames
  --out PREFIX    `shot`: where the pictures go (default: shot)
  --plays         buttons: keypad 1 and the left fire button at first, then mostly right, with
                  both fire buttons now and then
  --hold F:NAMES  from frame F on (F-G: up to frame G), player 1 holds these, with commas: up,
                  down, left, right, lfire, rfire, 0 to 9, star, hash; several spans with ; between them
  --state FILE    starts from the app's savestate in FILE (a slot, as the app saved it); the
                  frames count from 1 after it
  --pal           the PAL machine
  --firmware F    with the `firmware` feature only: runs OS7 from F, a dump of your own console, in
                  place of ours, to watch it at its boundary (docs/development.md). `run` refuses
                  it, and so does every measured run
  --patch A=HEX   writes these bytes into a copy of our OS7 at A (hex), to try what a routine
                  has to do: 1FEB=3E01C9 makes $1FEB return A=1. Several, with commas

It ends with status 3 when the core refuses the game.
";

/// What goes through title screens, and then moves about.
fn plays(frame: usize) -> u32 {
    let at = frame % 240;
    if frame < 1200 {
        return if (120..128).contains(&at) { button::key(1) | button::LEFT_FIRE } else { 0 };
    }
    let mut held = 0;
    if at < 170 {
        held |= button::RIGHT;
    }
    if (180..200).contains(&at) {
        held |= button::UP;
    }
    if frame % 37 < 4 {
        held |= button::LEFT_FIRE;
    }
    if frame % 53 < 12 {
        held |= button::RIGHT_FIRE;
    }
    held
}

/// FNV-1a over the picture's colour numbers.
fn hash(data: &[u8]) -> u64 {
    data.iter()
        .fold(0xCBF2_9CE4_8422_2325, |h, &b| (h ^ u64::from(b)).wrapping_mul(0x100_0000_01B3))
}

/// A quick hash of bytes. It only tells whether something is the same.
fn hash_bytes(mut h: u64, data: &[u8]) -> u64 {
    let (words, rest) = data.as_chunks::<8>();
    for word in words {
        h = (h ^ u64::from_le_bytes(*word)).wrapping_mul(0x9e37_79b9_7f4a_7c15).rotate_left(29);
    }
    rest.iter().fold(h, |h, &byte| (h ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3))
}

/// Seconds that this thread ran for, without the time when others had the CPU. Where the system
/// does not say that, it is the time that passed.
fn cpu(start: Instant) -> f64 {
    let ran = std::fs::read_to_string("/proc/thread-self/schedstat").ok();
    let ran = ran.and_then(|text| text.split(' ').next()?.parse::<f64>().ok());
    ran.map_or_else(|| start.elapsed().as_secs_f64(), |ns| ns / 1e9)
}

/// The four hashes of a frame that `verify` writes: memory, picture, sound and state.
/// Writes stereo 16-bit samples as a WAV file.
fn write_wav(samples: &[i16], rate: u32, path: &Path) -> Result<(), String> {
    let data = u32::try_from(samples.len() * 2).map_err(|_| "too long".to_string())?;
    let mut bytes = Vec::with_capacity(44 + samples.len() * 2);
    bytes.extend_from_slice(b"RIFF");
    bytes.extend_from_slice(&(36 + data).to_le_bytes());
    bytes.extend_from_slice(b"WAVEfmt ");
    bytes.extend_from_slice(&16u32.to_le_bytes());
    bytes.extend_from_slice(&1u16.to_le_bytes());
    bytes.extend_from_slice(&2u16.to_le_bytes());
    bytes.extend_from_slice(&rate.to_le_bytes());
    bytes.extend_from_slice(&(rate * 4).to_le_bytes());
    bytes.extend_from_slice(&4u16.to_le_bytes());
    bytes.extend_from_slice(&16u16.to_le_bytes());
    bytes.extend_from_slice(b"data");
    bytes.extend_from_slice(&data.to_le_bytes());
    samples.iter().for_each(|s| bytes.extend_from_slice(&s.to_le_bytes()));
    std::fs::write(path, bytes).map_err(|e| format!("{}: {e}", path.display()))
}

fn frame_hashes(console: &mut Console) -> [u64; 4] {
    let sound: Vec<u8> = console.sound().iter().flat_map(|s| s.to_le_bytes()).collect();
    let state = console.save_state();
    [console.ram(), console.picture().pixels, &sound[..], &state[..]].map(|d| hash_bytes(1, d))
}

/// Goes back to a state in a console that has since run other frames, and compares it with one
/// that never did. Says how many frames were compared.
fn reload(
    frames: usize,
    first: &Console,
    step: &dyn Fn(&mut Console, usize),
) -> Result<usize, String> {
    let (mut old, mut other) = (first.clone(), first.clone());
    let (mut frame, mut checked) = (1, 0);
    while frame <= frames {
        step(&mut old, frame);
        frame += 1;
        if frame < 400 || frame % 500 != 400 {
            continue;
        }
        let state = old.save_state();
        (frame..(frame + 90).min(frames + 1)).for_each(|f| step(&mut other, f));
        other.load_state(&state)?;
        for f in frame..(frame + 60).min(frames + 1) {
            step(&mut old, f);
            step(&mut other, f);
            if frame_hashes(&mut old) != frame_hashes(&mut other) {
                return Err(format!("frame {f} differs, after the state of frame {frame}"));
            }
            checked += 1;
        }
        frame = (frame + 60).min(frames + 1);
    }
    Ok(checked)
}

/// The registers that a call into OS7 can take, as text.
fn registers(cpu: &Cpu) -> String {
    format!(
        "A={:02X} F={:02X} BC={:04X} DE={:04X} HL={:04X} IX={:04X} IY={:04X} SP={:04X}",
        cpu.a, cpu.f, cpu.bc, cpu.de, cpu.hl, cpu.ix, cpu.iy, cpu.sp
    )
}

/// What `os7` gathers for one address of OS7.
#[derive(Default)]
struct Calls {
    count: usize,
    first_frame: usize,
    /// Each instruction that went there, and how often.
    from: BTreeMap<u16, usize>,
    /// The first few, in full.
    samples: Vec<String>,
}

/// `os7`: runs `frames` frames, answering an entry where OS7 has nothing with a return, and prints
/// what was asked.
fn os7(
    console: &mut Console,
    frames: usize,
    input: &dyn Fn(usize) -> u32,
    mut in_order: usize,
    memory: bool,
    watch: Option<u16>,
    firmware: bool,
) {
    // With a dump's OS7, its own bytes are never printed.
    let byte = |at: u16, value: u8| {
        if firmware && at < 0x2000 { "..".to_string() } else { format!("{value:02X}") }
    };
    let mut entries: BTreeMap<u16, Calls> = BTreeMap::new();
    let mut reads: BTreeMap<u16, Calls> = BTreeMap::new();
    let mut nmis = 0;
    let mut controller: BTreeMap<(bool, u8, bool), usize> = BTreeMap::new();
    for frame in 1..=frames {
        let held = input(frame);
        let snapshot: Vec<u8> =
            if memory { (0..=0xFFFFu16).map(|a| console.peek(a)).collect() } else { Vec::new() };
        let peek = memory.then_some(move |at: u16| snapshot[usize::from(at)]);
        console.run_frame_traced([held, 0], &mut |trace| match trace {
            Trace::Entry { from, cpu, stack, memory: at_call } => {
                let calls = entries.entry(cpu.pc).or_default();
                if calls.count == 0 {
                    calls.first_frame = frame;
                }
                calls.count += 1;
                *calls.from.entry(from).or_default() += 1;
                if in_order > 0 {
                    in_order -= 1;
                    println!("frame {frame:>4} {from:04X} -> {:04X} {}", cpu.pc, registers(cpu));
                    if let Some(peek) = &peek {
                        let bases = [cpu.hl, cpu.de, cpu.ix];
                        for ((name, bytes), base) in
                            ["HL", "DE", "IX"].iter().zip(at_call).zip(bases)
                        {
                            let bytes: Vec<String> = (0u16..)
                                .zip(bytes)
                                .map(|(i, b)| byte(base.wrapping_add(i), b))
                                .collect();
                            println!("    ({name}) {}", bytes.join(" "));
                        }
                        if let Some(at) = watch {
                            let bytes: Vec<String> = (0..16)
                                .map(|i| byte(at.wrapping_add(i), peek(at.wrapping_add(i))))
                                .collect();
                            println!("    (at, frame start) {}", bytes.join(" "));
                        }
                    }
                }
                if calls.samples.len() < 4 {
                    calls.samples.push(format!(
                        "frame {frame} from {from:04X}: {} stack {:02X}{:02X} {:02X}{:02X}",
                        registers(cpu),
                        stack[1],
                        stack[0],
                        stack[3],
                        stack[2]
                    ));
                }
                let written = cpu.pc >= 0x1F61 || cvemu_core::os7::OS7[usize::from(cpu.pc)] != 0;
                if written { Seen::Go } else { Seen::Return }
            }
            Trace::Controller { pc, port, joystick } => {
                *controller.entry((pc < 0x2000, port, joystick)).or_default() += 1;
                Seen::Go
            }
            Trace::Nmi { .. } => {
                nmis += 1;
                Seen::Go
            }
            Trace::Read { pc, addresses, cpu } => {
                for &address in addresses {
                    let calls = reads.entry(address).or_default();
                    if calls.count == 0 {
                        calls.first_frame = frame;
                    }
                    calls.count += 1;
                    *calls.from.entry(pc).or_default() += 1;
                    if calls.samples.len() < 2 {
                        calls
                            .samples
                            .push(format!("frame {frame} at {pc:04X}: {}", registers(cpu)));
                    }
                }
                Seen::Go
            }
        });
    }
    let print = |kind: &str, map: &BTreeMap<u16, Calls>| {
        for (address, calls) in map {
            let from: Vec<String> =
                calls.from.iter().take(6).map(|(at, n)| format!("{at:04X}x{n}")).collect();
            println!(
                "{kind} {address:04X} count {} first {} from {}",
                calls.count,
                calls.first_frame,
                from.join(",")
            );
            for sample in &calls.samples {
                println!("    {sample}");
            }
        }
    };
    println!("nmis {nmis}");
    for ((os7, port, joystick), count) in &controller {
        let by = if *os7 { "os7" } else { "game" };
        let half = if *joystick { "joystick" } else { "keypad" };
        println!("controller {by} {port:02X} {half} {count}");
    }
    print("call", &entries);
    print("read", &reads);
    if let Some(writes) = console.ram_writes() {
        let written: Vec<String> = writes
            .chunks(16)
            .enumerate()
            .map(|(row, w)| {
                format!(
                    "{:03X}:{}",
                    row * 16,
                    w.iter().map(|&n| if n > 0 { '#' } else { '.' }).collect::<String>()
                )
            })
            .collect();
        println!("ram {}", written.join(" "));
    }
    if let Some(first) = console.ram_read_first() {
        let unwritten: Vec<String> = (0..0x400)
            .filter(|&at| first[at] > 0)
            .map(|at| format!("{:04X}x{}", 0x7000 + at, first[at]))
            .collect();
        println!("unwritten {}", unwritten.join(" "));
    }
}

fn write_ppm(console: &Console, path: &Path) -> Result<(), String> {
    let picture = console.picture();
    let colours = palette();
    let mut out = format!("P6\n{} {}\n255\n", picture.width, picture.height).into_bytes();
    for &colour in picture.pixels {
        out.extend_from_slice(&colours[usize::from(colour & 0x0F)]);
    }
    std::fs::write(path, out).map_err(|e| format!("{}: {e}", path.display()))
}

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if matches!(args.first().map(String::as_str), Some("-h" | "--help" | "help")) {
        print!("{USAGE}");
        return ExitCode::SUCCESS;
    }
    let (Some(command), Some(game)) = (args.first(), args.get(1)) else {
        eprint!("{USAGE}");
        return ExitCode::from(2);
    };
    let value = |name: &str| args.iter().position(|a| a == name).and_then(|at| args.get(at + 1));
    let has = |name: &str| args.iter().any(|a| a == name);
    let frames: usize = value("--frames").and_then(|v| v.parse().ok()).unwrap_or(600);
    let at: Vec<usize> = value("--at")
        .map(|v| v.split(',').filter_map(|n| n.parse().ok()).collect())
        .unwrap_or_default();
    let out = value("--out").map_or("shot", String::as_str);
    let settings = Settings {
        video: if has("--pal") { Video::Pal } else { Video::Ntsc },
        ..Settings::default()
    };
    let file = match files::read_game(Path::new(game), &["col", "rom", "bin"]) {
        Ok(file) => file,
        Err(why) => {
            eprintln!("{why}");
            return ExitCode::from(1);
        }
    };
    let mut console = match Console::load(&file, &settings) {
        Ok(console) => console,
        Err(why) => {
            eprintln!("{why}");
            return ExitCode::from(3);
        }
    };
    let firmware = value("--firmware");
    #[cfg(not(feature = "firmware"))]
    if firmware.is_some() {
        eprintln!("--firmware needs a build with the `firmware` feature (docs/development.md)");
        return ExitCode::from(2);
    }
    #[cfg(feature = "firmware")]
    if let Some(path) = firmware {
        let dump = match std::fs::read(path) {
            Ok(dump) => dump,
            Err(why) => {
                eprintln!("--firmware {path}: {why}");
                return ExitCode::from(1);
            }
        };
        let Ok(os7) = <[u8; 0x2000]>::try_from(dump.as_slice()) else {
            eprintln!("--firmware {path}: OS7 is 8192 bytes, and this is {}", dump.len());
            return ExitCode::from(1);
        };
        match forge_firmware::identify(&os7, &compare::KNOWN) {
            Ok(name) => eprintln!("firmware: {name}"),
            Err(id) => eprintln!("firmware: SHA-1 {id} is no dump that this knows; going on"),
        }
        console.set_os7(Box::leak(Box::new(os7)));
    }
    if firmware.is_some() && (value("--patch").is_some() || command == "run") {
        eprintln!("--firmware is for watching: not with --patch, and no run is measured with it");
        return ExitCode::from(2);
    }
    if let Some(patches) = value("--patch") {
        let mut os7 = cvemu_core::os7::OS7;
        for patch in patches.split(',') {
            let Some((at, bytes)) = patch.split_once('=') else {
                eprintln!("--patch takes ADDRESS=BYTES");
                return ExitCode::from(2);
            };
            let at = usize::from_str_radix(at, 16).unwrap_or(usize::MAX);
            let bytes: Option<Vec<u8>> = (0..bytes.len())
                .step_by(2)
                .map(|i| bytes.get(i..i + 2).and_then(|b| u8::from_str_radix(b, 16).ok()))
                .collect();
            match bytes {
                Some(bytes) if at + bytes.len() <= os7.len() => {
                    os7[at..at + bytes.len()].copy_from_slice(&bytes);
                }
                _ => {
                    eprintln!("--patch {patch} does not fit");
                    return ExitCode::from(2);
                }
            }
        }
        console.set_os7(Box::leak(Box::new(os7)));
    }
    if let Some(path) = value("--state") {
        let loaded = std::fs::read(path).map_err(|e| e.to_string()).and_then(|bytes| {
            let state = forge_state::unpack(&bytes, "cvemu", &files::game_id(&file))?;
            console.load_state(state)
        });
        if let Err(why) = loaded {
            eprintln!("--state {path}: {why}");
            return ExitCode::from(1);
        }
    }
    let bit = |name: &str| match name {
        "up" => Some(button::UP),
        "down" => Some(button::DOWN),
        "left" => Some(button::LEFT),
        "right" => Some(button::RIGHT),
        "lfire" => Some(button::LEFT_FIRE),
        "rfire" => Some(button::RIGHT_FIRE),
        "star" => Some(button::STAR),
        "hash" => Some(button::HASH),
        _ => name.parse::<u32>().ok().filter(|&n| n < 10).map(button::key),
    };
    let mut holds: Vec<(usize, usize, u32)> = Vec::new();
    for span in value("--hold").map(|v| v.split(';').collect()).unwrap_or_else(Vec::new) {
        let parsed = span.split_once(':').and_then(|(from, names)| {
            let held = names.split(',').map(bit).try_fold(0, |all, b| b.map(|b| all | b))?;
            let (from, to) = from.split_once('-').unwrap_or((from, "18446744073709551615"));
            Some((from.parse::<usize>().ok()?, to.parse::<usize>().ok()?, held))
        });
        match parsed {
            Some(span) => holds.push(span),
            None => {
                eprintln!("--hold takes FRAME:NAMES, several with ;");
                return ExitCode::from(2);
            }
        }
    }
    let input = |frame: usize| {
        let mut held = if has("--plays") { plays(frame) } else { 0 };
        for &(from, to, bits) in &holds {
            if (from..=to).contains(&frame) {
                held |= bits;
            }
        }
        held
    };
    let step = |console: &mut Console, frame: usize| {
        let held = input(frame);
        console.run_frame([held, 0]);
    };
    match command.as_str() {
        "verify" | "core" => {
            let Some(out) = value("--out") else {
                eprintln!("--out is needed");
                return ExitCode::from(2);
            };
            let mut bytes = Vec::with_capacity(frames * 32);
            for frame in 1..=frames {
                step(&mut console, frame);
                let [ram, picture, sound, state] = frame_hashes(&mut console);
                if command == "core" {
                    bytes.extend(hash_bytes(ram, &state.to_le_bytes()).to_le_bytes());
                } else {
                    [ram, picture, sound, state].iter().for_each(|h| bytes.extend(h.to_le_bytes()));
                }
            }
            if let Err(why) = std::fs::write(out, bytes) {
                eprintln!("{out}: {why}");
                return ExitCode::FAILURE;
            }
            println!("{frames} frames");
            return ExitCode::SUCCESS;
        }
        "reload" => {
            return match reload(frames, &console, &step) {
                Ok(checked) => {
                    println!("{checked} frames after loading were the same");
                    ExitCode::SUCCESS
                }
                Err(why) => {
                    eprintln!("{why}");
                    ExitCode::FAILURE
                }
            };
        }
        "os7" => {
            let calls = value("--calls").and_then(|v| v.parse().ok()).unwrap_or(0);
            let watch = value("--watch").and_then(|v| u16::from_str_radix(v, 16).ok());
            let memory = has("--mem") || watch.is_some();
            os7(&mut console, frames, &input, calls, memory, watch, firmware.is_some());
            return ExitCode::SUCCESS;
        }
        #[cfg(feature = "firmware")]
        "compare" => {
            if firmware.is_none() {
                eprintln!("compare needs --firmware");
                return ExitCode::from(2);
            }
            let options = forge_firmware::Options {
                frames,
                detail: value("--calls").and_then(|v| v.parse().ok()).unwrap_or(0),
                only: value("--only").and_then(|v| u32::from_str_radix(v, 16).ok()),
                watch: value("--watch")
                    .and_then(|v| u32::from_str_radix(v, 16).ok())
                    .map(|at| ("ram".to_string(), at)),
                ..forge_firmware::Options::default()
            };
            let mut machine = compare::Colecovision { console, ours: &cvemu_core::os7::OS7 };
            let report = forge_firmware::compare(&mut machine, &|frame| input(frame), &options);
            print!("{}", report.text());
            return ExitCode::SUCCESS;
        }
        "vram" => {
            let Some(out) = value("--out") else {
                eprintln!("--out is needed");
                return ExitCode::from(2);
            };
            for frame in 1..=frames {
                step(&mut console, frame);
            }
            if let Err(why) = std::fs::write(out, console.vram()) {
                eprintln!("{why}");
                return ExitCode::from(1);
            }
            return ExitCode::SUCCESS;
        }
        "regs" => {
            let mut last = [0xFF; 8];
            for frame in 1..=frames {
                step(&mut console, frame);
                let regs = console.vdp_registers();
                if regs != last {
                    let text: Vec<String> = regs.iter().map(|r| format!("{r:02X}")).collect();
                    println!("frame {frame:>5}: {}", text.join(" "));
                    last = regs;
                }
            }
            return ExitCode::SUCCESS;
        }
        "wav" => {
            let Some(out) = value("--out") else {
                eprintln!("--out is needed");
                return ExitCode::from(2);
            };
            let mut sound: Vec<i16> = Vec::new();
            for frame in 1..=frames {
                step(&mut console, frame);
                sound.extend_from_slice(console.sound());
            }
            let rate = (sound.len() as f64 / 2.0 * console.frame_rate() / frames as f64).round();
            if let Err(why) = write_wav(&sound, rate as u32, Path::new(&out)) {
                eprintln!("{why}");
                return ExitCode::from(1);
            }
            println!(
                "{{\"frames\": {frames}, \"rate\": {rate}, \"samples\": {}}}",
                sound.len() / 2
            );
            return ExitCode::SUCCESS;
        }
        "run" | "shot" => {}
        _ => {
            eprint!("{USAGE}");
            return ExitCode::from(2);
        }
    }
    let last = if command == "shot" { at.iter().copied().max().unwrap_or(frames) } else { frames };
    let start = Instant::now();
    let before = cpu(start);
    for frame in 1..=last {
        step(&mut console, frame);
        if command == "shot"
            && at.contains(&frame)
            && let Err(why) = write_ppm(&console, Path::new(&format!("{out}-{frame}.ppm")))
        {
            eprintln!("{why}");
            return ExitCode::from(1);
        }
    }
    let seconds = start.elapsed().as_secs_f64();
    let us = (cpu(start) - before) * 1e6 / last.max(1) as f64;
    let ram = hash_bytes(1, console.ram());
    println!(
        "{{\"frames\": {last}, \"seconds\": {seconds:.4}, \"us\": {us:.2}, \"ram\": \"{ram:016x}\", \"fps\": {:.0}, \"picture\": \"{:016x}\", \"board\": \"{:?}\"}}",
        last as f64 / seconds,
        hash(console.picture().pixels),
        console.cartridge().board(),
    );
    ExitCode::SUCCESS
}
