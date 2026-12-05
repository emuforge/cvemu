; cvemu's own OS7: the entries that take their arguments after the CALL (included by os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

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

; $1FA9 and $1FAC: (the buffer, its address; the place in video memory, a word; how many bytes,
; a word), to video memory and back, as $1FDF and $1FE2. Zaxxon calls $1FA9 once as its game
; starts ($C3D5), with $0000 and $8002 (the word there is its sprite table, $702B, which it has
; filled with $C8, sprites below the screen), $712B (holding $1B00, the sprites in video memory)
; and $C3E1, the two bytes right after the four words, $0080: the whole table. It goes on at
; $C3E0, a RET. While this was a RET, the words ran as code and it went back to its options.
args_vram: .byte 3, 0x80, 2, 2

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

; $1FA9 (args_vram above).
p_write_vram:
        ld      hl, args_vram
        call    pascal_args
        ld      hl, (param)
        ld      de, (param+2)
        ld      bc, (param+4)
        jp      write_vram

; $1FAC (args_vram above).
p_read_vram:
        ld      hl, args_vram
        call    pascal_args
        ld      hl, (param)
        ld      de, (param+2)
        ld      bc, (param+4)
        jp      read_vram
