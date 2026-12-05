; cvemu's own OS7: the second block of routines, from $0260 (included by os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
;
; What each routine rests on is in its comment: the data that Donkey Kong (the USA cartridge) and
; other games hand it, read from their own code and tables, and what they do next. Where the
; owner's decision of 2026-12-05 allows it, an agent's general knowledge of OS7 gave the first
; guess, which a game then had to bear out; docs/hw/os7.md says which.

; ---------------------------------------------------------------------------------------------
; Entries that take their arguments after the CALL ($1F64 to $1FB5). Donkey Kong and Smurf -
; Rescue in Gargamel's Castle call them so: the CALL is followed by one word for each argument,
; the address where its value is, and the game's code goes on after the last word ($1FA6 at
; Donkey Kong's $854A: $8552 and $8554, then RET; at $8552 the bytes 1, $C2, $E2: register 1, and
; the values $C2 and $E2). A word $0000 stands before an argument whose address is itself in
; memory, at the word after it: Donkey Kong puts the address of a field into $7209 and then calls
; $1FA3 with $0000, $7209 ($B548), and arguments in the cartridge are never so. An argument is a
; byte, a word, or the address itself (a table in RAM, as the write queue at $70A3 that $1FAF
; gets, which ends where Donkey Kong's next variable, $70C1, starts).
; ---------------------------------------------------------------------------------------------

; Reads the arguments after the caller's CALL into `param`, one after another, as the list at HL
; says (its count, then 1 a byte, 2 a word, $80 the address), and moves the caller's return
; address past them.
pascal_args:
        ex      de, hl                  ; DE = the list of what the arguments are
        ld      hl, 2
        add     hl, sp                  ; HL = where the caller's return address is
        push    hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a                    ; HL = the words after the CALL
        ld      ix, param
        ld      a, (de)
        inc     de
        ld      b, a
1:      push    bc
        ld      c, (hl)
        inc     hl
        ld      b, (hl)
        inc     hl
        ld      a, b
        or      c
        jr      nz, 2f
        ld      c, (hl)                 ; $0000: the next word is where the address is
        inc     hl
        ld      b, (hl)
        inc     hl
        ld      a, (bc)
        push    af
        inc     bc
        ld      a, (bc)
        ld      b, a
        pop     af
        ld      c, a
2:      ld      a, (de)                 ; BC = the argument's address
        inc     de
        cp      2
        jr      z, 3f
        jr      nc, 4f
        ld      a, (bc)                 ; a byte
        ld      (ix+0), a
        inc     ix
        jr      5f
3:      ld      a, (bc)                 ; a word
        ld      (ix+0), a
        inc     bc
        ld      a, (bc)
        ld      (ix+1), a
        inc     ix
        inc     ix
        jr      5f
4:      ld      (ix+0), c               ; the address
        ld      (ix+1), b
        inc     ix
        inc     ix
5:      pop     bc
        djnz    1b
        ex      de, hl                  ; DE = past the words
        pop     hl
        ld      (hl), e
        inc     hl
        ld      (hl), d
        ret

args_b:   .byte 1, 1
args_bb:  .byte 2, 1, 1
args_bw:  .byte 2, 1, 2
args_wb:  .byte 2, 2, 1
args_ww:  .byte 2, 2, 2
args_ba:  .byte 2, 1, 0x80
; $1F91: Donkey Kong, the only game that calls it, gives five: three bytes that are all 0 there
; ($848F), the address of its sprite table (with $0000, the word at $8004) and the word $0012,
; after it has filled 72 bytes there with $D0. So the table (0, sprite attributes), the first
; item, the count (18 items of 4 bytes); which of the three zeros is the first item is a guess.
args_put: .byte 5, 1, 1, 1, 0x80, 2

; $1F64: (the object, a word; whether to load its graphics, a byte). Donkey Kong: $7203, which
; holds $B673, an object, and $B487, which holds 1 ($B47F).
p_activate:
        ld      hl, args_wb
        call    pascal_args
        ld      hl, (param)
        ld      a, (param+2)
        or      a                       ; no carry
        jr      z, 1f
        scf
1:      jp      activate

; $1F67: (the object, a word; the byte for PUTOBJ). Donkey Kong: $7209, holding $B673, and $B648.
p_putobj:
        ld      hl, args_wb
        call    pascal_args
        ld      ix, (param)
        ld      a, (param+2)
        ld      b, a
        jp      putobj

; $1F8B: (the table, a byte; its address, a word). Donkey Kong's five calls give tables 0 to 4 and
; $1C00, $3800, $1800 ... from its own bytes at $848E on.
p_init_table:
        ld      hl, args_bw
        call    pascal_args
        ld      a, (param)
        ld      hl, (param+1)
        jp      set_table

; $1F91 (args_put above).
p_put_vram:
        ld      hl, args_put
        call    pascal_args
        ld      a, (param+1)
        ld      e, a
        ld      d, 0
        ld      hl, (param+3)
        ld      iy, (param+5)
        ld      a, (param)
        jp      put_table

; $1F94: (the number of sprites, a byte). Donkey Kong: 16 ($8493), as many as its order table at
; $8004 has room for before its sprite table at $8002.
p_init_spr_order:
        ld      hl, args_b
        call    pascal_args
        ld      a, (param)
        jp      init_spr_order

; $1F9A: (the timers' table, a word; the second table, a word). Donkey Kong puts $7067 and $709F
; into $7048 and $704A and passes those ($8523 to $852F); Smurf does the same.
p_init_timer:
        ld      hl, args_ww
        call    pascal_args
        ld      hl, (param)
        ld      de, (param+2)
        jp      timer_init

; $1F9D: (the timer, a byte).
p_free_signal:
        ld      hl, args_b
        call    pascal_args
        ld      a, (param)
        jp      timer_free

; $1FA0: (repeats, a byte; the frames, a word). The number of the timer is in A after it: Donkey
; Kong stores A at once ($8242). Its arguments: 0 and $00B4, 1 and 7, 1 and 3, 0 and $0320.
p_request_signal:
        ld      hl, args_bw
        call    pascal_args
        ld      a, (param)
        ld      hl, (param+1)
        jp      timer_start

; $1FA3: (the timer, a byte). Donkey Kong tests Z after it ($8269: JP Z past what it does when the
; time is up).
p_test_signal:
        ld      hl, args_b
        call    pascal_args
        ld      a, (param)
        jp      timer_test

; $1FA6: (the register, a byte; the value, a byte). Donkey Kong: register 0 = 2, 7 = 0, and
; register 1 = $C2 and then $E2, which turns its frame interrupt on.
p_write_register:
        ld      hl, args_bb
        call    pascal_args
        ld      a, (param)
        ld      b, a
        ld      a, (param+1)
        ld      c, a
        jp      write_register

; $1FAF: (the number of entries, a byte; the queue, its address). Donkey Kong: 10, $70A3.
p_init_writer:
        ld      hl, args_ba
        call    pascal_args
        ld      a, (param)
        ld      hl, (param+1)
        jp      init_writer

; $1FB2: (the number of song areas, a byte; the song table, a word). Donkey Kong: 7, and $703A,
; which holds $B6FF, its table of 4-byte entries.
p_sound_init:
        ld      hl, args_bw
        call    pascal_args
        ld      a, (param)
        ld      b, a
        ld      hl, (param+1)
        jp      sound_init

; $1FB5: (the song, a byte). Donkey Kong: 1, 2, 3, 5, 6, 12, 13.
p_play_it:
        ld      hl, args_b
        call    pascal_args
        ld      a, (param)
        ld      b, a
        jp      play_it

; ---------------------------------------------------------------------------------------------
; The write queue. Donkey Kong sets $73C6 to 1 before its game ($8545) and gives $1FAF a queue of
; 10 entries at $70A3, 30 bytes before its own variable at $70C1: 3 bytes an entry. It calls
; $1FE8 once in each NMI, after its own drawing. Ours keeps an object to draw in each entry (its
; address and the byte for PUTOBJ), and draws it then, from what is in its status at that moment.
; ---------------------------------------------------------------------------------------------

; $1FE5: A entries at HL.
init_writer:
        ld      (qsize), a
        ld      (qbase), hl
        xor     a
        ld      (qhead), a
        ld      (qtail), a
        ret

; Puts IX and B at the end of the queue; carry when there is none, or no room.
enqueue:
        ld      a, (qsize)
        or      a
        scf
        ret     z
        ld      c, a
        ld      a, (qtail)
        ld      e, a
        inc     a
        cp      c
        jr      c, 1f
        xor     a
1:      ld      d, a                    ; where the end will be
        ld      a, (qhead)
        cp      d
        scf
        ret     z                       ; full
        ld      a, d
        ld      (qtail), a
        ld      a, e
        add     a, a
        add     a, e
        ld      e, a
        ld      d, 0
        ld      hl, (qbase)
        add     hl, de
        push    ix
        pop     de
        ld      (hl), e
        inc     hl
        ld      (hl), d
        inc     hl
        ld      (hl), b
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
        ld      a, c
        add     a, a
        add     a, c
        ld      e, a
        ld      d, 0
        ld      hl, (qbase)
        add     hl, de
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      b, (hl)
        push    de
        pop     ix
        ld      a, c
        inc     a
        ld      hl, qsize
        cp      (hl)
        jr      c, 2f
        xor     a
2:      ld      (qhead), a
        call    put_semi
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
; its status' frame, x and y. With $73C6 set, characters are drawn from the write queue.
putobj:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        call    put_obj
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

put_obj:
        ld      l, (ix+0)
        ld      h, (ix+1)
        ld      a, (hl)
        and     0x0F
        jr      z, 1f
        cp      3
        jp      z, put_sprite
        cp      4
        jp      z, put_group
        ret
1:      ld      a, (defer)
        or      a
        jr      z, put_semi
        call    enqueue
        ret     nc
        ; no queue, or no room: now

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
        ld      a, (hl)
        ld      (o_w), a
        inc     hl
        ld      a, (hl)
        ld      (o_h), a
        inc     hl
        ld      (o_names), hl
        ld      l, (iy+1)
        ld      h, (iy+2)
        call    cell
        ret     c
        ld      (o_col), a
        ld      l, (iy+3)
        ld      h, (iy+4)
        call    cell
        ret     c
        ld      (o_row), a
1:      ld      a, (o_h)
        or      a
        ret     z
        ld      a, (o_row)
        cp      24
        jr      nc, 5f                  ; above or below the screen
        ld      a, (o_col)
        ld      c, a                    ; C = the first column
        ld      b, 0                    ; B = the names to skip
        ld      a, (o_w)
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
        ld      hl, (o_names)
        ld      a, l
        add     a, b
        ld      l, a
        jr      nc, 4f
        inc     h
4:      push    hl                      ; the first name
        ld      a, (o_row)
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
        call    write_vram
5:      ld      hl, (o_names)
        ld      a, (o_w)
        add     a, l
        ld      l, a
        jr      nc, 6f
        inc     h
6:      ld      (o_names), hl
        ld      hl, o_row
        inc     (hl)
        ld      hl, o_h
        dec     (hl)
        jr      1b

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

