; cvemu's own OS7: $1F73, items made twice as large, from $1480 (included by os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

; $1F73: makes items of table A, from number DE on, BC of them, twice as wide and high, each as
; four items from HL on: its top left, bottom left, top right and bottom right quarters, so that a
; letter goes from HL to HL + 3, the next from HL + 4. Montezuma's Revenge calls it after $1F7F
; with A = 3, DE = $41, HL = $80 and BC = 26: the letters A to Z from character $80 on. Its title
; and messages are rows of those names with that order: "MONTEZUMA" at $82DE is $B0 $B2 $B8 $BA ...
; above $B1 $B3 $B9 $BB ... ("M" is $80 + 12 x 4). What the entry does came first from an agent's
; general knowledge of OS7. In mode II, for the characters, each third, and their colours too,
; each row twice (guess). The source item is kept on the caller's stack, which is where
; transform's state is too (Super Cobra's stack is inside OS7's RAM).
enlarge:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        ld      ix, -8
        add     ix, sp
        ld      sp, ix                  ; (IX+0) the source item, (IX+12) HL, (IX+14) DE,
                                        ; (IX+16) BC, (IX+19) A
        ld      a, (ix+19)
        ld      c, 0
        call    en_pass                 ; the patterns
        ld      a, (ix+19)
        cp      3
        jr      nz, 9f
        ld      a, (reg0)
        and     0x02
        jr      z, 9f
        ld      a, 4
        ld      c, 0x80
        call    en_pass                 ; and in mode II their colours
9:      ld      hl, 8
        add     hl, sp
        ld      sp, hl
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; One pass over the items of table A, colours (C = $80: each byte as it is) or patterns (0).
en_pass:
        push    bc
        push    af
        ld      iy, 0
        add     iy, sp                  ; (IY+1) the table, (IY+2) the flag
        ld      b, 1
        cp      3
        jr      nz, 1f
        ld      a, (reg0)
        and     0x02
        jr      z, 1f
        ld      b, 3                    ; mode II's characters: each third
1:      ld      e, (ix+14)
        ld      d, (ix+15)
        ld      l, (ix+12)
        ld      h, (ix+13)
2:      push    bc
        push    de
        push    hl
        ld      c, (ix+16)
        ld      b, (ix+17)
3:      ld      a, b
        or      c
        jr      z, 7f
        push    bc
        push    hl
        push    de
        ld      a, (iy+1)
        call    read_item               ; the source item, into the frame
        ld      hl, (0x8006)
        push    ix
        pop     de
        ld      bc, 8
        ldir
        pop     de
        pop     hl                      ; the first of its four
        push    de
        ld      c, (iy+2)
4:      call    quad
        push    bc
        push    hl
        ex      de, hl
        ld      a, (iy+1)
        call    write_item
        pop     hl
        pop     bc
        inc     hl
        inc     c
        ld      a, c
        and     3
        jr      nz, 4b
        pop     de
        inc     de
        pop     bc
        dec     bc
        jr      3b
7:      pop     hl
        pop     de
        pop     bc
        inc     h
        inc     d
        djnz    2b
        pop     af
        pop     bc
        ret

; Quarter C of the item at IX into the work buffer, each row twice: bit 0 the bottom half, bit 1
; the right half, bit 7 colours (each byte as it is, and no halves).
quad:
        push    bc
        push    de
        push    hl
        ld      hl, (0x8006)
        push    ix
        pop     de
        bit     0, c
        jr      z, 1f
        inc     de
        inc     de
        inc     de
        inc     de
1:      ld      b, 4
2:      ld      a, (de)
        inc     de
        bit     7, c
        jr      nz, 4f
        bit     1, c
        jr      nz, 3f
        rrca                            ; the left half to the low 4 bits
        rrca
        rrca
        rrca
3:      call    widen
4:      ld      (hl), a
        inc     hl
        ld      (hl), a
        inc     hl
        djnz    2b
        pop     hl
        pop     de
        pop     bc
        ret

; A = A's low 4 bits, each twice: bit 3 to bits 7 and 6, bit 0 to bits 1 and 0.
widen:
        push    bc
        push    de
        ld      c, a
        ld      b, 4
1:      rr      c
        rr      e
        sra     e
        djnz    1b
        ld      a, e
        pop     de
        pop     bc
        ret
