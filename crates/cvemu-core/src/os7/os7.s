; cvemu's own OS7: what the ColecoVision runs from $0000 to $1FFF.
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
;
; Our own program, written from what games show of themselves and from the documents that
; ATTRIBUTION.md names. Coleco's ROM, and any listing or disassembly of it, is never used.
; docs/hw/os7.md says what each part rests on. tools/os7.sh assembles this to os7.bin.

; OS7's own variables. Games set their stack just under $73B9 (SP $73B5, $73B3 and $73AF in
; cvemu-dev os7's logs), and fewer of them write above it: that is OS7's room. Where in it each
; variable is, is ours (guess: whether games read the real OS7's variables is not known yet).
tables  =       0x73C3                  ; 5 words: each VDP table's address, by number
reg0    =       0x73CD                  ; what was last written to VDP register 0
reg1    =       0x73CE                  ; and to register 1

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
        ld      a, b
        or      a
        jr      nz, 1f
        ld      a, c
        ld      (reg0), a
1:      dec     a
        jr      nz, 2f
        ld      a, c
        ld      (reg1), a
2:      ld      a, c
        out     (0xBF), a
        ld      a, b
        or      0x80
        out     (0xBF), a
        ret

; Fills DE bytes of video memory from HL with A. Games call it first with HL=$0000, DE=$4000
; (or $3FFF) and A=0, to clear all 16 KB, and with other spans later (cvemu-dev os7: 111 games).
fill_vram:
        ld      c, a
        ld      a, l
        out     (0xBF), a
        ld      a, h
        and     0x3F
        or      0x40
        out     (0xBF), a
        ld      a, d
        or      e
        ret     z
1:      ld      a, c
        out     (0xBE), a
        dec     de
        ld      a, d
        or      e
        jr      nz, 1b
        ret

; Sets where VDP table A is in video memory to HL. The addresses that games give each number
; tell the tables apart (cvemu-dev os7, 61 games): 0 the sprite attributes ($1B00, $1F00, $3F80:
; steps of $80), 1 the sprite patterns ($3800: steps of $800), 2 the names ($1800: steps of $400),
; 3 the patterns ($0000, $2000) and 4 the colours ($2000, $2340: steps of $40). Each goes to its
; register, as TI's data manual (section 2.2) divides it: 5, 6, 2, 4 and 3. In graphics mode II
; (register 0's M3 bit), the pattern and colour registers' low bits are masks, and all of them are
; set, so that the tables are whole (TI, section 2.4.3; that OS7 sets them so is a guess).
set_table:
        push    hl
        ld      c, a
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, tables
        add     hl, de
        pop     de                      ; DE = the address
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ex      de, hl                  ; HL = the address
        ld      a, c
        or      a
        jr      nz, 1f
        ; Sprite attributes: register 5 = HL / $80.
        add     hl, hl
        ld      c, h
        ld      b, 5
        jp      write_register
1:      dec     a
        jr      nz, 2f
        ; Sprite patterns: register 6 = HL / $800.
        ld      a, h
        rrca
        rrca
        rrca
        and     0x07
        ld      c, a
        ld      b, 6
        jp      write_register
2:      dec     a
        jr      nz, 3f
        ; Names: register 2 = HL / $400.
        ld      a, h
        rrca
        rrca
        and     0x0F
        ld      c, a
        ld      b, 2
        jp      write_register
3:      dec     a
        jr      nz, 4f
        ; Patterns: register 4 = HL / $800, with the masks in mode II.
        ld      a, h
        rrca
        rrca
        rrca
        and     0x07
        ld      c, a
        ld      a, (reg0)
        and     0x02
        jr      z, 31f
        ld      a, c
        or      0x03
        ld      c, a
31:     ld      b, 4
        jp      write_register
4:      ; Colours: register 3 = HL / $40, with the masks in mode II.
        add     hl, hl
        add     hl, hl
        ld      c, h
        ld      a, (reg0)
        and     0x02
        jr      z, 41f
        ld      a, c
        or      0x7F
        ld      c, a
41:     ld      b, 3
        jp      write_register

; Copies IY items of VDP table A, from number DE on, from HL. Games call it with A a table's
; number (as set_table), DE a small number and HL their data: Antarctic Adventure and BC's Quest
; for Tires copy one item (IY=1) at a time, numbers $60 and up, of table 3 (cvemu-dev os7, 43
; games). An item is as long as that table's entries (TI, section 2.4): 4 bytes of sprite
; attributes, 8 of a sprite's or a character's pattern, 1 name, and 8 colours in mode II or 1 in
; the other modes (guess: each byte of the colour table then serves 8 characters, so that an item
; may be one of those bytes).
put_table:
        push    hl                      ; the data
        ld      b, a                    ; the table
        ld      c, 4
        or      a
        jr      z, 1f
        ld      c, 1
        cp      2
        jr      z, 1f
        ld      c, 8
        cp      4
        jr      nz, 1f
        ld      a, (reg0)
        and     0x02
        jr      nz, 1f
        ld      c, 1
1:      ld      hl, 0                   ; HL = the first number × the size
        ld      a, c
2:      add     hl, de
        dec     a
        jr      nz, 2b
        push    hl
        ld      a, b                    ; + the table's address
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, tables
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        pop     hl
        add     hl, de
        push    hl                      ; the address in video memory
        push    iy                      ; BC = the count × the size
        pop     de
        ld      hl, 0
        ld      a, c
3:      add     hl, de
        dec     a
        jr      nz, 3b
        ld      b, h
        ld      c, l
        pop     de
        pop     hl
        jp      write_vram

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
        jp      fill_vram       ; $1F82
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
        jp      set_table       ; $1FB8
        ret                     ; $1FBB: not written yet
        nop
        nop
        jp      put_table       ; $1FBE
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
