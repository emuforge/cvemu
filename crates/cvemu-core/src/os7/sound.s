; cvemu's own OS7: songs and sound effects, from $11AB (included by os7.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
;
; What the songs are, from Donkey Kong's (its table at $B6FF: 13 songs, each 4 bytes, the song's
; data and its area of 10 bytes in RAM, $7235 to $727A; $1FB2 is told 7 areas). Each of its 13
; songs reads to its end with these rules, which an agent's general knowledge of OS7 first gave
; (the owner's decision, 2026-12-05):
;
; All 12 of Pitfall!'s songs read to their end with them too.
;
; - Each note starts with a byte whose bits 6-7 are the channel: 0 noise, 1 to 3 the tones.
; - Bit 5 set: a rest of the low 5 bits' frames (Donkey Kong's $A6 between its notes of 6 frames,
;   $7C four times, 28 frames each, before song 13's notes).
; - Bit 4 set: the end; with bit 3 too, the song starts again (songs 1, 3 and 7, which it plays
;   under its game, end so; its effects end with $10 alone).
; - Otherwise bits 0 and 1 say what follows the frequency (10 bits, the low 8, then the
;   attenuation in the high 4 bits of the next byte and its top 2 bits in the low 2) and the
;   length in frames: bit 0 a sweep of the frequency (frames a step, a byte with the frames to
;   the first step in the high 4 bits; the step, signed), bit 1 a sweep of the attenuation (the
;   step in the high 4 bits, signed, and how many in the low 4; frames a step, as before). With a
;   sweep of the frequency, the length counts its steps. Donkey Kong's notes are 4, 6, 6 and 8
;   bytes long so, and all of its steps take one frame each. Pitfall!'s song 1 tells frames and
;   steps apart: a length of 8, a step every 5 frames, and a sweep of the attenuation of 9 steps
;   of 5 frames, which ends with the note when the length counts steps (40 frames), and has
;   hardly begun when it counts frames (8).
; - Noise is laid out as a tone, with the noise's kind in the low 3 bits where a tone has the
;   frequency's top bits (Pitfall!'s song 2: $03, $00, $66, 4, ... and $10: kind 6, attenuation 6,
;   8 bytes as a tone's with both sweeps).
;
; Which area sounds when two have the same channel: the first in the table (guess, to be heard
; against the video of Donkey Kong). The sound chip is TI's SN76489: a latch byte %1ccvdddd
; and a data byte for a tone's top 6 bits (TI's data sheet).

snd_table =     0x7020                  ; the song table (no game that plays songs uses $7020-$702A)
snd_on  =       0x7022                  ; 4 words: the area that has the noise, tone 1, 2 and 3
snd_ctrl =      0x702A                  ; the noise's kind as last written
snd_count =     0x73FC                  ; how many areas

; $1FEE: B areas, HL the song table. The areas follow each other, 10 bytes each, from song 1's.
sound_init:
        push    af
        push    bc
        push    de
        push    hl
        ld      (snd_table), hl
        ld      a, b
        ld      (snd_count), a
        inc     hl
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a
        ld      de, 10
        ld      a, b
        or      a
        jr      z, 2f
1:      ld      (hl), 0xFF              ; not playing
        add     hl, de
        djnz    1b
2:      call    snd_none
        ld      a, 0xFF
        ld      (snd_ctrl), a
        call    sound_off
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; No area has any channel.
snd_none:
        ld      hl, snd_on
        ld      b, 8
1:      ld      (hl), 0
        inc     hl
        djnz    1b
        ret

; $1FD6: silences the chip and stops every song.
turn_off_sound:
        push    af
        push    bc
        push    de
        push    ix
        ld      a, (snd_count)
        or      a
        jr      z, 2f
        ld      b, a
        call    first_area
        ld      de, 10
1:      ld      (ix+0), 0xFF
        add     ix, de
        djnz    1b
        push    hl
        call    snd_none
        pop     hl
2:      call    sound_off
        pop     ix
        pop     de
        pop     bc
        pop     af
        ret

; IX = the first area.
first_area:
        push    hl
        ld      hl, (snd_table)
        inc     hl
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a
        push    hl
        pop     ix
        pop     hl
        ret

; HL = song C's entry in the table.
song_entry:
        ld      a, c
        dec     a
        ld      l, a
        ld      h, 0
        add     hl, hl
        add     hl, hl
        push    de
        ld      de, (snd_table)
        add     hl, de
        pop     de
        ret

; $1FF1: starts song B in its area, unless it is playing there already (guess).
play_it:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        ld      a, (snd_count)
        or      a
        jr      z, 9f
        ld      a, b
        and     0x3F
        jr      z, 9f
        ld      c, a
        call    song_entry
        ld      e, (hl)
        inc     hl
        ld      d, (hl)                 ; DE = the song
        inc     hl
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a
        push    hl
        pop     ix                      ; IX = its area
        ld      a, (ix+0)
        and     0x3F
        cp      c
        jr      z, 9f
        ld      a, (de)
        and     0xC0
        or      c
        ld      (ix+0), a
        ld      (ix+1), e
        ld      (ix+2), d
        call    next_note
9:      pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Area IX takes its next note. Area: 0 the song (low 6 bits) and channel (high 2), $FF none;
; 1-2 where the next note is; 3 the frequency's low 8 bits, or the noise's kind; 4 the
; attenuation (high 4) and the frequency's top 2 bits; 5 the frames or steps left; 6 a sweep of
; the frequency's frames (0 none); 7 its step; 8 a sweep of the attenuation (step, count: none
; when the count is 0); 9 its frames.
next_note:
        ld      l, (ix+1)
        ld      h, (ix+2)
        ld      e, 4                    ; at most so many times again from the start
1:      ld      a, (hl)
        bit     5, a
        jr      nz, 6f
        bit     4, a
        jr      nz, 7f
        ld      b, a                    ; the note's first byte
        and     0xC0
        ld      c, a
        ld      a, (ix+0)
        and     0x3F
        or      c
        ld      (ix+0), a
        inc     hl
        xor     a
        ld      (ix+6), a
        ld      (ix+8), a
        ld      a, (hl)                 ; noise is as a tone, with its kind for the top bits
        ld      (ix+3), a
        inc     hl
        ld      a, (hl)
        ld      (ix+4), a
        inc     hl
        ld      a, (hl)
        ld      (ix+5), a
        inc     hl
        bit     0, b
        jr      z, 2f
        ld      a, (hl)
        ld      (ix+6), a
        inc     hl
        ld      a, (hl)
        ld      (ix+7), a
        inc     hl
2:      bit     1, b
        jr      z, 3f
        ld      a, (hl)
        ld      (ix+8), a
        inc     hl
        ld      a, (hl)
        ld      (ix+9), a
        inc     hl
3:      ld      (ix+1), l
        ld      (ix+2), h
        ret
6:      and     0x1F                    ; a rest
        ld      (ix+5), a
        ld      a, (ix+4)
        or      0xF0
        ld      (ix+4), a
        xor     a
        ld      (ix+6), a
        ld      (ix+8), a
        inc     hl
        jr      3b
7:      bit     3, a                    ; the end
        jr      z, 8f
        dec     e
        jr      z, 8f
        push    bc
        ld      a, (ix+0)
        and     0x3F
        ld      c, a
        call    song_entry
        pop     bc
        ld      a, (hl)
        inc     hl
        ld      h, (hl)
        ld      l, a
        jp      1b
8:      ld      (ix+0), 0xFF
        ret

; $1FF4: once a frame, each area that plays goes on: its sweeps, and its next note when the
; last is over. Then each channel goes to the first area that has it.
sound_man:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        ld      a, (snd_count)
        or      a
        jr      z, 9f
        ld      b, a
        call    first_area
1:      ld      a, (ix+0)
        inc     a
        jr      z, 2f
        push    bc
        call    area_frame
        pop     bc
2:      ld      de, 10
        add     ix, de
        djnz    1b
        call    snd_none
        ld      a, (snd_count)
        ld      b, a
        call    first_area
3:      ld      a, (ix+0)
        cp      0xFF
        jr      z, 4f
        rlca
        rlca
        and     0x03
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, snd_on
        add     hl, de
        ld      a, (hl)
        inc     hl
        or      (hl)
        jr      nz, 4f                  ; an earlier area has it
        push    ix
        pop     de
        ld      (hl), d
        dec     hl
        ld      (hl), e
4:      ld      de, 10
        add     ix, de
        djnz    3b
9:      pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; One frame of area IX.
area_frame:
        ld      a, (ix+8)               ; a sweep of the attenuation
        and     0x0F
        jr      z, 3f
        ld      a, (ix+9)
        ld      c, a
        and     0xF0
        cp      0x20
        jr      c, 1f
        ld      a, c                    ; not yet
        sub     0x10
        ld      (ix+9), a
        jr      3f
1:      ld      a, c                    ; a step, and again after its frames
        and     0x0F
        ld      e, a
        rlca
        rlca
        rlca
        rlca
        or      e
        ld      (ix+9), a
        ld      a, (ix+8)
        sra     a
        sra     a
        sra     a
        sra     a
        ld      e, a                    ; the step, signed
        ld      a, (ix+4)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        add     a, e
        bit     7, a
        jr      z, 2f
        xor     a                       ; not below 0
2:      cp      16
        jr      c, 21f
        ld      a, 15                   ; nor above 15
21:     rlca
        rlca
        rlca
        rlca
        ld      e, a
        ld      a, (ix+4)
        and     0x0F
        or      e
        ld      (ix+4), a
        dec     (ix+8)
3:      ld      a, (ix+6)               ; a sweep of the frequency
        or      a
        jr      z, 5f
        ld      c, a
        and     0xF0
        cp      0x20
        jr      c, 4f
        ld      a, c
        sub     0x10
        ld      (ix+6), a
        ret
4:      ld      a, c
        and     0x0F
        ld      e, a
        rlca
        rlca
        rlca
        rlca
        or      e
        ld      (ix+6), a
        ld      a, (ix+7)
        ld      e, a
        rla
        sbc     a, a
        ld      d, a                    ; DE = the step, signed
        ld      a, (ix+4)
        and     0x03
        ld      h, a
        ld      l, (ix+3)
        add     hl, de
        ld      (ix+3), l
        ld      a, h
        and     0x03
        ld      h, a
        ld      a, (ix+4)
        and     0xF0
        or      h
        ld      (ix+4), a
5:      dec     (ix+5)
        ret     nz
        jp      next_note

; $1F61: once a frame, each channel's sound to the chip: tone n of OS7 is the chip's tone n - 1,
; and the noise its noise; a channel that no area has is silent.
play_songs:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        ld      a, (snd_count)
        or      a
        jr      z, 9f
        ld      hl, snd_on+2            ; the tones
        ld      c, 0x80                 ; the chip's tone 0
1:      ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      a, d
        or      e
        jr      nz, 2f
        ld      a, c
        or      0x1F                    ; silent
        out     (0xFF), a
        jr      3f
2:      push    de
        pop     ix
        ld      a, (ix+3)
        and     0x0F
        or      c
        out     (0xFF), a               ; the low 4 bits
        ld      a, (ix+4)
        and     0x03
        ld      b, a
        ld      a, (ix+3)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        ld      e, a
        ld      a, b
        rlca
        rlca
        rlca
        rlca
        or      e
        out     (0xFF), a               ; the top 6
        ld      a, (ix+4)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        or      c
        or      0x10
        out     (0xFF), a               ; the attenuation
3:      ld      a, c
        add     a, 0x20
        ld      c, a
        cp      0xE0
        jr      nz, 1b
        ld      hl, (snd_on)            ; the noise
        ld      a, h
        or      l
        jr      nz, 4f
        ld      a, 0xFF
        out     (0xFF), a
        jr      9f
4:      push    hl
        pop     ix
        ld      a, (ix+4)
        and     0x07
        ld      hl, snd_ctrl
        cp      (hl)
        jr      z, 5f
        ld      (hl), a                 ; writing the kind starts the noise again: only when it changes
        or      0xE0
        out     (0xFF), a
5:      ld      a, (ix+4)
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        or      0xF0
        out     (0xFF), a
9:      pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret
