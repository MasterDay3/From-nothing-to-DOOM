; Біжучий вогник ~1 Гц на світлодіодах (VIA port B, без використання RAM)
PORTB = $6000
DDRB  = $6002

.segment "CODE"
reset:
    ldx #$FF
    txs
    lda #$FF
    sta DDRB        ; PB0-PB7 = виходи
start:
    lda #$01
loop:
    sta PORTB
    ldx #$00        ; 256 ітерацій зовнішнього циклу
@outer:
    ldy #$00        ; 256 ітерацій внутрішнього циклу
@inner:
    nop
    nop
    nop
    nop
    nop
    dey
    bne @inner      ; 15 тактів * 256 ≈ 3840 тактів
    dex
    bne @outer      ; ~984 577 тактів ≈ 0.985 с при 1 MHz
    asl a
    bne loop
    bra start

nmi:
irq:
    rti

.segment "VECTORS"
    .word nmi, reset, irq
