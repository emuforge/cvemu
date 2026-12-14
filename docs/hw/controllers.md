# Controllers

Implemented in `crates/cvemu-core/src/controller.rs`. Each ColecoVision hand controller has an
8-way joystick, left and right fire buttons, and a 12-key telephone-style keypad (`0`..`9`, `*`,
`#`). The console has no dedicated Start or Pause button; most games start with keypad key `1`
(or `1`..`8` to choose skill level and player count).

## Port wiring: two halves on one port

Each controller is read through one I/O port (`$FC` for Player 1, `$FF` for Player 2, decoded from
`$E0..$FF` via `A1`), while an output write selects which half of **both** controllers is active:

| Output port | Selected half | Lines read on `$FC` (P1) / `$FF` (P2) |
|---|---|---|
| Write `$C0..$DF` (`$C0`) | Joystick half | 4 joystick directions + left fire button |
| Write `$80..$9F` (`$80`) | Keypad half | 4-bit encoded keypad code + right fire button |

All active switches pull their input line low (`0` = pressed, `1` = released):

| Bit | Joystick half | Keypad half |
|---|---|---|
| 0 | Up (guess vs bit 2) | Keypad code bit 0 |
| 1 | Right | Keypad code bit 1 |
| 2 | Down (guess vs bit 0) | Keypad code bit 2 |
| 3 | Left | Keypad code bit 3 |
| 4, 5 | `1` (guess) | `1` (guess) |
| 6 | Left fire button (`0` = pressed) | Right fire button (`0` = pressed) |
| 7 | `0` | `0` |

## Keypad 4-bit encoding

No key pressed reads `$F`. Pressing multiple keys simultaneously pulls the union of their diode
lines low (bitwise AND):

| Key | `0` | `1` | `2` | `3` | `4` | `5` | `6` | `7` | `8` | `9` | `*` | `#` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 4-bit code | `$A` | `$D` | `$7` | `$C` | `$2` | `$3` | `$E` | `$5` | `$1` | `$B` | `$9` | `$6` |

## Step-by-step walkthrough: reading a controller frame

1. A game (or OS7's poller `$1F76`) executes `OUT ($C0),A` to switch both controller multiplexers
   to `Half::Joystick`, then executes `IN A,($FC)` for Player 1 and `IN A,($FF)` for Player 2 to
   read directions (bits `3..0`) and left fire (bit `6`).
2. It then executes `OUT ($80),A` to switch both multiplexers to `Half::Keypad`, and reads `$FC`
   and `$FF` again for the 4-bit keypad nibble (bits `3..0`) and right fire (bit `6`).
3. OS7 decodes the 4-bit nibble back to a logical key index (`0`..`9`, `*`, `#`) and updates the
   debounced controller state table in RAM.

## In the app and lab

- **Standalone (`apps/cvemu`):** Keyboard uses arrows or `W A S D` for joystick, `Z`/`X` for
  left/right fire, top-row/numpad digits for `0`..`9`, `-`/Numpad `.` for `*`, and `=`/Numpad
  `Enter` for `#`. Gamepads bind joystick, both fire buttons, common keys (`1`..`4`, `6`, `7`,
  `0`, `*`, `#`), and an `L2`-held translucent 3x4 on-screen keypad overlay for both players
  ([Using cvemu](../using.md#controls)).
- **Lab (`apps/cvemu-lab`):** Maps `start` to keypad key `1`, `yes` to left fire, and `no` to
  right fire.

## Sources

- **Jay Tilton**, *"ColecoVision Controller Port"* (1998): DE-9 pinout and diode-matrix wiring.
- Empirical checks against cartridge code (*Galaxian* for East/West bit positions, *Sewer Sam* for
  bit 7 = `0`, *Montezuma's Revenge*, *Chuck Norris - Superkicks*, and *Video Hustler* for the exact
  bit-swapped keypad codes).

## Known gaps and guesses

- Up vs Down on bits 0 and 2, and the idle state of bits 4 and 5, are marked as guesses in
  `crates/cvemu-core/src/controller.rs`.
- Super Action Controller (speed roller and 4 fire buttons), Driving Module (steering wheel), and
  Roller Controller (trackball) are not yet emulated in `cvemu-core`.
