; cvemu's own OS7: the write queue, objects and sprites, from $0303 (included by os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
;
; What each routine rests on is in its comment: the data that Donkey Kong (the USA cartridge) and
; other games hand it, read from their own code and tables, and what they do next. Where the
; owner's decision of 2026-12-05 allows it, an agent's general knowledge of OS7 gave the first
; guess, which a game then had to bear out; docs/hw/os7.md says which.

; ---------------------------------------------------------------------------------------------
; The write queue. Donkey Kong sets $73C6 to 1 before its game ($8545) and gives $1FAF a queue of
; 10 entries at $70A3, 30 bytes before its own variable at $70C1: 3 bytes an entry. It calls
; $1FE8 once in each NMI, after its own drawing. Ours keeps an object to draw in each entry (its
; address and the byte for PUTOBJ), and draws it then, from what is in its status at that moment.
; ---------------------------------------------------------------------------------------------

;
; Its state is where Coleco's OS7 keeps it (watched: cvemu-dev compare --only 1FFA --watch 73C8 in
; Carnival, whose queue of 15 is at $7235): $73CA how many entries, $73CB the index of the end and
; $73CC of the start, $73CD the end's address, $73CF the start's and $73D1 the queue's. After
; $1FE5 Coleco's leaves $0F, 0, 0, $7235, $7235, $7235; each object queued moves the end on 3 bytes
; and 1 in its index, and gives back the index in A and the end in DE.

; $1FE5: A entries at HL.
init_writer:
        ld      (qsize), a
        ld      (qbase), hl
        ld      (qtailp), hl
        ld      (qheadp), hl
        xor     a
        ld      (qhead), a
        ld      (qtail), a
        ret

; Puts IX and B at the end of the queue; carry when there is none, or no room. A the end's index
; and DE its address after it.
enqueue:
        ld      a, (qsize)
        or      a
        scf
        ret     z
        ld      c, a
        ld      a, (qtail)
        inc     a
        cp      c
        jr      c, 1f
        xor     a
1:      ld      d, a                    ; the end's index after it
        ld      a, (qhead)
        cp      d
        scf
        ret     z                       ; full
        ld      hl, (qtailp)
        push    ix
        pop     de
        ld      (hl), e
        inc     hl
        ld      (hl), d
        inc     hl
        ld      (hl), b
        inc     hl
        ld      a, (qtail)
        inc     a
        cp      c
        jr      c, 2f
        xor     a                       ; round to the start
        ld      hl, (qbase)
2:      ld      (qtail), a
        ld      (qtailp), hl
        ex      de, hl
        or      a
        ret

; $1FE8: draws what is in the queue.
writer:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
1:      ld      a, (qhead)
        ld      c, a
        ld      a, (qtail)
        cp      c
        jr      z, 9f
        ld      hl, (qheadp)
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      b, (hl)
        inc     hl
        push    de
        pop     ix
        ld      a, c
        inc     a
        push    hl
        ld      hl, qsize
        cp      (hl)
        pop     hl
        jr      c, 2f
        xor     a
        ld      hl, (qbase)
2:      ld      (qhead), a
        ld      (qheadp), hl
        call    put_obj
        jr      1b
9:      pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; ---------------------------------------------------------------------------------------------
; Objects. An object in the cartridge is its graphics' address, then its status' address in RAM
; (Donkey Kong $9CA1: $9CA9, $716F), then more for some kinds. The graphics start with a byte
; whose low 4 bits are the kind, and the status is the frame (a byte), x and y (words): Donkey
; Kong writes x and y, as bytes with 0 after each, at status + 1 and + 3 before PUTOBJ ($9EB6).
; The kinds that Donkey Kong has:
;
; 0, characters: the first character, how many, their patterns' address, then a word for each
;    frame: its width and height in characters, then their names row by row ($9C4B: $57, 4,
;    $96B8, frames $9C54 and $9C5A; $9C54: 2, 2, $57 $59 $58 $5A). The object is 6 bytes, the
;    last two $FF $BF in all of Donkey Kong's.
; 3, a sprite: its first pattern, the patterns' address, how many (of 8 bytes), and the frames'
;    address: two bytes a frame, the colour and the pattern from the first ($9CCD: $B4, $92E0,
;    $14, $9CD4; frames $0F 0, $0F 4, $0F 8). The object has a fifth byte: which sprite it is in
;    the game's sprite table ($9CC8: $0C). Where two sprites' patterns overlap in the table
;    ($B4 + $14 > $C0), their data overlaps by as much in the cartridge, and is the same.
; 4, a group: its high 4 bits are how many parts, and the object lists the parts after its
;    status ($9CA1: $9CC8, $9CDA). For each frame two words: the parts' frames (a byte each) and
;    their places from the group's (two bytes each, x then y) ($9CA9: $9CB6 and $9CBC: frames 0,
;    0; places 16,0 and 0,0). Donkey Kong himself is one: 6 x 4 characters and a sprite.
; ---------------------------------------------------------------------------------------------

; $1FF7: HL = the object; its frame is 0 again, and with carry its graphics are loaded into
; video memory. Donkey Kong calls it with carry clear before it draws one ($9EAB, $9F19: OR A),
; and $1F64 with 1. It never sets the frame itself before it draws its board's objects ($9EF8 to
; $9F39 write x and y only), and the RAM of their status had other objects' frames on the board
; before: the rivets' status at $7114 had frame 2 from the barrel board's object $9DC0, and the
; rivet has two frames (0 a rivet, 1 none), so a frame past the end was drawn as a jumble of
; names over the second board. So the frame is set here (also each part's, in a group).
activate:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        push    af
        push    hl
        call    act_frame
        pop     hl
        pop     af
        call    c, act
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Object HL's frame, and its parts' in a group, to 0.
act_frame:
        push    hl
        pop     ix
        ld      l, (ix+2)
        ld      h, (ix+3)
        ld      (hl), 0
        ld      l, (ix+0)
        ld      h, (ix+1)
        ld      a, (hl)
        and     0x0F
        cp      4
        ret     nz
        ld      a, (hl)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        ret     z
        ld      b, a
1:      push    bc
        push    ix
        ld      l, (ix+4)
        ld      h, (ix+5)
        call    act_frame
        pop     ix
        pop     bc
        inc     ix
        inc     ix
        djnz    1b
        ret

act:
        push    hl
        pop     ix
        ld      l, (ix+0)
        ld      h, (ix+1)
        ld      a, (hl)
        and     0x0F
        jr      z, act_chars
        cp      3
        jr      z, act_sprite
        cp      4
        jr      z, act_group
        ret
act_chars:
        inc     hl
        ld      e, (hl)                 ; the first character
        ld      d, 0
        inc     hl
        ld      c, (hl)                 ; how many
        ld      b, 0
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a                    ; their patterns
        push    bc
        pop     iy
        ld      a, (reg0)               ; in mode II, in each third of the screen (guess)
        and     0x02
        ld      b, 1
        jr      z, 1f
        ld      b, 3
1:      push    bc
        push    de
        push    hl
        push    iy
        ld      a, 3
        call    put_table
        pop     iy
        pop     hl
        pop     de
        pop     bc
        inc     d                       ; the next third: 256 characters on
        djnz    1b
        ret
act_sprite:
        inc     hl
        ld      e, (hl)                 ; the first pattern
        ld      d, 0
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      b, (hl)
        inc     hl
        ld      c, (hl)                 ; how many
        ld      h, b
        ld      l, a                    ; the patterns
        ld      b, 0
        push    bc
        pop     iy
        ld      a, 1
        jp      put_table
act_group:
        ld      a, (hl)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        ret     z
        ld      b, a
1:      push    bc
        push    ix
        ld      l, (ix+4)
        ld      h, (ix+5)
        call    act
        pop     ix
        pop     bc
        inc     ix
        inc     ix
        djnz    1b
        ret

; $1FFA: IX = the object, B = a byte that its kind may use (not by these kinds yet). Draws it at
; its status' frame, x and y. With $73C6 set, the object goes into the write queue whole, of any
; kind, and $1FE8 draws it: Carnival's group of 10 parts takes one entry in Coleco's queue, and its
; sprites too (watched: cvemu-dev compare --only 1FFA --watch 73C8).
putobj:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        ld      a, (defer)
        or      a
        jr      z, 1f
        call    enqueue
        jr      nc, 2f
1:      call    put_obj                 ; no queue, or no room: now
2:
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Draws object IX now, whatever its kind.
put_obj:
        ld      l, (ix+0)
        ld      h, (ix+1)
        ld      a, (hl)
        and     0x0F
        jr      z, put_semi
        cp      3
        jp      z, put_sprite
        cp      4
        jp      z, put_group
        ret

; Draws characters' object IX at its frame, x and y: its names into the name table, at x / 8 and
; y / 8, the part of it that is on the screen (32 x 24).
put_semi:
        ld      l, (ix+2)
        ld      h, (ix+3)
        push    hl
        pop     iy                      ; IY = the status
        ld      a, (iy+0)
        ld      l, a
        ld      h, 0
        add     hl, hl
        ld      e, (ix+0)
        ld      d, (ix+1)
        add     hl, de
        ld      de, 5
        add     hl, de                  ; HL = the frame's word
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        ex      de, hl
        push    ix                      ; what it keeps is on the stack: games' stacks run over
        ld      ix, -6                  ; OS7's RAM, and the NMI draws too. IX+0 the width, 1
        add     ix, sp                  ; the rows left, 2 and 3 the next row's names, 4 the
        ld      sp, ix                  ; first column, 5 the row
        ld      a, (hl)
        ld      (ix+0), a
        inc     hl
        ld      a, (hl)
        ld      (ix+1), a
        inc     hl
        ld      (ix+2), l
        ld      (ix+3), h
        ld      l, (iy+1)
        ld      h, (iy+2)
        call    cell
        jp      c, 99f
        ld      (ix+4), a
        ld      l, (iy+3)
        ld      h, (iy+4)
        call    cell
        jp      c, 99f
        ld      (ix+5), a
1:      ld      a, (ix+1)
        or      a
        jp      z, 99f
        ld      a, (ix+5)
        cp      24
        jr      nc, 5f                  ; above or below the screen
        ld      a, (ix+4)
        ld      c, a                    ; C = the first column
        ld      b, 0                    ; B = the names to skip
        ld      a, (ix+0)
        ld      d, a                    ; D = how many
        bit     7, c
        jr      z, 2f
        ld      a, c                    ; left of the screen
        neg
        ld      b, a
        ld      a, d
        sub     b
        jr      c, 5f
        jr      z, 5f
        ld      d, a
        ld      c, 0
2:      ld      a, c
        cp      32
        jr      nc, 5f
        add     a, d
        sub     32
        jr      c, 3f
        jr      z, 3f
        ld      e, a                    ; past the right
        ld      a, d
        sub     e
        ld      d, a
3:      push    de
        ld      l, (ix+2)
        ld      h, (ix+3)
        ld      a, l
        add     a, b
        ld      l, a
        jr      nc, 4f
        inc     h
4:      push    hl                      ; the first name
        ld      a, (ix+5)
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        add     hl, hl
        ld      b, 0
        add     hl, bc
        ld      de, (tables+4)
        add     hl, de
        ex      de, hl                  ; DE = where in the name table
        pop     hl
        pop     bc
        ld      c, b
        ld      b, 0                    ; BC = how many
        push    ix
        call    write_vram
        pop     ix
5:      ld      l, (ix+2)
        ld      h, (ix+3)
        ld      a, (ix+0)
        add     a, l
        ld      l, a
        jr      nc, 6f
        inc     h
6:      ld      (ix+2), l
        ld      (ix+3), h
        inc     (ix+5)
        dec     (ix+1)
        jp      1b
99:     ld      hl, 6
        add     hl, sp
        ld      sp, hl
        pop     ix
        ret

; The cell of a coordinate in HL (a signed word): A = HL / 8, rounded down. Carry when that is
; outside -128 to 127.
cell:
        sra     h
        rr      l
        sra     h
        rr      l
        sra     h
        rr      l
        ld      a, l
        rla
        ld      a, h
        adc     a, 0
        jr      nz, 1f
        ld      a, l
        or      a
        ret
1:      scf
        ret

; Puts sprite object IX into the game's sprite table (the address at $8002, 4 bytes a sprite):
; y, x, its pattern and its colour, as the VDP has them (TI's data manual, section 2.3): the VDP
; draws a sprite one line below its y, a sprite left of the screen has 32 added to x and bit 7
; of its colour set, and y = $D0 ends the table, so a sprite that is off the screen gets y = $C0.
put_sprite:
        ld      l, (ix+2)
        ld      h, (ix+3)
        push    hl
        pop     iy                      ; IY = the status
        ld      l, (ix+0)
        ld      h, (ix+1)
        inc     hl
        ld      c, (hl)                 ; C = the first pattern
        ld      de, 4
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; DE = the frames
        ld      a, (iy+0)
        add     a, a
        add     a, e
        ld      e, a
        jr      nc, 1f
        inc     d
1:      ld      a, (de)
        ld      b, a                    ; B = the colour
        inc     de
        ld      a, (de)
        add     a, c
        ld      c, a                    ; C = the pattern
        ld      l, (ix+4)               ; which sprite
        ld      h, 0
        add     hl, hl
        add     hl, hl
        ld      de, (0x8002)
        add     hl, de                  ; HL = its entry
        ld      e, (iy+3)               ; y
        ld      d, (iy+4)
        ld      a, e
        add     a, 32
        ld      a, d
        adc     a, 0
        jr      nz, 8f                  ; not -32 to 223
        ld      a, e
        cp      192
        jr      c, 2f
        cp      256-32
        jr      c, 8f                   ; 192 to 223: below the screen
2:      dec     a
        ld      (hl), a
        inc     hl
        ld      e, (iy+1)               ; x
        ld      d, (iy+2)
        ld      a, d
        or      a
        jr      z, 3f
        inc     a
        jr      nz, 7f                  ; not -256 to 255
        ld      a, e
        cp      256-32
        jr      c, 7f                   ; left of -32
        add     a, 32
        ld      (hl), a
        set     7, b
        jr      4f
3:      ld      (hl), e
4:      inc     hl
        ld      (hl), c
        inc     hl
        ld      (hl), b
        ret
7:      dec     hl
8:      ld      (hl), 0xC0
        ret

; Draws group IX: each part gets its frame and its place for the group's frame, and is drawn.
put_group:
        ld      l, (ix+2)
        ld      h, (ix+3)
        push    hl
        pop     iy                      ; IY = the group's status
        ld      l, (ix+0)
        ld      h, (ix+1)
        ld      a, (hl)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        ret     z
        ld      c, a                    ; C = how many parts
        inc     hl
        ld      a, (iy+0)
        add     a, a
        add     a, a
        ld      e, a
        ld      d, 0
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; DE = the parts' frames
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a                    ; HL = their places
1:      push    bc
        push    de
        push    hl
        push    ix
        push    iy
        ld      a, (de)
        push    af                      ; the part's frame
        ld      e, (hl)                 ; its x from the group's
        inc     hl
        ld      d, (hl)                 ; its y
        ld      l, (ix+4)
        ld      h, (ix+5)
        push    hl
        inc     hl
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a                    ; HL = the part's status
        pop     ix                      ; IX = the part
        pop     af
        ld      (hl), a
        inc     hl
        ld      a, e
        rla
        sbc     a, a
        ld      c, a
        ld      a, (iy+1)
        add     a, e
        ld      (hl), a
        inc     hl
        ld      a, (iy+2)
        adc     a, c
        ld      (hl), a
        inc     hl
        ld      a, d
        rla
        sbc     a, a
        ld      c, a
        ld      a, (iy+3)
        add     a, d
        ld      (hl), a
        inc     hl
        ld      a, (iy+4)
        adc     a, c
        ld      (hl), a
        call    put_obj
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        inc     de
        inc     hl
        inc     hl
        inc     ix
        inc     ix
        dec     c
        jr      nz, 1b
        ret

; ---------------------------------------------------------------------------------------------
; Sprites. The game keeps its sprites in its own table (the address at $8002: 4 bytes each) and an
; order (the address at $8004: a byte each); Donkey Kong has 16 of each ($70C4 and $70D4), and
; sets $73C7 to 1 after the option screen. $1FC4 then writes them to video memory, once a frame.
; ---------------------------------------------------------------------------------------------

; $1FC1: the order 0, 1, 2 ... for A sprites.
init_spr_order:
        or      a
        ret     z
        push    bc
        push    hl
        ld      b, a
        ld      hl, (0x8004)
        xor     a
1:      ld      (hl), a
        inc     hl
        inc     a
        djnz    1b
        pop     hl
        pop     bc
        ret

; $1FC4: writes A sprites of the game's table to the sprite attribute table; with $73C7 set, in
; the game's order (the n-th entry of the order says which of its sprites goes n-th).
wr_spr_nm_tbl:
        or      a
        ret     z
        push    af
        push    bc
        push    de
        push    hl
        ld      b, a
        ld      hl, (tables+0)
        call    vram_write_at
        ld      a, (mux)
        or      a
        jr      nz, 2f
        ld      hl, (0x8002)
1:      ld      c, 4
11:     ld      a, (hl)
        out     (0xBE), a
        inc     hl
        dec     c
        jr      nz, 11b
        djnz    1b
        jr      9f
2:      ld      de, (0x8004)
3:      ld      a, (de)
        inc     de
        push    de
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        ld      de, (0x8002)
        add     hl, de
        ld      c, 4
4:      ld      a, (hl)
        out     (0xBE), a
        inc     hl
        dec     c
        jr      nz, 4b
        pop     de
        djnz    3b
9:      pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Points the VDP at HL to write (TI's data manual, section 2.1).
vram_write_at:
        ld      a, l
        out     (0xBF), a
        ld      a, h
        and     0x3F
        or      0x40
        out     (0xBF), a
        ret

