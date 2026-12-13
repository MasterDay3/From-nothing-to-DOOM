; all_leds_on — static port B test, readable with a plain multimeter.
; Writes $FF to DDRB and $FF to ORB in a tight loop forever.
; Expected: %11111111, all PB pins high (all 8 LEDs on)
; * every VIA pin PB0-PB7 sits at a steady 0 V or 5 V
; * the VIA is selected 2 of every 15 cycles, so VIA pin 23 (/CS2) averages
;   ~4.3 V instead of 5 V: proof that the CPU really writes to the VIA
; * CPU pin 25 (A15) averages ~4.3 V: the CPU runs from ROM
; Same safety rules as safe_blink.s: NMOS opcodes only, no RAM, no IRQs.
PORTB = $6000
DDRB  = $6002

.segment "CODE"
start:  sei
        cld
loop:   lda #$FF
        sta DDRB
        lda #$FF
        sta PORTB
        jmp loop

.segment "TRAP"
        jmp start

.segment "VECTORS"
        .word start, start, start
