; Драйвер ST7920 для плати 65C02 PC (8-бітний паралельний режим, 1 MHz)
; PB0-PB7 = дані, PA5 = RS, PA6 = R/W, PA7 = E

PORTB = $6000
PORTA = $6001
DDRB  = $6002
DDRA  = $6003

LCD_E  = %10000000
LCD_RW = %01000000
LCD_RS = %00100000

.segment "CODE"

; Налаштувати порти: PA5-PA7 виходи, PA0-PA4 входи (кнопки), PB виходи
via_init:
    lda #%11100000
    sta DDRA
    lda #$FF
    sta DDRB
    rts

; Ініціалізація в текстовому режимі (1 MHz)
lcd_init:
    ldx #50
@ms:
    ldy #200
@us:
    dey
    bne @us             ; 200 x 5 тактів = 1 мс при 1 MHz
    dex
    bne @ms

    lda #$30            ; 8 біт, базовий набір команд
    jsr send_cmd_pipe
    lda #$30
    jsr send_cmd_pipe
    lda #$0C            ; дисплей увімкнено, курсор вимкнено
    jsr send_cmd_pipe
    lda #$01            ; очистити
    jsr send_cmd_pipe
    lda #$06            ; інкремент адреси
    jmp send_cmd_pipe
