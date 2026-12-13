# Hardware bring-up status

*State as of 2026-12-13.*

## Summary

- The PCB, the ROM, and the board wiring are checked and working.
- The board is blocked on **the CPU**. A NOP test showed that the W65C02 chips we have (all marked `W65C02S8P-14`, likely one fake or defective batch) do not work.
- **Next step:** a genuine **W65C02S6TPG-14** from an authorized distributor (Mouser, DigiKey).

## The board

- Parts:
  - CPU: W65C02;
  - ROM: AT28C256;
  - RAM: 62256;
  - VIA: W65C22;
  - glue logic: 74HC00;
  - reset: NE555;
  - inputs and outputs: 8 LEDs on PB0–PB7, 5 buttons on PA0–PA4;
  - display: ST7920 128×64 LCD.
- Memory map:
  - RAM `$0000–$3FFF`;
  - VIA `$6000` (ORB `$6000`, DDRB `$6002`);
  - ROM `$8000–$FFFF`.
- Power is a regulated 5 V lab supply into the barrel jack (centre +). There is no regulator and no reverse-polarity protection on the board.
- The fabricated board ("Rev 1.0") does not fully match the files in `schematic/`. For example, the LCD footprint and the LED resistors differ. When in doubt, check against the real board.

## Verified

| What | How | Result |
|---|---|---|
| 5 V and GND on every socket | multimeter, empty sockets | ✅ ~5.0 V |
| Current draw | lab supply | ✅ ~0.09 A with all chips and the LCD backlight |
| Reset (NE555 + button) | CPU pin 40 / VIA pin 34 | ✅ 5 V idle, 0 V while pressed |
| CPU ↔ ROM address lines A0–A14 | continuity | ✅ all OK |
| CPU ↔ ROM data lines D0–D7 | continuity | ✅ all OK |
| 74HC00 power | pin 14 / pin 7 | ✅ 5 V / 0 V |
| ROM control | /OE (22), /WE (27), VCC (28) | ✅ 0 V, 5 V, 5 V. Pins 27 and 28 are both VCC by design, so a bridge between them is harmless |
| VIA power and reset | pins 20 / 1 / 34 | ✅ 5 V / 0 V / 5 V |
| Clock distribution | CPU 37 ↔ VIA 25 ↔ 74HC00 pin 9 | ✅ one net; feeding CPU 37 clocks everything |
| Address decoding | against the schematic | ✅ matches the memory map above |
| ROM programming | XGecu T48 + Xgpro, `AT28C256` | ✅ Program + Verify OK. Write protection (SDP) must stay off, see the README |
| LCD module | 12864B-V2.3 (ST7920) | ✅ switched from serial to parallel mode (jumper S opened, P bridged, PSB = VCC). Backlight bridges 19→2 and 20→1. ⏳ Not yet tested with a working CPU |
| CPUs | NOP test | ❌ the `W65C02S8P-14` chips we have are defective |

## Modifications on our board

| # | Modification | Why | What to do with a good CPU |
|---|---|---|---|
| 1 | Clock: Arduino Uno pin 9 → CPU pin 37, plus a GND wire | `J2 CLOCK_SEL` pads are torn and the X1 position is empty | Keep it, or fit a new 1 MHz oscillator and repair the J2 path. Sketch: `hardware/clock/uno_clock_1mhz/` |
| 2 | Wire from the CPU's leg 8 (VDD) to +5 V | Socket contact 8 did not touch the chip leg: 5 V under the socket, 1–2 V on the leg | Keep, or replace the socket |
| 3 | Wire CPU pin 2 (RDY) → pin 8 (+5 V) | The CPU inputs leaked to GND (2.1–2.4 V through the 3.3 kΩ pull-ups) | Remove; R1 alone should give ≥ 3.5 V. A direct wire is risky because the `WAI` instruction drives RDY low |
| 4 | R2 (IRQ pull-up) shorted with a wire | same as #3 | **Must** be removed before the launcher or DOOM, because the VIA drives IRQ. Use R2 alone, or 330–470 Ω if the input still sags |
| 5 | R3 (NMI pull-up) shorted with a wire | same as #3 | Remove; R3 alone should give ≥ 4.6 V on pin 6 |
| 6 | `JP1 LED_EN` bridged with solder (the jumper cap had no contact) | LED tests | Open it when the LCD is connected |

## Known issues and notes

- **SOB (CPU pin 38) is floating.** The datasheet says unused inputs must be tied to VDD, so add a 10 kΩ resistor to +5 V.
- **Datasheet input levels.** PHI2, RESB, IRQB, and NMIB need **≥ 4.6 V** for a logic 1 at VDD = 5 V; RDY and BE need ≥ 3.5 V.
  - A 3.3 V clock (ESP32) is out of spec.
  - An ESP32 + S8050 transistor shifter did not produce a usable clock at 1 MHz. Use the Uno (5 V) instead.
- **The old VIA and RAM may be damaged.** The VIA was once plugged into the CPU socket. Retest them with a good CPU.
- **An LCD on the bus can fake an LED test.** When the LCD is connected, its data-line pull-ups light the LEDs even when no program runs. Test the LEDs with the LCD unplugged.
- **Measure on the chip legs from the top.** The bottom view is mirrored, and a socket can look fine underneath while not touching the leg (see modification #2).
- **Quick "is the CPU running from ROM?" check.**
  - With the `00a`/`00b`/`00c` test ROMs, CPU pin 25 (A15) averages ≥ 4.3 V on a multimeter when code runs from ROM.
  - About 0.5 V means the CPU is not executing the ROM.

## Bring-up order with a new CPU

1. Use the clock from the Uno. Insert only the CPU, the ROM, the 74HC00, and the NE555; leave the VIA and RAM out. Flash `flash_ready/00a_all_leds_on.bin`, press RESET, and check that CPU pin 25 is ≥ 4.3 V.
2. Remove bodges #3–#5 one at a time. Check that pins 2, 4, and 6 stay high on the resistors alone.
3. Insert the VIA, with `00a_all_leds_on.bin` still in the ROM, and press RESET.
   - All 8 LEDs should light.
   - VIA pin 23 should be ~4.3 V.
4. Flash `00c_safe_blink.bin`: 3 flashes, then a running light.
5. Continue with the steps in the README: `01_blink` → `02_lcd_demo` (needs RAM and the LCD; open JP1) → `04_gfx_demo` → `05_doom_v2`.

The test ROM sources are in `hardware/test_roms/`. Run `./hardware/test_roms/build.sh` to rebuild them into `flash_ready/`.
