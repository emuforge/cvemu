# Controllers

Each hand controller has a joystick, a fire button on each side, and a keypad of 12 keys: 0 to 9, `*`
and `#`. Some games use the keypad to choose the game and level, and some during play. The console has
no Start or pause button.

## Two halves, one port

The console reads each controller through one port ($FC the first, $FF the second), and a write
chooses which half of both answers: one to $C0 the joystick with the left fire button, one to $80 the
keypad with the right fire button. Each line is pulled low while its button is held. **Jay Tilton,
"ColecoVision Controller Port" (1998):** pins 1 to 4 are north, south, west and east in one half and the
keypad's lines in the other, and pin 6 the fire button of each half.

| Bit | Joystick half | Keypad half |
|---|---|---|
| 0 | up | the keypad's code, bits 0 to 3 |
| 1 | right | |
| 2 | down | |
| 3 | left | |
| 4, 5 | 1 (guess) | 1 (guess) |
| 6 | the left fire button | the right fire button |
| 7 | 0 | 0 |

**Which pin is which bit** is not in what was read. Atari's Galaxian, which reads the port itself, moves
right with bit 1 low and left with bit 3 low, so east is bit 1 and west bit 3. That up is bit 0 and down
bit 2, and not the other way round, is a guess. **Bit 7 reads 0:** Sewer Sam ANDs four reads together and
compares them with $7F when nothing is held.

## The keypad's codes

They are from games. Tilton's table gave codes with bits 0 and 1, and 2 and 3, the other way round from
what games compare them with: Montezuma's Revenge asks for level 1, 2 or 3, and Chuck Norris -
Superkicks takes 2 for one player and 8 for two; Video Hustler, which reads the port itself, compares it
with $D, $7 and $9 for 1, 2 and `*`. With the same swap, Tilton's other keys give the rest:

| Key | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | `*` | `#` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Code | $A | $D | $7 | $C | $2 | $3 | $E | $5 | $1 | $B | $9 | $6 |

No key held reads $F. Keys held together pull all of their lines low: 1 and 2 together read as 7, as
Tilton says.

## In the app

The joystick is on the arrows, W A S D, a gamepad's D-pad and its left stick. Left fire is Z and a
gamepad's bottom button, right fire X and its right button. The keypad is on the number keys, `*` on `-`
and the number pad's `.`, and `#` on `=` and the number pad's Enter; on a gamepad, 1 to 7 and 0 are its
other buttons, `*` select and `#` start. Every one can be mapped again in the menu.

The lab presses key 1 for Start, as nearly every game takes 1 as its first choice (one player, the
easiest game), button 1 as the left fire button and button 2 as the right one.

Not there: the Super Action Controller's speed roller and its other buttons, the steering wheel, and
the roller controller.
