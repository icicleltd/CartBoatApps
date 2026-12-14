"""Makes the "new order" alert: android/app/src/main/res/raw/order_alert.wav and the
white notification icon (drawable-*dpi/ic_stat_cartboat.png). Re-run after changing.

The sound is a three-note bell (high, middle, low) repeated for about 20 seconds,
getting a little louder over the first rounds, so a seller near the phone notices it.
"""
import math
import struct
import wave
from pathlib import Path

from PIL import Image, ImageDraw

RES = Path(__file__).resolve().parent.parent / "android" / "app" / "src" / "main" / "res"
RATE = 22050


def bell(freq: float, t: float) -> float:
    # a bell: the note, an inharmonic partial and a short strike, fading out
    env = math.exp(-t * 3.2)
    strike = math.exp(-t * 40)
    return env * (
        math.sin(2 * math.pi * freq * t)
        + 0.45 * math.sin(2 * math.pi * freq * 2.76 * t) * math.exp(-t * 4)
        + 0.18 * math.sin(2 * math.pi * freq * 5.4 * t) * strike
    )


def sound() -> None:
    notes = [(0.00, 1318.5), (0.22, 1046.5), (0.44, 784.0)]  # E6, C6, G5
    rounds, gap = 13, 1.6
    total = rounds * gap + 1.2
    n = int(total * RATE)
    out = [0.0] * n
    for r in range(rounds):
        gain = 0.55 + 0.45 * min(1.0, r / 4)
        for start, freq in notes:
            s0 = int((r * gap + start) * RATE)
            for i in range(int(1.2 * RATE)):
                if s0 + i < n:
                    out[s0 + i] += gain * bell(freq, i / RATE)
    peak = max(abs(x) for x in out) or 1.0
    frames = b"".join(struct.pack("<h", int(x / peak * 0.89 * 32767)) for x in out)
    path = RES / "raw" / "order_alert.wav"
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(frames)
    print(f"{path.name}: {total:.1f}s, {path.stat().st_size // 1024} KB")


def icon() -> None:
    # a shopping bag: white on transparent, as Android wants for the status bar
    big = 384
    img = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([60, 130, 324, 344], radius=34, fill=255)
    d.arc([128, 40, 256, 200], start=180, end=360, fill=255, width=30)
    d.line([128, 120, 128, 150], fill=255, width=30)
    d.line([256, 120, 256, 150], fill=255, width=30)
    # a cut-out smile so it reads as a bag, not a box
    d.arc([140, 170, 244, 270], start=20, end=160, fill=0, width=22)
    for folder, size in {"mdpi": 24, "hdpi": 36, "xhdpi": 48, "xxhdpi": 72, "xxxhdpi": 96}.items():
        alpha = img.resize((size, size), Image.LANCZOS)
        rgba = Image.new("RGBA", (size, size), (255, 255, 255, 0))
        rgba.putalpha(alpha)
        out = RES / f"drawable-{folder}" / "ic_stat_cartboat.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        rgba.save(out)
    print("ic_stat_cartboat.png: 5 sizes")


if __name__ == "__main__":
    sound()
    icon()
