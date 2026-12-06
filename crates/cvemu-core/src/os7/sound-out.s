; cvemu's own OS7: each channel's sound to the sound chip, and effects, after $1979 (included by
; os7.s; the songs themselves are in sound.s).
;
; This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0. If a copy of
; the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.

; $1F61: once a frame, each channel's sound to the chip: tone n of OS7 is the chip's tone n - 1,
; and the noise its noise; a channel that no area has is silent.
play_songs:
        push    af
        push    bc
        push    de
        push    hl
        push    ix
        ld      hl, snd_on+2            ; the tones
        ld      c, 0x80                 ; the chip's tone 0
1:      ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        call    idle_de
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
        ld      de, (snd_on)            ; the noise
        call    idle_de
        jr      nz, 4f
        ld      a, 0xFF
        out     (0xFF), a
        jr      9f
4:      push    de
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

; Z when DE is no area: snd_idle, or 0 before $1FEE.
idle_de:
        ld      a, d
        or      e
        ret     z
        ld      a, e
        cp      snd_idle & 0xFF
        ret     nz
        ld      a, d
        cp      snd_idle >> 8
        ret

; A note whose first byte has bit 2 set is an effect: the word after it is a routine of the game's.
; The area's first byte becomes song $3E with the note's channel, and its next two the routine's
; address. The routine is called with HL at the note after the effect and A the song, and the code
; 7 bytes after it, with IX the area, then and once each frame: it sets the area's frequency and
; attenuation itself. Zaxxon's song 2 is one note, $C4 $25 $C6, for the engine: Coleco's OS7 leaves
; its area $FE $25 $C6, the routine at $C625 keeps $C21B and 2 at $728B to $728D (`ld (nn), hl;
; ld (nn), a; ret`), and the one at $C62C sets the area's bytes 3, 4, 6 and 7 in the same call
; (`cvemu-dev compare --only 1FF1 --watch 70EA`, and `--watch 7288`). Turbo, Destructor and The
; Dukes of Hazzard have such routines too. How an effect ends is not known: these play until the
; game writes $FF over the area.
effect:
        and     0xC0
        or      0x3E
        ld      b, a                    ; the area's first byte while it plays
        ld      a, (ix+0)
        and     0x3F
        ld      c, a                    ; the song
        inc     hl
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl                      ; HL = the note after it
        ld      (ix+0), b
        ld      (ix+1), e
        ld      (ix+2), d
        push    ix
        ld      a, c
        call    jp_de
        pop     ix
        push    ix
        call    effect_frame
        pop     ix
        ret

; One frame of the effect in area IX: the code 7 bytes after its routine.
effect_frame:
        ld      e, (ix+1)
        ld      d, (ix+2)
        ld      hl, 7
        add     hl, de
        ex      de, hl
jp_de:  push    de
        ret
