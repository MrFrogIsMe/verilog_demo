"""Module photos for the wiring slides: docs/slides/deck/img/src/* -> docs/slides/deck/img/*.

The monitor gets a game screenshot (sim/snap/hero.png) on its screen, the laptop gets the
silhouette half of the web page (docs/slides/ref/jump_lines.png). Sources and licenses: img/CREDITS.md.
"""
import os
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "../../.."))
SRC, OUT = os.path.join(HERE, "img/src"), os.path.join(HERE, "img")


def fit_into(base, pic, box, bg=(12, 12, 14)):
    """Paste pic into box (l, t, r, b) of base, keeping aspect, bars filled with bg."""
    l, t, r, b = box
    w, h = r - l, b - t
    panel = Image.new("RGB", (w, h), bg)
    pic = pic.convert("RGB")
    s = min(w / pic.width, h / pic.height)
    pic = pic.resize((round(pic.width * s), round(pic.height * s)), Image.NEAREST)
    panel.paste(pic, ((w - pic.width) // 2, (h - pic.height) // 2))
    base.paste(panel, (l, t))


def main():
    mon = Image.open(os.path.join(SRC, "monitor.png")).convert("RGBA")
    flat = Image.new("RGBA", mon.size, (255, 255, 255, 255))
    flat.alpha_composite(mon)
    flat = flat.convert("RGB")
    fit_into(flat, Image.open(os.path.join(REPO, "sim/snap/hero.png")), (47, 39, 1233, 697))
    flat.save(os.path.join(OUT, "monitor_game.jpg"), quality=90)

    lap = Image.open(os.path.join(SRC, "laptop.jpg")).convert("RGB")
    web = Image.open(os.path.join(REPO, "docs/slides/ref/jump_lines.png"))
    web = web.crop((web.width // 2, 0, web.width, web.height))   # silhouette half only
    fit_into(lap, web, (196, 146, 1088, 574))
    lap.save(os.path.join(OUT, "laptop_web.jpg"), quality=90)

    for name in ("de10.jpg", "hc05.jpg", "ov7670.jpg"):
        Image.open(os.path.join(SRC, name)).convert("RGB").save(os.path.join(OUT, name), quality=90)
    # 實機接線照：從 2400x1800 的原圖（已去 EXIF）裁出板子、鏡頭和藍牙模組
    board = Image.open(os.path.join(SRC, "board_photo.jpg")).convert("RGB")
    board.crop((629, 33, 2213, 1617)).save(os.path.join(OUT, "board_cam.jpg"), quality=90)
    print("photos ->", OUT)


if __name__ == "__main__":
    main()
