; cvemu's own OS7: what the ColecoVision runs from $0000 to $1FFF.
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
;
; Our own program, written from what games show of themselves and from the documents that
; ATTRIBUTION.md names. Coleco's ROM, and any listing or disassembly of it, is never used.
; docs/hw/os7.md says what each part rests on. tools/os7.sh assembles this to os7.bin.

; OS7's own variables, from $73B9 up. Games set their stack just under $73B9 (SP $73B5, $73B3 and
; $73AF in cvemu-dev os7's logs), and some read and write OS7's variables themselves, at the
; places the real OS7 has them (a scan of the 157 retail cartridges for their addresses): $73C4,
; register 1 as last written (39 games); $73C5, the VDP's status (Donkey Kong stores it there in
; its NMI, $9E60); $73C6, write objects from the queue (35; Donkey Kong sets it to 1, $8545);
; $73C7, write sprites in the game's order (42; Donkey Kong 1, after the option screen); $73C8,
; the random numbers (40); $73EB and $73EC, the spinners (Pitstop and Bump 'n' Jump, the two
; that come with the steering wheel); $73F2 to $73FB, the five tables' addresses (7 to 17
; games read them). Where these are came first from an agent's general knowledge of OS7 (the
; owner's decision, 2026-12-05) and then from the scan; the rest are ours, at places that no
; game uses.
param   =       0x73BA                  ; arguments of the entries that take them after the CALL
reg0    =       0x73C3                  ; what was last written to VDP register 0
reg1    =       0x73C4                  ; and to register 1
vdpstat =       0x73C5
defer   =       0x73C6
mux     =       0x73C7
seed    =       0x73C8                  ; a word: the random numbers' state
qsize   =       0x73CA                  ; the write queue (objects.s): its entries,
qtail   =       0x73CB                  ; the end's index,
qhead   =       0x73CC                  ; the start's,
qtailp  =       0x73CD                  ; the end's address,
qheadp  =       0x73CF                  ; the start's,
qbase   =       0x73D1                  ; and the queue's, where Coleco's keeps them
timers  =       0x73D3                  ; a word: the game's table of timers ($1FC7), where Coleco's keeps it
tdata   =       0x73D5                  ; a word: the game's second table, for long repeating timers
tables  =       0x73F2                  ; 5 words: each VDP table's address, by number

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
        ld      sp, 0x73B9              ; under OS7's own RAM, where games that set their own stack put it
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

; ---------------------------------------------------------------------------------------------
; Doors. Some games call addresses inside OS7 and not its table of entries at $1F61: mostly
; third-party games, a few by the same hands (Aquattack, Sewer Sam and Blockade Runner share most
; of their code; so do TOMARC the Barbarian and Word Feud). Each such address in ours holds a jump
; to the routine that the game wants there, which the registers that it passes and what it does
; next show to be one that games also reach through the table (cvemu-dev os7, and the game's own
; code at the call). Each door's comment says what shows it. os7.rs lists them, and tests that
; each is still a door.
; ---------------------------------------------------------------------------------------------

; $003B: the random numbers. Aquattack (11 calls; at $8A15 and $8A24) calls it and then reads
; $73C8, their state, and ANDs it with 7 and 3.
        jp      random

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


; Our code is between the doors. Every byte that is neither is a RET, so that a call to an address
; that no door is at yet returns at once.

; $01B1: add A to the word at HL (helpers.s).
        .org    0x01B1, 0xC9
        jp      add_a_to_word

; $0213: the songs' set-up, B areas and the table at HL. Aquattack: B = $0A, HL = $90EA, a table
; of 4-byte entries as Donkey Kong's (at $B22E, before its first songs).
        .org    0x0213, 0xC9
        jp      sound_init

; $023B: the sound off. Castelo, Frantic Freddy, Antarctic Adventure, Blockade Runner and Sewer Sam
; call it first of all, after their stack (Castelo then sets channel 3's tone itself); a guess
; that does no harm in any of them.
        .org    0x023B, 0xC9
        jp      sound_off

; $025E: start song B. Aquattack has it at RST $20 ($8015) and calls it with B = 3, 4, 5, 9,
; $0F, $12, $14, $15 after its set-up; Sewer Sam at RST $08; Blockade Runner calls it 18 times.
        .org    0x025E, 0xC9
        jp      play_it

; $027F and $0300: the songs once a frame. Aquattack takes no NMI, and calls these two one after
; the other ($B15C, $BB41), in a loop that waits with $196B and ends when its song's area says
; that the song is over ($7200 = $FF, as ours marks it): send the sound to the chip, and move the
; songs on.
        .org    0x027F, 0xC9
        jp      play_songs
        .org    0x0300, 0xC9
        jp      sound_man

        .org    0x0303, 0xC9
        .include "objects.s"
        .include "helpers.s"


; $07C1: Boulder Dash jumps here once, with HL = $07C1, after reading OS7's bytes itself; what it
; wants is not known, and a RET lets it go on.
        .org    0x07C1, 0xC9

; $07E8: dots to characters, DE / 8 (helpers.s).
        .org    0x07E8, 0xC9
        jp      dots_to_chars

; $080B: B rows of C names from HL, at row D and column E of the name table. Omega Race writes
; its option screen so (at $9245: B = 1, C = the length of each line, D the row, E the column,
; and the text after them); Destructor writes 12 rows of 21 at row 6, column 6, whose text has
; its lines 21 characters apart.
        .org    0x080B, 0xC9
        jp      put_block

; $08C0: row D and column E to their place in the name table, D x 32 + E (helpers.s).
        .org    0x08C0, 0xC9
        jp      chars_to_name

        .org    0x0900, 0xC9
start:
        call    sound_off
        ; OS7's own RAM, from $73B9 up, starts at 0 (ours: so that no table is set up).
        ld      hl, 0x73B9
        ld      b, 0x400 - 0x3B9
1:      ld      (hl), 0
        inc     hl
        djnz    1b
        ; The VDP's tables where mode I has them ($1F85), the display off. Coleco's title screen
        ; comes before every game and leaves the VDP set up, and ours has none: Destructor never
        ; writes registers 2 to 6, and wrote its option screen at $0000 over its patterns while
        ; they stayed 0. Where the title leaves them is a guess, the places that 72 games give
        ; $1F85.
        call    mode_1
        ; The random numbers' word, as Coleco's OS7 leaves it when the cartridge starts (cvemu-dev
        ; compare --watch 73C8: $0033 at the first call in every game watched; `random`).
        ld      hl, 0x0033
        ld      (seed), hl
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

; $1FFD: a random number, in HL and in A (as L). 73 games call it (Donkey Kong at $B0B5, then
; uses L), and 40 read or write its state at $73C8 themselves. **Watched at the boundary** (cvemu-dev
; compare --only 1FFD --watch 73C8): in 12 games, all 10,127 calls whose values could be shown move the word at $73C8 one bit to the
; left, with bit 15 XOR bit 8 of the old word as the new bit 0, and in all 22,512 calls where the
; registers could be shown, HL is the new word and A its low byte. The word is $0033 when the
; cartridge starts (`start`). Its flags are not matched: no game is known to test them.
random:
        ld      hl, (seed)
        ld      a, h
        rlca                            ; bit 0: bit 15 of the word, bit 1: bit 8
        xor     h                       ; bit 0: bit 15 XOR bit 8
        rra                             ; into the carry
        adc     hl, hl                  ; the word one to the left, the carry as bit 0
        ld      (seed), hl
        ld      a, l
        ret

; Reads both controllers into the cartridge's controller map, whose address is at $8008 in its
; header (in RAM in 109 of 157 cartridges). What games put there (cvemu-dev os7 --watch, after 600
; frames) shows its layout: a byte for each controller at the start ($90, $9B or $9F: bit 7 on, and
; a bit for each thing to read), then 5 bytes for controller 1 and 5 for controller 2, whose last
; byte games set to $0F, "no key", and read before anything else writes it (19 and 15 games). So
; bits 0 to 4 ask for fields 0 to 4 of the five, and field 4 is the keypad. Donkey Kong's option
; screen asks for the keypad alone ($90). The other fields are ours to place: 0 the left fire
; button, 1 the stick, 2 the spinner (no count yet), 3 the right fire button: Coleco's OS7 keeps a pair of
; bytes for each in the same order (below). A fire button reads $40 while held, the stick its 4 bits
; (bit 0 up, 1 right, 2 down, 3 left, high while held), and the keypad the key's number: 0 to 9,
; 10 for * and 11 for #, or $0F for none: what Coleco's OS7 leaves there too (cvemu-dev compare
; --only 1FEB in Beamrider, Gorf, Spy Hunter and Donkey Kong: no call differs in RAM).
poll:
        push    bc
        push    de
        push    hl
        push    ix
        push    iy
        call    controller_scan         ; both controllers into $73EE to $73F1, as $1F76
        ld      ix, (0x8008)
        push    ix
        pop     iy
        inc     iy
        inc     iy                      ; controller 1's fields
        ld      hl, 0x73EE              ; its stick's half; its keypad's is 2 after
        ld      de, 0x73D7              ; its pairs
        ld      b, 2
1:      push    bc
        ld      b, (ix+0)               ; what is asked for
        bit     7, b
        jr      z, 7f
        ld      c, 0                    ; field 0: the stick's half's button
        ld      a, (hl)
        and     0x40
        bit     0, b
        call    nz, take
        inc     c                       ; 1: the stick
        ld      a, (hl)
        and     0x0F
        bit     1, b
        call    nz, take
        inc     hl
        inc     hl
        ld      c, 3                    ; 3: the keypad's half's button
        ld      a, (hl)
        and     0x40
        bit     3, b
        call    nz, take
        inc     c                       ; 4: the keypad, its lines as they are pulled
        ld      a, (hl)
        and     0x0F
        bit     4, b
        call    nz, take
        dec     hl
        dec     hl
7:      pop     bc
        inc     ix                      ; controller 2: its byte, its fields, its halves, its pairs
        ld      a, e
        add     a, 10
        ld      e, a
        inc     iy
        inc     iy
        inc     iy
        inc     iy
        inc     iy
        inc     hl
        djnz    1b
        pop     iy
        pop     ix
        pop     hl
        pop     de
        pop     bc
        ret

; Field C of the controller whose pairs are at DE and fields at IY reads A now. A field is taken
; into the map only when it reads the same twice: its pair holds what it read last, and 1 once it
; was taken. Coleco's OS7 keeps the pairs at $73D7 on, 2 bytes for each field of controller 1 and
; then of controller 2 (watched: Beamrider presses its fire button at frame 121, and Coleco's
; leaves $40 $00 at $73D7 and the map as it was, then $40 $01 and $40 in the map at the next call;
; the stick at $73D9 and the keypad at $73DF the same). The keypad's pair has its lines as they are
; pulled, 0 for none, and the map the key's number.
take:
        push    hl
        push    de
        ld      h, a
        ld      a, c
        add     a, a
        add     a, e
        ld      e, a
        ld      a, h
        ex      de, hl                  ; HL = the pair
        cp      (hl)
        jr      nz, 2f
        inc     hl
        bit     0, (hl)
        jr      nz, 9f                  ; taken already
        ld      (hl), 1
        ld      e, a
        ld      a, c
        cp      4
        jr      nz, 1f
        ld      a, e                    ; the keypad: the key's number
        xor     0x0F
        ld      hl, keypad
        add     a, l
        ld      l, a
        jr      nc, 3f
        inc     h
3:      ld      e, (hl)
1:      push    iy
        pop     hl
        ld      a, c
        add     a, l
        ld      l, a
        jr      nc, 4f
        inc     h
4:      ld      (hl), e
        jr      9f
2:      ld      (hl), a                 ; changed: wait for the next call
        inc     hl
        ld      (hl), 0
9:      pop     de
        pop     hl
        ret

; The keypad's number for each code that the port reads (cvemu-core's controller::KEYPAD says
; where they come from): 0 to 9, 10 for *, 11 for #, and $0F for none or a code that no key gives.
keypad:
        .byte   0x0F, 8, 4, 5, 0x0F, 7, 11, 2, 0x0F, 10, 0, 9, 3, 1, 6, 0x0F

; The game option screen. Donkey Kong calls only this at its start, with nothing in its
; registers, and then reads the keypad (cvemu-dev os7); 37 games call it. It is in graphics mode
; II, which the game keeps: Donkey Kong never writes register 0, and loads its characters and
; colours in mode II's three thirds (items 0, $100 and $200 of the pattern and colour tables). A video of Donkey Kong on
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
        ld      bc, 0x0002              ; register 0: graphics mode II, which games then keep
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
        ld      a, 3                    ; patterns at $2000 and colours at $0000: Donkey Kong,
        ld      hl, 0x2000              ; which keeps them, fills $60 bytes at $0510 with $F0 to
        call    set_table               ; make its 12 characters from $A2 (its digits) white,
        ld      a, 4                    ; which is their colours there, and shows them white
        ld      hl, 0x0000              ; in the video
        call    set_table
        ld      hl, 0x0000              ; all of video memory clear
        ld      de, 0x4000
        xor     a
        call    fill_vram
        ld      de, 0x2100              ; the font's $20 to $5F as characters $20 to $5F, in
1:      ld      hl, 0x15A3              ; each third of the screen
        ld      bc, 0x0200
        push    de
        call    write_vram
        pop     de
        ld      a, d
        add     a, 0x08
        ld      d, a
        cp      0x39
        jr      c, 1b
        ld      hl, 0x0000              ; every character white on dark blue, in each third
        ld      de, 0x1800
        ld      a, 0xF4
        call    fill_vram
        ld      hl, 0x1B00              ; no sprites
        ld      de, 0x0001
        ld      a, 0xD0
        call    fill_vram
        ld      bc, 0x0700              ; register 7: the backdrop black. The blue is the
        call    write_register          ; characters' own; Donkey Kong never sets register 7,
                                        ; and its game is on black in the video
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

; The timers, in the game's tables, as Coleco's OS7 leaves them (watched with `cvemu-dev compare
; --watch` on the table: Carnival's at $716E, Frenzy's at $7037, Donkey Kong's at $7067). $1FC7
; gets the table at HL and a second table at DE, for long repeating timers. A timer is 3 bytes: its
; flags, then for one of 255 frames or fewer its frames left and its frames, and for a longer one
; its frames left as a word. Flags: bit 7 done, bit 6 repeats, bit 5 free, bit 4 the last slot of
; the table so far, bit 3 long, bits 0 to 2 a long repeating timer's word in the second table (a
; guess: no game of the lab was seen to start one). A timer's number is its place.
timer_init:
        ld      (timers), hl
        ld      (tdata), de
        ld      (hl), 0x30              ; one slot, free and the last
        ex      de, hl                  ; as Coleco's leaves them
        ret

; Starts a timer of HL frames, repeating when A is not 0: in the first free slot, or after the
; last (which is the last no more). A and B its number, HL its slot.
timer_start:
        push    de
        ld      c, a                    ; repeats?
        ex      de, hl                  ; DE = the frames
        ld      hl, (timers)
        ld      b, 0                    ; the number
1:      bit     5, (hl)
        jr      nz, 2f                  ; free
        bit     4, (hl)
        jr      nz, 3f                  ; the last: the one after it
        inc     hl
        inc     hl
        inc     hl
        inc     b
        jr      1b
3:      res     4, (hl)
        inc     hl
        inc     hl
        inc     hl
        inc     b
        ld      (hl), 0x10
2:      ld      a, (hl)
        and     0x10                    ; keep "last"
        inc     c
        dec     c
        jr      z, 5f
        or      0x40                    ; repeats
5:      ld      c, a                    ; the flags so far
        ld      a, d
        or      a
        jr      nz, 6f
        ld      (hl), c                 ; short: its frames left and its frames
        inc     hl
        ld      (hl), e
        inc     hl
        ld      (hl), e
        dec     hl
        dec     hl
        jr      8f
6:      set     3, c                    ; long: the frames left as a word
        bit     6, c
        call    nz, long_word           ; and if it repeats, its frames in the second table
        ld      (hl), c
        inc     hl
        ld      (hl), e
        inc     hl
        ld      (hl), d
        dec     hl
        dec     hl
8:      ld      a, b
        pop     de
        ret

; For a long repeating timer: the first word of the second table that no other uses, in C's low 3
; bits, with DE written there.
long_word:
        push    hl
        push    bc
        ld      c, 0
1:      ld      hl, (timers)            ; is word C in use?
2:      ld      a, (hl)
        and     0x68                    ; not free, repeats, long
        cp      0x48
        jr      nz, 3f
        ld      a, (hl)
        and     0x07
        cp      c
        jr      nz, 3f
        inc     c                       ; yes: try the next
        jr      1b
3:      bit     4, (hl)
        jr      nz, 4f
        inc     hl
        inc     hl
        inc     hl
        jr      2b
4:      ld      a, c
        ld      hl, (tdata)
        add     a, a
        add     a, l
        ld      l, a
        jr      nc, 5f
        inc     h
5:      ld      (hl), e
        inc     hl
        ld      (hl), d
        ld      a, c
        pop     bc
        or      c
        ld      c, a
        pop     hl
        ret

; The slot of timer A in HL.
timer_slot:
        push    de
        ld      e, a
        ld      d, 0
        ld      hl, (timers)
        add     hl, de
        add     hl, de
        add     hl, de
        pop     de
        ret

; Whether timer A is done: A = 1 and NZ when it is, A = 0 and Z when not, HL its slot (Donkey Kong:
; JP Z past what it does when the time is up, $8269). It is done no more; one that does not repeat
; is free (Carnival's timer of $B4 frames at $716E: $90, done, before, and $30 after).
timer_test:
        call    timer_slot
        bit     7, (hl)
        jr      z, 1f
        res     7, (hl)
        bit     6, (hl)
        call    z, slot_free
        ld      a, 1
        or      a
        ret
1:      xor     a
        ret

; Frees timer A: bit 5 set, and the rest as it was (Frenzy's long timer at $7037 goes from $18 to
; $38, and a repeating one from $40 to $60).
timer_free:
        call    timer_slot
slot_free:
        set     5, (hl)
        ret

; Counts down each timer that is not free once a frame, done or not: one that reaches 0 is done,
; and one that repeats starts again from its frames. A short one that does not repeat goes on below
; 0 (Carnival's at $7186: $80 $00, then $80 $FF, $80 $FE); a long one stays at 1 when it is done
; (Carnival's at $7189: $18 $01 $00, then $98 $01 $00).
timer_tick:
        push    af
        push    bc
        push    de
        push    hl
        ld      hl, (timers)
        ld      a, h
        or      l
        jr      z, 9f                   ; no table yet
1:      ld      a, (hl)
        bit     5, a
        jr      nz, 8f                  ; free
        push    hl
        bit     3, (hl)
        inc     hl
        ld      a, (hl)
        jr      z, 3f
        ld      e, a                    ; long
        inc     hl
        ld      d, (hl)
        dec     de
        ld      a, d
        or      e
        jr      z, 11f
        ld      (hl), d
        dec     hl
        ld      (hl), e
        jr      7f
11:     pop     hl
        set     7, (hl)
        bit     6, (hl)
        jr      z, 8f
        ld      a, (hl)                 ; a long repeating timer: its frames again
        push    hl
        and     0x07
        add     a, a
        ld      hl, (tdata)
        add     a, l
        ld      l, a
        jr      nc, 2f
        inc     h
2:      ld      e, (hl)
        inc     hl
        ld      d, (hl)
        pop     hl
        inc     hl
        ld      (hl), e
        inc     hl
        ld      (hl), d
        dec     hl
        dec     hl
        jr      8f
3:      dec     (hl)                    ; short
        jr      nz, 7f
        inc     hl
        ld      a, (hl)
        pop     hl
        set     7, (hl)
        bit     6, (hl)
        jr      z, 8f
        inc     hl
        ld      (hl), a
        dec     hl
        jr      8f
7:      pop     hl
8:      bit     4, (hl)
        jr      nz, 9f
        inc     hl
        inc     hl
        inc     hl
        jr      1b
9:      pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Silences the sound chip's four channels (TI's SN76489 data sheet: a latch byte %1cc1vvvv with
; volume $F is off).
sound_off:
        push    af
        ld      a, 0x9F
        out     (0xFF), a
        ld      a, 0xBF
        out     (0xFF), a
        ld      a, 0xDF
        out     (0xFF), a
        ld      a, 0xFF
        out     (0xFF), a
        pop     af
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
        call    table_span
        jp      write_vram

; $1FBB: reads IY items of VDP table A, from number DE on, into HL: $1FBE the other way (19 games).
get_vram:
        call    table_span
        jp      read_vram

; DE = where item DE of table A is, BC = how long IY items are; HL kept.
table_span:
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

        .include "video.s"
        .include "pascal.s"

; $1105: Blockade Runner calls it once, after $023B, at its start, with nothing in its registers;
; what it wants is not known, and a RET lets it go on.
        .org    0x1105, 0xC9                ; the end of our code's room (an error if it is past)

; $114A: both controllers into $73EE to $73F1, as $1F76. Castelo calls it with HL = $73EE and reads
; (HL) after it, twice until the two agree; Blockade Runner and Cosmic Crisis read $73EE to $73F1
; after it. controller_scan keeps HL.
        .org    0x114A, 0xC9
        jp      controller_scan

; $118B: the controllers' decoder, as $1F79. Strike It!, Cosmic Crisis and Meteoric Shower call it
; with HL = $0001 and $0101 and take L as the key (1 to 8, $0A and $0B).
        .org    0x118B, 0xC9
        jp      decoder

; $119D and $11AA: the decoder for controller H, the stick's half and the keypad's: Castelo sets H
; = 0 only, takes L as the key after $11AA, and compares A with $40, the button, after both.
        .org    0x119D, 0xC9
        ld      l, 0
        call    decoder
        ld      a, h
        ret
        .org    0x11AA, 0xC9
        ld      l, 1
        call    decoder
        ld      a, h
        ret

        .include "sound.s"

; $1F73's code, after the songs and before the font. It was at $0070 at first, and The Heist,
; which calls nothing in OS7, stopped before its title unless $0100, $0101 or $0102 was a RET
; again (probably a return into OS7 that the tracer does not show); so the low addresses stay
; RETs where no game is known to need anything.
        .org    0x1480, 0xC9
        .include "enlarge.s"
        .include "font.s"

; $18A3: an empty list of characters. Antarctic Adventure, Cabbage Patch Kids, BC's Quest for Tires
; II and The Dam Busters, after $1F7F, read a list here that ends with $FF, and put into character
; $60 on, one for each entry, the 8 bytes at $14C3 + 8 x the entry (the same code in all four:
; Antarctic Adventure's $BECD). What Coleco's list holds is not known; while this was a RET's $C9,
; they took patterns from far past our font and read on to $1FFF. Empty, the characters stay as
; $1F7F left them.
        .org    0x18A3, 0xC9
        .byte   0xFF

; $18D4: fill video memory (as $1F82: HL the address, DE how many, A the value). Aquattack,
; Castelo, Strike It! and four others clear all of it with HL = 0, DE = $4000, A = 0 first, then
; the name table, HL = $1800, DE = $0300.
        .org    0x18D4, 0xC9
        jp      fill_vram

; $18E9: graphics mode I and its tables, as $1F85. Aquattack, Sewer Sam and Blockade Runner call it
; after they clear video memory, and then copy patterns, names and colours into tables 1 to 4 with
; $1C27, which they never set up themselves.
        .org    0x18E9, 0xC9
        jp      mode_1

; $18F7: graphics mode II and its tables (helpers.s).
        .org    0x18F7, 0xC9
        jp      mode_2

; $1968 and $196B: waits ($196B: HL steps, helpers.s). $1968 is three bytes before it, and waits
; as long each time: TOMARC the Barbarian and Word Feud show their titles, turn the display on and
; call it, then go on to their games; It's Only Rock 'N' Roll calls it 19 times, each after it
; puts a picture or a message on the screen. Ours loads 1,200 steps, about 2 seconds (a guess), and
; goes on into $196B.
        .org    0x1968, 0xC9
        ld      hl, 1200
        jp      delay

; $1979: the game option screen, as $1F7C. Cosmic Crisis, Meteoric Shower and Strike It! turn the
; display off, call it, turn it on, and wait for a key from 1 to 8.
        .org    0x1979, 0xC9
        jp      options
        .include "sound-out.s"

; $1B1D: where table A is in video memory, HL, as $1FB8. Blockade Runner calls it with A = 4 and
; HL = $1000 (the colours), then A = 1 and HL = $2000 (the sprites' patterns), when a game starts.
        .org    0x1B1D, 0xC9
        jp      set_table

; $1BA3: read items of a table, as $1FBB. Aquattack and Sewer Sam call it with A = 2, the names,
; IY = $1F or $20 items and HL in their RAM, and then read that RAM.
        .org    0x1BA3, 0xC9
        jp      get_vram

; $1C27 and $1C4F: put items into a table, as $1FBE. Sewer Sam and Blockade Runner have $1C27 at RST
; $28, Aquattack $1C4F, with the same registers: A = 3, DE = $1D, HL = $158B, IY = $A0 to copy the
; font, then sprites (A = 1), names (2) and colours (4).
        .org    0x1C27, 0xC9
        jp      put_table
        .org    0x1C4F, 0xC9
        jp      put_table

; $1C82: write A sprites, as $1FC4. Blockade Runner fills its order list at $7040 (the word at its
; $8004) with 0 to 31 and calls it with A = $20 in each frame; its sprites are at $7080 ($8002).
        .org    0x1C82, 0xC9
        jp      wr_spr_nm_tbl

; $1CCA: write C to VDP register B, as $1FD9. Seven games: B = 1 with C = $82, $C2, $C3, and B = 7.
        .org    0x1CCA, 0xC9
        jp      write_register

; $1D01 and $1D3E: copy BC bytes from HL to video memory at DE, and back, as $1FDF and $1FE2.
; Strike It! reads 8 bytes of a pattern from $0180 into $7164 with $1D3E and writes them to $0480
; with $1D01; Tank Wars copies $0310 bytes to $0300; five games in all.
        .org    0x1D01, 0xC9
        jp      write_vram
        .org    0x1D3E, 0xC9
        jp      read_vram

; $1D43 and $1D47: the VDP's two ports, as bytes that games read and then use with OUT (C) and
; IN (C): Subroc ($83C2) writes L and then $40 + H to the port at $1D43, an address in video
; memory for a write, so it is the control port, $BF; and then its data to the port at $1D47,
; the data port, $BE. Buck Rogers, Star Trek, Pepper II, Spy Hunter, Subroc, Tarzan and Zaxxon
; read them, and drew nothing while these were RETs ($C9, a port of the controllers).
        .org    0x1D43, 0xC9
        .byte   0xBF
        .org    0x1D47, 0xC9
        .byte   0xBE

; $1D57: the VDP's status, as $1FDC. Sewer Sam ANDs it with $80, the frame's bit, at $A578;
; Aquattack calls it after the songs in its loop, which takes no NMI.
        .org    0x1D57, 0xC9
        jp      read_status

; $1D5A, $1D60 and $1D66: mirror, turn upside down, and turn a quarter, with the registers of
; $1F6A: A = 3, DE the first item, HL where the new ones go, BC how many. Blockade Runner makes
; two sets from its 8 items at $90, at $98 with $1D66 and at $A0 with $1D5A; Sewer Sam mirrors.
; Which is which follows the table's order, $1F6A, $1F6D and $1F70, 6 bytes apart here as 3 there
; (a guess).
        .org    0x1D5A, 0xC9
        jp      reflect_vertical
        .org    0x1D60, 0xC9
        jp      reflect_horizontal
        .org    0x1D66, 0xC9
        jp      rotate_90

; ---------------------------------------------------------------------------------------------
; The entries that games call, 3 bytes apart from $1F61 to $1FFD (cvemu-dev os7: 33 addresses,
; each called by cartridges in steps of 3). An entry that is not written yet returns at once.
; ---------------------------------------------------------------------------------------------
        .org    0x1F61, 0xC9
        jp      play_songs      ; $1F61
        jp      p_activate      ; $1F64
        jp      p_putobj        ; $1F67
        jp      reflect_vertical; $1F6A
        jp      reflect_horizontal; $1F6D
        jp      rotate_90       ; $1F70
        jp      enlarge         ; $1F73
        jp      controller_scan ; $1F76
        jp      decoder         ; $1F79
        jp      options         ; $1F7C
        jp      load_ascii      ; $1F7F
        jp      fill_vram       ; $1F82
        jp      mode_1          ; $1F85
        ret                     ; $1F88: not written yet
        nop
        nop
        jp      p_init_table    ; $1F8B
        ret                     ; $1F8E: not written yet
        nop
        nop
        jp      p_put_vram      ; $1F91
        jp      p_init_spr_order; $1F94
        ret                     ; $1F97: not written yet
        nop
        nop
        jp      p_init_timer    ; $1F9A
        jp      p_free_signal   ; $1F9D
        jp      p_request_signal; $1FA0
        jp      p_test_signal   ; $1FA3
        jp      p_write_register; $1FA6
        jp      p_write_vram    ; $1FA9
        jp      p_read_vram    ; $1FAC
        jp      p_init_writer   ; $1FAF
        jp      p_sound_init    ; $1FB2
        jp      p_play_it       ; $1FB5
        jp      set_table       ; $1FB8
        jp      get_vram        ; $1FBB
        jp      put_table       ; $1FBE
        jp      init_spr_order  ; $1FC1
        jp      wr_spr_nm_tbl   ; $1FC4
        jp      timer_init      ; $1FC7
        jp      timer_free      ; $1FCA
        jp      timer_start     ; $1FCD
        jp      timer_test      ; $1FD0
        jp      timer_tick      ; $1FD3
        jp      turn_off_sound  ; $1FD6
        jp      write_register  ; $1FD9
        jp      read_status     ; $1FDC
        jp      write_vram      ; $1FDF
        jp      read_vram       ; $1FE2
        jp      init_writer     ; $1FE5
        jp      writer          ; $1FE8
        jp      poll            ; $1FEB
        jp      sound_init      ; $1FEE
        jp      play_it         ; $1FF1
        jp      sound_man       ; $1FF4
        jp      activate        ; $1FF7
        jp      putobj          ; $1FFA
        jp      random          ; $1FFD
