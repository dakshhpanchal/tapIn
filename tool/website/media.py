#!/usr/bin/env python3
"""Fills website/media. python3 tool/website/media.py <work folder>
Work folder: raw/ (1440x3200 captures; run with "bars" first to fill shots/), out/ (renders from studio/shoot.mjs), photos/, vid/ (recordings), cards.json {name: [shot, y inside the card]}."""
import json, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageOps
S = Path(sys.argv[1]); M = Path(__file__).resolve().parents[2] / "website/media"; M.mkdir(exist_ok=True)
L = Image.LANCZOS

def save(im, name, w, q=84, half=True):
    if im.width != w: im = im.resize((w, round(im.height * w / im.width)), L)
    im.save(M / f"{name}.webp", quality=q, method=6, alpha_quality=95)
    if half: im.resize((w // 2, round(im.height / 2)), L).save(M / f"{name}-s.webp", quality=q, method=6, alpha_quality=95)

def bars():
    """Moves the clock and the status icons in from the corners, where a real phone puts them. raw/ -> shots/."""
    (S / "shots").mkdir(exist_ok=True)
    for f in (S / "raw").glob("*.png"):
        im = Image.open(f).convert("RGB")
        a, b = im.crop((0, 0, 200, 74)), im.crop((1227, 0, 1440, 74))
        im.paste(a, (60, 16)); im.paste(b, (1167, 16)); im.save(S / "shots" / f.name)

def shot(src, name, w=900):
    im = Image.open(S / "shots" / f"{src}.png").convert("RGB"); e = 5  # the emulator draws a thin focus line round the edge
    save(im.crop((e, e * 2, im.width - e, im.height - e * 2)), name, w)

def card(name, src, y, R=84, bg=(14, 14, 20)):
    """Cuts an app card out along its own rounded corners."""
    im = Image.open(S / "shots" / f"{src}.png").convert("RGB"); px = im.load()
    out = lambda x, y: max(abs(a - b) for a, b in zip(px[x, y], bg)) < 3
    x0 = next(x for x in range(8, 300) if not out(x, y)); x1 = next(x for x in range(im.width - 8, 900, -1) if not out(x, y)) + 1
    t = y
    while not out(x0 + R + 6, t - 1): t -= 1
    b = y
    while not out(x0 + R + 6, b): b += 1
    im = im.crop((x0, t, x1, b)); k = 4
    m = Image.new("L", (im.width * k, im.height * k)); ImageDraw.Draw(m).rounded_rectangle((k, k, im.width * k - k - 1, im.height * k - k - 1), (R - 1) * k, fill=255)
    im.putalpha(m.resize(im.size, L)); print("card", name, im.size)
    save(im, "c-" + name, min(im.width, 1200), 88)

def cut(name, src, x0, y0, x1, y1, R=84):
    """A rounded piece of a screen that has no card of its own."""
    im = Image.open(S / "shots" / f"{src}.png").convert("RGB").crop((x0, y0, x1, y1)); k = 4
    m = Image.new("L", (im.width * k, im.height * k)); ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width * k - 1, im.height * k - 1), R * k, fill=255)
    im.putalpha(m.resize(im.size, L)); save(im, "c-" + name, min(im.width, 1200), 88)

def render(name, w, trim=True, q=86):
    im = Image.open(S / "out" / f"{name}.png")
    if im.mode == "RGBA" and trim: im = im.crop(im.getchannel("A").point(lambda a: 255 if a > 6 else 0).getbbox())
    elif im.mode == "RGBA" and im.getchannel("A").getextrema()[0] == 255: im = im.convert("RGB")
    save(im, "r-" + name, min(w, im.width), q)

def frame():
    im = Image.open(S / "out/frame.png"); k = 16; cx, cy = im.width / 2, im.height / 2
    im = im.crop((round(cx - 36.6 * k), round(cy - 77.5 * k), round(cx + 36.6 * k), round(cy + 77.5 * k)))
    im.resize((878, 1860), L).save(M / "frame.webp", quality=90, method=6, alpha_quality=100)

def photo(src, name, w, box=None, f=None, q=80):
    im = ImageOps.exif_transpose(Image.open(S / "photos" / f"{src}.jpg")).convert("RGB")
    if box: im = im.crop(tuple(round(v * d) for v, d in zip(box, (im.width, im.height) * 2)))
    save(f(im) if f else im, name, w, q)

def dark(im):
    g = ImageOps.colorize(ImageOps.grayscale(im), (4, 3, 4), (236, 206, 186), (92, 66, 52))
    return ImageEnhance.Brightness(ImageEnhance.Contrast(Image.blend(im, g, .72)).enhance(1.18)).enhance(.74)

def clip(name, *parts):
    """parts: [start, seconds], cut together with short cross-fades."""
    v = S / "vid" / f"{name}.mp4"; o = M / f"vid-{name}.mp4"; n = len(parts); x = .25
    g = ["[0]fps=30,split=3[v][l][r];[l]crop=150:55:0:0[l1];[r]crop=160:55:920:0[r1];[v][l1]overlay=45:12[v1];[v1][r1]overlay=875:12,crop=in_w-10:in_h-20,scale=720:-2:flags=lanczos,split=%d%s" % (n, "".join(f"[s{i}]" for i in range(n)))]
    g += [f"[s{i}]trim={a}:{a + d},setpts=PTS-STARTPTS,fps=30,settb=1/30[p{i}]" for i, (a, d) in enumerate(parts)]
    last, t = "p0", parts[0][1]
    for i in range(1, n):
        g.append(f"[{last}][p{i}]xfade=duration={x}:offset={t - x:.3f}[x{i}]"); last = f"x{i}"; t += parts[i][1] - x
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", v, "-an", "-filter_complex", ";".join(g), "-map", f"[{last}]", "-pix_fmt", "yuv420p", "-c:v", "libx264", "-preset", "slow", "-crf", "21", "-movflags", "+faststart", o], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", o, "-frames:v", "1", S / f"p-{name}.png"], check=True)
    Image.open(S / f"p-{name}.png").save(M / f"vid-{name}.webp", quality=88, method=6)

def film():
    f = S / "out/film.mp4"
    if not f.exists(): return
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f, "-an", "-vf", "hqdn3d=3:2:9:9", "-c:v", "libx264", "-preset", "slow", "-crf", "27", "-pix_fmt", "yuv420p", "-movflags", "+faststart", M / "film.mp4"], check=True)
    # the README copy: GitHub shows animated WebP, not video
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f, "-vf", "hqdn3d=3:2:9:9,crop=iw:iw*0.5,fps=15,scale=1000:-2:flags=lanczos", "-c:v", "libwebp_anim", "-q:v", "62", "-compression_level", "5", "-loop", "0", M.parents[1] / "docs/media/film.webp"], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", f, "-frames:v", "1", S / "p-film.png"], check=True)
    Image.open(S / "p-film.png").save(M / "film.webp", quality=84, method=6)

J = json.loads((S / "cards.json").read_text())
jobs = [(frame,), (film,)]
jobs += [(shot, *a) for a in J["shots"]] + [(card, n, *a) for n, a in J["cards"].items()] + [(cut, n, *a) for n, a in J["cuts"].items()] + [(clip, n, *a) for n, a in J["clips"].items()]
jobs += [(render, "hero", 1500), (render, "progress", 1500), (render, "habits", 2200), (render, "end", 1900), (render, "themes", 1500), (render, "weight", 2400, False, 82), (render, "ring", 1800, False, 82)]
jobs += [(photo, "thali", "thali", 2400), (photo, "thali", "thali-crop", 1800, (0, .15, 1, .85)), (photo, "dosa", "dosa", 1600, None, None, 76), (photo, "rack", "rack", 2600, (0, .2797, 1, 1), dark, 78)]
only = sys.argv[2:]
if only == ["bars"]: bars(); sys.exit()
with ThreadPoolExecutor(6) as ex:
    for r, j in [(ex.submit(*j), j) for j in jobs if not only or j[0].__name__ in only or (len(j) > 1 and j[1] in only)]:
        try: r.result()
        except Exception as e: print("FAILED", j[:3], repr(e)[:200])
