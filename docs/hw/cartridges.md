# Cartridges

## Files

A file is the cartridge's ROM as it is, with no header that a dumper added: `.col`, `.rom` and
`.bin`, or a `.zip` with one in it. **A game is known by the SHA-1 of its data**
(`cvemu_core::lab::identify`), which is what the lab's list of games and its results use.

## The header

Every cartridge starts at $8000 with a header that OS7 reads ([OS7](os7.md)):

| Address | What |
|---|---|
| $8000-$8001 | $AA $55 or $55 $AA, which OS7 checks before it starts the cartridge. Ours starts it at once in both cases, with no title screen ([At power on](os7.md#at-power-on)) |
| $800A-$800B | where the game starts |
| $800C-$8023 | the slots that OS7's restarts and the NMI jump to: a JP, RET or RETI in each |

The lab notes a cartridge without either pair at $8000, as OS7 does not start it.

## Boards

| Board | What | Which |
|---|---|---|
| ROM | up to 32 KB at $8000. A smaller ROM is seen again above itself (guess) | every retail cartridge: none is larger than 32 KB |
| With banks | banks of 16 KB, up to 1 MB: the last bank at $8000 to $BFFF, and the one chosen last at $C000 to $FFFF. Any access to $FFC0 to $FFFF chooses the bank of its low bits | a file larger than 32 KB (guess: from what such boards are known to do; no document of them was read, and no retail game needs one) |

Not there: boards with an EEPROM for saves, and the Super Game Module's RAM and sound chip.
