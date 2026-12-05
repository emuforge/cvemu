; cvemu's own OS7: what the ColecoVision runs from $0000 to $1FFF.
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
;
; Our own program, written from what games show of themselves and from the documents that
; ATTRIBUTION.md names. Coleco's ROM, and any listing or disassembly of it, is never used.
; docs/hw/os7.md says what each part rests on. tools/os7.sh assembles this to os7.bin.

        .org    0x0000

; ---------------------------------------------------------------------------------------------
; Power on and reset.
;
; Every cartridge but one starts with $AA $55 or $55 $AA, and has the address of its program at
; $800A (what 199 of the 200 cartridges of No-Intro's set show). Ours starts it at once: there is
; no title screen (the owner's decision, 2026-12-05).
; ---------------------------------------------------------------------------------------------
reset:
        di
        ld      sp, 0x7400              ; the top of RAM (guess: games set their own)
        jp      start

; The restarts and the interrupts go to the cartridge's slots of 3 bytes from $800C: each slot
; holds a JP, a RET or a RETI in the cartridges (what they show). RST $08 to RST $30 take the first
; six in order (guess from that order), the maskable interrupt the seventh, at $801E, which holds a
; RETI in 49 of them, and the NMI the eighth, at $8021, which holds a JP in all of them.
        .org    0x0008
        jp      0x800C
        .org    0x0010
        jp      0x800F
        .org    0x0018
        jp      0x8012
        .org    0x0020
        jp      0x8015
        .org    0x0028
        jp      0x8018
        .org    0x0030
        jp      0x801B
        .org    0x0038
        jp      0x801E
        .org    0x0066
        jp      0x8021

start:
        ; Silence: each of the four channels of the sound chip to its lowest volume (TI's SN76489
        ; data sheet: a latch byte %1cc1vvvv with volume $F is off).
        ld      a, 0x9F
        out     (0xFF), a
        ld      a, 0xBF
        out     (0xFF), a
        ld      a, 0xDF
        out     (0xFF), a
        ld      a, 0xFF
        out     (0xFF), a
        ; The cartridge's signature, either way round.
        ld      hl, (0x8000)
        ld      de, 0x55AA              ; $AA at $8000, $55 at $8001
        or      a
        sbc     hl, de
        jr      z, run
        ld      hl, (0x8000)
        ld      de, 0xAA55
        or      a
        sbc     hl, de
        jr      z, run
nothing:
        ; No cartridge that starts this way: wait with nothing on the screen.
        halt
        jr      nothing
run:
        ld      hl, (0x800A)
        jp      (hl)

        .org    0x1FFF
        .byte   0xFF
