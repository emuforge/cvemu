; cvemu's own OS7: controllers and video memory, after the first block's routines (included by
; os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

; ---------------------------------------------------------------------------------------------
; Controllers.
; ---------------------------------------------------------------------------------------------

; $1F79: H = the controller (0 or 1), L = which half: 0 the stick's, 1 the keypad's. 37 games call
; it, most with HL = 1 and then compare L with $0F, "no key" (Frogger at $9A26, Campaign '84,
; Chuck Norris, Jumpman Junior), others with HL = 0 and then test bit 6 of H (Escape from the
; Mind Master, Gyruss), and Destructor reads E after HL = 0. So: from the stick's half H = $40
; while the fire button is held, L its 4 directions and E the spinner's count (no spinner yet:
; 0); from the keypad's, H = $40 while the other button is held and L the key, as $1FEB gives them.
decoder:
        push    bc
        ld      c, 0xFC                 ; controller 1's port, $FF for controller 2
        ld      a, h
        or      a
        jr      z, 1f
        ld      c, 0xFF
1:      ld      a, l
        or      a
        jr      nz, 2f
        out     (0xC0), a               ; the stick's half
        in      a, (c)
        cpl
        ld      b, a
        and     0x40
        ld      h, a
        ld      a, b
        and     0x0F
        ld      l, a
        ld      e, 0
        pop     bc
        ret
2:      out     (0x80), a               ; the keypad's half
        in      a, (c)
        ld      b, a
        cpl
        and     0x40
        ld      c, a
        ld      a, b
        and     0x0F
        ld      hl, keypad
        add     a, l
        ld      l, a
        jr      nc, 3f
        inc     h
3:      ld      l, (hl)
        ld      h, c
        pop     bc
        ret

; $1F76: both controllers into $73EE to $73F1, as the port gives them, inverted: the sticks of
; controllers 1 and 2, then their keypads. A bit is 1 while its line is pulled low: the stick's
; directions or the keypad's lines in bits 0 to 3, the button of that half in bit 6, and bit 7,
; which the port reads 0. 37 games call it. Montezuma's Revenge asks for level 1, 2 or 3 and
; compares $73F0 with $82, $88 and $83 (keys 1, 2 and 3 pull lines $2, $8 and $3); Chuck Norris -
; Superkicks takes 2 for one player and 8 for two; Star Trek watches for 7 and $B, lines that no
; number key pulls; Pitfall! and Montezuma AND $73EE with $0F for the directions, and Pitfall!
; tests bit 6 of $73EE and $73F0 for the buttons. (Until 2026-12-05 these were key numbers, as
; $1F79 gives them, and Montezuma never took a key.) Where they are: an agent's general knowledge
; of OS7 first, borne out so.
controller_scan:
        push    af
        push    bc
        ld      a, 0
        out     (0xC0), a               ; the sticks' half
        in      a, (0xFC)
        cpl
        ld      (0x73EE), a
        in      a, (0xFF)
        cpl
        ld      (0x73EF), a
        out     (0x80), a               ; the keypads' half
        in      a, (0xFC)
        cpl
        ld      (0x73F0), a
        in      a, (0xFF)
        cpl
        ld      (0x73F1), a
        pop     bc
        pop     af
        ret

; $1F7F: our font as characters $1D to $7F of the pattern table, at their ASCII codes. 66 games
; call it; Pitfall II calls it in mode II and then reads 10 characters back from $0180, its
; digits "0" to "9" ($30 x 8), to use them itself.
load_ascii:
        push    af
        push    bc
        push    de
        push    hl
        push    iy
        ld      a, 3                    ; from $1D: Coleco's writes characters $1D to $1F too
        ld      de, 0x1D                ; (cvemu-dev compare --only 1F7F in Popeye: $20E8 to
        ld      hl, 0x158B              ; $20FB); ours are its own (c) and (tm), font.s
        ld      iy, 0x63
        call    put_table
        pop     iy
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; $1F85: graphics mode I, with the tables where games then use them: names at $1800, patterns at
; $0000, colours at $2000, sprite attributes at $1B00 and sprite patterns at $3800; the display
; off. 72 games call it. After it, James Bond 007 fills $10 bytes of colours at $2000, and Fall
; Guy, Front Line and BC's Quest for Tires $20 (mode I's colour table is 32 bytes), Evolution
; writes the end of the sprites at $1B00, and Pitfall! sets the pattern and colour tables itself
; and then loads its sprites' patterns with $1FBE (into table 1) and its names (table 2), which
; went over its patterns at $0000 while this was a RET. That the display is off is a guess:
; games turn it on themselves (Pitfall! at $80E5, register 1 = $E2).
mode_1:
        push    af
        push    bc
        push    de
        push    hl
        ld      bc, 0x0000              ; register 0: mode I
        call    write_register
        ld      bc, 0x0180              ; register 1: 16 KB, the display off, no interrupt
        call    write_register
        ld      a, 0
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
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; ---------------------------------------------------------------------------------------------
; Video memory.
; ---------------------------------------------------------------------------------------------

; How many bytes Coleco's OS7 moves for a count of BC: C, and B - 1 pages of 256 more when B and C
; are both not 0 (watched: James Bond 007 reads BC = $0260 bytes into $70DF at frame 1152, and
; Coleco's leaves HL at $723F, $160 on, and its RAM after that as it was; with all $260, its RAM
; up to $733F took video memory and it lost a life at once). BC with C = 0 is B pages.
os7_count:
        ld      a, b
        or      a
        ret     z
        ld      a, c
        or      a
        ret     z
        dec     b
        ret

; $1FDF and $1FE2 (and their doors $1D01 and $1D3E): BC bytes from HL to video memory at DE, and
; back (82 games call $1FE2), counted as Coleco's counts them. The same in Q*bert ($0280 bytes:
; HL ends $180 on), Moonsweeper ($09F8: $8F8) and Super Cobra ($0380: $280).
vram_out:
        call    os7_count
        jp      write_vram
vram_in:
        call    os7_count
        jp      read_vram

; Reads BC bytes from video memory at DE into HL, as write_vram writes them.
read_vram:
        ld      a, e
        out     (0xBF), a
        ld      a, d
        and     0x3F
        out     (0xBF), a
        ld      a, b
        or      c
        ret     z
1:      in      a, (0xBE)
        ld      (hl), a
        inc     hl
        dec     bc
        ld      a, b
        or      c
        jr      nz, 1b
        ret

; $1F6A: makes the patterns of table A, from number DE on, again from number HL on, mirrored left
; to right, BC of them. Donkey Kong (at $8D35) asks for $27 characters from $1F to go to $7B on,
; before its game: the patterns of its characters facing the other way. Pitfall! mirrors its
; 16 x 16 sprites two 8 x 8 items at a time, and swaps their halves itself ($8DFE, $8E0C: $20 and
; $21 to $46 and $47, then $22 and $23 to $44 and $45, table 1), so each item is mirrored as it
; is, in any table. Each byte's bits go the other way round; in mode II, for the characters, in
; each third of the screen, with each pattern's colours copied as they are (guess). The 8 bytes
; in hand are kept in the game's work buffer, the address at $8006 (guess: it is Donkey Kong's
; $7000, and nothing else of its own is there).
reflect_vertical:
        push    bc
        ld      c, 0
        jr      transform

; $1F6D: as $1F6A, with each item upside down, and in mode II its colours too (guess: a row's
; colours go with the row). Blockade Runner reaches it through $1D60. That this entry turns items
; upside down came first from an agent's general knowledge of OS7.
reflect_horizontal:
        push    bc
        ld      c, 1
        jr      transform

; $1F70: as $1F6A, with each item turned a quarter clockwise (which way is a guess), and in mode II
; its colours as they are. Blockade Runner reaches it through $1D66. That this entry turns items
; came first from an agent's general knowledge of OS7.
rotate_90:
        push    bc
        ld      c, 2

; Items of table A from DE on, as C says (0 mirrored, 1 upside down, 2 turned), to HL on; how many
; is the BC that the entry pushed. All that it keeps is on the caller's stack, as IX's frame says:
; Super Cobra keeps its stack at $73DD, inside the RAM above $73B9 where ours has its variables,
; and lost its picture while this kept its own there.
transform:
        push    de
        push    hl
        push    ix
        push    iy
        push    af
        ld      b, a
        push    bc
        ld      ix, 0
        add     ix, sp                  ; (IX+0) the kind, (IX+1) the table, (IX+12) how many
        ld      a, (ix+12)
        or      (ix+13)
        jr      z, 9f
        ld      b, 1
        call    chars_mode2
        jr      z, 1f
        ld      b, 3
1:      push    bc                      ; for each third
        push    de
        push    hl
        ld      c, (ix+12)
        ld      b, (ix+13)
2:      push    bc
        push    de
        push    hl
        ld      a, (ix+1)
        call    flip_item               ; DE's pattern to HL's, mirrored or turned
        pop     hl
        pop     de
        call    chars_mode2
        jr      z, 3f
        push    de
        push    hl
        ld      a, (ix+0)
        cp      1
        ld      a, 4
        jr      nz, 31f
        call    flip_item               ; and its colours upside down too
        jr      32f
31:     call    copy_item               ; or as they are
32:     pop     hl
        pop     de
3:      inc     de
        inc     hl
        pop     bc
        dec     bc
        ld      a, b
        or      c
        jr      nz, 2b
        pop     hl
        pop     de
        pop     bc
        inc     h
        inc     d
        djnz    1b
9:      pop     bc
        pop     af
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        ex      de, hl                  ; DE past the items, BC 0, A the table, HL as it was,
        add     hl, bc                  ; and F with Z and P/V as Coleco's leaves it (cvemu-dev
        ex      de, hl                  ; compare --only 1F6A). BC's Quest for Tires II mirrors
        push    af                      ; 2 items at a time in a loop ($9D47) that ends when E,
        ex      (sp), hl                ; which only this moves, reaches $70 (given DE back as it
        ld      l, 0x44                 ; was, it never ended), and moves HL on by 4 itself
        ex      (sp), hl
        pop     af
        ld      bc, 0
        ret

; NZ when the frame's table is the patterns in graphics mode II, which has them in each third.
chars_mode2:
        ld      a, (ix+1)
        cp      3
        jr      z, 1f
        xor     a
        ret
1:      ld      a, (reg0)
        and     0x02
        ret

; Item DE of table A as item HL, as transform's frame at IX says: mirrored (0), upside down (1) or
; turned a quarter clockwise (2), 8 bytes through the work buffer.
flip_item:
        push    bc
        push    hl
        push    af
        call    read_item
        call    work_item
        ld      a, (ix+0)
        or      a
        jr      z, 10f
        dec     a
        jr      z, 20f
        ; A quarter clockwise: row R of the new item is column R of the old, read from the bottom
        ; row up, left to right (the old top row becomes the new right column).
        ld      c, 8
1:      push    hl
        ld      b, 8
2:      sla     (hl)                    ; the old row's next column, left first
        rr      e                       ; the top row's ends in bit 0
        inc     hl
        djnz    2b
        pop     hl
        push    de
        dec     c
        jr      nz, 1b
        ld      de, 7                   ; the new rows, last first
        add     hl, de
        ld      b, 8
3:      pop     de
        ld      (hl), e
        dec     hl
        djnz    3b
        jr      30f
20:     ; Upside down: the rows the other way round.
        ld      d, h
        ld      e, l
        ld      bc, 7
        add     hl, bc
        ld      b, 4
21:     ld      a, (de)
        ld      c, (hl)
        ld      (hl), a
        ld      a, c
        ld      (de), a
        inc     de
        dec     hl
        djnz    21b
        jr      30f
10:     ; Mirrored: each row's bits the other way round.
        ld      c, 8
11:     ld      a, (hl)
        ld      b, 8
12:     rla
        rr      e
        djnz    12b
        ld      (hl), e
        inc     hl
        dec     c
        jr      nz, 11b
30:     pop     af
        pop     de
        call    write_item
        pop     bc
        ret

; Item DE of table A copied as it is to item HL.
copy_item:
        push    bc
        push    hl
        call    read_item
        pop     de
        call    write_item
        pop     bc
        ret

; HL = the 8 bytes of the game's work buffer (its address at $8006) where an item is turned: from
; its 9th byte, the item as it was being in the first 8. Coleco's OS7 writes both in $1F6A
; (BC's Quest for Tires II: $7127 to $7136, its buffer at $7127).
work_item:
        ld      hl, (0x8006)
        push    de
        ld      de, 8
        add     hl, de
        pop     de
        ret

; Item DE of 8 bytes of table A into the work buffer (A kept).
read_item:
        push    af
        call    item_address
        ld      hl, (0x8006)            ; into the first 8 bytes, and again into the next 8,
        push    hl                      ; where it is turned
        ld      bc, 8
        call    read_vram
        pop     hl
        push    de
        ld      d, h
        ld      e, l
        ld      bc, 8
        ex      de, hl
        add     hl, bc
        ex      de, hl
        ldir
        pop     de
        pop     af
        ret

; The work buffer into item DE of table A.
write_item:
        call    item_address
        call    work_item
        ld      bc, 8
        jp      write_vram

; DE = where item DE of 8 bytes of table A is.
item_address:
        push    hl
        ex      de, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     a, a
        ld      e, a
        ld      d, 0
        push    hl
        ld      hl, tables
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        pop     hl
        add     hl, de
        ex      de, hl
        pop     hl
        ret
