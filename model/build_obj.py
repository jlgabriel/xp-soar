"""Write XP-Soar's 3D unit, XPSoar/3D/XPSoar.obj and its texture: our own model, no exporter.

    python build_obj.py [FOLDER]

The screen set 1 mm in a case, in three sizes named by the inches of the screen's diagonal: 43, 54 and 65. All
have the same rounded case with a knob in each corner: knobs, words and the frame beside the screen are for the hand and the
eye, and stay as large in each. All are in the one object, which shows the one the dataref xpsoar/size names. Metres; the
origin is the middle of the case's back, x right, y up, +z towards the pilot. Each has a line `# GROWN`, half of its height
over HELD, for the installer to move it up or down.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "XPSoar" / "3D"
SW, SH = 0.066, 0.088   # the 43's screen, 3:4 as its 480 x 640 pixels
SIZES = {43: 1.0, 54: 1.25, 65: 1.5}
HELD = 0.096            # the height the mounts were made for, the first 43's: they keep its upper or its lower edge
DEPTH, BEVEL = 0.010, 0.0015
NITS = 2500             # the screen's full brightness

# A knob: corner (left or right, down or up), its word, its commands clockwise and
# back, and the dataref with its place, 0 to 11, one step of 30 degrees each. At -1 the knob and its word are
# not there: MC, in a glider whose own instruments set the MacCready.
SIDE, STRIP, ROUND = 0.0075, 0.0165, 0.009  # beside the screen, above and below it, the corners
KNOB_IN, KNOB_R, KNOB_H = 0.0078, 0.0062, 0.0092
KNOBS = (((-1, 1), "PAGE", "page_next", "page_prev", "knob_page"),
         ((1, 1), "ZOOM", "map_closer", "map_wider", "knob_zoom"),
         ((-1, -1), "POINT", "point_next", "point_prev", "knob_point"),
         ((1, -1), "MC", "mc_up", "mc_down", "knob_mc"))
CAP, STROKE = 0.0027, 0.00056               # the words' height and the width of their lines

# The texture. X-Plane adds the screen's light to the object's own texture under it, so all that lies under
# the screen is one dark colour: anything else there shows through. The other colours are in a strip on the
# left that the screen leaves out, with a margin on both sides for when X-Plane blurs the texture from afar.
TEX_W, TEX_H = 2048, 64
STRIP_PX, FROM_PX, TO_PX = 4, 12, 2044      # the strip; what the screen takes: 4 of its 480 pixels are lost
SCREEN_UV = [(FROM_PX / TEX_W, 0), (FROM_PX / TEX_W, 1), (TO_PX / TEX_W, 1), (TO_PX / TEX_W, 0)]
COLOURS = ((5, 5, 6), (15, 15, 16), (192, 198, 205))
CASE = (0.5, 0.5)
GLASS, KNOB, LIGHT = [(STRIP_PX / 2 / TEX_W, 1 - (8 + 16 * i) / TEX_H) for i in range(3)]

verts, idx = [], []


def quad(pts, uvs):
    """Four corners, clockwise seen from the front (X-Plane's winding)."""
    a, b, c = (np.array(p) for p in pts[:3])
    n = np.cross(c - a, b - a)
    n = n / np.linalg.norm(n)
    k = len(verts)
    verts.extend((*p, *n, *uv) for p, uv in zip(pts, uvs))
    idx.extend(k + i for i in (0, 1, 2, 0, 2, 3))


def rect(w, h, z):
    """Corners clockwise from the front: lower left, upper left, upper right, lower right."""
    return [(-w / 2, -h / 2, z), (-w / 2, h / 2, z), (w / 2, h / 2, z), (w / 2, -h / 2, z)]


def rounded(w, h, r, z, x0=0.0, y0=0.0, n=6):
    """A rectangle with round corners, clockwise from the front."""
    out = []
    for sx, sy, start in ((1, -1, 0), (-1, -1, 270), (-1, 1, 180), (1, 1, 90)):
        for i in range(n + 1):
            a = math.radians(start - 90 * i / n)
            out.append((x0 + sx * (w / 2 - r) + r * math.cos(a), y0 + sy * (h / 2 - r) + r * math.sin(a), z))
    return out


def wall(outer, inner, uv):
    """Between two outlines of as many points."""
    for i in range(len(outer)):
        j = (i + 1) % len(outer)
        quad([outer[i], outer[j], inner[j], inner[i]], [uv] * 4)


def lid(outline, uv):
    """A flat face, seen from the front: from its middle, so that teeth do no harm."""
    k, n = len(verts), len(outline)
    middle = tuple(sum(p[i] for p in outline) / n for i in range(3))
    verts.extend((*p, 0.0, 0.0, 1.0, *uv) for p in (middle, *outline))
    for i in range(n):
        idx.extend((k, k + 1 + i, k + 1 + (i + 1) % n))


def toothed(r, z):
    """A knob's outline round 0, 0, clockwise: 24 teeth."""
    out = []
    for i in range(96):
        a = -2 * math.pi * (i + 0.5) / 96
        q = r if i // 2 % 2 else r - 0.0005
        out.append((q * math.cos(a), q * math.sin(a), z))
    return out


def knob():
    """A knob on the case's face, round its own axis."""
    low, high = DEPTH, DEPTH + KNOB_H
    wall(toothed(KNOB_R, low), toothed(KNOB_R, high - 0.0012), KNOB)
    top = [(x * 0.86, y * 0.86, high) for x, y, _ in toothed(KNOB_R, high)]
    wall(toothed(KNOB_R, high - 0.0012), top, KNOB)
    lid(top, KNOB)
    lid([(x, y + 0.0030, high + 0.0002) for x, y, _ in rect(0.0008, 0.0036, 0.0)], LIGHT)


def arc(x, y, rx, ry, start, end, n=12):
    return [(x + rx * math.cos(math.radians(start + (end - start) * i / n)),
             y + ry * math.sin(math.radians(start + (end - start) * i / n))) for i in range(n + 1)]


# Our own letters, as lines: width, and one path or more. The height is 1.
LETTERS = {
    "A": (0.72, [(0, 0), (0.36, 1), (0.72, 0)], [(0.12, 0.33), (0.60, 0.33)]),
    "C": (0.74, arc(0.42, 0.5, 0.42, 0.5, 45, 315)),
    "E": (0.55, [(0.55, 1), (0, 1), (0, 0), (0.55, 0)], [(0, 0.52), (0.47, 0.52)]),
    "G": (0.78, arc(0.42, 0.5, 0.42, 0.5, 45, 328) + [(0.78, 0.47), (0.46, 0.47)]),
    "I": (0.0, [(0, 0), (0, 1)]),
    "M": (0.84, [(0, 0), (0, 1), (0.42, 0.3), (0.84, 1), (0.84, 0)]),
    "N": (0.68, [(0, 0), (0, 1), (0.68, 0), (0.68, 1)]),
    "O": (0.84, arc(0.42, 0.5, 0.42, 0.5, 0, 360, 16)),
    "P": (0.56, [(0, 0), (0, 1)] + arc(0.29, 0.73, 0.27, 0.27, 90, -90, 8) + [(0, 0.46)]),
    "T": (0.68, [(0, 1), (0.68, 1)], [(0.34, 1), (0.34, 0)]),
    "Z": (0.64, [(0, 1), (0.64, 1), (0, 0), (0.64, 0)]),
}
APART = 0.40  # between two letters


def write(word, side, x, y, z):
    """A word on the case, its middle at height y: it ends at x (side 1) or starts there (-1)."""
    long = sum(LETTERS[c][0] for c in word) + APART * (len(word) - 1)
    x -= (long * CAP + STROKE / 2) if side > 0 else -STROKE / 2
    for c in word:
        wide, *paths = LETTERS[c]
        for path in paths:
            pts = [(x + a * CAP, y + (b - 0.5) * CAP) for a, b in path]
            for px, py in pts:  # round ends and joints
                lid([(px + STROKE / 2 * math.cos(-i * math.pi / 4), py + STROKE / 2 * math.sin(-i * math.pi / 4), z)
                     for i in range(8)], LIGHT)
            for (ax, ay), (bx, by) in zip(pts, pts[1:]):
                d = STROKE / 2 / math.hypot(bx - ax, by - ay)
                u, v = -(by - ay) * d, (bx - ax) * d
                quad([(ax - u, ay - v, z), (ax + u, ay + v, z), (bx + u, by + v, z), (bx - u, by - v, z)], [LIGHT] * 4)
        x += (wide + APART) * CAP


def draw_texture():
    a = np.full((TEX_H, TEX_W, 3), (22, 22, 24), "u1")
    for i, c in enumerate(COLOURS):
        a[16 * i:16 * (i + 1), :STRIP_PX] = c
    return Image.fromarray(a, "RGB")


def unit(sw, sh, touches=(rect,)):
    """One unit round a screen of sw x sh: where case, screen and touch start and touch ends; where the four words
    start and the last ends; its height; and the knobs' place. touches: the areas for a click or a VR hand, each a
    function of sw, sh and z giving its corners."""
    cw, ch = sw + 2 * SIDE, sh + 2 * STRIP
    start = len(idx)
    out = [rounded(cw, ch, ROUND, 0.0), rounded(cw, ch, ROUND, DEPTH - BEVEL),
           rounded(cw - BEVEL, ch - BEVEL, ROUND - BEVEL / 2, DEPTH - BEVEL / 3),
           rounded(cw - 3 * BEVEL, ch - 3 * BEVEL, ROUND - 1.5 * BEVEL, DEPTH)]
    for a, b in zip(out, out[1:]):
        wall(a, b, CASE)
    lid(out[-1], CASE)  # whole: the glass and the screen lie on it
    lid(rounded(sw + 0.005, sh + 0.004, 0.0015, DEPTH + 0.0002), GLASS)
    kx, ky = cw / 2 - KNOB_IN, ch / 2 - KNOB_IN
    case = len(idx)
    quad(rect(sw, sh, DEPTH + 0.0004), SCREEN_UV)
    screen = len(idx)
    for area in touches:
        quad(area(sw, sh, DEPTH + 0.0006), [CASE] * 4)  # not drawn
    end = len(idx)
    words = []
    for (sx, sy), word, *_ in KNOBS:
        words.append(len(idx))
        write(word, sx, sx * (kx - KNOB_R - 0.0028), sy * ky, DEPTH + 0.0001)
    return (start, case, screen, end), [*words, len(idx)], ch, (kx, ky)


def turning(words, at, knob_idx, names="xpsoar"):
    """The four knobs: each turns with its dataref, and answers the wheel, a click and the VR hand."""
    out = []
    for i, ((sx, sy), word, clockwise, back, ref) in enumerate(KNOBS):
        out += ["ANIM_begin", f"ANIM_hide -1.5 -0.5 {names}/{ref}", f"TRIS\t{words[i]} {words[i + 1] - words[i]}",
                "ANIM_trans {0:.6f} {1:.6f} 0 {0:.6f} {1:.6f} 0".format(sx * at[0], sy * at[1]),
                f"ANIM_rotate 0 0 1 0 -360 0 12 {names}/{ref}", "ANIM_keyframe_loop 12",
                f"ATTR_manip_command_switch_left_right\trotate_medium\t{names}/{clockwise}\t{names}/{back}\t{word}",
                f"TRIS\t0 {knob_idx}", "ATTR_manip_none", "ANIM_end"]
    return out


def save(out, name, body):
    """The object and its texture, from what has been put in verts and idx."""
    lines = ["I", "800", "OBJ", "", "GLOBAL_cockpit_lit", f"TEXTURE\t{name}.png",
             f"POINT_COUNTS\t{len(verts)}\t0\t0\t{len(idx)}", ""]
    lines += ["VT\t" + "\t".join(f"{x:.6f}" for x in v) for v in verts]
    lines += [f"IDX\t{i}" for i in idx]
    lines += ["", "# MOUNT_BEGIN", *body, "# MOUNT_END", ""]
    out.mkdir(parents=True, exist_ok=True)
    (out / f"{name}.obj").write_text("\n".join(lines), encoding="ascii", newline="\n")
    draw_texture().save(out / f"{name}.png")
    print(len(verts), "vertices,", len(idx) // 3, "triangles")


def main():
    knob()  # one for all
    knob_idx = len(idx)
    body = []
    for size, k in SIZES.items():
        (start, case, screen, end), words, tall, at = unit(SW * k, SH * k)
        # Without the script the dataref reads 0, and the first size is the one that shows.
        body += ["ANIM_begin", *(["ANIM_hide 53.5 65.5 xpsoar/size"] if size == 43 else
                                 ["ANIM_hide -1 100 xpsoar/size", f"ANIM_show {size - 0.5} {size + 0.5} xpsoar/size"]),
                 f"# GROWN {(tall - HELD) / 2:.6f}"]
        body += [f"TRIS\t{start} {case - start}",
                 f"ATTR_cockpit_device\txpsoar_display_1\t1\t-1\t1\t{NITS}",
                 f"TRIS\t{case} {screen - case}", "ATTR_no_cockpit",
                 "ATTR_draw_disable", "ATTR_manip_command\tbutton\txpsoar/page_next\tNext page",
                 f"TRIS\t{screen} {end - screen}", "ATTR_manip_none", "ATTR_draw_enable", *turning(words, at, knob_idx), "ANIM_end"]
    save(OUT, "XPSoar", body)


if __name__ == "__main__":
    main()
