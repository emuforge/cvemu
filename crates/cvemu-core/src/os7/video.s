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

; ---------------------------------------------------------------------------------------------
; Video memory.
; ---------------------------------------------------------------------------------------------

; $1FE2: reads BC bytes from video memory at DE into HL, as $1FDF writes them (82 games call it).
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
; before its game: the patterns of its characters facing the other way. Each byte's bits go the
; other way round; in mode II in each third of the screen, with each pattern's colours copied as
; they are; for sprites (table 1) the two halves of each 16 x 16 sprite also change places (guess
; for both). The 8 bytes in hand are kept in the game's work buffer, the address at $8006 (guess:
; it is Donkey Kong's $7000, and nothing else of its own is there).
reflect_vertical:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        ld      (r_tab), a
        ld      (r_count), bc
        ld      a, b
        or      c
        jp      z, 9f
        ld      a, (r_tab)
        cp      1
        jr      z, 5f
        ld      a, (reg0)
        and     0x02
        ld      (r_mode2), a
        ld      b, 1
        jr      z, 1f
        ld      b, 3
1:      push    bc                      ; for each third
        push    de
        push    hl
        ld      bc, (r_count)
2:      push    bc
        push    de
        push    hl
        ld      a, (r_tab)
        call    flip_item               ; DE's pattern to HL's, mirrored
        pop     hl
        pop     de
        ld      a, (r_mode2)
        or      a
        jr      z, 3f
        push    de
        push    hl
        ld      a, 4
        call    copy_item               ; and its colours as they are
        pop     hl
        pop     de
3:      inc     de
        inc     hl
        pop     bc
        dec     bc
        ld      a, b
        or      c
        jp      nz, 2b
        pop     hl
        pop     de
        pop     bc
        inc     h
        inc     d
        djnz    1b
        jr      9f
5:      ld      bc, (r_count)           ; sprites: four 8 x 8 quarters at a time
        ld      a, b
        or      a
        jr      nz, 6f
        ld      a, c
        cp      4
        jr      c, 9f
6:      ld      b, 2                    ; the left two quarters go right, the right two left
7:      push    bc
        push    de
        push    hl
        inc     hl
        inc     hl
        ld      a, 1
        call    flip_item
        pop     hl
        pop     de
        push    de
        push    hl
        inc     de
        inc     de
        ld      a, 1
        call    flip_item
        pop     hl
        pop     de
        pop     bc
        inc     de
        inc     hl
        djnz    7b
        inc     de
        inc     de
        inc     hl
        inc     hl
        ld      bc, (r_count)
        dec     bc
        dec     bc
        dec     bc
        dec     bc
        ld      (r_count), bc
        jr      5b
9:      pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Item DE of table A, mirrored, as item HL (8 bytes, through the work buffer).
flip_item:
        push    bc
        push    hl
        push    af
        call    read_item
        ld      hl, (0x8006)
        ld      c, 8
1:      ld      a, (hl)
        ld      b, 8
2:      rla
        rr      e
        djnz    2b
        ld      (hl), e
        inc     hl
        dec     c
        jr      nz, 1b
        pop     af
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

; Item DE of 8 bytes of table A into the work buffer (A kept).
read_item:
        push    af
        call    item_address
        ld      hl, (0x8006)
        ld      bc, 8
        call    read_vram
        pop     af
        ret

; The work buffer into item DE of table A.
write_item:
        call    item_address
        ld      hl, (0x8006)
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
