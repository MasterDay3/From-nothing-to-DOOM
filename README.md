<h1 align="center">Second-year Computer Science students, Applied Sciences Faculty, Ukrainian Catholic University (UCU)</h1>

<table>
  <tr>
    <td align="center" width="25%">
      <a href="https://github.com/MasterDay3"><img src="https://github.com/MasterDay3.png" width="200"></a>
      <h3>@MasterDay3</h3>
       <td align="center" width="25%">
      <a href="https://github.com/MasterDay3"><img src="https://github.com/MasterDay3.png" width="200"></a>
      <h3>Mykola Zabulskyi</h3>
      <a href="https://github.com/MasterDay3">@MasterDay3</a>
    </td></a>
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

## Прошивка ROM (`AT28C256`) та запуск на реальній платі (`XGecu Pro T48`)

### 1. Підготовка та ПЗ для програматора
- **Програматор:** XGecu Pro T48 (`TL866-3G`)
- **ROM:** `AT28C256-15PU` (DIP-28, 32 KB, 150 нс)
- **Офіційне ПЗ (Xgpro для Windows) та інструкції:** [xgecu.com/en](http://www.xgecu.com/en/)
- **Порада щодо живлення:** підключайте T48 напряму в USB-порт материнської плати (без пасивних USB-хабів і довгих подовжувачів), щоб уникнути помилок *Over-Current* під час запису паралельної EEPROM.

### 2. Як прошити `AT28C256` у Xgpro
1. **Вибір мікросхеми:** у Xgpro натисніть **Select IC** → знайдіть **`AT28C256`** (Atmel / Microchip) → оберіть **`AT28C256 @DIP28`**.
2. **Встановлення в ZIF-40 сокет (без перехідника):**
   - Підніміть важіль ZIF-панельки.
   - Вставте мікросхему **вирівняною по нижньому краю** ZIF-40 (ближче до важеля фіксатора), **ключем (виїмкою) вгору**.
   - Опустіть важіль і звіртеся з кнопкою **View Adapter / Pinout** у Xgpro.
3. **Завантаження прошивки:** натисніть **Load** → оберіть потрібний `.bin` із папки `flash_ready/` (формат **Binary**, `Load Address: 00000`, розмір файлу має бути рівно **32 768 байт**).
4. **Опції та запис:**
   - Залиште увімкненими **Pin Detect** і **Verify**.
   - **Не вмикайте** захист після запису (*Protect after programming* / *SDP*), щоб чіп можна було вільно перезаписувати.
   - Натисніть **Program** (`PROG.`) і дочекайтесь `Programming and Verification OK`.

### 3. Порядок «0-го прогону» (поетапна перевірка плати)
Усі готові 32 KB файли зібрані в папці `flash_ready/`:

| Крок | Файл | RESET-вектор | Що перевіряє |
| :--- | :--- | :--- | :--- |
| 0 | *(без мікросхем)* | — | Подайте 5 В на роз'єм живлення і перевірте мультиметром 5 В / GND на панельках, 1 МГц на `CLOCK` та перехід `RESET` при натисканні `SW1`. |
| 1 | `flash_ready/01_blink.bin` | `$8000` | **CPU + ROM + 74HC00 + VIA** (без RAM і LCD): блимає/перебирає `PB0–PB7` (світлодіоди `D1..D8`). |
| 2 | `flash_ready/02_lcd_demo.bin` | `$80B3` | **RAM (стек + ZP) + LCD (текст) + 5 кнопок**: виводить `HELLO 65C02 PC!` та показує стан `M U D L R` (`#` при натисканні). |
| 3 | `flash_ready/04_gfx_demo.bin` | `$80B3` | **Графічний режим ST7920 (128×64)**: заповнює екран смугастим візерунком. |
| 4 | `flash_ready/05_doom_v2.bin` | `$A2AE` | **MINI-DOOM v6 (1 МГц, standalone)** — основна прошивка для запуску DOOM на платі. |
| 5 | `flash_ready/06_launcher_menu.bin` | `$80B3` | **Лаунчер-меню** з іграми Guess / Snake / старий DOOM (опційно). |

### 4. Підключення ROM у плату та запуск DOOM
1. **Знеструмте плату** перед встановленням або вийманням `AT28C256`.
2. **Вставте ROM у панельку `U3` (`28C256`)**, сумістивши виїмку (ключ) на мікросхемі з ключем на платі.
3. **Перевірте джампери та налаштування:**
   - **`J2` (`CLOCK_SEL`)**: перемичка має подавати 1 МГц від генератора `X1` (`OUT`) на `CLOCK`.
   - **`JP1` (`LED_EN`)**: замкніть джампер для увімкнення підсвітки дисплея `ST7920`.
   - **`RV2` (`10K`)**: потенціометр контрасту `ST7920` (якщо екран порожній або повністю чорний — підкрутіть `RV2`).
4. **Запуск:** подайте стабілізовані **5 В DC**; за потреби натисніть **`SW1` (`RESET`)**.
5. **Керування в DOOM (`05_doom_v2.bin`):**
   - `UP` / `DOWN` (`SW3`/`SW4`) — вперед / назад (у меню — вибір складності).
   - `LEFT` / `RIGHT` (`SW5`/`SW6`) — поворот.
   - `MIDDLE` (`SW2`) — дія / постріл / відкрити двері / `EXIT`.
   - Комбінації: `MIDDLE + LEFT/RIGHT` — стрейф, `MIDDLE + DOWN` — карта рівня (Automap), `MIDDLE + UP` — зміна зброї.
