# Status

What works today, and what does not. `ROADMAP.md` says what comes next. What games do on cvemu is in
[its compatibility database](https://emuforge.org/emulators/cvemu/compatibility/), and not here.

## The console

| Part | State |
|---|---|
| Z80 | forge's: all instructions, documented and not, exact to each bus cycle, with the `/NMI` line that the video chip drives ([the console](hw/console.md)) |
| Video chip | forge's TMS9918A and TMS9929A, drawn to the dot, as in sgemu ([video and sound](hw/video-and-sound.md)) |
| Sound chip | forge's SN76489, TI's ([video and sound](hw/video-and-sound.md)) |
| Memory and ports | 1 KB of RAM, the cartridge at $8000, the ports of the video chip, the sound chip and the controllers ([the console](hw/console.md)) |
| Cartridges | ROM up to 32 KB, and boards with banks of 16 KB up to 1 MB ([cartridges](hw/cartridges.md)) |
| Controllers | Two hand controllers: the joystick, both fire buttons and the keypad ([controllers](hw/controllers.md)) |
| OS7 | Our own, written from what games do, and checked against Coleco's, watched at its boundary: what each routine leaves is compared call by call over the lab's games ([development](development.md#watching-the-original)). Most of what games call is there; what is not, what is a guess, and the known differences are on [its page](hw/os7.md#known-differences) |
| Regions | NTSC (TMS9928A, 262 lines) and PAL (TMS9929A, 313 lines) |
| Savestates | All of the console, in forge's `forge-state` |

## The app

The app is forge's `forge-app` with cvemu's core: a window, sound, gamepads, the menu, savestates, fast
forward, screenshots and button mapping are forge's ([cores and front ends](https://github.com/emuforge/harness/blob/main/guides/frontends.md)).
It reads `.col`, `.rom` and `.bin` files, and `.zip` files with one in them. Its one setting, **Region**
(NTSC or PAL), takes effect at the next reset. The keypad is on the number keys, and on a gamepad's
other buttons.

- **The app has not been tested as a player sees it** ([how](https://github.com/emuforge/harness/blob/main/guides/playbooks/test-app.md)).
  The owner has played it.
- `apps/cvemu-libretro` is the libretro core, from forge's adapter. It has not been tried in a libretro
  front end.

## Commandments not kept yet

[What every core has to have](https://github.com/emuforge/harness/blob/main/guides/commandments.md),
and what is missing here. Take a row out when a test shows that it is kept.

| | Missing |
|---|---|
| 1, 2 | the C API is not built for cvemu. `--core` and the libretro core are forge's, and have not been tried with cvemu |
| 4 | button mapping is forge-app's, and has not been tried with a gamepad by a person |
| 5 | rewind, which forge does not have yet |
| 7 | determinism is by design, and the lab's `steady` check compares runs of a person's games, and runs from a savestate. It is not yet a test that every check runs |
| 8 | no speed standard yet, and the app is not measured in use |
| 9 | the app has not been tested as a player sees it |

## Known gaps and guesses

Each is marked "guess" in the code, with what it rests on.

- **OS7:** routines that games call and that are not written yet return at once, and some of what is
  written is a guess that the games tried so far agree with ([OS7](hw/os7.md#not-written-yet)). Games
  that add up OS7's own bytes, as Boulder Dash does for its random numbers, get other numbers than with
  Coleco's.
- **The console:** the clocks (as on the SG-1000), RAM at power on (0), what an address or port with
  nothing on it reads ($FF), that each port answers in its whole block of 32, and that the reset button
  resets only the Z80 ([the console](hw/console.md)).
- **Controllers:** which of the joystick's up and down lines is bit 0 and which bit 2, and what bits 4
  and 5 read ([controllers](hw/controllers.md)).
- **Boards with banks:** from what such boards are known to do, and no retail game needs one.
- Not there: the Super Action Controller's speed roller and the steering wheel, the Super Game Module,
  the expansion port's modules (the Atari 2600 adapter, the ADAM), and cartridges with an EEPROM.
