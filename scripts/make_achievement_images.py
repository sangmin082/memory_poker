#!/usr/bin/env python3
"""업적 그림(1024×1024)을 그린다. 단계 지도의 붉은 도장과 같은 모양이다."""
import math
import os
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "assets", "gamecenter")
FONT = "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"
PAPER, INK, RED, GOLD, SEA = "#F4F1E6", "#1B1E26", "#C6432B", "#CC9E33", "#2E6671"
S = 2048


def star(draw, cx, cy, r, fill):
    pts = [(cx + (r if i % 2 == 0 else r * 0.42) * math.sin(math.pi * i / 5),
            cy - (r if i % 2 == 0 else r * 0.42) * math.cos(math.pi * i / 5)) for i in range(10)]
    draw.polygon(pts, fill=fill)


def make(name, text, stars, color):
    base = Image.new("RGB", (S, S), PAPER)
    d = ImageDraw.Draw(base)
    # Game Center가 그림을 둥글게 자르므로 모든 것을 가운데 원 안에 둔다
    d.ellipse((90, 90, S - 90, S - 90), outline=INK, width=22)
    d.ellipse((138, 138, S - 138, S - 138), outline=INK, width=8)
    stamp = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    t = ImageDraw.Draw(stamp)
    box = (S // 2 - 520, S // 2 - 560, S // 2 + 520, S // 2 + 480)
    t.rounded_rectangle(box, 90, fill=color)
    t.rounded_rectangle((box[0] + 50, box[1] + 50, box[2] - 50, box[3] - 50), 58, outline=PAPER, width=14)
    size = {1: 760, 2: 640}.get(len(text), 430)
    t.text((S // 2, (box[1] + box[3]) // 2), text, font=ImageFont.truetype(FONT, size), fill=PAPER, anchor="mm")
    base.paste(stamp.rotate(5, resample=Image.BICUBIC), (0, 0), stamp.rotate(5, resample=Image.BICUBIC))
    d = ImageDraw.Draw(base)
    for i in range(stars):
        star(d, S // 2 + (i - (stars - 1) / 2) * 210, S // 2 + 660, 92, GOLD)
    base.resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, name + ".png"), optimize=True)


os.makedirs(OUT, exist_ok=True)
make("firststage", "1", 1, RED)
for i, cards in enumerate([3, 4, 6, 8, 12, 16], 1):
    make(f"gate{i}", str(cards), 3, RED)
make("streak7", "7", 0, INK)
make("streak30", "30", 0, INK)
make("perfectpuzzle", "A", 3, SEA)
make("hardwin", "K", 2, SEA)
