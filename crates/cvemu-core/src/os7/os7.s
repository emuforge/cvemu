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

; ---------------------------------------------------------------------------------------------
; The routines. Each one's comment says what games show of it: the registers that they set before
; the call, in many games (cvemu-dev os7), and what then has to be on the screen or in sound.
; ---------------------------------------------------------------------------------------------

; Writes C to VDP register B. Games call it with B from 0 to 7, and C values that make sense for
; that register: B=1 with C=$80 and then $E2, B=0 with C=$02, B=7 with C=$FF (38 games' first
; calls, cvemu-dev os7). The VDP's control port takes the value, then $80 + the register (TI's
; TMS9918A data manual, section 2.2).
write_register:
        ld      a, c
        out     (0xBF), a
        ld      a, b
        or      0x80
        out     (0xBF), a
        ret

; Copies BC bytes from HL to video memory at DE. Games call it with HL in the cartridge, DE at the
; places where the VDP's tables go ($2000, $2800, $3000) and BC a table's length ($800, $80, $30)
; (cvemu-dev os7, Frogger and others). The VDP takes the address low byte first, then the high one
; with bit 6 set for a write, and counts up after each byte (TI, section 2.1).
write_vram:
        ld      a, e
        out     (0xBF), a
        ld      a, d
        and     0x3F
        or      0x40
        out     (0xBF), a
        ld      a, b
        or      c
        ret     z
1:      ld      a, (hl)
        out     (0xBE), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, 1b
        ret

; ---------------------------------------------------------------------------------------------
; The entries that games call, 3 bytes apart from $1F61 to $1FFD (cvemu-dev os7: 33 addresses,
; each called by cartridges in steps of 3). An entry that is not written yet returns at once.
; ---------------------------------------------------------------------------------------------
        .org    0x1F61
        ret                     ; $1F61: not written yet
        nop
        nop
        ret                     ; $1F64: not written yet
        nop
        nop
        ret                     ; $1F67: not written yet
        nop
        nop
        ret                     ; $1F6A: not written yet
        nop
        nop
        ret                     ; $1F6D: not written yet
        nop
        nop
        ret                     ; $1F70: not written yet
        nop
        nop
        ret                     ; $1F73: not written yet
        nop
        nop
        ret                     ; $1F76: not written yet
        nop
        nop
        ret                     ; $1F79: not written yet
        nop
        nop
        ret                     ; $1F7C: not written yet
        nop
        nop
        ret                     ; $1F7F: not written yet
        nop
        nop
        ret                     ; $1F82: not written yet
        nop
        nop
        ret                     ; $1F85: not written yet
        nop
        nop
        ret                     ; $1F88: not written yet
        nop
        nop
        ret                     ; $1F8B: not written yet
        nop
        nop
        ret                     ; $1F8E: not written yet
        nop
        nop
        ret                     ; $1F91: not written yet
        nop
        nop
        ret                     ; $1F94: not written yet
        nop
        nop
        ret                     ; $1F97: not written yet
        nop
        nop
        ret                     ; $1F9A: not written yet
        nop
        nop
        ret                     ; $1F9D: not written yet
        nop
        nop
        ret                     ; $1FA0: not written yet
        nop
        nop
        ret                     ; $1FA3: not written yet
        nop
        nop
        ret                     ; $1FA6: not written yet
        nop
        nop
        ret                     ; $1FA9: not written yet
        nop
        nop
        ret                     ; $1FAC: not written yet
        nop
        nop
        ret                     ; $1FAF: not written yet
        nop
        nop
        ret                     ; $1FB2: not written yet
        nop
        nop
        ret                     ; $1FB5: not written yet
        nop
        nop
        ret                     ; $1FB8: not written yet
        nop
        nop
        ret                     ; $1FBB: not written yet
        nop
        nop
        ret                     ; $1FBE: not written yet
        nop
        nop
        ret                     ; $1FC1: not written yet
        nop
        nop
        ret                     ; $1FC4: not written yet
        nop
        nop
        ret                     ; $1FC7: not written yet
        nop
        nop
        ret                     ; $1FCA: not written yet
        nop
        nop
        ret                     ; $1FCD: not written yet
        nop
        nop
        ret                     ; $1FD0: not written yet
        nop
        nop
        ret                     ; $1FD3: not written yet
        nop
        nop
        ret                     ; $1FD6: not written yet
        nop
        nop
        jp      write_register  ; $1FD9
        ret                     ; $1FDC: not written yet
        nop
        nop
        jp      write_vram      ; $1FDF
        ret                     ; $1FE2: not written yet
        nop
        nop
        ret                     ; $1FE5: not written yet
        nop
        nop
        ret                     ; $1FE8: not written yet
        nop
        nop
        ret                     ; $1FEB: not written yet
        nop
        nop
        ret                     ; $1FEE: not written yet
        nop
        nop
        ret                     ; $1FF1: not written yet
        nop
        nop
        ret                     ; $1FF4: not written yet
        nop
        nop
        ret                     ; $1FF7: not written yet
        nop
        nop
        ret                     ; $1FFA: not written yet
        nop
        nop
        ret                     ; $1FFD: not written yet
        nop
        nop
