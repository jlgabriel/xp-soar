"""Write XP-Soar 7's 3D unit, XPSoar7/3D/XPSoar7.obj and its texture, with build_obj.py's case, knobs and letters.

    python build_obj7.py [FOLDER]

One size: a 7 inch screen, 91.5 x 152.5 mm, 480 x 800 pixels. Its touch areas are the script's own (screen.lua, touched):
the strip, the map, the figures, and three below, which on the lists' pages are buttons.
"""
import sys
from pathlib import Path

from build_obj import HELD, NITS, idx, knob, save, turning, unit

W, H = 480, 800
SW, SH = 0.0915, 0.1525
TOUCHES = (  # name, what the hand reads, and its pixels: left, bottom, right, top
    ("strip", "Back to the active point", (0, 700, W, H)), ("map", "Map: ground or plain", (0, 270, W, 700)),
    ("figures", "Next figures", (0, 90, W, 270)),
    ("left", "Next figures, or the left button", (0, 0, W / 3, 90)),
    ("middle", "Next figures, or the middle button", (W / 3, 0, 2 * W / 3, 90)),
    ("right", "Next figures, or the right button", (2 * W / 3, 0, W, 90)),
)


def area(left, bottom, right, top):
    def corners(sw, sh, z):
        x0, y0, x1, y1 = (left / W - 0.5) * sw, (bottom / H - 0.5) * sh, (right / W - 0.5) * sw, (top / H - 0.5) * sh
        return [(x0, y0, z), (x0, y1, z), (x1, y1, z), (x1, y0, z)]
    return corners


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "XPSoar7" / "3D"
    knob()
    knob_idx = len(idx)
    (start, case, screen, _), words, tall, at = unit(SW, SH, [area(*px) for _, _, px in TOUCHES])
    body = ["ANIM_begin", f"# GROWN {(tall - HELD) / 2:.6f}", f"TRIS\t{start} {case - start}",
            f"ATTR_cockpit_device\txpsoar7_display_1\t1\t-1\t1\t{NITS}",
            f"TRIS\t{case} {screen - case}", "ATTR_no_cockpit", "ATTR_draw_disable"]
    for i, (name, words_, _) in enumerate(TOUCHES):
        body += [f"ATTR_manip_command\tbutton\txpsoar7/touch_{name}\t{words_}", f"TRIS\t{screen + 6 * i} 6"]
    save(out, "XPSoar7", [*body, "ATTR_manip_none", "ATTR_draw_enable", *turning(words, at, knob_idx, "xpsoar7"), "ANIM_end"])


if __name__ == "__main__":
    main()
