<h1 align="center">Second-year Computer Science students, Applied Sciences Faculty, Ukrainian Catholic University (UCU)</h1>

<table>
  <tr>
    <td align="center" width="25%">
      <a href="https://github.com/MasterDay3"><img src="https://github.com/MasterDay3.png" width="200"></a>
      <h3>Mykola Zabulskyi</h3>
      <a href="https://github.com/MasterDay3">@MasterDay3</a>
    </td>
    <td align="center" width="25%">
      <a href="https://github.com/chasyuk"><img src="https://github.com/chasyuk.png" width="200"></a>
      <h3>Oleksandr Vlasiuk</h3>
      <a href="https://github.com/chasyuk">@chasyuk</a>
    </td>
    <td align="center" width="25%">
      <a href="https://github.com/2surfff"><img src="https://github.com/2surfff.png" width="200"></a>
      <h3>Anton Vertyporokh</h3>
      <a href="https://github.com/2surfff">@2surfff</a>
    </td>
    <td align="center" width="25%">
      <a href="https://github.com/Maksym-Kyba"><img src="https://github.com/Maksym-Kyba.png" width="200"></a>
      <h3>Maksym Kyba</h3>
      <a href="https://github.com/Maksym-Kyba">@Maksym-Kyba</a>
    </td>
  </tr>
</table>

## Board schematic

![65C02 computer schematic](schematic/schematic.png)

KiCad project: [`schematic/`](schematic/) ([`6502_pc.kicad_sch`](schematic/6502_pc.kicad_sch), [`6502_pc.kicad_pcb`](schematic/6502_pc.kicad_pcb)). Without KiCad installed, you can view the schematic in the browser by dragging the `.kicad_sch` file onto [kicanvas.org](https://kicanvas.org).

| Part | Chip | Address / role |
| :--- | :--- | :--- |
| CPU | W65C02 | 1 MHz clock (`X1` via `J2 CLOCK_SEL`, or external on `CLOCK`) |
| ROM | AT28C256 (32 KB) | `$8000–$FFFF` |
| RAM | 62256 (16 KB usable) | `$0000–$3FFF` |
| VIA | W65C22 | `$6000–$7FFF`: PB0–PB7 = LCD data + 8 LEDs, PA5–PA7 = LCD RS / R/W / E, PA0–PA4 = 5 buttons |
| Address decoding | 74HC00 | ROM `/CE = NOT A15`, RAM `/CS = NAND(CLK, NOT A15)`, VIA `/CS2 = NAND(NOT A15, A14)`, `CS1 = A13` |
| Reset | NE555 + button `SW1` | power-on / manual reset |
| Display | ST7920 128×64 LCD | 8-bit parallel mode (`PSB = VCC`) |

> The fabricated board does not match these files exactly. See [`hardware/STATUS.md`](hardware/STATUS.md).

## Photos

<table>
  <tr>
    <td align="center" width="33%"><img src="images/board_in_case.jpg" width="260"><br>The board in its 3D-printed case with the ST7920 display</td>
    <td align="center" width="33%"><img src="images/board_leds.jpg" width="260"><br>Bring-up on the bench: the assembled board, LEDs on PB0–PB7, LCD on a ribbon cable</td>
    <td align="center" width="33%"><img src="images/case_parts.jpg" width="320"><br>3D-printed case parts: display bezel, display box, base</td>
  </tr>
</table>

## Build & Run (C Emulator)

```sh
# Build emulator
cmake -S emulator_c -B emulator_c/build
cmake --build emulator_c/build -j

# Build launcher ROM
./launcher/build.sh

# Or build a standalone program (e.g. DOOM)
ca65 --cpu 65C02 emulator/doom.s -o doom.o
ld65 -C emulator_c/rom.cfg doom.o -o rom.bin

# Run
./emulator_c/build/sim rom.bin
```

---

## Flashing the ROM (`AT28C256`) and running on the real board (`XGecu Pro T48`)

> **Hardware status:** see [`hardware/STATUS.md`](hardware/STATUS.md) for what has been built, measured, and verified, the modifications on our board, and the open issues.

### 1. Programmer and software
- **Programmer:** XGecu Pro T48 (`TL866-3G`)
- **ROM:** `AT28C256-15PU` (DIP-28, 32 KB, 150 ns)
- **Official software (Xgpro for Windows) and docs:** [xgecu.com/en](http://www.xgecu.com/en/)
- **Power tip:** plug the T48 directly into a USB port on the motherboard (no passive hubs or long extension cables). This avoids *Over-Current* errors while writing the parallel EEPROM.

### 2. Flashing the `AT28C256` in Xgpro
1. **Select the chip:** in Xgpro click **Select IC**, search for **`AT28C256`** (Atmel / Microchip), and choose **`AT28C256 @DIP28`**.
2. **Insert it into the ZIF-40 socket (no adapter):**
   - Lift the ZIF lever.
   - Seat the chip **flush with the bottom edge** of the ZIF-40 (closest to the lever), **notch facing up**.
   - Close the lever and compare with **View Adapter / Pinout** in Xgpro.
3. **Load the firmware:** click **Load**, then pick a `.bin` from `flash_ready/`. Use format **Binary** and `Load Address: 00000`. The file must be exactly **32,768 bytes**.
   - Each test ROM below lists its expected **Checksum**. Compare it with the one Xgpro shows.
4. **Options and programming:**
   - Keep **Pin Detect** and **Verify** enabled.
   - **Do not** enable protection after programming (*Protect after programming* / *SDP*), so the chip can be rewritten.
   - Click **Program** (`PROG.`) and wait for `Programming and Verification OK`.
   - If Verify suddenly fails on a chip that used to program fine, the chip is probably write-protected. Run **Erase**, then **Blank Check**, then program again.
   - **Never put a chip that failed Verify into the board.**

### 3. "Zero run" order (step-by-step board check)
All ready-to-flash 32 KB images are in `flash_ready/`. The `00x` test ROMs are built from `hardware/test_roms/`; rebuild them with `./hardware/test_roms/build.sh`.

| Step | File | RESET vector | What it checks |
| :--- | :--- | :--- | :--- |
| 0 | *(no chips)* | — | Apply 5 V to the power jack. With a multimeter, check 5 V / GND on the sockets, the clock on CPU pin 37 (~2.5 V average on a multimeter, 1 MHz on a scope), and that `RESET` goes low while `SW1` is pressed. |
| 0a | `flash_ready/00a_all_leds_on.bin` | `$8000` | **CPU + ROM (+ VIA)**: all 8 LEDs on, steady. Multimeter-friendly: CPU pin 25 (A15) ≈ 4.3 V proves the CPU runs from ROM (works without the VIA). With the VIA in, VIA pin 23 ≈ 4.3 V and PB0–PB7 = 5 V. Checksum `F3A6`. |
| 0b | `flash_ready/00b_pattern_55.bin` | `$8000` | Same, but outputs `%01010101` (LEDs 1, 3, 5, 7 on). A wrong pattern points to a bad CPU↔VIA data line. Checksum `F2FC`. |
| 0c | `flash_ready/00c_safe_blink.bin` | `$8000` | **CPU + ROM + 74HC00 + VIA**, no RAM: 3 flashes of all LEDs, then a running light (~0.33 s per step). NMOS-only opcodes, no RAM or stack, all vectors point to the start. Checksum `C661`. |
| 1 | `flash_ready/01_blink.bin` | `$8000` | **CPU + ROM + 74HC00 + VIA** (no RAM, no LCD): blinks / walks `PB0–PB7` (LEDs `D1..D8`). |
| 2 | `flash_ready/02_lcd_demo.bin` | `$80B3` | **RAM (stack + ZP) + LCD (text) + 5 buttons**: shows `HELLO 65C02 PC!` and the button state `M U D L R` (`#` when pressed). |
| 3 | `flash_ready/04_gfx_demo.bin` | `$80B3` | **ST7920 graphics mode (128×64)**: fills the screen with a striped pattern. |
| 4 | `flash_ready/05_doom_v2.bin` | `$A2AE` | **MINI-DOOM v6 (1 MHz, standalone)**: the main firmware for running DOOM on the board. |
| 5 | `flash_ready/06_launcher_menu.bin` | `$80B3` | **Launcher menu** with Guess / Snake / old DOOM (optional). |

> Test the LEDs **with the LCD unplugged**. The LCD's data-line pull-ups can light the LEDs even when no program is running.

### 4. Installing the ROM and running DOOM
1. **Power the board off** before inserting or removing the `AT28C256`.
2. **Insert the ROM into socket `U3` (`28C256`)**, matching the chip's notch with the key on the board.
3. **Check the jumpers and settings:**
   - **Clock:**
     - **`J2` (`CLOCK_SEL`)** must route 1 MHz from the oscillator `X1` (`OUT`) to `CLOCK`.
     - Without a working `X1`/`J2`, feed an external 1 MHz clock into CPU pin 37. An Arduino Uno works (sketch: `hardware/clock/uno_clock_1mhz/`).
     - The W65C02 needs a 5 V clock (logic 1 ≥ 4.6 V), so a 3.3 V board such as an ESP32 is out of spec.
   - **`JP1` (`LED_EN`)** connects the 8 LEDs on `PB0–PB7` to GND.
     - Close it for the LED tests.
     - **Open it when the LCD is connected.** The LEDs share the LCD data lines and load them.
     - It does **not** control the LCD backlight.
   - **`RV2` (`10K`)**: `ST7920` contrast potentiometer. If the screen is blank or fully dark, adjust `RV2`.
4. **Start:** apply regulated **5 V DC** and press **`SW1` (`RESET`)** after power-on.
5. **DOOM controls (`05_doom_v2.bin`):**
   - `UP` / `DOWN` (`SW3`/`SW4`): forward / back (in the menu: difficulty).
   - `LEFT` / `RIGHT` (`SW5`/`SW6`): turn.
   - `MIDDLE` (`SW2`): use / fire / open doors / `EXIT`.
   - Combos: `MIDDLE + LEFT/RIGHT` strafe, `MIDDLE + DOWN` level map (Automap), `MIDDLE + UP` switch weapon.
