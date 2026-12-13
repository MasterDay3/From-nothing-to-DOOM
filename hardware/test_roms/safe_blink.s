; safe_blink — the most defensive LED test for the board.
; * plain NMOS 6502 opcodes only (no BRA/STZ/PHX...), runs on any 6502/65C02
; * no RAM, no stack (no JSR/RTS/PHA), interrupts never enabled
; * port A (buttons, LCD control) untouched; only port B (LEDs) is used
; * all free ROM is NOP and ends in JMP start (see test_rom.cfg)
; * NMI, RESET and IRQ vectors all point to start
; Expected: 3 flashes of all 8 LEDs (~0.33 s on/off at 1 MHz),
;           then a single running light, ~0.33 s per step, forever.
PORTB = $6000
DDRB  = $6002

.macro DELAY            ; ~0.33 s at 1 MHz, clobbers X and Y, keeps A
    .local outer, inner
    ldx #0
outer:
    ldy #0
inner:
    dey
    bne inner
    dex
    bne outer
.endmacro

.segment "CODE"
start:
    sei
    cld
    ldx #$FF
    txs
    lda #$FF
    sta DDRB            ; PB0-PB7 = outputs

    .repeat 3           ; 3 flashes of all LEDs
    lda #$FF
    sta DDRB
    sta PORTB
    DELAY
    lda #$00
    sta PORTB
    DELAY
    .endrepeat

loop:
    lda #$01
step:
    ldx #$FF
    stx DDRB            ; re-assert outputs on every step
    sta PORTB
    DELAY
    asl a
    bne step
    jmp loop

.segment "TRAP"
    jmp start           ; end of the NOP slide

.segment "VECTORS"
    .word start, start, start
