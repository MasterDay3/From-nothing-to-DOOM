"""Convert Freedoom/Doom WAD E1M1-E1M3 into 64x32 grid levels for Mini-DOOM v6."""
import argparse
import math
import struct
from collections import deque

W = 64
H = 32
DEFAULT_WAD = "/usr/share/doom/freedoom1.wad"

T_EMPTY = 0
T_STONE = 1
T_BRICK = 2
T_TECH = 3
T_HELL = 4
T_SECRET = 5
T_DOOR = 6
T_EXIT = 7

DOOR_SPECIALS = {1, 26, 27, 28, 31, 32, 33, 34, 117}
EXIT_SPECIALS = {11, 51}

# WAD Thing IDs -> (mob_type, default_skill_mask)
# mob_type: 0 = Pinky Demon, 1 = Zombieman, 2 = Imp
WAD_ENEMIES = {
    3004: 1,  # Zombieman
    9:    1,  # Shotgun Guy -> Zombieman
    3001: 2,  # Imp
    3002: 0,  # Pinky Demon
    58:   0,  # Spectre -> Pinky Demon
}

# WAD Thing IDs -> pick_type: 2 = Medkit, 3 = Ammo, 4 = Armor
WAD_PICKS = {
    2011: 2, 2012: 2, 2013: 2, 2014: 2,  # Stimpack / Medikit / Soulsphere / Health bonus
    2007: 3, 2008: 3, 2048: 3, 2049: 3, 2001: 3,  # Clip / Shells / Boxes / Shotgun
    2018: 4, 2019: 4, 2015: 4,  # Green/Blue Armor / Armor bonus
}


def classify_texture(tex_bytes):
    name = tex_bytes.rstrip(b"\0").decode("ascii", "ignore").upper()
    if any(k in name for k in ("COMP", "TECH", "METAL", "SILVER", "LITE", "SW1", "SW2", "AQ")):
        return T_TECH
    if any(k in name for k in ("BRICK", "BROWN", "BRN", "STONE2", "BIGBRIK")):
        return T_BRICK
    if any(k in name for k in ("RED", "SKIN", "HELL", "MARB", "WOOD", "GST", "FIRE", "BLOOD", "SP_")):
        return T_HELL
    return T_STONE


def load_wad_lumps(fh):
    fh.seek(0)
    sig, num, dir_ofs = struct.unpack("<4sII", fh.read(12))
    assert sig in (b"IWAD", b"PWAD"), "Not a WAD file"
    fh.seek(dir_ofs)
    lumps = []
    for _ in range(num):
        ofs, sz, raw_name = struct.unpack("<II8s", fh.read(16))
        name = raw_name.rstrip(b"\0").decode("ascii", "ignore").upper()
        lumps.append((name, ofs, sz))
    return lumps


def read_lump(fh, lump):
    _, ofs, sz = lump
    fh.seek(ofs)
    return fh.read(sz)


def point_seg_dist2(px, py, x1, y1, x2, y2):
    dx = x2 - x1
    dy = y2 - y1
    l2 = dx * dx + dy * dy
    if l2 <= 0:
        return (px - x1) ** 2 + (py - y1) ** 2
    t = ((px - x1) * dx + (py - y1) * dy) / l2
    if t < 0.0:
        t = 0.0
    elif t > 1.0:
        t = 1.0
    cx = x1 + t * dx
    cy = y1 + t * dy
    return (px - cx) ** 2 + (py - cy) ** 2


def bfs_from(grid, sx, sy):
    q = deque([(sx, sy)])
    vis = {(sx, sy)}
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < W and 0 <= ny < H:
                if grid[ny][nx] in (T_EMPTY, T_DOOR, T_SECRET) and (nx, ny) not in vis:
                    vis.add((nx, ny))
                    q.append((nx, ny))
    return vis


def convert_single_map(fh, lumps, map_name):
    idx = next(i for i, (n, _, _) in enumerate(lumps) if n == map_name)
    sub = {lumps[idx + k][0]: lumps[idx + k] for k in range(1, 11)}

    vdata = read_lump(fh, sub["VERTEXES"])
    ldata = read_lump(fh, sub["LINEDEFS"])
    sdata = read_lump(fh, sub["SIDEDEFS"])
    secdata = read_lump(fh, sub["SECTORS"])
    tdata = read_lump(fh, sub["THINGS"])

    verts = [struct.unpack("<hh", vdata[i:i + 4]) for i in range(0, len(vdata), 4)]
    lines = [struct.unpack("<hhhhhhh", ldata[i:i + 14]) for i in range(0, len(ldata), 14)]
    sides = [struct.unpack("<hh8s8s8sh", sdata[i:i + 30]) for i in range(0, len(sdata), 30)]
    secs = [struct.unpack("<hh8s8shhh", secdata[i:i + 26]) for i in range(0, len(secdata), 26)]
    things = [struct.unpack("<hhhhh", tdata[i:i + 10]) for i in range(0, len(tdata), 10)]

    xs = [v[0] for v in verts]
    ys = [v[1] for v in verts]
    span_x = max(xs) - min(xs)
    span_y = max(ys) - min(ys)
    rot = span_y > span_x

    def xform(x, y):
        # Flip Y so north is row 0; if rotated 90 deg CW, (x, y) -> (y, -x)
        return (y, -x) if rot else (x, -y)

    xverts = [xform(x, y) for x, y in verts]
    minx = min(v[0] for v in xverts)
    maxx = max(v[0] for v in xverts)
    miny = min(v[1] for v in xverts)
    maxy = max(v[1] for v in xverts)
    cell = max((maxx - minx) / (W - 3), (maxy - miny) / (H - 3))

    def to_grid(x, y):
        tx, ty = xform(x, y)
        gx = int((tx - minx) / cell) + 1
        gy = int((ty - miny) / cell) + 1
        return max(1, min(W - 2, gx)), max(1, min(H - 2, gy))

    # Build per-sector boundary edge lists and sector adjacency
    sec_edges = [[] for _ in range(len(secs))]
    sec_adj = {i: set() for i in range(len(secs))}
    tex_segments = []
    for v1, v2, flags, spec, tag, rside, lside in lines:
        s1 = sides[rside][5] if rside >= 0 else -1
        s2 = sides[lside][5] if lside >= 0 else -1
        x1, y1 = xverts[v1]
        x2, y2 = xverts[v2]
        if rside >= 0:
            raw_top = sides[rside][2].rstrip(b"\0")
            tex_id = classify_texture(sides[rside][4] if raw_top in (b"", b"-") else sides[rside][2])
            tex_segments.append((x1, y1, x2, y2, tex_id))
        if lside >= 0:
            raw_top_l = sides[lside][2].rstrip(b"\0")
            raw_mid_l = sides[lside][4].rstrip(b"\0")
            if raw_top_l not in (b"", b"-") or raw_mid_l not in (b"", b"-"):
                tex_id_l = classify_texture(sides[lside][4] if raw_top_l in (b"", b"-") else sides[lside][2])
                tex_segments.append((x1, y1, x2, y2, tex_id_l))
        if s1 == s2:
            continue
        if s1 >= 0:
            sec_edges[s1].append((x1, y1, x2, y2))
        if s2 >= 0:
            sec_edges[s2].append((x1, y1, x2, y2))
        if s1 >= 0 and s2 >= 0:
            if secs[s1][1] != secs[s1][0] and secs[s2][1] != secs[s2][0]:
                sec_adj[s1].add(s2)
                sec_adj[s2].add(s1)

    sec_bb = []
    for edges in sec_edges:
        if not edges:
            sec_bb.append(None)
        else:
            ex = [e[0] for e in edges] + [e[2] for e in edges]
            ey = [e[1] for e in edges] + [e[3] for e in edges]
            sec_bb.append((min(ex), max(ex), min(ey), max(ey)))

    def sector_at(px, py):
        for si, bb in enumerate(sec_bb):
            if bb is None:
                continue
            if px < bb[0] or px > bb[1] or py < bb[2] or py > bb[3]:
                continue
            inside = False
            for x1, y1, x2, y2 in sec_edges[si]:
                if (y1 > py) != (y2 > py):
                    ix = x1 + (py - y1) * (x2 - x1) / (y2 - y1)
                    if px < ix:
                        inside = not inside
            if inside:
                return si
        return -1

    grid = [[T_STONE] * W for _ in range(H)]
    cell_sec = [[-1] * W for _ in range(H)]
    for gy in range(1, H - 1):
        for gx in range(1, W - 1):
            wx = minx + (gx - 0.5) * cell
            wy = miny + (gy - 0.5) * cell
            si = sector_at(wx, wy)
            cell_sec[gy][gx] = si
            if si >= 0:
                fh, ch = secs[si][0], secs[si][1]
                if ch - fh >= 48:
                    grid[gy][gx] = T_EMPTY
                elif ch == fh:
                    # Closed ceiling door sector
                    grid[gy][gx] = T_DOOR

    p1 = next(t for t in things if t[3] == 1)
    px, py = to_grid(p1[0], p1[1])
    grid[py][px] = T_EMPTY

    # Convert WAD angle (0=East, 90=North, 180=West, 270=South) to Mini-DOOM p_angle (0=+X, 64=+Y(South), 128=-X, 192=-Y(North))
    wad_ang = p1[2] % 360
    rad = math.radians(wad_ang)
    vx, vy = math.cos(rad), math.sin(rad)
    # In xform: if not rot -> (vx, -vy); if rot -> (vy, -vx)
    fx, fy = (vy, -vx) if rot else (vx, -vy)
    start_ang = round(math.atan2(fy, fx) * 256.0 / (2.0 * math.pi)) & 255
    # Snap to nearest multiple of 4 so turning aligns cleanly
    start_ang = (round(start_ang / 4) * 4) & 255

    # Paint doors & exits across full linedef span (fixes bypassable half-doors)
    exits = []
    for v1, v2, flags, spec, tag, rside, lside in lines:
        if spec not in EXIT_SPECIALS and spec not in DOOR_SPECIALS:
            continue
        wx1, wy1 = xverts[v1]
        wx2, wy2 = xverts[v2]
        seg_len = math.hypot(wx2 - wx1, wy2 - wy1)
        steps = max(2, math.ceil(seg_len / (cell * 0.25)))
        rx1, ry1 = verts[v1]
        rx2, ry2 = verts[v2]
        if spec in EXIT_SPECIALS:
            seen_cells = set()
            for k in range(steps):
                t = (k + 0.5) / steps
                gx, gy = to_grid(rx1 + t * (rx2 - rx1), ry1 + t * (ry2 - ry1))
                if (gx, gy) not in seen_cells:
                    seen_cells.add((gx, gy))
                    grid[gy][gx] = T_EXIT
                    exits.append((gx, gy))
        else:
            door_cells = []
            for k in range(steps):
                t = 0.15 + 0.70 * (k + 0.5) / steps
                gx, gy = to_grid(rx1 + t * (rx2 - rx1), ry1 + t * (ry2 - ry1))
                if (gx, gy) not in door_cells:
                    door_cells.append((gx, gy))
            painted = False
            for gx, gy in door_cells:
                if (gx, gy) != (px, py) and grid[gy][gx] in (T_EMPTY, T_DOOR):
                    grid[gy][gx] = T_DOOR
                    painted = True
            if not painted:
                gx, gy = to_grid((rx1 + rx2) * 0.5, (ry1 + ry2) * 0.5)
                if (gx, gy) != (px, py) and grid[gy][gx] != T_EXIT:
                    grid[gy][gx] = T_DOOR

    # Filter out stray/decorative doors that don't touch at least 2 walkable/door cells
    for gy in range(1, H - 1):
        for gx in range(1, W - 1):
            if grid[gy][gx] == T_DOOR:
                nbr_open = sum(
                    1 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                    if grid[gy + dy][gx + dx] in (T_EMPTY, T_DOOR)
                )
                if nbr_open < 2:
                    grid[gy][gx] = T_STONE

    # Seal 2-wide/3-wide doorway gaps beside T_DOOR so doors cannot be walked around
    solid_tiles = (T_STONE, T_BRICK, T_TECH, T_HELL, T_DOOR)
    for _ in range(3):
        changed = False
        for gy in range(1, H - 1):
            for gx in range(1, W - 1):
                if grid[gy][gx] != T_DOOR:
                    continue
                # Vertical doorway spanning E-W passage
                if grid[gy][gx - 1] == T_EMPTY and grid[gy][gx + 1] == T_EMPTY:
                    for dy in (-1, 1):
                        if grid[gy - dy][gx] in solid_tiles and 1 <= gy + dy < H - 1:
                            if grid[gy + dy][gx] == T_EMPTY and (gx, gy + dy) != (px, py):
                                if grid[gy + dy][gx - 1] == T_EMPTY and grid[gy + dy][gx + 1] == T_EMPTY:
                                    if 0 <= gy + 2 * dy < H and grid[gy + 2 * dy][gx] in solid_tiles:
                                        grid[gy + dy][gx] = T_DOOR
                                        changed = True
                                    elif 0 <= gy + 3 * dy < H and grid[gy + 2 * dy][gx] == T_EMPTY and grid[gy + 3 * dy][gx] in solid_tiles:
                                        if (gx, gy + 2 * dy) != (px, py) and grid[gy + 2 * dy][gx - 1] == T_EMPTY and grid[gy + 2 * dy][gx + 1] == T_EMPTY:
                                            grid[gy + dy][gx] = T_DOOR
                                            grid[gy + 2 * dy][gx] = T_DOOR
                                            changed = True
                # Horizontal doorway spanning N-S passage
                if grid[gy - 1][gx] == T_EMPTY and grid[gy + 1][gx] == T_EMPTY:
                    for dx in (-1, 1):
                        if grid[gy][gx - dx] in solid_tiles and 1 <= gx + dx < W - 1:
                            if grid[gy][gx + dx] == T_EMPTY and (gx + dx, gy) != (px, py):
                                if grid[gy - 1][gx + dx] == T_EMPTY and grid[gy + 1][gx + dx] == T_EMPTY:
                                    if 0 <= gx + 2 * dx < W and grid[gy][gx + 2 * dx] in solid_tiles:
                                        grid[gy][gx + dx] = T_DOOR
                                        changed = True
                                    elif 0 <= gx + 3 * dx < W and grid[gy][gx + 2 * dx] == T_EMPTY and grid[gy][gx + 3 * dx] in solid_tiles:
                                        if (gx + 2 * dx, gy) != (px, py) and grid[gy - 1][gx + 2 * dx] == T_EMPTY and grid[gy + 1][gx + 2 * dx] == T_EMPTY:
                                            grid[gy][gx + dx] = T_DOOR
                                            grid[gy][gx + 2 * dx] = T_DOOR
                                            changed = True
        if not changed:
            break

    # Remove protruding/open-room door stubs that don't actually span wall-to-wall
    while True:
        removed = False
        for gy in range(1, H - 1):
            for gx in range(1, W - 1):
                if grid[gy][gx] != T_DOOR:
                    continue
                ew_sealed = grid[gy][gx - 1] in solid_tiles and grid[gy][gx + 1] in solid_tiles
                ns_sealed = grid[gy - 1][gx] in solid_tiles and grid[gy + 1][gx] in solid_tiles
                if not ew_sealed and not ns_sealed:
                    grid[gy][gx] = T_EMPTY
                    removed = True
        if not removed:
            break

    # Ensure at least one exit cell is reachable from (px, py) by carving a 1-cell doorway if blocked
    vis = bfs_from(grid, px, py)
    def exit_adj_vis(vset):
        return [
            (ex, ey) for (ex, ey) in exits
            if any((ex + dx, ey + dy) in vset for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        ]

    if not exit_adj_vis(vis) and exits:
        # Carve shortest Manhattan path from closest exit to vis
        best = min(
            ((abs(ex - vx0) + abs(ey - vy0), ex, ey, vx0, vy0)
             for (ex, ey) in exits for (vx0, vy0) in vis),
            key=lambda t: t[0]
        )
        _, ex, ey, vx0, vy0 = best
        cx, cy = vx0, vy0
        while abs(cx - ex) + abs(cy - ey) > 1:
            if abs(ex - cx) >= abs(ey - cy):
                cx += 1 if ex > cx else -1
            else:
                cy += 1 if ey > cy else -1
            if grid[cy][cx] not in (T_EMPTY, T_DOOR, T_EXIT):
                grid[cy][cx] = T_EMPTY
        vis = bfs_from(grid, px, py)

    assert exit_adj_vis(vis), f"{map_name}: exit still unreachable!"

    # Mark secret walls: look for sector_type == 9 cells bordering reachable space,
    # or convert 1-2 alcove entrances into T_SECRET (7).
    secret_walls = []
    for gy in range(1, H - 1):
        for gx in range(1, W - 1):
            si = cell_sec[gy][gx]
            if si >= 0 and secs[si][5] == 9 and grid[gy][gx] == T_EMPTY and (gx, gy) in vis:
                # Check if this cell has a wall neighbor separating it or is itself a narrow entrance
                open_nbrs = [(gx + dx, gy + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                             if grid[gy + dy][gx + dx] == T_EMPTY]
                if len(open_nbrs) <= 2 and (gx, gy) != (px, py):
                    grid[gy][gx] = T_SECRET
                    secret_walls.append((gx, gy))
                    if len(secret_walls) >= 2:
                        break
        if len(secret_walls) >= 2:
            break

    # Guarantee at least 1 secret alcove per level (find a wall adjacent to reachable empty space with another empty/carvable cell behind it)
    if not secret_walls:
        for gy in range(2, H - 2):
            for gx in range(2, W - 2):
                if grid[gy][gx] in (T_STONE, T_BRICK, T_TECH, T_HELL):
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        fx0, fy0 = gx - dx, gy - dy
                        bx0, by0 = gx + dx, gy + dy
                        if (fx0, fy0) in vis and grid[fy0][fx0] == T_EMPTY:
                            if 1 <= bx0 < W - 1 and 1 <= by0 < H - 1 and grid[by0][bx0] in (T_STONE, T_BRICK, T_TECH, T_HELL):
                                grid[gy][gx] = T_SECRET
                                grid[by0][bx0] = T_EMPTY
                                secret_walls.append((gx, gy))
                                break
                if secret_walls:
                    break
            if secret_walls:
                break

    # Smooth stray 1-cell dead-end alcoves (preserving secret sectors and door/exit/secret neighbors)
    wall_tiles = (T_STONE, T_BRICK, T_TECH, T_HELL)
    while True:
        smoothed = False
        for gy in range(1, H - 1):
            for gx in range(1, W - 1):
                if grid[gy][gx] != T_EMPTY or (gx, gy) == (px, py):
                    continue
                si = cell_sec[gy][gx]
                if si >= 0 and secs[si][5] == 9:
                    continue
                nbrs = [grid[gy + dy][gx + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                if any(n in (T_DOOR, T_EXIT, T_SECRET) for n in nbrs):
                    continue
                if sum(1 for n in nbrs if n in wall_tiles) == 3 and sum(1 for n in nbrs if n == T_EMPTY) == 1:
                    grid[gy][gx] = T_STONE
                    smoothed = True
        if not smoothed:
            break

    # Re-run BFS and clean up unreachable open cells -> solid walls
    vis = bfs_from(grid, px, py)
    for gy in range(1, H - 1):
        for gx in range(1, W - 1):
            if grid[gy][gx] in (T_EMPTY, T_DOOR) and (gx, gy) not in vis:
                grid[gy][gx] = T_STONE

    # Enforce outer border solid walls
    for gx in range(W):
        grid[0][gx] = T_STONE
        grid[H - 1][gx] = T_STONE
    for gy in range(H):
        grid[gy][0] = T_STONE
        grid[gy][W - 1] = T_STONE

    # Classify wall textures (1..4) for solid cells adjacent to open cells using nearest linedef
    for gy in range(H):
        for gx in range(W):
            if grid[gy][gx] in (T_STONE, T_BRICK, T_TECH, T_HELL):
                adj_open = any(
                    0 <= gx + dx < W and 0 <= gy + dy < H and grid[gy + dy][gx + dx] in (T_EMPTY, T_DOOR, T_EXIT, T_SECRET)
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                )
                if adj_open and tex_segments:
                    wx = minx + (gx - 0.5) * cell
                    wy = miny + (gy - 0.5) * cell
                    best_tex = min(tex_segments, key=lambda s: point_seg_dist2(wx, wy, s[0], s[1], s[2], s[3]))[4]
                    grid[gy][gx] = best_tex

    open_cells = [(gx, gy) for gy in range(1, H - 1) for gx in range(1, W - 1) if grid[gy][gx] == T_EMPTY]
    assert len(open_cells) >= 200, f"{map_name}: too few open cells ({len(open_cells)})"

    def nearest_open(gx, gy, used, want_sec=-1):
        if (gx, gy) in vis and grid[gy][gx] == T_EMPTY and (gx, gy) not in used:
            return (gx, gy)
        cands = [c for c in open_cells if c not in used]
        if not cands:
            return None
        d2 = lambda c: (c[0] - gx) ** 2 + (c[1] - gy) ** 2
        if want_sec >= 0:
            same = [c for c in cands if cell_sec[c[1]][c[0]] == want_sec]
            if same:
                best_s = min(same, key=d2)
                if d2(best_s) <= 36:
                    return best_s
            adj_secs = sec_adj.get(want_sec, ())
            if adj_secs:
                adj = [c for c in cands if cell_sec[c[1]][c[0]] in adj_secs]
                if adj:
                    best_a = min(adj, key=d2)
                    if d2(best_a) <= 36:
                        return best_a
        return min(cands, key=d2)

    used_cells = {(px, py)}

    # Extract enemies (<= 16)
    raw_mobs = []
    for tx, ty, tang, ttype, tflags in things:
        if ttype in WAD_ENEMIES:
            gx, gy = to_grid(tx, ty)
            dist2 = (gx - px) ** 2 + (gy - py) ** 2
            if dist2 < 4:
                continue  # Don't spawn directly on top of player start
            skill_mask = tflags & 0x07
            if skill_mask == 0:
                skill_mask = 0x07
            want_sec = sector_at(*xform(tx, ty))
            raw_mobs.append((dist2, gx, gy, WAD_ENEMIES[ttype], skill_mask, want_sec))

    # Evenly sample up to 16 enemies across distance spread (always keeping a couple close ones!)
    raw_mobs.sort(key=lambda m: m[0])
    if len(raw_mobs) > 16:
        step = len(raw_mobs) / 16.0
        sampled = [raw_mobs[int(i * step)] for i in range(16)]
    else:
        sampled = raw_mobs

    mobs = []
    for _, gx, gy, mtype, smask, want_sec in sampled:
        pos = nearest_open(gx, gy, used_cells, want_sec)
        if pos is None:
            continue
        used_cells.add(pos)
        mobs.append((pos[0], pos[1], mtype, smask))

    # Ensure at least 6 mobs spawn on Easy (skill bit 0)
    easy_count = sum(1 for m in mobs if m[3] & 1)
    for i in range(len(mobs)):
        if easy_count >= 6:
            break
        if not (mobs[i][3] & 1):
            mobs[i] = (mobs[i][0], mobs[i][1], mobs[i][2], mobs[i][3] | 1)
            easy_count += 1

    # Extract pickups (<= 16)
    raw_picks = []
    for tx, ty, tang, ttype, tflags in things:
        if ttype in WAD_PICKS:
            gx, gy = to_grid(tx, ty)
            want_sec = sector_at(*xform(tx, ty))
            raw_picks.append(((gx - px) ** 2 + (gy - py) ** 2, gx, gy, WAD_PICKS[ttype], want_sec))

    raw_picks.sort(key=lambda p: p[0])
    if len(raw_picks) > 16:
        step = len(raw_picks) / 16.0
        sampled_p = [raw_picks[int(i * step)] for i in range(16)]
    else:
        sampled_p = raw_picks

    picks = []
    for _, gx, gy, ptype, want_sec in sampled_p:
        pos = nearest_open(gx, gy, used_cells, want_sec)
        if pos is None:
            continue
        used_cells.add(pos)
        picks.append((pos[0], pos[1], ptype))

    # Ensure at least 2 medkits, 2 ammo, 1 armor
    for req_type, req_min in ((2, 2), (3, 2), (4, 1)):
        cnt = sum(1 for p in picks if p[2] == req_type)
        while cnt < req_min and len(picks) < 16:
            pos = nearest_open(px + 2, py, used_cells)
            if pos is None:
                break
            used_cells.add(pos)
            picks.append((pos[0], pos[1], req_type))
            cnt += 1

    return {
        "name": map_name,
        "grid": grid,
        "start_x": px,
        "start_y": py,
        "start_ang": start_ang,
        "mobs": mobs,
        "picks": picks,
        "num_secrets": len(secret_walls),
        "open_count": len(open_cells),
        "exits": exit_adj_vis(vis),
    }


def convert_wad_levels(wad_path=DEFAULT_WAD):
    with open(wad_path, "rb") as fh:
        lumps = load_wad_lumps(fh)
        return [convert_single_map(fh, lumps, m) for m in ("E1M1", "E1M2", "E1M3")]


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--wad", default=DEFAULT_WAD)
    args = ap.parse_args()
    levels = convert_wad_levels(args.wad)
    chmap = {0: ".", 1: "#", 2: "#", 3: "#", 4: "#", 5: "S", 6: "D", 7: "E"}
    for lv in levels:
        print(f"\n=== {lv['name']} === start=({lv['start_x']},{lv['start_y']}) ang={lv['start_ang']} "
              f"open={lv['open_count']} mobs={len(lv['mobs'])} picks={len(lv['picks'])} secrets={lv['num_secrets']} exits={lv['exits']}")
        mob_set = {(m[0], m[1]): m[2] for m in lv["mobs"]}
        pk_set = {(p[0], p[1]): p[2] for p in lv["picks"]}
        for y, row in enumerate(lv["grid"]):
            out = []
            for x, t in enumerate(row):
                if (x, y) == (lv["start_x"], lv["start_y"]):
                    out.append("@")
                elif (x, y) in mob_set:
                    out.append("PZI"[mob_set[(x, y)]])
                elif (x, y) in pk_set:
                    out.append({2: "+", 3: "a", 4: "R"}[pk_set[(x, y)]])
                else:
                    out.append(chmap.get(t, "?"))
            print("  " + "".join(out))
