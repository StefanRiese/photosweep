#!/usr/bin/env python3
"""Draws Support/AppIcon.icns from Support/AppIcon.svg. Needs librsvg (GObject), pycairo and Pillow."""
from pathlib import Path

import cairo
import gi
from PIL import Image

gi.require_version("Rsvg", "2.0")
from gi.repository import Rsvg  # noqa: E402

support = Path(__file__).resolve().parent.parent / "Support"
svg = Rsvg.Handle.new_from_file(str(support / "AppIcon.svg"))


def draw(size):
    surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
    area = Rsvg.Rectangle()
    area.x = area.y = 0
    area.width = area.height = size
    svg.render_document(cairo.Context(surface), area)
    surface.flush()
    return Image.frombuffer("RGBa", (size, size), bytes(surface.get_data()), "raw", "BGRa",
                            surface.get_stride(), 1).convert("RGBA")


sizes = [draw(s) for s in (1024, 512, 256, 128, 64, 32, 16)]
sizes[0].save(support / "AppIcon.icns", append_images=sizes[1:])
