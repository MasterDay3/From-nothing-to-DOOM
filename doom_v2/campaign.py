"""Original three-map MINI-DOOM campaign, authored on the engine's tile grid."""

from collections import deque

from wad2grid import H, T_BRICK, T_DOOR, T_EMPTY, T_EXIT, T_HELL, T_SECRET, T_STONE, T_TECH, W


CAMPAIGN_TITLES = ("SIGNAL LOCK", "COOLANT WORKS", "THE BREACH")

PINKY, ZOMBIE, IMP = 0, 1, 2
MEDKIT, AMMO, ARMOR = 2, 3, 4
ALL = 0b111
MEDIUM_AND_HARD = 0b110
HARD = 0b100


def room(grid, x0, y0, x1, y1, material):
    """Carve an inclusive rectangle and clad its exposed four sides."""
    for y in range(y0, y1 + 1):
        grid[y][x0:x1 + 1] = [T_EMPTY] * (x1 - x0 + 1)
    edge = [(x, y) for x in range(x0, x1 + 1) for y in (y0 - 1, y1 + 1)]
    edge += [(x, y) for y in range(y0, y1 + 1) for x in (x0 - 1, x1 + 1)]
    for x, y in edge:
        if grid[y][x] != T_EMPTY:
            grid[y][x] = material


def tiles(grid, material, *cells):
    for x, y in cells:
        grid[y][x] = material


def signal_lock(grid):
    # A safe stair head, a visible hatch into the relay room, then a bend
    # past its bright console wall into the loading gallery.
    room(grid, 2, 6, 6, 10, T_BRICK)
    room(grid, 8, 5, 14, 11, T_BRICK)
    room(grid, 11, 12, 13, 13, T_TECH)
    room(grid, 9, 14, 18, 19, T_STONE)
    room(grid, 19, 17, 20, 17, T_BRICK)
    # The gallery has a backup magazine and an optional return shortcut.
    room(grid, 4, 15, 8, 18, T_STONE)
    room(grid, 4, 12, 6, 14, T_STONE)
    tiles(grid, T_DOOR, (7, 8))
    tiles(grid, T_SECRET, (5, 11))
    tiles(grid, T_STONE, (8, 15), (8, 16), (8, 18), (15, 16))
    tiles(grid, T_TECH, (7, 7), (7, 9), (15, 7), (15, 8), (15, 9),
          (13, 4), (14, 4), (14, 13), (19, 16), (19, 18))
    tiles(grid, T_EXIT, (21, 17))

    return (
        (4, 8, 0),
        ((11, 8, ZOMBIE, ALL), (12, 16, PINKY, ALL),
         (17, 18, ZOMBIE, MEDIUM_AND_HARD), (18, 14, IMP, MEDIUM_AND_HARD),
         (9, 18, PINKY, HARD)),
        ((5, 9, ARMOR), (9, 8, AMMO), (12, 12, MEDKIT),
         (10, 18, MEDKIT), (5, 13, ARMOR), (6, 16, AMMO), (18, 17, AMMO)),
    )


def coolant_works(grid):
    # Light intake control, two flanking routes around a dark pump island,
    # and a pressure lock before the last encounter.
    room(grid, 2, 13, 6, 17, T_TECH)
    room(grid, 8, 10, 16, 20, T_STONE)
    room(grid, 17, 15, 19, 15, T_BRICK)
    room(grid, 21, 12, 26, 18, T_BRICK)
    room(grid, 9, 6, 13, 8, T_TECH)
    tiles(grid, T_DOOR, (7, 15), (20, 15))
    tiles(grid, T_SECRET, (10, 9))
    for y in range(13, 18):
        tiles(grid, T_BRICK, (12, y), (13, y), (14, y))
    tiles(grid, T_TECH, (13, 13), (13, 17), (17, 12), (17, 18),
          (20, 14), (20, 16), (27, 14), (27, 16))
    tiles(grid, T_HELL, (25, 11), (26, 11), (25, 19), (26, 19))
    tiles(grid, T_EXIT, (27, 15))

    return (
        (4, 15, 0),
        ((10, 15, ZOMBIE, ALL), (15, 11, IMP, ALL),
         (10, 19, PINKY, ALL), (16, 19, PINKY, HARD),
         (24, 15, IMP, ALL), (25, 13, ZOMBIE, MEDIUM_AND_HARD),
         (25, 17, PINKY, MEDIUM_AND_HARD)),
        ((5, 15, AMMO), (10, 12, MEDKIT), (10, 18, AMMO),
         (11, 7, ARMOR), (12, 7, AMMO), (18, 15, MEDKIT),
         (22, 16, ARMOR), (26, 16, AMMO)),
    )


def the_breach(grid):
    # The brightly clad airlock leads to a failed containment perimeter.
    # Around the broken baffles, sparse tech tiles point to the exit chute.
    room(grid, 3, 6, 7, 12, T_TECH)
    room(grid, 8, 9, 10, 9, T_BRICK)
    room(grid, 12, 5, 18, 13, T_STONE)
    room(grid, 13, 2, 16, 3, T_TECH)
    room(grid, 15, 14, 17, 16, T_BRICK)
    room(grid, 12, 17, 23, 24, T_HELL)
    room(grid, 24, 20, 28, 20, T_BRICK)
    tiles(grid, T_DOOR, (11, 9), (25, 20))
    tiles(grid, T_SECRET, (14, 4))
    tiles(grid, T_TECH, (19, 7), (19, 8), (19, 10), (19, 11),
          (24, 19), (24, 21), (28, 19), (28, 21))
    tiles(grid, T_HELL, (18, 12), (18, 13), (18, 14),
          (14, 18), (14, 19), (19, 20), (20, 20),
          (20, 21), (21, 21))
    tiles(grid, T_STONE, (15, 9), (16, 9))
    tiles(grid, T_EXIT, (29, 20))

    return (
        (5, 9, 0),
        ((13, 9, ZOMBIE, ALL), (16, 6, IMP, ALL), (17, 13, PINKY, ALL),
         (14, 23, PINKY, ALL), (19, 18, IMP, ALL),
         (22, 18, PINKY, HARD), (22, 23, ZOMBIE, MEDIUM_AND_HARD),
         (27, 20, IMP, ALL)),
        ((6, 9, AMMO), (14, 3, ARMOR), (15, 2, AMMO),
         (13, 10, MEDKIT), (16, 15, ARMOR), (17, 19, AMMO),
         (13, 22, MEDKIT), (22, 19, MEDKIT), (26, 20, AMMO)),
    )


def neighbors(x, y):
    return ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1))


def reachable(grid, spawn, passable):
    seen = {spawn}
    queue = deque([spawn])
    while queue:
        x, y = queue.popleft()
        for nx, ny in neighbors(x, y):
            if (nx, ny) not in seen and grid[ny][nx] in passable:
                seen.add((nx, ny))
                queue.append((nx, ny))
    return seen


def campaign_levels():
    """Return records in the same layout as the existing WAD converter."""
    levels = []
    for name, design in zip(CAMPAIGN_TITLES, (signal_lock, coolant_works, the_breach)):
        grid = [[T_STONE] * W for _ in range(H)]
        (sx, sy, angle), mobs, picks = design(grid)
        floors = {(x, y) for y, row in enumerate(grid) for x, tile in enumerate(row)
                  if tile == T_EMPTY}
        exits = [(x, y) for y, row in enumerate(grid) for x, tile in enumerate(row)
                 if tile == T_EXIT]
        spawn = (sx, sy)
        items = [spawn, *(row[:2] for row in mobs), *(row[:2] for row in picks)]
        assert len(mobs) <= 16 and len(picks) <= 16
        assert len(items) == len(set(items)) and set(items) <= floors
        assert len(exits) == 1
        assert all(grid[y][0] == grid[y][-1] == T_STONE for y in range(H))
        assert all(tile == T_STONE for tile in (*grid[0], *grid[-1]))
        main = reachable(grid, spawn, (T_EMPTY, T_DOOR))
        assert any(cell in main for cell in neighbors(*exits[0]))
        assert floors <= reachable(grid, spawn, (T_EMPTY, T_DOOR, T_SECRET))
        levels.append({
            "name": name, "grid": grid, "start_x": sx, "start_y": sy, "start_ang": angle,
            "mobs": mobs, "picks": picks,
            "num_secrets": sum(row.count(T_SECRET) for row in grid),
            "open_count": len(floors), "exits": exits,
        })
    return levels
