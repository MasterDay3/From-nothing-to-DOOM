"""Генерує doom_data.inc для doom_v6 (Standalone 32KB, 1MHz):
- 64x32 Freedoom-derived campaign via wad2grid.py, or --original-campaign;
- 8 симетричних спрайтів 32x32 (Pinky, Death, Medkit, Ammo, Zombie, Imp, Armor, Fireball);
- 7 портретів Doomguy (3 стани HP, прямий біль, біль ліворуч/праворуч, усмішка підбору/секрету);
- Розширений шрифт 4x5 (0..39) + таблиця затримок screen melt.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from wad2grid import (
    DEFAULT_WAD, W, H,
    T_EMPTY, T_STONE, T_BRICK, T_TECH, T_HELL, T_SECRET, T_DOOR, T_EXIT,
    convert_wad_levels,
)

RAYS = 64
CENTER = RAYS // 2
VIEW_H = 56
HORIZON = VIEW_H // 2
PROJ = 64
NDIST = 256
SPR_NDIST = 181           # |dx|,|dy| < 8 -> bb_cd <= 180
TEX = 16
SPR = 32
MOVE = 32
FAR_TEX = 64
FAR_TEX_DOOR = 80
MAP_BASE = 0x3400         # 64x32 карта ($3400..$3BFF, 2KB)
SEEN_BASE = 0x0600        # 64x32 бітова маска бачених клітинок (256B)

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def byte_rows(name, values, per_line=16):
    out = [f"{name}:"]
    for i in range(0, len(values), per_line):
        out.append("    .byte " + ", ".join(f"${v & 0xFF:02X}" for v in values[i:i + per_line]))
    return out


def bits(row, on="#"):
    return int("".join("1" if c in on else "0" for c in row), 2)


def fixed(v):
    v = max(0, min(0xFFFF, round(v * 256)))
    return v & 0xFF, v >> 8


def compute_wide_sprite(art, width_bytes):
    w = width_bytes * 8
    pic, shape = [], []
    for y, row in enumerate(art):
        assert len(row) == w, (y, len(row))
        p = 0
        for x, c in enumerate(row):
            on = c == "#" or (c == "+" and (x + y) % 2 == 0)
            p = (p << 1) | int(on)
        pic.append(p)
        shape.append(bits(row, "#+X"))
    full = (1 << w) - 1
    mask = []
    for i, r in enumerate(shape):
        m = r | (r << 1) | (r >> 1)
        if i > 0:
            m |= shape[i - 1]
        if i + 1 < len(shape):
            m |= shape[i + 1]
        mask.append(m & full)
    pic_bytes, inv_mask_bytes = [], []
    shifts = [8 * (width_bytes - 1 - i) for i in range(width_bytes)]
    for p, m in zip(pic, mask):
        pic_bytes += [(p >> s) & 0xFF for s in shifts]
        inv_mask_bytes += [((~m) >> s) & 0xFF for s in shifts]
    return pic_bytes, inv_mask_bytes


def wide_sprite_split(name, art, width_bytes):
    pic_bytes, inv_mask_bytes = compute_wide_sprite(art, width_bytes)
    const_lines.append(f"{name}_ROWS = {len(art)}")
    add_ro_bytes(f"{name}_pic", pic_bytes, width_bytes)
    add_ro_bytes(f"{name}_imask", inv_mask_bytes, width_bytes)


const_lines = ["; Згенеровано gen_doom_data.py (doom_v13) — не редагувати вручну", ""]
pnc_items = []
blob_items = []
code_lines = []


def add_ro_bytes(name, values, per_line=16):
    if len(values) <= 256:
        pnc_items.append((name, len(values), byte_rows(name, values, per_line)))
    else:
        blob_items.append((name, len(values), byte_rows(name, values, per_line)))


def add_ro_byte_exprs(name, exprs):
    item_lines = [f"{name}:"] + [f"    .byte {e}" for e in exprs]
    if len(exprs) <= 256:
        pnc_items.append((name, len(exprs), item_lines))
    else:
        blob_items.append((name, len(exprs), item_lines))


# Знаковий одиничний cos (масштаб 127) для 2D billboard-проєкції та руху (usin[a] = ucos[(a-64)&255]!)
ucos_v = [max(-127, min(127, round(127 * math.cos(2 * math.pi * a / 256)))) for a in range(256)]
add_ro_bytes("ucos", [v & 0xFF for v in ucos_v])

# Згорнуті 0..64 таблиці dd_lo, dd_hi, acos (4-кратна симетрія: ~790B економії ROM, 0B RAM!)
dd_lo, dd_hi, acos = [], [], []
for a in range(65):
    c = abs(math.cos(2 * math.pi * a / 256))
    d = 0x7FFF if c < 1e-6 else min(0x7FFF, round(256 / c))
    dd_lo.append(d & 0xFF)
    dd_hi.append(d >> 8)
    acos.append(min(255, round(256 * c)))
add_ro_bytes("dd_lo", dd_lo)
add_ro_bytes("dd_hi", dd_hi)
add_ro_bytes("acos", acos)

# Таблиця 16-бітного оберненого числа inv_cd[i] = round(256 * 32 / max(i,1)) для sx = 32 + (cx * inv_cd) >> 8
# Забезпечує точний екранний X для 90-градусного FOV (32 промені на 45 град -> tan(45)=1 -> sx_off = 32 * cx / cz)
inv_lo, inv_hi = [], []
for i in range(NDIST):
    val = min(0x7FFF, round(256 * 32 / max(i, 1)))
    inv_lo.append(val & 0xFF)
    inv_hi.append(val >> 8)
assert all(v == 0 for v in inv_hi[33:])

add_ro_bytes("fish", [min(255, round(256 * math.cos(2 * math.pi * (c - RAYS // 2) / 256)))
                      for c in range(RAYS)])

# Проєкція стін і спрайтів (FAR_TEX = 60 -> двері й вихід чітко текстуровані до 3.75 клітинки!)
top, bot, vs_lo, v0_lo, v0_hi, light = [], [], [], [], [], []
stop, sbot, svs_lo, svs_hi, sv0_lo, sv0_hi, spr_hw = [], [], [], [], [], [], []
pktop, pkv0_lo, pkv0_hi = [], [], []
for i in range(NDIST):
    dist = max(i, 1) / 16
    h = PROJ / dist
    ut = HORIZON - h / 2
    ub = HORIZON + h / 2
    t = max(0, round(ut))
    b = min(VIEW_H, round(ub))
    top.append(t)
    bot.append(b)
    vstep = TEX / h
    if vstep >= 1.0:
        vslo = 255
        span_tex = (b - t) * (vslo / 256.0)
        v0_f = max(0.0, (TEX - span_tex) * 0.5)
        lo, hi = fixed(v0_f)
    else:
        vslo, _ = fixed(vstep)
        lo, hi = fixed((t - ut) * vstep)
    hi = min(15, hi)
    if i < FAR_TEX_DOOR and b > t:
        while (hi * 256 + lo) + (b - t) * vslo >= 16 * 256 and vslo > 0:
            vslo -= 1
        assert (hi * 256 + lo) + (b - t) * vslo < 16 * 256, (i, hi, lo, vslo, b - t)
    vs_lo.append(vslo)
    v0_lo.append(lo)
    v0_hi.append(hi)
    # Strong near/far falloff, with a separate shadow-side curve.
    raw_l = max(3, min(14, round(16 - dist * 2.1)))
    light.append(raw_l)

    dh = h * 0.88
    st = ub - dh
    s = max(1, round(st))
    stop.append(s)
    sbot.append(b)
    sstep = SPR / dh
    slo, shi = fixed(sstep)
    lo, hi = fixed(max(0, s - st) * sstep)
    hi = min(31, hi)
    # Прямий старт для предметів на підлозі (пропускає порожні верхні 17 рядків спрайта!)
    pk_ut = st + 17.0 / sstep
    pk_t = max(s, min(b, round(pk_ut)))
    pktop.append(pk_t)
    plo, phi = fixed(max(17.0, (pk_t - st) * sstep))
    phi = min(31, phi)
    # Універсальна гарантія для SPR_SCALER (будь-який vsH >= 0): Y завжди < 32 на останньому рядку!
    step = shi * 256 + slo
    if b > s:
        while (hi * 256 + lo) + (b - 1 - s) * step >= 32 * 256 and step > 0:
            step -= 1
    if i < 128 and b > pk_t:
        while (phi * 256 + plo) + (b - 1 - pk_t) * step >= 32 * 256 and step > 0:
            step -= 1
    slo, shi = step & 0xFF, step >> 8
    assert shi < 64
    if i >= 4 and b > s:
        assert (hi * 256 + lo) + (b - 1 - s) * step < 32 * 256
    if 4 <= i < 128 and b > pk_t:
        assert (phi * 256 + plo) + (b - 1 - pk_t) * step < 32 * 256
    svs_lo.append(slo)
    svs_hi.append(shi)
    sv0_lo.append(lo)
    sv0_hi.append(hi)
    pkv0_lo.append(plo)
    pkv0_hi.append(phi)
    # Напівширина 2D billboard-спрайта у променях (при dist=1 -> півширина 16 променів = 32px)
    spr_hw.append(max(1, min(31, round(16.0 / dist))))

assert all(top[i] + bot[i] == VIEW_H for i in range(NDIST))
light_ns = [max(2, v - 5) for v in light]

for name, vals in (("top_lut", top), ("bot_lut", bot), ("light_lut", light), ("light_lut_ns", light_ns),
                   ("vstep_lo", vs_lo[:FAR_TEX_DOOR]), ("v0_lo", v0_lo[:FAR_TEX_DOOR]),
                   ("v0_hi", v0_hi[:FAR_TEX_DOOR]), ("inv_cd_lo", inv_lo[:SPR_NDIST]),
                   ("inv_cd_hi", inv_hi[:33]), ("spr_top_lut", stop[:SPR_NDIST]),
                   ("svstep_lo", svs_lo[:SPR_NDIST]), ("svstep_hi", svs_hi[:SPR_NDIST]),
                   ("sv0_lo", sv0_lo[:SPR_NDIST]), ("sv0_hi", sv0_hi[:SPR_NDIST]),
                   ("pk_top_lut", pktop[:128]), ("pk_v0_lo", pkv0_lo[:128]), ("pk_v0_hi", pkv0_hi[:128]),
                   ("spr_hw_lut", spr_hw[:SPR_NDIST])):
    add_ro_bytes(name, vals)

# 8.8 fixed-point LUT for constant-time billboard U stepping: step(hw) = floor(16*256 / hw)
u_step_lo, u_step_hi = [0], [0]
for hw in range(1, 32):
    step = (16 * 256) // hw
    assert (step // 2) + (2 * hw - 1) * step < 32 * 256, hw
    u_step_lo.append(step & 0xFF)
    u_step_hi.append(step >> 8)
add_ro_bytes("u_step_lo", u_step_lo)
add_ro_bytes("u_step_hi", u_step_hi)

# Єдина таблиця дизерингу 64-променевого режиму (індекс Y = level*4 + (col&3), 0..67)
# A compact horizontal cluster gives texture edges a less scattered field.
WALL_DITHER = [[0, 6, 8, 14], [4, 2, 12, 10], [9, 15, 1, 7], [13, 11, 5, 3]]
for ry in range(4):
    vals = []
    for lev in range(17):
        for col_mod4 in range(4):
            par = col_mod4 & 1
            x0 = par * 2
            two_bits = (int(WALL_DITHER[ry][x0] < lev) << 1) | int(WALL_DITHER[ry][x0 + 1] < lev)
            vals.append(two_bits << (6 - 2 * col_mod4))
    add_ro_bytes(f"dith_y{ry}", vals, 16)

# Єдина таблиця дизерингу 32-променевого режиму (індекс Y = level*2 + (0/1), 0..33)
for ry in range(4):
    vals = []
    for lev in range(17):
        nibble = sum(int(WALL_DITHER[ry][x] < lev) << (3 - x) for x in range(4))
        vals.append(nibble << 4)
        vals.append(nibble)
    add_ro_bytes(f"dith32_y{ry}", vals, 16)


def bg_level(y):
    if y < 35:
        return 0
    if y < 42:
        return 1
    if y < 48:
        return 2
    if y < 53:
        return 3
    return 4


bg_vals = [sum(int(BAYER[y & 3][x & 3] < bg_level(y)) << (7 - x) for x in range(8))
           for y in range(VIEW_H)]
add_ro_bytes("bgbyte", bg_vals)
add_ro_bytes("fb_spd_lut", [0, 120, 60, 40, 30, 24, 20, 17, 15])
add_ro_bytes("asl4_lut", [i << 4 for i in range(16)])

add_ro_bytes("expand", [v << (6 - 2 * k) for k in range(4) for v in range(4)])
add_ro_bytes("left_px_inv", [(~(0x80 >> (2 * k))) & 0xFF for k in range(4)])
add_ro_bytes("left_px32_inv", [0x7F, 0xF7])
add_ro_bytes("left_px_pos", [0x80 >> (2 * k) for k in range(4)])
add_ro_bytes("left_px32_pos", [0x80, 0x08])
add_ro_bytes("col64_mask", [0xC0 >> (2 * k) for k in range(4)])
add_ro_bytes("jamb64_inv", [(~(0xC0 >> (2 * k))) & 0xFF for k in range(4)])
add_ro_bytes("col32_mask", [0xF0, 0x0F])
add_ro_bytes("col32_inv", [0x0F, 0xF0])
add_ro_bytes("jamb32_inv", [0x3F, 0xF3])

add_ro_bytes("map_row_lo", [(MAP_BASE + r * 64) & 0xFF for r in range(32)])
add_ro_bytes("map_row_hi", [(MAP_BASE + r * 64) >> 8 for r in range(32)])
add_ro_bytes("seen_row_lo", [(SEEN_BASE + r * 8) & 0xFF for r in range(32)])

# Текстури 16x16 у перекритому суперрядку (через tex_col_lo/hi)
TEXTURES = [
    [  # Cast concrete
        "................",
        "##++++++++++++##",
        "##+##########+##",
        "##+##########+##",
        "##+####+#####+##",
        "##+####+#####+##",
        "##+##########+##",
        "##++++++++++++##",
        "##...........+##",
        "##+##########+##",
        "##+##########+##",
        "##+########+#+##",
        "##+########+#+##",
        "##+##########+##",
        "##++++++++++++##",
        "................",
    ],
    [  # Ribbed steel
        "................",
        ".##############.",
        ".#++++++++++++#.",
        ".#+##########+#.",
        ".#+##########+#.",
        ".#+##########+#.",
        ".#+##########+#.",
        ".#++++++++++++#.",
        ".#............#.",
        ".#++++++++++++#.",
        ".#+##++++++##+#.",
        ".#+##++++++##+#.",
        ".#++++++++++++#.",
        ".#............#.",
        ".##############.",
        "................",
    ],
    [  # Power terminals
        "................",
        "################",
        "#+............+#",
        "#+.++++++++++.+#",
        "#+.##..##..##.+#",
        "#+.##..##..##.+#",
        "#+.##..##..##.+#",
        "#+.++++++++++.+#",
        "#+............+#",
        "#+.######.....+#",
        "#+.######.##..+#",
        "#+.++++++.##..+#",
        "#+........##..+#",
        "#+............+#",
        "################",
        "................",
    ],
    [  # Corrupted wall
        "+++++++..+++++++",
        "+#####+..+#####+",
        "+#####.++.+####+",
        "+####.++++.####+",
        "+####.+##+.####+",
        "+###.++..++.###+",
        "+##.++....++.##+",
        "+#.++..##..++.#+",
        "+.++...##...++.+",
        ".++..+.##.+..++.",
        "++..++.##.++..++",
        "+..++......++..+",
        "..++..####..++..",
        ".++...####...++.",
        "++...++++++...++",
        "++++++....++++++",
    ],
    [  # Split shutter and central lock
        "................",
        "................",
        "..#####..#####..",
        "..#####..#####..",
        "..#...#..#...#..",
        "..#####..#####..",
        "..#####..#####..",
        "..###......###..",
        "..###..##..###..",
        "..###..##..###..",
        "..###......###..",
        "..#####..#####..",
        "..#####..#####..",
        "..#...#..#...#..",
        "..#####..#####..",
        "................",
    ],
    [  # Extraction marking
        "################",
        "#..............#",
        "#.###.#.#.#.####",
        "#.#...#.#.#..#.#",
        "#.##...#..#..#.#",
        "#.#...#.#.#..#.#",
        "#.###.#.#.#..#.#",
        "#..............#",
        "#++++++++++++++#",
        "#+...##..##...+#",
        "#+..##..##....+#",
        "#+...##..##...+#",
        "#+....##..##..+#",
        "#+............+#",
        "#++++++++++++++#",
        "################",
    ],
]

def pack_superstring(cols):
    uniq = list(dict.fromkeys(bytes(c) for c in cols))
    uniq.sort(key=len, reverse=True)
    pool = bytearray(uniq[0])
    rem = uniq[1:]
    while rem:
        best_ov, best_i, best_side = -1, 0, 0
        for i, c in enumerate(rem):
            w = len(c)
            if c in pool:
                best_ov, best_i, best_side = w, i, 2
                break
            for ov in range(w - 1, 0, -1):
                if pool.endswith(c[:ov]):
                    if ov > best_ov:
                        best_ov, best_i, best_side = ov, i, 0
                    break
                if pool.startswith(c[w - ov:]):
                    if ov > best_ov:
                        best_ov, best_i, best_side = ov, i, 1
                    break
        c = rem.pop(best_i)
        if best_side == 2:
            continue
        elif best_ov <= 0:
            pool.extend(c)
        elif best_side == 0:
            pool.extend(c[best_ov:])
        else:
            pool = bytearray(c[:len(c) - best_ov]) + pool
    assert all(bytes(c) in pool for c in cols)
    return bytes(pool)


WALL_TONE = {"#": 0, ".": 4, "+": 8}
raw_tex_cols = [bytes(WALL_TONE[t[v][u]] for v in range(TEX))
                for t in TEXTURES for u in range(TEX)]
tex_pool = pack_superstring(raw_tex_cols)
add_ro_bytes("tex_cols", tex_pool)
tex_offsets = [tex_pool.index(c) for c in raw_tex_cols]
add_ro_byte_exprs("tex_col_lo", [f"<(tex_cols + {ofs})" for ofs in tex_offsets])
add_ro_byte_exprs("tex_col_hi", [f">(tex_cols + {ofs})" for ofs in tex_offsets])

# ==============================================================================
# 4 симетричні спрайти 32x32 (по 16 унікальних стовпчиків = 512B кожен, всього 2 KB!)
# ==============================================================================
def sym(half_rows):
    assert len(half_rows) == SPR
    res = []
    for y, r in enumerate(half_rows):
        assert len(r) == SPR // 2, (y, len(r))
        res.append(r + r[::-1])
    return res


def add_dark_halo(core, radius=2):
    assert len(core) == SPR and all(len(r) == SPR for r in core)
    out = [list(r) for r in core]
    for y in range(SPR):
        for x in range(SPR):
            if core[y][x] == ".":
                found = False
                for dy in range(-radius, radius + 1):
                    for dx in range(-radius, radius + 1):
                        if abs(dx) + abs(dy) <= radius + 1:
                            ny, nx = y + dy, x + dx
                            if 0 <= ny < SPR and 0 <= nx < SPR and core[ny][nx] != ".":
                                found = True
                                break
                    if found:
                        break
                if found:
                    out[y][x] = "X"
    res = ["".join(r) for r in out]
    for y, r in enumerate(res):
        assert len(r) == SPR and r == r[::-1], (y, r)
    return res


DEMON_CORE = sym([
    "................",
    "................",
    "....###.........",
    "....####........",
    ".....####.......",
    "......##########",
    "......##########",
    ".......##XXX####",
    ".......##XXX####",
    ".......##XXX####",
    "........########",
    "........###X#X#X",
    "........###XXXXX",
    ".....######X#X#X",
    "....############",
    "...####.########",
    "..####..########",
    "..###...###XX###",
    "..###...########",
    "..###...###XX###",
    "..###...########",
    "..##....########",
    "........#######.",
    "........######..",
    "........######..",
    "........#####...",
    "........#####...",
    "........#####...",
    ".......######...",
    ".......######...",
    "................",
    "................",
])

DEMON_OUTLINED = add_dark_halo(DEMON_CORE, 2)

DEMON_DEATH = [
    "................................",
    "................................",
    "........#..............#........",
    "......#..#....#..#....#..#......",
    ".........##..#.##.#..##.........",
    ".......#..############..#.......",
    ".........###XXXXXXXX###.........",
    "......#.###X##XXXX##X###.#......",
    "........##XXXX####XXXX##........",
    ".....#...###XXXXXXXX###...#.....",
    "..........############..........",
    ".......##..####XX####..##.......",
    ".....##...###XXXXXX###...##.....",
    "....#....###XX####XX###....#....",
    "........###XXX####XXX###........",
    "......####XXXX#..#XXXX####......",
    ".....###XXXXX......XXXXX###.....",
    "....###XXXX..........XXXX###....",
    ".....##XXX....####....XXX##.....",
    ".......##...########...##.......",
    "..........###XXXXXX###..........",
    "........###XXXXXXXXXX###........",
    ".......###XXXX####XXXX###.......",
    "......###XXXXX#..#XXXXX###......",
    ".....####XXXXXX..XXXXXX####.....",
    "....#####XXXXXXXXXXXXXX#####....",
    "...######XXXXXXXXXXXXXX######...",
    "..#######XXXXXXXXXXXXXX#######..",
    "..############################..",
    "................................",
    "................................",
    "................................",
]

MEDKIT = ["................................"] * 17 + [
    "........################........",
    ".......#XXXXXXXXXXXXXXXX#.......",
    ".......#X##############X#.......",
    ".......#X#####XXXX#####X#.......",
    ".......#X#####XXXX#####X#.......",
    ".......#X##XXXXXXXXXX##X#.......",
    ".......#X##XXXXXXXXXX##X#.......",
    ".......#X##XXXXXXXXXX##X#.......",
    ".......#X#####XXXX#####X#.......",
    ".......#X#####XXXX#####X#.......",
    ".......#X##############X#.......",
    ".......#XXXXXXXXXXXXXXXX#.......",
    "........################........",
    "................................",
    "................................",
]

# Cartridges in an open supply tray, mirrored by the billboard scaler.
AMMO_BOX = ["." * 32] * 18 + [
    "................................",
    ".......#....##....##....#.......",
    "......###...##....##...###......",
    "......###..####..####..###......",
    "......#X#..#XX#..#XX#..#X#......",
    "......#X#..#XX#..#XX#..#X#......",
    "......#X#..#XX#..#XX#..#X#......",
    "....########################....",
    "....#XXXXXXXXXXXXXXXXXXXXXX#....",
    "....#X####################X#....",
    "....#X#XXXXXXXXXXXXXXXXXX#X#....",
    "....########################....",
    "................................",
    "................................",
]

ZOMBIE = add_dark_halo(sym([
    "................",
    "................",
    "............####",
    "...........#####",
    "..........######",
    "..........##XXXX",
    "..........##XXXX",
    "..........######",
    "...........###XX",
    "...........#####",
    "........########",
    ".......#########",
    "......####X#####",
    "......###XX#####",
    ".....###########",
    ".....####XXXXXXX",
    ".....###########",
    "......####XX####",
    ".......###XX####",
    "........#XX#####",
    "..........######",
    "..........#####.",
    "..........#####.",
    "..........#####.",
    "..........####..",
    "..........####..",
    "..........####..",
    "..........####..",
    ".........#####..",
    ".........#####..",
    "................",
    "................",
]), 2)

IMP = add_dark_halo(sym([
    "................",
    "........##......",
    ".......####.....",
    ".......####..###",
    "........########",
    ".........#######",
    ".........##XX###",
    ".........#XXX###",
    "..........#####X",
    "..........##XXXX",
    ".........#######",
    "......##########",
    "......####X#####",
    ".....####XX#####",
    "....####..###XXX",
    "....###...###XXX",
    "...###....######",
    "..###.....###XXX",
    "..###......#####",
    "..##.......#####",
    "..#.......#####.",
    "..........#####.",
    ".........######.",
    ".........#####..",
    "........#####...",
    "........#####...",
    "........####....",
    ".......#####....",
    ".......#####....",
    "......######....",
    "................",
    "................",
]), 2)

ARMOR = ["." * 32] * 17 + [
    ".....####..............####.....",
    "....######............######....",
    "....#X#####...####...#####X#....",
    "...##XX##################XX##...",
    "...##XXXX##X########X##XXXX##...",
    "...###XXXXXX########XXXXXX###...",
    "....###XXXX#XXX##XXX#XXXX###....",
    "....#######XXXX##XXXX#######....",
    ".....##X##XXXX####XXXX##X##.....",
    ".....##XX######XX######XX##.....",
    "......##XX##XXXXXXXX##XX##......",
    ".......##XXXXXXXXXXXXXX##.......",
    "........################........",
    "................................",
    "................................",
]

FIREBALL = add_dark_halo(sym([
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    ".............###",
    "...........#####",
    ".........#######",
    "........####XX##",
    "........###X####",
    ".......###X#####",
    ".......##X######",
    "......###X######",
    "......##########",
    "......##########",
    "......###X######",
    ".......##X######",
    ".......###X#####",
    "........###X####",
    "........####XX##",
    ".........#######",
    "...........#####",
    ".............###",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
]), 2)

CORPSE = ["................................"] * 17 + [
    "................................",
    "................................",
    "................................",
    "................................",
    ".........XXXXX....XXXXX.........",
    "......XXX#####XXXX#####XXX......",
    "....XX###XX###XXXX###XX###XX....",
    "...X##XXXX####XXXX####XXXX##X...",
    "..X###XX####XX####XX####XX###X..",
    "..X####XXXX##########XXXX####X..",
    "..X##########################X..",
    "...XXXXXXXXXXXXXXXXXXXXXXXXXX...",
    ".....XXXXXXXXXXXXXXXXXXXXXX.....",
    "................................",
    "................................",
]

uniq_spr_cols = []
spr_col_map = {}
spr_col_id = []
for sidx, spr_art in enumerate((DEMON_OUTLINED, DEMON_DEATH, MEDKIT, AMMO_BOX, ZOMBIE, IMP, ARMOR, FIREBALL, CORPSE)):
    assert len(spr_art) == SPR and all(len(r) == SPR for r in spr_art)
    assert all(r == r[::-1] for r in spr_art), sidx
    for u in range(SPR // 2):
        full_col = bytes(0xFF if spr_art[v][u] == "#" else (0x01 if spr_art[v][u] == "X" else 0x00)
                         for v in range(SPR))
        if all(b == 0 for b in full_col):
            spr_col_id.append(0xFF)
            continue
        enc = bytearray(8)
        for k in range(8):
            v = 0
            for b in range(4):
                px = full_col[k * 4 + b]
                c = 2 if px == 0xFF else (1 if px == 0x01 else 0)
                v |= (c << (2 * b))
            enc[k] = v
        col_2bpp = bytes(enc)
        cid = spr_col_map.get(col_2bpp)
        if cid is None:
            cid = len(uniq_spr_cols)
            spr_col_map[col_2bpp] = cid
            uniq_spr_cols.append(col_2bpp)
        spr_col_id.append(cid)

assert len(uniq_spr_cols) < 128, len(uniq_spr_cols)
assert len(spr_col_id) == 144, len(spr_col_id)
for k in range(8):
    add_ro_bytes(f"spr_b{k}", [col[k] for col in uniq_spr_cols], 16)
add_ro_bytes("spr_col_id", spr_col_id, 16)

def packbits_bytes(data):
    out = []
    i, n = 0, len(data)
    while i < n:
        r = 1
        while i + r < n and data[i + r] == data[i] and r < 127:
            r += 1
        if r >= 3:
            out += [(256 - r) & 0xFF, data[i]]
            i += r
        else:
            lit = []
            while i < n and len(lit) < 128:
                r2 = 1
                while i + r2 < n and data[i + r2] == data[i] and r2 < 127:
                    r2 += 1
                if r2 >= 3:
                    break
                lit.append(data[i])
                i += 1
            out.append(len(lit) - 1)
            out.extend(lit)
    out.append(0x80)
    return out


gun_art = [
    ".......................##.......................",
    "....................########....................",
    "...................###XXXX###...................",
    "...................##XXXXXX##...................",
    "...................##X#XX##X#...................",
    "...................##X#XX##X#...................",
    "...................##X#XX##X#...................",
    "..................###X#XX##X##..................",
    "..................###X#XX##X##..................",
    ".................####X#XX##X###.................",
    ".................###+X#XX##X###.................",
    "................####+X#XX##X####................",
    "................####+X#XX##X####................",
    "..............####XX#XX##XXXX#####..............",
    ".............####XXXXXXXXXXXX#######............",
    ".............#++##################+#............",
    "..........###++##X#########X###++####...........",
    ".......####++###X#######X#####++##XXX##.........",
    ".....###XXX++####XXXXXXXXX###++##XXXX###........",
    "....#XXXXXX+++####XXXXX###+++##XXXXXX###........",
    "...##XXXXXX+++++#######++++###XXXXXXX###........",
    "..####XXXXXX+++++++##++++++###XXXXXXX###........",
]
gun_pic_bytes, gun_imask_bytes = compute_wide_sprite(gun_art, 6)
const_lines.append(f"gun_ROWS = {len(gun_art)}")
add_ro_bytes("gun_pic", gun_pic_bytes, 6)
add_ro_bytes("gun_imask", gun_imask_bytes, 6)

gun_pump_art = [
    "...............##...............................",
    ".............########...........................",
    "............###XXXX###..........................",
    "............##XXXXXX##..........................",
    ".............##X#XX##X#.............##..........",
    ".............##X#XX##X#..............##X........",
    ".............##X#XX##X#.........................",
    ".............###X#XX##X##..............XX###....",
    ".............###X#XX##X##.......................",
    "............####X#XX##X###......................",
    ".............###+X#XX##X###.....................",
    "............####+X#XX##X####....................",
    "............####+X#XX##X####....................",
    "...........####XX#XX##XXXX#####.................",
    "..........####XXXXXXXXXXXX#######...............",
    "..........#++##################+#...............",
    "........###++##X#########X###++####.............",
    ".....####++###X#######X#####++##XXX##...........",
    "...###XXX++####XXXXXXXXX###++##XXXX###..........",
    "...#XXXXXX+++####XXXXX###+++##XXXXXX###.........",
    "..##XXXXXX+++++#######++++###XXXXXXX###.........",
    ".####XXXXXX+++++++##++++++###XXXXXXX###.........",
]
gun_pump_pic_bytes, gun_pump_imask_bytes = compute_wide_sprite(gun_pump_art, 6)
const_lines.append(f"gun_pump_ROWS = {len(gun_pump_art)}")
add_ro_bytes("gun_pump_pic", gun_pump_pic_bytes, 6)
add_ro_bytes("gun_pump_imask", gun_pump_imask_bytes, 6)

pistol_art = [
    "...............##...............",
    ".............######.............",
    "............##XXXX##............",
    "............##X#XX##............",
    "............##X#XX##............",
    "............##X#XX##............",
    "...........###X#XX###...........",
    "...........###X#XX###...........",
    "...........###XXXXX##...........",
    "..........############..........",
    "..........##XXXXXX####..........",
    "........####XXXXXXXX###.........",
    "......####++###XXXXX#X####......",
    "...####XX+++##XXX###+++###......",
    "..###XXXX++##XX##++++XXX##......",
    ".###XXXXXX++####++++XXXX###.....",
    ".####XXXXX++####++++XXXX###.....",
]
pistol_pic_bytes, pistol_imask_bytes = compute_wide_sprite(pistol_art, 4)
const_lines.append(f"pistol_ROWS = {len(pistol_art)}")
add_ro_bytes("pistol_pic", pistol_pic_bytes, 4)
add_ro_bytes("pistol_imask", pistol_imask_bytes, 4)

sg_flash_art = [
    ".....#.............##.............#.............",
    "..#...#..........######..........#...#..........",
    "...##..#........########........#..##...........",
    "#....##.#......##########......#.##....#........",
    ".###...###..################..###...###.........",
    "...####..######################..####...........",
    ".......##########################...............",
    "####..############################..####........",
    ".......##########################...............",
    "...####..######################..####...........",
    ".###...###..################..###...###.........",
    "#....##.#......##########......#.##....#........",
]
sg_flash_pic, _ = compute_wide_sprite(sg_flash_art, 6)
const_lines.append(f"sg_flash_ROWS = {len(sg_flash_art)}")
add_ro_bytes("sg_flash_pic", sg_flash_pic, 6)

pflash_art = [
    ".......##.......",
    "....#..##..#....",
    "..############..",
    "....########....",
    "....#..##..#....",
    ".......##.......",
]
pflash_pic, _ = compute_wide_sprite(pflash_art, 2)
const_lines.append(f"pflash_ROWS = {len(pflash_art)}")
add_ro_bytes("pflash_pic", pflash_pic, 2)

FACES = [
    [
        "..############..",
        ".##..........##.",
        ".#.###....###.#.",
        ".#..#......#..#.",
        ".#............#.",
        ".##..######..##.",
        "..############..",
    ],
    [
        "..############..",
        ".##..#....#..##.",
        ".#.###....##..#.",
        ".#............#.",
        ".#..########..#.",
        ".##.#.#..#.#.##.",
        "..############..",
    ],
    [
        "...##########...",
        "..##........##..",
        "..#.##....##.#..",
        "..#.##....##.#..",
        "...#...##...#...",
        "...#.#.##.#.#...",
        "....########....",
    ],
    [
        "..############..",
        ".##.#......#.##.",
        ".#.###....###.#.",
        ".#.###....###.#.",
        ".#...######...#.",
        ".##..#....#..##.",
        "..############..",
    ],
    [   # 4: Pain Look Left
        "..############..",
        ".##..........##.",
        ".###......###.#.",
        ".###......###.#.",
        ".#...######...#.",
        ".##..#....#..##.",
        "..############..",
    ],
    [   # 5: Pain Look Right
        "..############..",
        ".##..........##.",
        ".#.###......###.",
        ".#.###......###.",
        ".#...######...#.",
        ".##..#....#..##.",
        "..############..",
    ],
    [   # 6: Pickup / Secret Evil Grin
        "..############..",
        ".##..........##.",
        ".#.###....###.#.",
        ".#............#.",
        ".#.#........#.#.",
        ".##.########.##.",
        "..############..",
    ],
]
face_bytes = []
for face in FACES:
    for row in face:
        b = bits(row)
        face_bytes += [b >> 8, b & 0xFF]
add_ro_bytes("hud_faces", face_bytes, 14)

# Шрифт 4x5 (єдине джерело правди для font, FONT_MAP і CH_* у doom_defs.inc!)
FONT_DEFS = [
    ("0", None, ["###.", "#.#.", "#.#.", "#.#.", "###."]),
    ("1", None, [".#..", "##..", ".#..", ".#..", "###."]),
    ("2", None, ["###.", "..#.", "###.", "#...", "###."]),
    ("3", None, ["###.", "..#.", ".##.", "..#.", "###."]),
    ("4", None, ["#.#.", "#.#.", "###.", "..#.", "..#."]),
    ("5", None, ["###.", "#...", "###.", "..#.", "###."]),
    ("6", None, ["###.", "#...", "###.", "#.#.", "###."]),
    ("7", None, ["###.", "..#.", "..#.", ".#..", ".#.."]),
    ("8", None, ["###.", "#.#.", "###.", "#.#.", "###."]),
    ("9", None, ["###.", "#.#.", "###.", "..#.", "###."]),
    ("H", "CH_H",     ["#.#.", "#.#.", "###.", "#.#.", "#.#."]),
    ("P", "CH_P",     ["###.", "#.#.", "###.", "#...", "#..."]),
    ("A", "CH_A",     [".#..", "#.#.", "###.", "#.#.", "#.#."]),
    ("M", "CH_M",     ["#.#.", "###.", "###.", "#.#.", "#.#."]),
    ("K", "CH_K",     ["#.#.", "#.#.", "##..", "#.#.", "#.#."]),
    ("/", "CH_SLASH", ["..#.", "..#.", ".#..", "#...", "#..."]),
    ("L", "CH_L",     ["#...", "#...", "#...", "#...", "###."]),
    ("+", "CH_PLUS",  [".#..", ".#..", "###.", ".#..", ".#.."]),
    ("E", "CH_E",     ["###.", "#...", "##..", "#...", "###."]),
    ("D", "CH_D",     ["##..", "#.#.", "#.#.", "#.#.", "##.."]),
    ("S", "CH_S",     ["###.", "#...", "###.", "..#.", "###."]),
    ("O", "CH_O",     ["###.", "#.#.", "#.#.", "#.#.", "###."]),
    ("U", "CH_U",     ["#.#.", "#.#.", "#.#.", "#.#.", "###."]),
    ("T", "CH_T",     ["###.", ".#..", ".#..", ".#..", ".#.."]),
    ("C", "CH_C",     ["###.", "#...", "#...", "#...", "###."]),
    ("R", "CH_R",     ["###.", "#.#.", "###.", "##..", "#.#."]),
    ("V", "CH_V",     ["#.#.", "#.#.", "#.#.", ".#..", ".#.."]),
    ("I", "CH_I",     ["###.", ".#..", ".#..", ".#..", "###."]),
    ("Y", "CH_Y",     ["#.#.", "#.#.", ".#..", ".#..", ".#.."]),
    ("!", "CH_BANG",  [".#..", ".#..", ".#..", "....", ".#.."]),
    (" ", "CH_SPC",   ["....", "....", "....", "....", "...."]),
    ("B", "CH_B",     ["##..", "#.#.", "##..", "#.#.", "##.."]),
    ("%", "CH_PCT",   ["#.#.", "..#.", ".#..", "#...", "#.#."]),
    (":", "CH_COL",   ["....", ".#..", "....", ".#..", "...."]),
    ("F", "CH_F",     ["###.", "#...", "##..", "#...", "#..."]),
    ("N", "CH_N",     ["###.", "#.#.", "#.#.", "#.#.", "#.#."]),
    ("G", "CH_G",     ["###.", "#...", "#.#.", "#.#.", "###."]),
    ("W", "CH_W",     ["#.#.", "#.#.", "#.#.", "###.", "#.#."]),
    ("X", "CH_X",     ["#.#.", "#.#.", ".#..", "#.#.", "#.#."]),
    ("Z", "CH_Z",     ["###.", "..#.", ".#..", "#...", "###."]),
    ("<", "CH_LT",    ["..#.", ".#..", "#...", ".#..", "..#."]),
    (">", "CH_GT",    ["#...", ".#..", "..#.", ".#..", "#..."]),
]
FONT = [rows for _, _, rows in FONT_DEFS]
FONT_MAP = {ch: idx for idx, (ch, _, _) in enumerate(FONT_DEFS)}
add_ro_bytes("font", [bits(r) for g in FONT for r in g], 5)
add_ro_bytes("melt_init_delay", [0, 1, 2, 1, 3, 2, 0, 2, 4, 3, 1, 2, 3, 1, 0, 2])

LOGO_ART = [
    ".##############################################################################################################################.",
    "##............................................................................................................................##",
    "##............................................................................................................................##",
    "##.................##################.........###############.........###############......######.........######..............##",
    "##.................##################.........###############.........###############......######.........######..............##",
    "###.#.###.#.#.###..######......#########...#########...#########...#########...#########...#########...#########..............##",
    "#####..#..###..#...######......#########...#########...#########...#########...#########...#########...#########..............##",
    "#####..#..###..#...######.........######...######.........######...######.........######...#####################..............##",
    "###.#..#..###..#...######.........######...######.........######...######.........######...#####################..............##",
    "###.#.###.#.#.###.######.........######...######.........######...######.........######...######...###...######...............##",
    "##................######.........######...######.........######...######.........######...######...###...######.........####..##",
    "##................######.........######...######.........######...######.........######...######.........######........####...##",
    "##................######.........######...######.........######...######.........######...######.........######.......####....##",
    "##................######......#########...#########...#########...#########...#########...######.........######........####...##",
    "##................######......#########...#########...#########...#########...#########...######.........######.........####..##",
    "##................##################.........###############.........###############......######.........######...............##",
    "##................##################.........###############.........###############......######.........######...............##",
    ".##############################################################################################################################.",
]


def rle_map_1byte(flat):
    assert len(flat) == 2048 and all(0 <= v <= 7 for v in flat)
    out = []
    i, n = 0, len(flat)
    while i < n:
        v = flat[i]
        r = 1
        while i + r < n and flat[i + r] == v and r < 32:
            r += 1
        out.append(((r - 1) << 3) | (v & 7))
        i += r
    return out


logo_raw = []
for row in LOGO_ART:
    assert len(row) == 128
    for b in range(16):
        logo_raw.append(bits(row[b * 8:(b + 1) * 8]))
add_ro_bytes("logo_pb", packbits_bytes(logo_raw))

# Side walls of the intake hatch frame the title creature without crowding it.
title_panel = []
for y in range(32):
    border = (abs(15 - y) // 2) + 13
    accents = {border, border + 1, 127 - border, 126 - border}
    if y in (2, 3, 13, 14, 24, 25):
        accents.update(range(border + 3, border + 13))
        accents.update(range(115 - border, 125 - border))
    if y in (0, 1, 30, 31):
        accents.update(range(20, 39))
        accents.update(range(89, 108))
    title_panel.extend(sum((8 * group + lane in accents) << (7 - lane) for lane in range(8))
                       for group in range(16))
add_ro_bytes("title_panel_pb", packbits_bytes(title_panel))

# ==============================================================================
# Freedoom-derived campaign and optional original campaign
# ==============================================================================
if sys.argv[1:] == ["--original-campaign"]:
    from campaign import CAMPAIGN_TITLES, campaign_levels

    levels = campaign_levels()
    level_titles = tuple(f"{index:02d} {name}" for index, name in enumerate(CAMPAIGN_TITLES, 1))
else:
    wad_path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_WAD
    levels = convert_wad_levels(wad_path)
    if "freedoom" in os.path.basename(wad_path).lower():
        level_titles = ("E1M1 PRISON", "E1M2 COMMS", "E1M3 WASTE")
    else:
        level_titles = ("E1M1 HANGAR", "E1M2 NUCLEAR", "E1M3 TOXIN")

for idx, lv in enumerate(levels):
    flat = [c for row in lv["grid"] for c in row]
    assert len(flat) == 2048
    add_ro_bytes(f"level_{idx}_rle", rle_map_1byte(flat))
    mob_bytes = []
    for mx, my, mtype, smask in lv["mobs"]:
        mob_bytes += [mx, my, ((smask & 0x07) << 4) | (mtype & 0x03)]
    mob_bytes.append(0xFF)
    add_ro_bytes(f"lvl{idx}_mobs", mob_bytes, 15)
    pk_bytes = []
    for px0, py0, ptype in lv["picks"]:
        pk_bytes += [px0, py0, ptype]
    pk_bytes.append(0xFF)
    add_ro_bytes(f"lvl{idx}_picks", pk_bytes, 15)

add_ro_byte_exprs("level_ptr_lo", ["<level_0_rle", "<level_1_rle", "<level_2_rle"])
add_ro_byte_exprs("level_ptr_hi", [">level_0_rle", ">level_1_rle", ">level_2_rle"])
add_ro_byte_exprs("lvl_mobs_lo",  ["<lvl0_mobs", "<lvl1_mobs", "<lvl2_mobs"])
add_ro_byte_exprs("lvl_mobs_hi",  [">lvl0_mobs", ">lvl1_mobs", ">lvl2_mobs"])
add_ro_byte_exprs("lvl_picks_lo", ["<lvl0_picks", "<lvl1_picks", "<lvl2_picks"])
add_ro_byte_exprs("lvl_picks_hi", [">lvl0_picks", ">lvl1_picks", ">lvl2_picks"])
add_ro_bytes("level_start_x", [lv["start_x"] for lv in levels])
add_ro_bytes("level_start_y", [lv["start_y"] for lv in levels])
add_ro_bytes("level_start_ang", [lv["start_ang"] for lv in levels])
add_ro_bytes("level_secrets_cnt", [lv["num_secrets"] for lv in levels])

add_ro_bytes("lvl_str_x", [(32 - len(title)) // 2 for title in level_titles])
for i, title in enumerate(level_titles):
    enc = [FONT_MAP[ch] for ch in title] + [0xFF]
    add_ro_bytes(f"gstr_lvl{i + 1}", enc)
add_ro_byte_exprs("lvl_str_lo", ["<gstr_lvl1", "<gstr_lvl2", "<gstr_lvl3"])
add_ro_byte_exprs("lvl_str_hi", [">gstr_lvl1", ">gstr_lvl2", ">gstr_lvl3"])

def idle_weapon_blit(label, picture, inverse_mask, width, strip_x):
    rows, remainder = divmod(len(picture), width)
    assert remainder == 0 and 0 < rows <= VIEW_H and strip_x + width <= 16
    out = [f"{label}:"]
    constant_a = None
    for index, (pixels, old_mask) in enumerate(zip(picture, inverse_mask, strict=True)):
        mask = old_mask & (pixels ^ 0xFF)
        assert all(((old & old_mask) | pixels) == ((old & mask) | pixels)
                   for old in range(256))
        row, column = divmod(index, width)
        address = f"FB + {(VIEW_H - rows + row) * 16 + strip_x + column}"
        if mask == 0xFF and pixels == 0:
            continue
        if mask == 0 and pixels == 0:
            out.append(f"    stz {address}")
        elif mask == 0:
            if constant_a != pixels:
                out.append(f"    lda #${pixels:02X}")
            out.append(f"    sta {address}")
            constant_a = pixels
        else:
            out.extend((f"    lda {address}", f"    and #${mask:02X}"))
            if pixels:
                out.append(f"    ora #${pixels:02X}")
            out.append(f"    sta {address}")
            constant_a = None
    out.append("    rts")
    return out


code_lines.extend(idle_weapon_blit("blit_idle_shotgun", gun_pic_bytes, gun_imask_bytes, 6, 5))
code_lines.extend(idle_weapon_blit("blit_idle_pistol", pistol_pic_bytes, pistol_imask_bytes, 4, 6))

# Симетрично згорнуті FLAT_SET та FLAT_ORA (28 пар [k, 55-k], stride=8B/12B без таблиць!)
for k in range(HORIZON):
    code_lines.append(f"flat_set_{k}:")
    code_lines.append(f"    lda z_litBD + {k & 3}")
    code_lines.append(f"    sta strip + {k}")
    code_lines.append(f"    lda z_litBD + {(VIEW_H - 1 - k) & 3}")
    code_lines.append(f"    sta strip + {VIEW_H - 1 - k}")
code_lines.append("    rts")
for k in range(HORIZON):
    code_lines.append(f"flat_ora_{k}:")
    code_lines.append(f"    lda strip + {k}")
    code_lines.append(f"    ora z_litBD + {k & 3}")
    code_lines.append(f"    sta strip + {k}")
    code_lines.append(f"    lda strip + {VIEW_H - 1 - k}")
    code_lines.append(f"    ora z_litBD + {(VIEW_H - 1 - k) & 3}")
    code_lines.append(f"    sta strip + {VIEW_H - 1 - k}")
code_lines.append("    rts")

# Розгорнутий прямий копіювач підлоги [28..55] у FB + r*16, x (вхід: X = bx, A = #$88)
has_other_nz = False
for r in range(HORIZON, VIEW_H):
    code_lines.append(f"flr_r{r}:")
    v = bg_vals[r]
    if v == 0:
        code_lines.append(f"    stz FB + {r * 16}, x")
    elif v == 0x88 and not has_other_nz:
        code_lines.append(f"    sta FB + {r * 16}, x")
    else:
        code_lines.append(f"    lda #${v:02X}")
        code_lines.append(f"    sta FB + {r * 16}, x")
        has_other_nz = True
code_lines.append(f"flr_r{VIEW_H}:")
code_lines.append("    jmp render_flush_strip")

add_ro_byte_exprs("fset_lo", [f"<flat_set_{k}" for k in range(HORIZON)])
add_ro_byte_exprs("fset_hi", [f">flat_set_{k}" for k in range(HORIZON)])
add_ro_byte_exprs("fora_lo", [f"<flat_ora_{k}" for k in range(HORIZON)])
add_ro_byte_exprs("fora_hi", [f">flat_ora_{k}" for k in range(HORIZON)])
add_ro_byte_exprs("flr_lo", [f"<flr_r{r}" for r in range(HORIZON, VIEW_H + 1)])
add_ro_byte_exprs("flr_hi", [f">flr_r{r}" for r in range(HORIZON, VIEW_H + 1)])

# Best-Fit Decreasing (BFD) Page-Packer for <= 256B RODATA tables (0 page-crossings, minimal padding)
pnc_items.sort(key=lambda item: (-item[1], item[0]))
bins = []  # [used_bytes, [(name, size, item_lines), ...]]
for item in pnc_items:
    sz = item[1]
    best_bi = -1
    best_rem = 257
    for bi, (used, _) in enumerate(bins):
        rem = 256 - used
        if rem >= sz and rem < best_rem:
            best_rem = rem
            best_bi = bi
    if best_bi < 0:
        bins.append([sz, [item]])
    else:
        bins[best_bi][0] += sz
        bins[best_bi][1].append(item)

lines = list(const_lines)
lines.append(".align 256")
pad_total = 0
for bi, (used, bitems) in enumerate(bins):
    ofs = 0
    for name, sz, ilines in bitems:
        assert 0 <= ofs and ofs + sz <= 256, (name, ofs, sz)
        lines.extend(ilines)
        ofs += sz
    if bi < len(bins) - 1 and used < 256:
        pad_total += 256 - used
        lines.append(".align 256")
for name, sz, ilines in blob_items:
    lines.extend(ilines)
lines.append(f"; BFD RODATA: {len(bins)} bins, {pad_total} bytes padding")
lines.append('.segment "CODE"')
lines.extend(code_lines)

# The top row of a clipped span consumes the first bit of its row group.
texture_carries = []
for group_start in range(0, VIEW_H, 8):
    for depth in range(FAR_TEX_DOOR):
        first = max(group_start, top[depth])
        last = min(group_start + 8, bot[depth])
        mask = 0
        for row in range(first, last):
            fraction = v0_lo[depth] + (row - top[depth]) * vs_lo[depth]
            carry = (fraction % 256) + vs_lo[depth] >= 256
            mask |= carry << (7 - (row - first))
        texture_carries.append(mask)

lines += [".macro EMIT_TEXTURE_CARRIES", *byte_rows("texture_carries", texture_carries), ".endmacro"]

# Fixed-depth wall spans selected from the held-turn, move and campaign replays.
# TOP, BOT and the texture advance sequence are all functions of CD.
# Each pair is (depth, SET flag). ORA handles the other layers of a strip.
COMPILED_WALL_SPANS = (
    (7, 0), (7, 1), (21, 0), (22, 0), (23, 0), (23, 1), (24, 0),
    (25, 0), (27, 0), (28, 1), (29, 0), (32, 0), (35, 1),
)


def compiled_span_blocks(depth):
    """Split a fixed-depth draw into groups with the same absolute row phase."""
    blocks = []
    block = []
    fraction = v0_lo[depth]
    for row in range(top[depth], bot[depth]):
        advance, fraction = divmod(fraction + vs_lo[depth], 256)
        block.append((row, bool(advance and row + 1 < bot[depth])))
        if (row + 1) % 4 == 0 or row + 1 == bot[depth]:
            blocks.append(tuple(block))
            block = []
    return blocks


def emit_span_block(mode, block):
    code = []
    for row, advance in block:
        if mode:
            code.append(f"    lda z_litBD + {row & 3},x")
        else:
            code.extend((f"    lda strip + {row}", f"    ora z_litBD + {row & 3},x"))
        code.append(f"    sta strip + {row}")
        if advance:
            code.extend(("    iny", "    lda (tex_ptr),y", "    tax"))
    return code


def emit_compiled_wall_spans():
    depth_count = 1 + max(d for d, _ in COMPILED_WALL_SPANS)
    out = [f"COMPILED_WALL_DEPTHS = {depth_count}", ".macro EMIT_COMPILED_WALL_SPANS"]
    for mode, name in ((0, "ora"), (1, "set")):
        spans = {depth: compiled_span_blocks(depth)
                 for depth, m in COMPILED_WALL_SPANS if m == mode}
        uses = {}
        for blocks in spans.values():
            for block in blocks:
                uses[block] = uses.get(block, 0) + 1
        shared = {}
        for block, count in uses.items():
            body_bytes = len(block) * (4 if mode else 6) + 4 * sum(carry for _, carry in block)
            if (count - 1) * body_bytes > count * 3 + 1:
                shared[block] = f"tex_{name}_rows_{len(shared)}"

        labels = [f"tex_{name}_{d}" if d in spans else "$0000" for d in range(depth_count)]
        for part, prefix in (("lo", "<"), ("hi", ">")):
            out.append(f"compiled_{name}_{part}:")
            for i in range(0, len(labels), 8):
                out.append("    .byte " + ", ".join(prefix + label for label in labels[i:i + 8]))
        for depth, blocks in spans.items():
            out.extend((f"tex_{name}_{depth}:", "    ldy vH", "    lda (tex_ptr),y", "    tax"))
            for i, block in enumerate(blocks):
                if block in shared:
                    # A final shared block can return directly to the renderer.
                    jump = "jmp" if i == len(blocks) - 1 else "jsr"
                    out.append(f"    {jump} {shared[block]}")
                else:
                    out.extend(emit_span_block(mode, block))
            if blocks[-1] not in shared:
                out.append("    rts")
        for block, label in shared.items():
            out.append(f"{label}:")
            out.extend(emit_span_block(mode, block))
            out.append("    rts")
    out.append(".endmacro")
    return out


lines.extend(emit_compiled_wall_spans())

defs_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "doom_defs.inc")
defs_lines = [
    "; Згенеровано gen_doom_data.py — спільні константи Python і ca65",
    f"RAYS         = {RAYS}",
    f"CENTER       = {CENTER}",
    f"VIEW_H       = {VIEW_H}",
    f"HORIZON      = {HORIZON}",
    f"FAR_TEX      = {FAR_TEX}",
    f"FAR_TEX_DOOR = {FAR_TEX_DOOR}",
    f"MAP_BASE     = ${MAP_BASE:04X}",
    f"SEEN_BASE    = ${SEEN_BASE:04X}",
    f"MAP_W        = {W}",
    f"MAP_H        = {H}",
    f"T_EMPTY      = {T_EMPTY}",
    f"T_STONE      = {T_STONE}",
    f"T_BRICK      = {T_BRICK}",
    f"T_TECH       = {T_TECH}",
    f"T_HELL       = {T_HELL}",
    f"T_SECRET     = {T_SECRET}",
    f"T_DOOR       = {T_DOOR}",
    f"T_EXIT       = {T_EXIT}",
] + [
    f"{asm_name} = {idx}"
    for idx, (_, asm_name, _) in enumerate(FONT_DEFS)
    if asm_name is not None
]
with open(defs_path, "w") as df:
    df.write("\n".join(defs_lines) + "\n")

print("\n".join(lines))
