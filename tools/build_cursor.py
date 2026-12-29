"""Draws the mouse pointer. Run: python3 tools/build_cursor.py"""
import math
import os
import cairocffi as cairo

SIZE = 48
INK = (0.05, 0.03, 0.12)
BRASS = (1.0, 0.78, 0.40)

s = cairo.ImageSurface(cairo.FORMAT_ARGB32, SIZE, SIZE)
c = cairo.Context(s)
c.translate(SIZE / 2, SIZE / 2)
c.set_line_join(cairo.LINE_JOIN_ROUND)
c.set_line_cap(cairo.LINE_CAP_ROUND)
for width, color in ((7.5, INK), (3.2, BRASS)):
    c.set_source_rgb(*color)
    c.set_line_width(width)
    for k in range(4):                          # a ring in four pieces
        a = k * math.pi / 2 + math.pi / 4
        c.arc(0, 0, 15.5, a - 0.52, a + 0.52)
        c.stroke()
for width, color in ((5.0, INK), (0, BRASS)):   # a diamond in the middle
    c.move_to(0, -6); c.line_to(5, 0); c.line_to(0, 6); c.line_to(-5, 0); c.close_path()
    c.set_source_rgb(*color)
    if width:
        c.set_line_width(width); c.stroke()
    else:
        c.fill()
s.write_to_png(os.path.join(os.path.dirname(__file__), "..", "ui", "cursor.png"))
