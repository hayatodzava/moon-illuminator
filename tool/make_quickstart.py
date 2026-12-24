from __future__ import annotations

import math
import sys
from pathlib import Path

WORKSPACE = Path(__file__).resolve().parent.parent
BASE = WORKSPACE if (WORKSPACE / "moon_app").exists() else WORKSPACE / "moon"
sys.path.insert(0, str(WORKSPACE / ".tools" / "pydeps"))
import qrcode
from PIL import Image, ImageDraw, ImageFont

W, H = 2480, 3508  # A4 при 300 dpi
OUT = BASE / "docs" / "quickstart"
OUT.mkdir(parents=True, exist_ok=True)
FONT_DIR = BASE / "moon_app" / "assets" / "fonts"

INK = "#17243A"
INK_SOFT = "#4F5D70"
GOLD = "#E5AA4F"
GOLD_DARK = "#9A6420"
GOLD_PALE = "#FFF0D4"
BG = "#F8F4EC"
CARD = "#FFFEFA"
BORDER = "#DED5C4"
BLUE_PALE = "#EAF0FB"
QR_URL = "https://github.com/hayatodzava/moon-illuminator/releases/latest"


def font(size: int, weight: str = "Regular") -> ImageFont.FreeTypeFont:
    return ImageFont.truetype(str(FONT_DIR / f"Roboto-{weight}.ttf"), size)


img = Image.new("RGB", (W, H), BG)
d = ImageDraw.Draw(img)


def text(x: int, y: int, value: str, f: ImageFont.FreeTypeFont, fill: str = INK,
         anchor: str = "la", spacing: int = 5) -> None:
    d.multiline_text((x, y), value, font=f, fill=fill, anchor=anchor, spacing=spacing)


def wrap(value: str, f: ImageFont.FreeTypeFont, width: int) -> str:
    lines: list[str] = []
    for paragraph in value.split("\n"):
        current = ""
        for word in paragraph.split():
            candidate = word if not current else current + " " + word
            if d.textlength(candidate, font=f) <= width:
                current = candidate
            else:
                if current:
                    lines.append(current)
                current = word
        lines.append(current)
    return "\n".join(lines)


def paragraph(x: int, y: int, value: str, f: ImageFont.FreeTypeFont, width: int,
              fill: str = INK_SOFT, spacing: int = 9) -> int:
    wrapped = wrap(value, f, width)
    text(x, y, wrapped, f, fill, spacing=spacing)
    bbox = d.multiline_textbbox((x, y), wrapped, font=f, spacing=spacing)
    return bbox[3]


def icon(cx: int, cy: int, kind: str, radius: int = 52,
         bg: str = GOLD_PALE, fg: str = INK) -> None:
    d.ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=bg)
    sw = 9
    r = int(radius * 0.48)
    if kind == "power":
        d.arc((cx - r, cy - r, cx + r, cy + r), -55, 235, fill=fg, width=sw)
        d.line((cx, cy - r - 8, cx, cy + 2), fill=fg, width=sw)
    elif kind == "wifi":
        for k, rr in enumerate((r + 10, int(r * 0.68), int(r * 0.35))):
            d.arc((cx - rr, cy - rr + 8, cx + rr, cy + rr + 8), 225, 315, fill=fg, width=sw)
        d.ellipse((cx - 7, cy + r * 0.5, cx + 7, cy + r * 0.5 + 14), fill=fg)
    elif kind == "browser":
        bw, bh = int(r * 1.55), int(r * 1.22)
        d.rounded_rectangle((cx - bw, cy - bh, cx + bw, cy + bh), radius=12, outline=fg, width=sw)
        d.line((cx - bw + 4, cy - bh + 25, cx + bw - 4, cy - bh + 25), fill=fg, width=sw)
        d.ellipse((cx - bw + 15, cy - bh + 8, cx - bw + 23, cy - bh + 16), fill=fg)
        d.ellipse((cx - bw + 31, cy - bh + 8, cx - bw + 39, cy - bh + 16), fill=fg)
    elif kind == "home":
        pts = [(cx - r, cy), (cx, cy - r), (cx + r, cy)]
        d.line(pts + [pts[0]], fill=fg, width=sw, joint="curve")
        d.rectangle((cx - int(r * 0.68), cy, cx + int(r * 0.68), cy + int(r * 0.8)), outline=fg, width=sw)
        d.rectangle((cx - 9, cy + int(r * 0.38), cx + 9, cy + int(r * 0.8)), fill=fg)
    elif kind == "download":
        d.line((cx, cy - r, cx, cy + int(r * 0.35)), fill=fg, width=sw)
        d.line((cx - 23, cy + 6, cx, cy + int(r * 0.35), cx + 23, cy + 6), fill=fg, width=sw, joint="curve")
        d.line((cx - r, cy + int(r * 0.75), cx + r, cy + int(r * 0.75)), fill=fg, width=sw)
    elif kind == "phone":
        pw, ph = int(r * 0.72), int(r * 1.28)
        d.rounded_rectangle((cx - pw, cy - ph, cx + pw, cy + ph), radius=15, outline=fg, width=sw)
        d.line((cx - 12, cy + ph - 18, cx + 12, cy + ph - 18), fill=fg, width=sw)
        d.line((cx - 10, cy - ph + 19, cx + 10, cy - ph + 19), fill=fg, width=sw)
    elif kind == "search":
        rr = int(r * 0.68)
        d.ellipse((cx - rr - 7, cy - rr - 9, cx + rr - 7, cy + rr - 9), outline=fg, width=sw)
        d.line((cx + int(rr * 0.55), cy + int(rr * 0.55), cx + r, cy + r), fill=fg, width=sw + 1)
    elif kind == "router":
        bw = int(r * 1.05)
        d.rounded_rectangle((cx - bw, cy, cx + bw, cy + int(r * 0.72)), radius=14, outline=fg, width=sw)
        d.line((cx - bw + 30, cy, cx - bw + 5, cy - r), fill=fg, width=sw)
        d.line((cx + bw - 30, cy, cx + bw - 5, cy - r), fill=fg, width=sw)
        for dx in (-bw // 2, 0, bw // 2):
            d.ellipse((cx + dx - 6, cy + int(r * 0.31), cx + dx + 6, cy + int(r * 0.31) + 12), fill=GOLD_DARK)
    elif kind == "bulb":
        rr = int(r * 0.72)
        d.ellipse((cx - rr, cy - r - 3, cx + rr, cy + int(r * 0.5)), outline=fg, width=sw)
        d.line((cx - rr + 8, cy + int(r * 0.55), cx - 14, cy + r), fill=fg, width=sw)
        d.line((cx + rr - 8, cy + int(r * 0.55), cx + 14, cy + r), fill=fg, width=sw)
        d.line((cx - 15, cy + r, cx + 15, cy + r), fill=fg, width=sw)
        d.line((cx - 12, cy + r + 12, cx + 12, cy + r + 12), fill=fg, width=sw)


# Фон: мягкие декоративные круги за карточками (без шума печати).
d.ellipse((2040, -180, 2700, 480), fill="#F1E7D2")
d.ellipse((-300, 2900, 420, 3660), fill="#EFE9DA")

# ── Шапка ───────────────────────────────────────────────────────────────
d.rounded_rectangle((150, 135, 2330, 590), radius=54, fill=INK)
# Луна: золотой полумесяц и звёзды.
d.ellipse((296, 228, 540, 472), fill=GOLD)
d.ellipse((356, 220, 592, 456), fill=INK)
for sx, sy, sr in ((570, 278, 7), (627, 336, 4), (624, 245, 3), (500, 500, 5), (276, 300, 4)):
    d.ellipse((sx - sr, sy - sr, sx + sr, sy + sr), fill=GOLD)
text(690, 205, "ЛУНА  •  СВЕТИЛЬНИК", font(36, "Medium"), GOLD, spacing=3)
text(685, 262, "Быстрое подключение", font(94, "Bold"), "#FFFFFF")
text(690, 392, "Wi‑Fi  —  приложение  —  управление светом", font(44, "Regular"), "#F9E8CA")
d.rounded_rectangle((1900, 225, 2225, 305), radius=40, outline=GOLD, width=3)
text(2062, 265, "БЫСТРЫЙ СТАРТ", font(31, "Medium"), GOLD, anchor="mm")
d.rounded_rectangle((1900, 333, 2225, 413), radius=40, fill=GOLD)
text(2062, 373, "Android  •  2,4 ГГц", font(31, "Medium"), INK, anchor="mm")

# ── Блок 1: лампа ───────────────────────────────────────────────────────
d.rounded_rectangle((150, 655, 2330, 1515), radius=46, fill=CARD, outline=BORDER, width=3)
d.ellipse((206, 712, 304, 810), fill=INK)
text(255, 760, "1", font(53, "Bold"), GOLD, anchor="mm")
text(342, 702, "Подключи лампу к домашнему Wi‑Fi", font(60, "Bold"), INK)
text(344, 778, "Сначала лампа создаёт собственную точку доступа — телефон подключается к ней только для настройки.", font(34), INK_SOFT)

steps1 = [
    ("power", "Включи лампу", "Подай питание 5 В. Если домашняя сеть ещё не настроена, лампа сразу создаёт Wi‑Fi‑сеть MoonLamp-Setup."),
    ("wifi", "Подключись к точке", "В настройках Wi‑Fi телефона выбери сеть MoonLamp-Setup. Пароль по умолчанию: moonlamp — маленькими латинскими буквами."),
    ("browser", "Открой страницу", "В браузере открой http://192.168.4.1/setup — обычно страница открывается сама. Выбери домашнюю сеть 2,4 ГГц, введи пароль и сохрани."),
    ("home", "Вернись в Wi‑Fi", "Точка MoonLamp-Setup исчезнет. Переключи телефон на ту же домашнюю Wi‑Fi 2,4 ГГц. Лампа запомнит сеть и будет подключаться к ней сама."),
]
x0, top, gap, cw, ch = 214, 855, 24, 495, 598
for i, (kind, title, body) in enumerate(steps1):
    left = x0 + i * (cw + gap)
    d.rounded_rectangle((left, top, left + cw, top + ch), radius=32, fill="#FBF8F1", outline="#E7DFD0", width=3)
    icon(left + 84, top + 88, kind, 57)
    d.rounded_rectangle((left + cw - 154, top + 52, left + cw - 34, top + 104), radius=26, fill=INK)
    text(left + cw - 94, top + 77, f"ШАГ {i + 1}", font(27, "Medium"), GOLD, anchor="mm")
    text(left + 36, top + 186, title, font(39, "Bold"), INK)
    paragraph(left + 36, top + 258, body, font(33), cw - 72, INK_SOFT, spacing=10)
    # Стрелка к следующему шагу.
    if i < len(steps1) - 1:
        ax = left + cw + gap // 2
        ay = top + 88
        d.ellipse((ax - 17, ay - 17, ax + 17, ay + 17), fill=GOLD)
        d.line((ax - 5, ay - 7, ax + 4, ay, ax - 5, ay + 7), fill=INK, width=4, joint="curve")

# ── Блок 2: приложение и поиск лампы ───────────────────────────────────
d.rounded_rectangle((150, 1575, 2330, 3165), radius=46, fill=CARD, outline=BORDER, width=3)
d.ellipse((206, 1632, 304, 1730), fill=INK)
text(255, 1680, "2", font(53, "Bold"), GOLD, anchor="mm")
text(342, 1622, "Установи приложение и найди свою луну", font(60, "Bold"), INK)
text(344, 1698, "Приложение и лампа должны быть в одной домашней Wi‑Fi‑сети 2,4 ГГц.", font(34), INK_SOFT)

# QR-карточка.
qx, qy, qw, qh = 214, 1790, 700, 1322
d.rounded_rectangle((qx, qy, qx + qw, qy + qh), radius=34, fill="#FFFFFF", outline=INK, width=4)
text(qx + qw // 2, qy + 58, "Приложение «Луна»", font(43, "Bold"), INK, anchor="mm")
text(qx + qw // 2, qy + 113, "последняя версия для Android", font(30), INK_SOFT, anchor="mm")

qr = qrcode.QRCode(version=None, error_correction=qrcode.constants.ERROR_CORRECT_M, box_size=1, border=4)
qr.add_data(QR_URL)
qr.make(fit=True)
matrix = qr.get_matrix()
modules = len(matrix)
module_px = 9  # 41/45 модулей → 369/405 px; целые пиксели без размытия
qr_px = modules * module_px
qr_left = qx + (qw - qr_px) // 2
qr_top = qy + 155
d.rectangle((qr_left, qr_top, qr_left + qr_px, qr_top + qr_px), fill="#FFFFFF")
for row_i, row in enumerate(matrix):
    for col_i, dark in enumerate(row):
        if dark:
            x = qr_left + col_i * module_px
            y = qr_top + row_i * module_px
            d.rectangle((x, y, x + module_px - 1, y + module_px - 1), fill="#000000")

ty = qr_top + qr_px + 42
text(qx + qw // 2, ty, "Наведи камеру телефона", font(38, "Bold"), INK, anchor="mm")
ty += 54
end = paragraph(qx + 44, ty, "Открой последний релиз на GitHub, скачай APK из раздела Assets и разреши установку из браузера. Нужен интернет.", font(30), qw - 88, INK_SOFT, spacing=8)
ty = max(end + 30, qy + qh - 190)
d.line((qx + 44, ty, qx + qw - 44, ty), fill=BORDER, width=2)
text(qx + qw // 2, ty + 38, "github.com/hayatodzava/", font(27, "Medium"), GOLD_DARK, anchor="mm")
text(qx + qw // 2, ty + 78, "moon-illuminator/releases/latest", font(27, "Medium"), GOLD_DARK, anchor="mm")
text(qx + qw // 2, ty + 132, "Файл сейчас: moon-app-0.4.0.apk", font(26), INK_SOFT, anchor="mm")

# Шаги 3–6 справа.
steps2 = [
    ("download", "3", "Установи APK", "Нажми скачанный файл и подтверди установку Android. Если система попросит — разреши установку из этого источника."),
    ("wifi", "4", "Вернись в домашнюю Wi‑Fi", "И телефон, и лампа должны быть в одной сети 2,4 ГГц. Не используй точку MoonLamp-Setup для управления."),
    ("phone", "5", "Открой приложение «Луна»", "Приложение само найдёт лампу в локальной сети. Если она одна — подключение произойдёт само, и появится главный экран управления."),
    ("search", "6", "Если ламп несколько или нет связи", "При нескольких лампах выбери нужную в списке «Луна · IP · прошивка». Если лампа не нашлась — нажми «Подключиться по адресу» и введи её IP или moonlamp.local."),
]
rx, rw, ry, rh, rgap = 965, 1310, 1790, 282, 23
for i, (kind, num, title, body) in enumerate(steps2):
    top_r = ry + i * (rh + rgap)
    d.rounded_rectangle((rx, top_r, rx + rw, top_r + rh), radius=30, fill="#FBF8F1", outline="#E7DFD0", width=3)
    icon(rx + 85, top_r + 94, kind, 57, BLUE_PALE, INK)
    d.ellipse((rx + 39, top_r + 48, rx + 131, top_r + 140), outline=CARD, width=6)
    # Маленький номер на ободке иконки.
    bx, by = rx + 127, top_r + 47
    d.ellipse((bx - 27, by - 27, bx + 27, by + 27), fill=INK)
    text(bx, by - 1, num, font(31, "Bold"), GOLD, anchor="mm")
    text(rx + 178, top_r + 30, title, font(41, "Bold"), INK)
    paragraph(rx + 178, top_r + 99, body, font(33), rw - 222, INK_SOFT, spacing=8)

# ── Нижняя плашка-напоминание ───────────────────────────────────────────
d.rounded_rectangle((150, 3205, 2330, 3405), radius=34, fill=INK)
icon(244, 3305, "bulb", 47, GOLD, INK)
text(322, 3244, "Если Wi‑Fi забыли или сменили роутер", font(36, "Bold"), "#FFFFFF")
text(322, 3302, "Подключись к MoonLamp-Setup (пароль moonlamp), открой http://192.168.4.1/setup и выбери домашнюю сеть 2,4 ГГц.", font(33), "#F9E8CA")

# Подпись.
text(W // 2, 3453, "Луна v0.4.0  •  QR-код ведёт на страницу последнего релиза GitHub  •  инструкция для печати на A4", font(27), INK_SOFT, anchor="mm")

png = OUT / "quickstart_a4.png"
pdf = OUT / "quickstart_a4.pdf"
img.save(png, dpi=(300, 300), optimize=True)
img.save(pdf, "PDF", resolution=300.0, title="Луна — быстрое подключение к Wi-Fi и приложению", author="Moon Illuminator")
print("written", png.relative_to(WORKSPACE), png.stat().st_size)
print("written", pdf.relative_to(WORKSPACE), pdf.stat().st_size)
print("QR", modules, "modules x", module_px, "px =", qr_px, "at", qr_left, qr_top, "URL", QR_URL)
