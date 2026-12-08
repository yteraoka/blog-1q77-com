#!/usr/bin/env python3
"""tcardgen 互換の OGP 画像 (cover.png) を Pillow で生成する。

tcardgen (Go) をビルドできない環境向け。tcardgen/tcardgen.yaml の
レイアウト設定と tcardgen/template.png, tcardgen/fonts/kintosans を使い、
記事の front matter (title / categories / tags / author / date) から描画する。

Usage: python3 tcardgen/ogp.py content/posts/xxx/index.md [-c tcardgen/tcardgen.yaml]
"""
import argparse
import datetime as dt
import os
import re
import sys

import yaml
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_DIR = os.path.join(ROOT, "tcardgen", "fonts", "kintosans")


def font(style, size):
    return ImageFont.truetype(os.path.join(FONT_DIR, f"KintoSans-{style}.ttf"), size)


def front_matter(path):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    m = re.match(r"^---\s*\n(.*?)\n---\s*\n", text, re.S)
    if not m:
        sys.exit(f"{path}: YAML front matter not found")
    return yaml.safe_load(m.group(1))


def tokens(text):
    # ASCII の単語は分割せず、それ以外 (日本語など) は 1 文字ずつ折り返し可能にする
    return re.findall(r"[A-Za-z0-9_.,:;!?'\"()\-/+&@#%]+|\s+|.", text)


def wrap(draw, text, fnt, max_width):
    lines, cur = [], ""
    for tok in tokens(text):
        trial = cur + tok
        if cur and draw.textlength(trial, font=fnt) > max_width:
            lines.append(cur.rstrip())
            cur = tok.lstrip()
        else:
            cur = trial
    if cur.strip():
        lines.append(cur.rstrip())
    return lines


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("markdown")
    ap.add_argument("-c", "--config", default=os.path.join(ROOT, "tcardgen", "tcardgen.yaml"))
    ap.add_argument("-o", "--output")
    args = ap.parse_args()

    with open(args.config, encoding="utf-8") as f:
        cfg = yaml.safe_load(f)
    fm = front_matter(args.markdown)
    out = args.output or os.path.join(os.path.dirname(args.markdown), "cover.png")

    img = Image.open(os.path.join(ROOT, cfg["template"])).convert("RGBA")
    draw = ImageDraw.Draw(img)

    # category
    c = cfg["category"]
    cats = fm.get("categories") or []
    if cats:
        draw.text((c["start"]["px"], c["start"]["py"]), str(cats[0]),
                  font=font(c["fontStyle"], c["fontSize"]), fill=c["fgHexColor"])

    # title
    t = cfg["title"]
    tf = font(t["fontStyle"], t["fontSize"])
    y = t["start"]["py"]
    for line in wrap(draw, str(fm["title"]), tf, t["maxWidth"]):
        draw.text((t["start"]["px"], y), line, font=tf, fill=t["fgHexColor"])
        y += t["fontSize"] + t["lineSpacing"]

    # info: author - date
    i = cfg["info"]
    date = fm.get("date")
    if isinstance(date, str):
        date = dt.datetime.fromisoformat(date)
    parts = [p for p in [fm.get("author"), date.strftime("%Y-%m-%d") if date else None] if p]
    draw.text((i["start"]["px"], i["start"]["py"]), i["separator"].join(parts),
              font=font(i["fontStyle"], i["fontSize"]), fill=i["fgHexColor"])

    # tags (右寄せのボックス)
    g = cfg["tags"]
    gf = font(g["fontStyle"], g["fontSize"])
    pad = g["boxPadding"]
    boxes = []
    for tag in fm.get("tags") or []:
        tag = str(tag)
        w = draw.textlength(tag, font=gf) + pad["left"] + pad["right"]
        boxes.append((tag, w))
    x = g["start"]["px"] - sum(w for _, w in boxes) - g["boxSpacing"] * max(len(boxes) - 1, 0)
    top = g["start"]["py"]
    h = g["fontSize"] + pad["top"] + pad["bottom"]
    for tag, w in boxes:
        draw.rectangle([x, top, x + w, top + h], fill=g["bgHexColor"])
        draw.text((x + pad["left"], top + pad["top"]), tag, font=gf, fill=g["fgHexColor"])
        x += w + g["boxSpacing"]

    img.convert("RGB").save(out, "PNG")
    print(out)


if __name__ == "__main__":
    main()
