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
; What each routine leaves in RAM is what Coleco's OS7 leaves, watched at its boundary with
; `cvemu-dev compare` (docs/hw/os7.md, "What Coleco's OS7 is seen to leave"): the state at $7020 to
; $702A, the areas, which area each channel sounds, sweeps, rests and the ends of notes and songs,
; and effects (sound-out.s). The sound chip is TI's SN76489: a latch byte %1ccvdddd
; and a data byte for a tone's top 6 bits (TI's data sheet).

snd_table =     0x7020                  ; the song table (no game that plays songs uses $7020-$702A)
snd_on  =       0x7022                  ; 4 words: the area that has the noise, tone 1, 2 and 3
snd_ctrl =      0x702A                  ; the noise's kind as last written
snd_idle =      0x024C                  ; a channel that no area has (as Coleco's leaves it)

; $1FEE: B areas, HL the song table. The areas follow each other, 10 bytes each, from song 1's,
; and a 0 after the last ends them (guess: Coleco's keeps no count of them where it can be seen).
sound_init:
        push    af
        push    bc
        push    de
        push    hl
        ld      (snd_table), hl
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
2:      ld      (hl), 0                 ; the end
        call    snd_none
        ld      a, 0xFF
        ld      (snd_ctrl), a
        call    sound_off
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; No area has any channel: each channel's word is snd_idle.
snd_none:
        ld      hl, snd_on
        ld      b, 4
1:      ld      (hl), snd_idle & 0xFF
        inc     hl
        ld      (hl), snd_idle >> 8
        inc     hl
        djnz    1b
        ret

; Z when no song table was given.
no_table:
        push    hl
        ld      hl, (snd_table)
        ld      a, h
        or      l
        pop     hl
        ret

; $1FD6: silences the chip and stops every song.
turn_off_sound:
        push    af
        push    bc
        push    de
        push    ix
        call    no_table
        jr      z, 2f
        call    first_area
        ld      de, 10
1:      ld      a, (ix+0)
        or      a
        jr      z, 3f
        ld      (ix+0), 0xFF
        add     ix, de
        jr      1b
3:      push    hl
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
        call    no_table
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
        call    claim
        call    channels
9:      pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Area IX takes its channel from whichever area had it: the song started last is heard (BurgerTime
; starts song 16 on the noise while song 15 has it, $7022 goes to song 16's area, and back to song
; 15's when 16 ends).
claim:
        ld      a, (ix+0)
        cp      0xFF
        ret     z
        rlca
        rlca
        and     0x03
        add     a, a
        ld      e, a
        ld      d, 0
        ld      hl, snd_on
        add     hl, de
        push    ix
        pop     de
        ld      (hl), e
        inc     hl
        ld      (hl), d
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
        bit     2, a
        jp      nz, effect
        ld      b, a                    ; the note's first byte
        and     0xC0
        ld      c, a
        ld      a, (ix+0)
        and     0x3F
        or      c
        ld      (ix+0), a
        inc     hl
        xor     a                       ; no sweeps: a step of 0 and a count of 0, and the
        ld      (ix+7), a               ; sweep's frames as they were (Zaxxon's song 15 keeps
        ld      (ix+8), a               ; $11 at byte 6 from song 14's)
        ld      a, b                    ; noise with a sweep of the attenuation only: no byte
        and     0xC3                    ; where a tone has its frequency, and the first byte
        cp      0x02                    ; stays at byte 3
        jr      nz, 12f
        ld      (ix+3), b
        jr      11f
12:     ld      a, (hl)                 ; noise is as a tone, with its kind for the top bits
        ld      (ix+3), a
        inc     hl
11:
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
        ld      (ix+4), 0xF0
        xor     a
        ld      (ix+7), a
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
        call    no_table
        jr      z, 9f
        call    first_area
1:      ld      a, (ix+0)
        or      a
        jr      z, 3f
        cp      0xFF
        jr      z, 2f
        and     0x3F
        cp      0x3E
        jr      nz, 11f
        push    ix                      ; an effect: the game's routine does its frame
        call    effect_frame
        pop     ix
        jr      2f
11:     call    area_frame
2:      ld      de, 10
        add     ix, de
        jr      1b
3:      call    channels
9:      pop     ix
        pop     hl
        pop     de
        pop     bc
        pop     af
        ret

; Each channel keeps its area while that has it, or goes to the first that has it (guess), or to
; none. $1FF1 does this as soon as it starts a song too: when BurgerTime starts song 15 on the noise
; in the area where song 9 had tone 3, tone 3's word goes to none in the same call.
channels:
        ld      hl, snd_on
        ld      c, 0
5:      ld      e, (hl)
        inc     hl
        ld      d, (hl)
        dec     hl
        call    idle_de
        jr      z, 6f
        ld      a, (de)
        cp      0xFF
        jr      z, 6f
        and     0xC0
        cp      c
        jr      z, 8f
6:      call    first_area
7:      ld      a, (ix+0)
        or      a
        jr      z, 71f
        cp      0xFF
        jr      z, 72f
        and     0xC0
        cp      c
        jr      z, 73f
72:     ld      de, 10
        add     ix, de
        jr      7b
71:     ld      de, snd_idle
        jr      74f
73:     push    ix
        pop     de
74:     ld      (hl), e
        inc     hl
        ld      (hl), d
        dec     hl
8:      inc     hl
        inc     hl
        ld      a, c
        add     a, 0x40
        ld      c, a
        jr      nz, 5b
        ret

; One frame of area IX: the sweep of the attenuation, then the length, and on a note's last frame
; (or step) the next note.
area_frame:
        call    sweep_att
        ld      a, (ix+7)               ; a sweep of the frequency: the length counts its steps
        or      a
        jr      nz, 4f
        ld      a, (ix+5)               ; else frames
        dec     a
        jp      z, next_note            ; the count stays 1
        ld      (ix+5), a
        ret
4:      ld      a, (ix+6)
        ld      c, a
        and     0xF0
        cp      0x20
        jr      c, 5f
        ld      a, c                    ; not yet
        sub     0x10
        ld      (ix+6), a
        ret
5:      ld      a, (ix+5)
        dec     a
        jp      z, next_note
        ld      (ix+5), a
        ld      a, c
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
        ret

; A sweep of the attenuation, if area IX has one: byte 8 the step (high 4 bits, signed) and a
; count (low 4), byte 9 frames a step (high 4) and frames left until the next (low 4). Each step
; takes one from the count, and the step that leaves it 0 ends the sweep without a change: Donkey
; Kong's notes with a count of 1 left on their last frame keep their attenuation, and leave the
; count 0 and the frames left at their start (song 4 at frame 1128, song 6 at 1021 in
; `cvemu-dev compare --only 1FF4 --watch 7263`). It runs on a note's last frame too.
sweep_att:
        ld      a, (ix+8)
        and     0x0F
        ret     z
        ld      a, (ix+9)
        dec     a
        ld      c, a
        and     0x0F
        jr      z, 1f
        ld      (ix+9), c               ; not yet
        ret
1:      ld      a, c                    ; a step, and again after its frames
        rrca
        rrca
        rrca
        rrca
        and     0x0F
        or      c
        ld      (ix+9), a
        dec     (ix+8)
        ld      a, (ix+8)
        and     0x0F
        ret     z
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
        jr      c, 3f
        ld      a, 15                   ; nor above 15
3:      rlca
        rlca
        rlca
        rlca
        ld      e, a
        ld      a, (ix+4)
        and     0x0F
        or      e
        ld      (ix+4), a
        ret
