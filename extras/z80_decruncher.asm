;
; decruncher.asm
;
; Z80 decompressor for TSCrunch 1.4 standalone streams.
;
; Ported from the NMOS 6502 decrunch_small.asm.
;
; Copyright Antonio Savona 2022.
; Z80 port 2026.
;
; Usage:
;
;   Non-inplace (default):
;     LD IX, compressed_data    ; source address
;     LD DE, destination        ; destination address
;     CALL tsdecrunch
;
;   Inplace (define INPLACE before including this file):
;     LD IX, compressed_data    ; source address (includes embedded destination)
;     CALL tsdecrunch
;
; Trashes: AF, BC, DE, HL, IX
;

; DEFINE INPLACE

tsdecrunch:
        push    ix
        pop     hl                      ; keep the stream in HL between tokens
    IFDEF INPLACE
        ld      e, (hl)
        inc     hl
        ld      d, (hl)
        inc     hl
        ld      a, (hl)
        inc     hl
        push    af                      ; restore the remainder at the end
    ENDIF
        ld      b, 0

; B is zero on entry and after every LDIR.
entry2:
        ld      a, (hl)
        inc     hl
        or      a
        jp      m, rleorlz
        cp      $20
        jr      nc, lz2
literal:
        ld      c, a                    ; 1..31 or 128 bytes
        ldir
        jr      entry2

lz2:
        jr      z, done
        sub     127                     ; signed displacement, -94..-1
        ld      c, a
        dec     b                       ; sign extend
        push    hl
        ld      h, d
        ld      l, e
        add     hl, bc
        ldi
        ldi
        inc     b                       ; C was >= $a2, so B is still $ff
        pop     hl
        jr      entry2

done:
        dec     hl
        push    hl
        pop     ix                      ; leave IX on the terminator
    IFDEF INPLACE
        pop     af
        ld      (de), a
    ENDIF
        ret

rleorlz:
        cp      $80
        jr      z, literal
        and     $7f
        srl     a                       ; carry selects RLE, Z selects zeros
        jr      nc, ts_delz
        jr      z, zero_run
        ld      c, a
        ld      a, (hl)
        inc     hl
        jr      run
zero_run:
        ld      c, 255                  ; first store plus 255 copies
run:
        ld      (de), a
        push    hl
        ld      h, d
        ld      l, e
        inc     de
        ldir                            ; replicate the first byte
        pop     hl
        jr      entry2

ts_delz:
        srl     a                       ; carry selects short offset
        ld      c, (hl)
        inc     hl
        jr      nc, long_lz
        push    hl
        ld      h, d
        ld      l, e
        or      a                       ; clear carry before subtracting
        sbc     hl, bc
        jr      lz_copy

long_lz:
        ld      b, (hl)
        inc     hl
        rl      b                       ; high bit is the missing length bit
        rla
        scf
        rr      b                       ; restore offset with sign bit set
        push    hl
        ld      h, d
        ld      l, e
        add     hl, bc
        ld      b, 0
lz_copy:
        inc     a
        ld      c, a
        ldir
        pop     hl
        jr      entry2
