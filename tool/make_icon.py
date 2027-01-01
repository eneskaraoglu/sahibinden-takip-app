"""Uygulama simgesini çizer: mavi zemin üzerinde beyaz bir fiyat etiketi,
içinde aşağı inen basamaklı fiyat çizgisi.

Çalıştırma:  python tool/make_icon.py
Çıktılar assets/icon/ altına yazılır; ardından
  dart run flutter_launcher_icons
ile Android ve iOS simge dosyaları üretilir.
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "icon"
SIZE = 1024
SS = 4  # kenar yumuşatma için büyük çizip küçült

BG_TOP = (62, 124, 184)
BG_BOTTOM = (27, 62, 99)
TAG = (255, 255, 255)
ACCENT = (255, 179, 0)
TILT = -12  # derece; eksi = saat yönünde


def gradient(size):
    """Sol üstten sağ alta koyulaşan zemin."""
    ramp = Image.linear_gradient("L").resize((size * 2, size * 2))
    ramp = ramp.rotate(45, resample=Image.BICUBIC).crop(
        (size // 2, size // 2, size // 2 + size, size // 2 + size)
    )
    top = Image.new("RGB", (size, size), BG_TOP)
    bottom = Image.new("RGB", (size, size), BG_BOTTOM)
    return Image.composite(bottom, top, ramp)


def tag_layers(canvas, width):
    """Etiketin maskesini ve vurgu noktasının maskesini döndürür (canvas x canvas, 'L')."""
    c = canvas * SS
    w = width * SS
    h = w * 0.66
    ox = (c - w) / 2
    oy = (c - h) / 2

    def pt(x, y):
        return (ox + x * w, oy + y * w)

    mask = Image.new("L", (c, c), 0)
    d = ImageDraw.Draw(mask)

    # Gövde: sol ucu sivri, köşeleri yuvarlatılmış.
    r = 0.07 * w
    inset = r / w
    body = [
        pt(0.27, inset),
        pt(1 - inset, inset),
        pt(1 - inset, 0.66 - inset),
        pt(0.27, 0.66 - inset),
        pt(0.02 + inset, 0.33),
    ]
    d.polygon(body, fill=255)
    d.line(body + body[:2], fill=255, width=int(2 * r), joint="curve")

    # İp deliği.
    hx, hy = pt(0.185, 0.33)
    hr = 0.05 * w
    d.ellipse((hx - hr, hy - hr, hx + hr, hy + hr), fill=0)

    # Aşağı inen basamaklı fiyat çizgisi (etiketten oyulur).
    steps = [
        pt(0.36, 0.17),
        pt(0.52, 0.17),
        pt(0.52, 0.33),
        pt(0.68, 0.33),
        pt(0.68, 0.49),
        pt(0.80, 0.49),
    ]
    lw = 0.052 * w
    d.line(steps, fill=0, width=int(lw), joint="curve")
    sx, sy = steps[0]
    d.ellipse((sx - lw / 2, sy - lw / 2, sx + lw / 2, sy + lw / 2), fill=0)

    # Çizginin ucundaki güncel fiyat noktası.
    ex, ey = pt(0.845, 0.49)
    cut = 0.082 * w
    d.ellipse((ex - cut, ey - cut, ex + cut, ey + cut), fill=0)
    dot = Image.new("L", (c, c), 0)
    dr = 0.056 * w
    ImageDraw.Draw(dot).ellipse((ex - dr, ey - dr, ex + dr, ey + dr), fill=255)

    def finish(layer):
        layer = layer.rotate(TILT, resample=Image.BICUBIC)
        return layer.resize((canvas, canvas), Image.LANCZOS)

    return finish(mask), finish(dot)


def foreground(width, shadow=True):
    """Saydam zemin üzerinde etiket (gölgesiyle)."""
    mask, dot = tag_layers(SIZE, width)
    layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    if shadow:
        solid = ImageChops.lighter(mask, dot)
        blur = solid.filter(ImageFilter.GaussianBlur(SIZE * 0.022))
        blur = ImageChops.offset(blur, 0, int(SIZE * 0.022))
        shade = Image.new("RGBA", (SIZE, SIZE), (8, 24, 44, 0))
        shade.putalpha(blur.point(lambda v: int(v * 0.42)))
        layer = Image.alpha_composite(layer, shade)
    for color, m in ((TAG, mask), (ACCENT, dot)):
        fill = Image.new("RGBA", (SIZE, SIZE), color + (0,))
        fill.putalpha(m)
        layer = Image.alpha_composite(layer, fill)
    return layer


def rounded_mask(size, radius):
    m = Image.new("L", (size * SS, size * SS), 0)
    ImageDraw.Draw(m).rounded_rectangle(
        (0, 0, size * SS - 1, size * SS - 1), radius=radius * SS, fill=255
    )
    return m.resize((size, size), Image.LANCZOS)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    bg = gradient(SIZE)
    bg.save(OUT / "background.png")

    # Uyarlanabilir simge (Android 8+): içerik ortadaki güvenli alana sığmalı.
    foreground(width=480).save(OUT / "foreground.png")

    # Temalı simge (Android 13+): tek renk siluet.
    mask, dot = tag_layers(SIZE, 480)
    mono = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
    mono.putalpha(ImageChops.lighter(mask, dot))
    mono.save(OUT / "monochrome.png")

    # Tam simge: iOS (köşesiz, saydamlık yok) ve eski Android (yuvarlak köşeli).
    full = Image.alpha_composite(bg.convert("RGBA"), foreground(width=680))
    full.convert("RGB").save(OUT / "icon_ios.png")
    legacy = full.copy()
    legacy.putalpha(rounded_mask(SIZE, 230))
    legacy.save(OUT / "icon_android.png")

    # Göz kontrolü için: başlatıcıların uyguladığı daire maskesiyle önizleme.
    adaptive = Image.alpha_composite(bg.convert("RGBA"), foreground(width=480))
    inner = int(SIZE * 72 / 108)
    off = (SIZE - inner) // 2
    circle = adaptive.crop((off, off, off + inner, off + inner))
    circle.putalpha(rounded_mask(inner, inner // 2))
    preview = Image.new("RGBA", (1240, 560), (236, 238, 242, 255))
    preview.alpha_composite(legacy.resize((460, 460), Image.LANCZOS), (50, 50))
    preview.alpha_composite(circle.resize((460, 460), Image.LANCZOS), (560, 50))
    for px, y in ((48, 150), (72, 240), (96, 350)):
        small = circle.resize((px, px), Image.LANCZOS)
        preview.alpha_composite(small, (1130 - px // 2, y))
    preview.convert("RGB").save(OUT / "_preview.png")
    print("written:", OUT)


if __name__ == "__main__":
    main()
