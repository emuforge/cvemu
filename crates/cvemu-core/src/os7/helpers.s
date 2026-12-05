; cvemu's own OS7: routines that games reach only through the doors, after objects.s (included by
; os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

; $080B: B rows of C names from HL, at row D and column E of the name table (os7.s says what
; shows it), the rows one after the other in HL. Row and column are signed, and only what is on
; the screen (32 x 24) is written: Aquattack draws its 6-name objects with E = $F9, 7 columns off
; the left edge, as they come in, and they appeared a row lower on the right while this wrapped.
put_block:
        push    af
        push    bc
        push    de
        push    hl
        ld      a, b
        or      a
        jr      z, 9f
1:      push    bc
        push    de
        push    hl
        ld      a, d
        cp      24                      ; above the screen ($80 to $FF) or below it
        jr      nc, 8f
        ld      a, e
        bit     7, a
        jr      z, 2f
        neg                             ; A = how many are off the left edge
        cp      c
        jr      nc, 8f
        ld      b, a
        add     a, l                    ; the first that is on the screen
        ld      l, a
        jr      nc, 11f
        inc     h
11:     ld      a, c
        sub     b
        ld      c, a
        ld      e, 0
2:      ld      a, e
        cp      32
        jr      nc, 8f                  ; off the right edge
        ld      a, 32
        sub     e
        cp      c
        jr      nc, 3f
        ld      c, a                    ; only those left of the right edge
3:      push    hl
        ld      l, d                    ; HL = D x 32 + E
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      d, 0
        add     hl, de
        ld      de, (tables + 4)        ; + the name table
        add     hl, de
        ex      de, hl                  ; DE = where in video memory
        pop     hl
        ld      b, 0
        call    write_vram
8:      pop     hl
        pop     de
        pop     bc
        ld      a, c                    ; the next row's names
        add     a, l
        ld      l, a
        jr      nc, 81f
        inc     h
81:     inc     d
        djnz    1b
9:      pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; $196B: waits HL steps of about a tenth of a frame (near 6,000 cycles of the Z80's 3.58 MHz), and
; keeps every register. Aquattack and Sewer Sam take no NMI and time themselves with it: Aquattack
; moves its songs on once in each turn of a loop that waits 9 steps ($B15C), so a step is near a
; tenth of a frame if its songs keep their time, as Donkey Kong's do once a frame. That the songs
; do keep their time is the guess. Other waits: 2 to $0B steps between moves, $20 to $2D between
; the colours of a title, $65 once.
delay:
        push    af
        push    bc
        push    hl
1:      ld      a, h
        or      l
        jr      z, 3f
        ld      bc, 229
2:      dec     bc                      ; 26 cycles a turn
        ld      a, b
        or      c
        jr      nz, 2b
        dec     hl
        jr      1b
3:      pop     hl
        pop     bc
        pop     af
        ret

; $18F7: graphics mode II, with its tables where mode I's are ($1F85), and whole: names at $1800,
; patterns at $0000, colours at $2000, sprite attributes at $1B00 and sprite patterns at $3800.
; TOMARC the Barbarian, Word Feud and It's Only Rock 'N' Roll write register 0 = 2 (mode II) and
; then call it, and write their characters in all three thirds of the screen; TOMARC showed only
; the first third, its caves, with the pattern and colour registers as $1F85 had left them ($00
; and $80), and its whole screen with them as here.
mode_2:
        push    af
        push    bc
        push    de
        push    hl
        ld      bc, 0x0002              ; register 0: mode II, which set_table's masks follow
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
