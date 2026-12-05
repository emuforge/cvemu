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
seed    =       0x73CF                  ; a word: the random numbers' state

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
        .org    0x0008, 0xC9
        jp      0x800C
        .org    0x0010, 0xC9
        jp      0x800F
        .org    0x0018, 0xC9
        jp      0x8012
        .org    0x0020, 0xC9
        jp      0x8015
        .org    0x0028, 0xC9
        jp      0x8018
        .org    0x0030, 0xC9
        jp      0x801B
        .org    0x0038, 0xC9
        jp      0x801E
        .org    0x0066, 0xC9
        jp      0x8021

; Where the font's letters and digits are. About 30 games read these two words, and then copy
; from where they point: from $006C 10 characters (Lady Bug, Mountain King) or 10 items of a
; pattern table (Donkey Kong), and from $006A 26 characters (Lady Bug) or 64 (Mountain King)
; (cvemu-dev os7, with HL the word that was read). 10 are the digits and 26 the letters, of our
; font (font.s).
        .org    0x006A, 0xC9
        .word   0x16AB                  ; "A"
        .word   0x1623                  ; "0"


; A few games call addresses inside OS7 that are not in its table of entries ($023B, $025E,
; $080B and others between $1100 and $1D3E, at most 7 games each), and about 30 read the bytes at
; $0069 to $006D (cvemu-dev os7). Our code is therefore from $0400 on, and every byte that is not
; ours yet is a RET, so that a call to it returns at once.
        .org    0x0400, 0xC9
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

; Reads the VDP's status into A, which clears its frame interrupt (TI, section 2.1.6). Frogger,
; Activision Decathlon and Gyruss call it once in each NMI, and take one NMI only without it,
; as the VDP's /INT stays low until the status is read (cvemu-dev os7: 1 NMI in 900 frames, and
; 899, 880 and 871 with it). Others poll it.
read_status:
        in      a, (0xBF)
        ret

; A random number, in HL and in A (as L). What games use of it, when each value is tried in its
; place: L in Q*bert and Frogger, H in Brain Strainers, and A in Gyruss (cvemu-dev os7 and
; --patch: 4 to 12 different runs from 12 values). Brain Strainers and others call it in a loop
; until they get a number that they want. The numbers are ours: a 16-bit Galois LFSR with the taps
; $B400 (x^16 + x^14 + x^13 + x^11 + 1, a maximal-length polynomial), stepped 8 times a call so that
; each byte is new; the real OS7's numbers are not known, and only whether a game plays matters.
random:
        push    bc
        ld      hl, (seed)
        ld      a, h
        or      l
        jr      nz, 1f
        ld      hl, 0xACE1              ; a state of 0 would stay 0
1:      ld      b, 8
2:      srl     h
        rr      l
        jr      nc, 3f
        ld      a, h
        xor     0xB4
        ld      h, a
3:      djnz    2b
        ld      (seed), hl
        ld      a, l
        pop     bc
        ret

; Reads both controllers into the cartridge's controller map, whose address is at $8008 in its
; header (in RAM in 109 of 157 cartridges). What games put there (cvemu-dev os7 --watch, after 600
; frames) shows its layout: a byte for each controller at the start ($90, $9B or $9F: bit 7 on, and
; a bit for each thing to read), then 5 bytes for controller 1 and 5 for controller 2, whose last
; byte games set to $0F, "no key", and read before anything else writes it (19 and 15 games). So
; bits 0 to 4 ask for fields 0 to 4 of the five, and field 4 is the keypad. Donkey Kong's option
; screen asks for the keypad alone ($90). The other fields are ours to place: 0 the left fire
; button, 1 the stick, 2 the spinner (no count yet), 3 the right fire button (guess: an order with
; each half's fire button beside it). A fire button reads $40 while held, the stick its 4 bits
; (bit 0 up, 1 right, 2 down, 3 left, high while held), and the keypad the key's number: 0 to 9,
; 10 for * and 11 for #, or $0F (guess: numbers, as games set $0F for none).
poll:
        push    bc
        push    de
        push    hl
        push    ix
        ld      ix, (0x8008)
        ld      c, 0xFC                 ; controller 1's port, then $FF for controller 2
        ld      b, 2
1:      ld      a, (ix+0)
        bit     7, a
        jr      z, 8f
        ld      e, a                    ; what is asked for
        out     (0xC0), a               ; the joystick's half
        in      a, (c)
        cpl
        ld      d, a
        bit     0, e
        jr      z, 2f
        and     0x40
        ld      (ix+2), a
2:      bit     1, e
        jr      z, 3f
        ld      a, d
        and     0x0F
        ld      (ix+3), a
3:      out     (0x80), a               ; the keypad's half
        in      a, (c)
        ld      d, a
        bit     3, e
        jr      z, 4f
        cpl
        and     0x40
        ld      (ix+5), a
4:      bit     4, e
        jr      z, 8f
        ld      a, d
        and     0x0F
        ld      hl, keypad
        add     a, l
        ld      l, a
        jr      nc, 5f
        inc     h
5:      ld      a, (hl)
        ld      (ix+6), a
8:      inc     ix                      ; the next controller: its byte, and its fields 5 on
        ld      a, c
        add     a, 3
        ld      c, a
        djnz    9f
        pop     ix
        pop     hl
        pop     de
        pop     bc
        ret
9:      ; Controller 2's fields are 5 bytes after controller 1's, and its byte 1 after: IX + 1 for
        ; the byte, so the fields at IX + 2 to IX + 6 have to move 4 more.
        push    ix
        ld      a, (ix+0)
        bit     7, a
        jr      z, 10f
        ld      e, a
        out     (0xC0), a
        in      a, (c)
        cpl
        ld      d, a
        bit     0, e
        jr      z, 11f
        and     0x40
        ld      (ix+6), a
11:     bit     1, e
        jr      z, 12f
        ld      a, d
        and     0x0F
        ld      (ix+7), a
12:     out     (0x80), a
        in      a, (c)
        ld      d, a
        bit     3, e
        jr      z, 13f
        cpl
        and     0x40
        ld      (ix+9), a
13:     bit     4, e
        jr      z, 10f
        ld      a, d
        and     0x0F
        ld      hl, keypad
        add     a, l
        ld      l, a
        jr      nc, 14f
        inc     h
14:     ld      a, (hl)
        ld      (ix+10), a
10:     pop     ix
        pop     ix
        pop     hl
        pop     de
        pop     bc
        ret

; The keypad's number for each code that the port reads (cvemu-core's controller::KEYPAD, from
; Jay Tilton's table): 0 to 9, 10 for *, 11 for #, and $0F for none or a code that no key gives.
keypad:
        .byte   0x0F, 4, 8, 5, 0x0F, 0, 10, 9, 0x0F, 11, 7, 2, 3, 6, 1, 0x0F

; The game option screen. Donkey Kong calls only this at its start, with nothing in its
; registers, and then reads the keypad (cvemu-dev os7); 37 games call it. A video of Donkey Kong on
; a ColecoVision shows what is on the screen then: "TO SELECT GAME OPTION, PRESS BUTTON ON KEYPAD."
; and the 8 options of skill 1 to 4 for one and two players, white on dark blue, from column 5 on
; rows 1, 3, 6, 8, 10, 12, 15, 17, 19 and 21. The text is in no cartridge, so it is OS7's. Ours
; shows the same words in our own font; the game reads the key itself. The display is on when it
; returns and the frame interrupt off: Donkey Kong's NMI handler writes its score over the text
; (row 1, column 6) when the interrupt is on, so the game turns it on itself when the game starts.
options:
        push    bc
        push    de
        push    hl
        ld      bc, 0x0180              ; register 1: 16 KB, the display off
        call    write_register
        ld      bc, 0x0000              ; register 0: graphics mode I
        call    write_register
        ld      a, 0                    ; the tables, where most games have them
        ld      hl, 0x1B00
        call    set_table
        ld      a, 1
        ld      hl, 0x3800
        call    set_table
        ld      a, 2
        ld      hl, 0x1800
        call    set_table
        ld      a, 3
        ld      hl, 0x0000
        call    set_table
        ld      a, 4
        ld      hl, 0x2000
        call    set_table
        ld      hl, 0x0000              ; all of video memory clear
        ld      de, 0x4000
        xor     a
        call    fill_vram
        ld      hl, 0x15A3              ; the font's $20 to $5F as characters $20 to $5F
        ld      de, 0x0100
        ld      bc, 0x0200
        call    write_vram
        ld      hl, 0x2000              ; every character white on dark blue
        ld      de, 0x0020
        ld      a, 0xF4
        call    fill_vram
        ld      hl, 0x1B00              ; no sprites
        ld      de, 0x0001
        ld      a, 0xD0
        call    fill_vram
        ld      bc, 0x07F4              ; register 7: the backdrop dark blue
        call    write_register
        ld      hl, option_text
        ld      a, 10
1:      push    af
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      c, (hl)
        inc     hl
        ld      b, 0
        call    write_vram              ; leaves HL after the line
        pop     af
        dec     a
        jr      nz, 1b
        ld      bc, 0x01C0              ; register 1: the display on, no frame interrupt
        call    write_register
        pop     hl
        pop     de
        pop     bc
        ret

; Each line: its address in the name table, its length, its letters.
option_text:
        .word   0x1825
        .byte   22
        .ascii  "TO SELECT GAME OPTION,"
        .word   0x1865
        .byte   23
        .ascii  "PRESS BUTTON ON KEYPAD."
        .word   0x18C5
        .byte   22
        .ascii  "1 = SKILL 1/ONE PLAYER"
        .word   0x1905
        .byte   22
        .ascii  "2 = SKILL 2/ONE PLAYER"
        .word   0x1945
        .byte   22
        .ascii  "3 = SKILL 3/ONE PLAYER"
        .word   0x1985
        .byte   22
        .ascii  "4 = SKILL 4/ONE PLAYER"
        .word   0x19E5
        .byte   23
        .ascii  "5 = SKILL 1/TWO PLAYERS"
        .word   0x1A25
        .byte   23
        .ascii  "6 = SKILL 2/TWO PLAYERS"
        .word   0x1A65
        .byte   23
        .ascii  "7 = SKILL 3/TWO PLAYERS"
        .word   0x1AA5
        .byte   23
        .ascii  "8 = SKILL 4/TWO PLAYERS"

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

        .include "font.s"

; ---------------------------------------------------------------------------------------------
; The entries that games call, 3 bytes apart from $1F61 to $1FFD (cvemu-dev os7: 33 addresses,
; each called by cartridges in steps of 3). An entry that is not written yet returns at once.
; ---------------------------------------------------------------------------------------------
        .org    0x1F61, 0xC9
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
        jp      random          ; $1F79
        jp      options         ; $1F7C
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
        jp      read_status     ; $1FDC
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
        jp      poll            ; $1FEB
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
