// 1 MHz clock for the 65C02 board from an Arduino Uno (5 V logic, no level shifter).
//
// Wiring:
//   Uno pin 9  --[100 ohm, optional]-->  CPU pin 37 (PHI2 in; the board routes it to VIA pin 25 and 74HC00 pin 9)
//   Uno GND    ------------------------>  board GND (CPU pin 21)
// Power the Uno from USB. Nothing else may drive CPU pin 37 (no X1 oscillator, no other wire).
//
// Timer1 toggles OC1A (pin 9) in hardware: f = 16 MHz / (2 * prescaler * (OCR1A + 1)).
//   OCR1A = 7,    prescaler 1    -> 1 MHz   (normal operation)
//   OCR1A = 79,   prescaler 1    -> 100 kHz
//   OCR1A = 7812, prescaler 1024 -> 1 Hz    (single-stepping, readable with a multimeter or an LED)
// Check: a multimeter on pin 9 reads ~2.5 V DC at 1 MHz.

void setup() {
  pinMode(9, OUTPUT);
  TCCR1A = _BV(COM1A0);              // toggle OC1A (pin 9) on compare match
  TCCR1B = _BV(WGM12) | _BV(CS10);   // CTC mode, prescaler 1
  OCR1A  = 7;                        // 1 MHz
}

void loop() {}
