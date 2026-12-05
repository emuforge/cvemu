# Features

cvemu has the
[base](https://github.com/emuforge/harness/blob/main/guides/commandments.md#the-base)
that every emuforge core has, and emulates the ColecoVision's hardware. **State** is
*done*, *planned*, *to be surveyed*, or *not for this console* with the reason.

## The base

The app is forge's `forge-app`, so most of the base is forge's, and the same as in every emuforge app. It
has not been tested with cvemu as a player sees it yet ([Status](status.md#the-app)).

| Feature | State |
|---|---|
| One binary with standard wrapping: standalone, `--core`, C API and libretro | started: standalone and `--core` from forge-app, and the libretro core as a second library (`apps/cvemu-libretro`), from forge's adapter. The C API is not built |
| A game from its file on the command line, and the base's options | done, from forge-app: `.col`, `.rom`, `.bin`, and `.zip` with one of them |
| The menu overlay, from forge: pause, savestates, controls, settings, reset and quit | done, from forge-app. Reset is the console's reset button |
| Window and fullscreen, aspect ratio, VSync, frame rate on screen, screenshots | done, from forge-app |
| Sound and volume | done, from forge-app |
| Gamepads on every port, plugged in at any time, and the keyboard | done, from forge-app: two controllers, with the keypad on the number keys and the gamepad's other buttons |
| Standard button mapping, with every control able to be mapped again | done, from forge-app: the joystick, both fire buttons and the 12 keys ([controllers](hw/controllers.md#in-the-app)) |
| The console's own saves | not yet: no retail cartridge has saves; the boards with an EEPROM are not there |
| Ten savestate slots for each game, with pictures, and starting from a state | done: forge-app's slots, with the core's savestates |
| Settings kept between runs, and changed while a game runs | done, from forge-app. Its one setting, the region, waits for a reset |
| Rewind and fast forward, from forge | started: fast forward, from forge-app. forge has no rewind yet |
| 3D picture options | not for this console: it draws in 2D |
| Widescreen | not for this console: it has no setting of its own for it |
| Rumble | not for this console: its controllers have none |
| Disc speed | not for this console: it has no drive |
| A choice of CPU | not for this console: there is one way to run its Z80 |
| Host performance profile | not for this console: it needs little of the machine |

## The console's hardware

| Hardware | State |
|---|---|
| Files: `.col`, `.rom` and `.bin`, the ROM as it is, with no header | done |
| NTSC (TMS9928A) and PAL (TMS9929A) | done |
| OS7, our own, so that a game is all that is needed | started: what games call, as far as they show it ([OS7](hw/os7.md)) |
| ROM cartridges, up to 32 KB | done ([cartridges](hw/cartridges.md)) |
| Boards with banks of 16 KB | done, from what such boards are known to do (guess) |
| Boards with an EEPROM | to be surveyed |
| Hand controllers: joystick, both fire buttons, keypad | done ([controllers](hw/controllers.md)) |
| The Super Action Controller, the steering wheel and the roller controller | to be surveyed |
| The Super Game Module (more RAM, and an AY-3-8910) | planned, with the AY-3-8910 in forge's `forge-ym2149` |
| The expansion port's modules: the Atari 2600 adapter, the ADAM | not for now: the database has the ColecoVision's own games |

## Extras

Everything else is an
[extra](https://github.com/emuforge/harness/blob/main/guides/commandments.md#extras):
an optional crate that plugs in. The plug points that cvemu has are named here.
There are none yet. The core gives its picture as colour numbers with the palette, and its sound as
samples, which is where a filter or a shader would start. Playing back movies to test the core is the lab's
work.
