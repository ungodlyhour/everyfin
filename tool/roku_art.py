"""Bake the two backdrop gradients and card edges at packaging time."""
from functools import lru_cache
import math
import re
import struct
import zlib

import look


def png(width, height, pixel):
    def chunk(name, content):
        return struct.pack(">I", len(content)) + name + content + struct.pack(">I", zlib.crc32(name + content))

    body = bytearray()
    for y in range(height):
        body.append(0)
        for x in range(width):
            body.extend(pixel(x, y))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(body, 9)) + chunk(b"IEND", b""))


def rounded(w, h, radius, border, ground, focus, filled=False):
    def pixel(x, y):
        dx = max(0, radius + border - min(x, w - x - 1) - 0.5)
        dy = max(0, radius + border - min(y, h - y - 1) - 0.5)
        d = math.hypot(dx, dy) - radius
        if filled:
            if d < 0:
                return *ground, 255
            return *focus, round(255 * min(1, max(0, border + .5 - d)))
        if focus is None:
            return *ground, round(255 * min(1, max(0, .5 - d)))
        if d > border and ground is None:
            return *focus, 0
        if d > border:
            return *ground, 255
        return *focus, round(255 * min(1, max(0, d + 0.5)))
    return png(w, h, pixel)


def arc(start, end, radius, clockwise):
    """Points on the shorter arc between two points. A radius that is too small becomes half their distance."""
    (x, y), (u, v) = start, end
    chord = math.hypot(u - x, v - y)
    radius = max(radius, chord / 2)
    height = math.sqrt(radius ** 2 - chord ** 2 / 4) * (1 if clockwise else -1)
    cx = (x + u) / 2 - height * (v - y) / chord
    cy = (y + v) / 2 + height * (u - x) / chord
    first = math.atan2(y - cy, x - cx)
    turn = 2 * math.asin(min(1, chord / 2 / radius)) * (1 if clockwise else -1)
    return [(cx + radius * math.cos(first + turn * i / 12), cy + radius * math.sin(first + turn * i / 12)) for i in range(1, 13)]


def crossings(shapes, y):
    """From where to where a line at this height is in the shapes."""
    edges = ((a, b) for shape in shapes for a, b in zip(shape, shape[1:] + shape[:1]) if min(a[1], b[1]) <= y < max(a[1], b[1]))
    found = sorted(a[0] + (y - a[1]) * (b[0] - a[0]) / (b[1] - a[1]) for a, b in edges)
    return list(zip(found[::2], found[1::2]))


def coverage(shapes, width, height, scale, left=0, top=0, without=()):
    """How much of each pixel is in the shapes and not in those they are without. A pixel is as wide as the scale."""
    fine = 6
    size = scale / fine
    cover = [[0] * width for _ in range(height)]
    for row in range(height * fine):
        y = top + (row + .5) * size
        line = [False] * (width * fine)
        for inside, areas in ((True, shapes), (False, without)):
            for first, last in crossings(areas, y):
                for x in range(max(0, round((first - left) / size)), min(width * fine, round((last - left) / size))):
                    line[x] = inside
        for x, inside in enumerate(line):
            cover[row // fine][x // fine] += inside / fine ** 2
    return cover


def curve(a, b, c, d):
    """Points on a cubic Bézier curve after its first one."""
    points = []
    for i in range(1, 25):
        t = i / 24
        u = 1 - t
        points.append(tuple(u ** 3 * a[k] + 3 * u * u * t * b[k] + 3 * u * t * t * c[k] + t ** 3 * d[k] for k in (0, 1)))
    return points


def fins(size):
    """The three fins of the icon as its front wave leaves them, the largest first, as in spinner.dart."""
    shapes = []
    for step, text in re.findall(r"\.\.(moveTo|lineTo|cubicTo|close)\((.*)\)", (look.CLIENT / "app_icon.dart").read_text().split("final appIconParts")[1]):
        numbers = [float(n) for n in re.findall(r"\d+(?:\.\d+)?", text)]
        points = list(zip(numbers[::2], numbers[1::2]))
        if step == "moveTo":
            shapes.append(points)
        elif step == "lineTo":
            shapes[-1] += points
        elif step == "cubicTo":
            shapes[-1] += curve(shapes[-1][-1], *points)
    *parts, wave = shapes[:4]
    ends = []
    for step in range(5120):
        y = step / 10
        dark = crossings([wave], y)
        for first, last in crossings([parts[0]], y):
            for start, end in dark:
                if start <= first < end:
                    first = min(end, last)
                if start < last <= end:
                    last = max(start, first)
            if first < last:
                ends += [(first, y), (last, y)]
    left, right = min(x for x, _ in ends), max(x for x, _ in ends)
    top, bottom = ends[0][1], ends[-1][1]
    scale = max(right - left, bottom - top) / size
    left -= (size * scale - (right - left)) / 2
    top -= (size * scale - (bottom - top)) / 2
    for fin in parts:
        cover = coverage([fin], size, size, scale, left, top, [wave])
        yield png(size, size, lambda x, y: (255, 255, 255, round(255 * min(1, cover[y][x]))))


def tmdb_logo(width):
    """The logo of tmdb_logo.dart. Their rules keep its colours and shape."""
    source = (look.CLIENT / "components/tmdb_logo.dart").read_text()
    full = tuple(map(float, re.search(r"_size = Size\(([\d.]+), ([\d.]+)\)", source).groups()))
    colours = [bytes.fromhex(c) for c in re.findall(r"Color\(0xFF([0-9A-F]{6})\)", source)]
    stops = [float(s) for s in re.search(r"const \[(0, [\d.]+, 1)\]", source)[1].split(", ")]
    shapes = []
    for step in re.findall(r"\.\.(moveTo|lineTo|arcToPoint|close)\((.*)\)", source.split("final _logo")[1]):
        numbers = [float(n) for n in re.findall(r"\d+(?:\.\d+)?", step[1])]
        if step[0] == "moveTo":
            shapes.append([tuple(numbers)])
        elif step[0] == "lineTo":
            shapes[-1].append(tuple(numbers))
        elif step[0] == "arcToPoint":
            shapes[-1] += arc(shapes[-1][-1], tuple(numbers[:2]), numbers[2], "clockwise: false" not in step[1])
    height = math.ceil(width * full[1] / full[0])
    cover = coverage(shapes, width, height, full[0] / width)

    def pixel(x, y):
        at = (x + .5) / width
        i = 0 if at < stops[1] else 1
        share = (at - stops[i]) / (stops[i + 1] - stops[i])
        return *(round(a + (b - a) * share) for a, b in zip(colours[i], colours[i + 1])), round(255 * cover[y][x])
    return png(width, height, pixel)


def flag_switch(sizes, rgb, on, lit, scale):
    """The switch of flag_switch.dart."""
    w, h = sizes["flag"]["w"], sizes["flag"]["h"]
    line = rgb("surfaceRaised" if lit else "textMuted")
    ground = rgb("onFocus" if lit else "accent")
    ink = rgb("focus" if lit else "surface") if on else line
    knob = sizes["flagOn" if on else "flagOff"] / 2
    middle = w - h / 2 if on else h / 2

    def pixel(x, y):
        x, y = (x + .5) / scale, (y + .5) / scale
        inside = h / 2 - math.hypot(x - min(max(x, h / 2), w - h / 2), y - h / 2)
        share = lambda depth: min(1, max(0, depth * scale + .5))
        dot = share(knob - math.hypot(x - middle, y - h / 2))
        ring = share(inside) if on else share(inside) - share(inside - sizes["flagLine"])
        whole = max(ring, dot)
        tone = ground if on else line
        return *(round(a * (1 - dot) + b * dot) for a, b in zip(tone, ink)), round(255 * whole)
    return png(round(scale * w), round(scale * h), pixel)


@lru_cache
def pictures():
    data = look.read()
    sizes = data["sizes"]
    rgb = lambda name: bytes.fromhex(data["palette"][name][1:])
    black, white = rgb("background"), rgb("focus")
    art = {}
    source = (look.CLIENT / "components/backdrop.dart").read_text().split("class _FadeBesideWords")[1].split("class _FadeBelowWords")[0]
    gradients = re.findall(r"colors: \[(.+?)\],\s+stops: \[(.+?)\]", source)
    if len(gradients) != 2:
        raise ValueError("Check the two fades in backdrop.dart.")
    controls = (look.CLIENT / "screens/player_controls.dart").read_text()
    stop = re.search(r"colors: \[Palette.clear, Palette.scrim\],\s+stops: \[0, ([.\d]+)\]", controls)
    if not stop:
        raise ValueError("Cannot read the player fade in player_controls.dart.")
    for suffix, scale in (("hd", 1), ("fhd", 1.5)):
        w, r = round(scale * sizes["questionWidth"]), round(scale * sizes["questionRadius"])
        for side in ("top", "bottom"):
            def edge(x, y):
                dx = max(0, r - min(x, w - 1 - x) - .5)
                dy = r - y - .5 if side == "top" else y + .5
                return *rgb("surface"), round(255 * min(1, max(0, r + .5 - math.hypot(dx, dy))))
            art[f"images/question-{side}-{suffix}.png"] = png(w, r, edge)
        for key, width, high in (("chapter", "panelRow", "chapterRow"), ("queueRow", "panelRow", "songRow"), ("aboutRow", "panelRow", "aboutRow"),
                                 *((width, width, "optionHeight") for width in ("panelRow", "ruleWidth", "sideRow", "serverRow", "serverSide"))):
            art[f"images/{key}-{suffix}.png"] = rounded(
                round(scale * sizes[width]), round(scale * (sizes[high] - sizes["smallGap"])),
                scale * sizes["radius"], 0, white, None)
        side = sizes["searchSide"] - sizes["gutter"]
        for name, cols, high in (("key", 6, "keyHeight"), ("long", 3, "keyHeight"), ("pad", 3, "padHeight")):
            width = round(scale * ((side + sizes["keyGap"]) / cols - sizes["keyGap"]))
            for state in ("surfaceRaised", "focus"):
                art[f"images/{name}-{state}-{suffix}.png"] = rounded(
                    width, round(scale * sizes[high]), sizes["keyRadius"] * scale, 0, rgb(state), None)
        for cols in (10, 6, 5):
            width = round(scale * ((sizes["typingWidth"] + sizes["keyGap"]) / cols - sizes["keyGap"]))
            for state in ("surfaceRaised", "focus", *(["accent"] if cols == 5 else [])):
                art[f"images/typing{cols}-{state}-{suffix}.png"] = rounded(
                    width, round(scale * sizes["keyHeight"]), sizes["keyRadius"] * scale, 0, rgb(state), None)
        # The last row of digits has a wide key for the way back.
        part = (sizes["pinWidth"] - sizes["keyGap"]) / 3
        for name, width in (("digit", (sizes["pinWidth"] + sizes["keyGap"]) / 3 - sizes["keyGap"]), ("digitZero", part), ("digitErase", 2 * part)):
            for state in ("surfaceRaised", "focus"):
                art[f"images/{name}-{state}-{suffix}.png"] = rounded(
                    round(scale * width), round(scale * sizes["keyHeight"]), sizes["keyRadius"] * scale, 0, rgb(state), None)
        cell = sizes["digitCell"]
        for state, tone in (("empty", "surfaceRaised"), ("filled", "accent")):
            rim = round(scale * sizes["overlap"])
            art[f"images/code-{state}-{suffix}.png"] = rounded(
                round(scale * cell["w"]), round(scale * cell["h"]), scale * sizes["radius"] - rim, rim, rgb("surface"), rgb(tone), True)
        w = round(scale * sizes["profileFace"])
        art[f"images/profileFace-{suffix}.png"] = rounded(w, w, w / 2, 0, black, black)
        for name, inset, tone in (("outline", 0, "surfaceRaised"), ("line", sizes["overlap"], "surface")):
            for page, wide in (("search", side), ("typing", sizes["typingWidth"])):
                art[f"images/{page}-{name}-{suffix}.png"] = rounded(
                    round((wide - inset * 2) * scale), round((sizes["searchLine"] - inset * 2) * scale),
                    (sizes["radius"] - inset) * scale, 0, rgb(tone), None)
        diameter = int(scale * sizes["pinDot"])
        for state in ("empty", "filled"):
            colour = rgb("textMuted" if state == "empty" else "accent")
            def dot(x, y):
                r = diameter / 2
                d = r - math.hypot(x + .5 - r, y + .5 - r)
                alpha = min(d, sizes["pinStroke"] * scale - d) if state != "filled" else d
                return *colour, round(255 * min(1, max(0, alpha + .5)))
            art[f"images/pin-{state}-{suffix}.png"] = png(diameter, diameter, dot)
        for key, radius in (("songCover", "radius"), ("songSide", "radius"), ("albumCover", "radius"), ("songPicture", "songRadius")):
            w = round(scale * sizes[key])
            art[f"images/mask-{key}-{suffix}.png"] = rounded(w, w, scale * sizes[radius], 0, white, None)
        for key in ("signInCode", "aboutCode", "entryCode"):
            w = round(scale * sizes[key])
            art[f"images/{key}-{suffix}.png"] = rounded(w, w, scale * sizes["radius"], 0, white, None)
        for state in ("on", "off"):
            for lit in ("", "-lit"):
                art[f"images/flag-{state}{lit}-{suffix}.png"] = flag_switch(sizes, rgb, state == "on", bool(lit), scale)
        w = round(scale * sizes["guestFace"])
        art[f"images/mask-guestFace-{suffix}.png"] = rounded(w, w, w / 2, 0, white, None)
        for key in ("fins", "statusFins", "songMainIcon"):
            for index, fin in enumerate(fins(round(scale * sizes[key]))):
                art[f"images/{key}{index}-{suffix}.png"] = fin
        art[f"images/tmdb-{suffix}.png"] = tmdb_logo(round(scale * sizes["logoWide"]))
        w = round(scale * sizes["artistPhoto"])
        art[f"images/mask-artistPhoto-{suffix}.png"] = rounded(w, w, w / 2, 0, white, None)
        art[f"images/artistPhoto-{suffix}.png"] = rounded(w, w, w / 2, 0, black, black)
        for key in ("albumSongs", "songRows", "queueList"):
            art[f"images/{key}-{suffix}.png"] = rounded(
                round(scale * sizes[key]["w"]), round(scale * sizes[key]["h"]), scale * sizes["radius"], 0, white, None)
        art[f"images/music-sign-{suffix}.png"] = rounded(
            round(scale * sizes["songSign"]), round(scale * sizes["corner"]), scale * sizes["radius"], 0, rgb("surface"), None)
        for key in ("songLine", "songLineLit", "plainLine"):
            high = round(scale * sizes[key])
            for side in ("left", "right"):
                def line_end(x, y):
                    dx = high / 2 - x - .5 if side == "left" else x + .5 - high % 2 / 2
                    return *white, round(255 * min(1, max(0, high / 2 + .5 - math.hypot(max(0, dx), y + .5 - high / 2))))
                art[f"images/{key}-{side}-{suffix}.png"] = png(math.ceil(high / 2), high, line_end)
        for key in ("songMain", "songButton", "songKnob"):
            diameter = round(scale * sizes[key])
            art[f"images/{key}-{suffix}.png"] = rounded(diameter, diameter, diameter / 2, 0, white, None)
        diameter = int(scale * sizes["playerDot"] * 2)
        art[f"images/dot-{suffix}.png"] = rounded(diameter, diameter, diameter / 2, 0, white, None)
        title = data["styles"]["title"]
        room = sum(sizes["player" + key] for key in ("Head", "Line", "Gap", "Buttons", "Bottom", "TitleGap"))
        length = round(scale * (room + title["fontSize"] * title["height"]))
        fade_end = length * float(stop[1])
        scrim = rgb("scrim")
        art[f"images/player-{suffix}.png"] = png(1, length, lambda x, y: (*scrim[:3], round(scrim[3] * min(1, (y + .5) / fade_end))))
        for (colours, stops), axis in zip(gradients, ("w", "h")):
            colours = colours.replace("Palette.background", "FF").replace("Palette.clear", "00")
            alpha = [int(c, 16) for c in re.sub(r"Color\(0x(..)000000 \| Palette.ground\)", r"\1", colours).split(", ")]
            a, b, c = alpha
            start, middle, end = map(float, stops.split(", "))
            def fade(x, y):
                t = (x + y + 0.5) / length
                level = a + (b - a) * (t - start) / (middle - start) if t < middle else b + (c - b) * (t - middle) / (end - middle)
                return *black, round(level)
            length = int(scale * (sizes["backdrop"][axis] + sizes["overlap"]))
            art[f"images/fade-{axis}-{suffix}.png"] = png(length if axis == "w" else 1, length if axis == "h" else 1, fade)
        for shape in ("listFace", "poster", "square", "round", "wide", "portrait", "face", "avatar"):
            size = sizes[shape] if isinstance(sizes[shape], dict) else dict.fromkeys(("w", "h"), sizes[shape])
            radius = size["w"] / 2 if shape in ("face", "avatar", "listFace", "round") else sizes["radius"]
            for active in (False, True):
                factor = scale * (sizes["zoom"] if active else 1)
                border = round(sizes["border"] * factor) if active else 0
                w, h = (round(size[k] * factor) + border * 2 for k in ("w", "h"))
                if not active and shape != "face":
                    art[f"images/mask-{shape}-{suffix}.png"] = rounded(w, h, factor * radius, 0, white, None)
                if active and shape not in ("avatar", "face", "listFace"):
                    art[f"images/rim-{shape}-{suffix}.png"] = rounded(w, h, factor * radius, border, None, white)
                name = shape + ("-focus" if active else "")
                art[f"images/{name}-{suffix}.png"] = rounded(w, h, factor * radius, border, black, white if active else black)
        height = round(scale * sizes["wide"]["h"])
        art[f"images/shared-{suffix}.png"] = png(1, height, lambda x, y: (*black, round(102 + 102 * y / height)))
        station = dict(inset=sizes["gridGap"], h=sizes["channelRow"] - sizes["channelGap"])
        for name, row in (("station-side", dict(station, w=sizes["channelPanel"] - 2 * sizes["titleTop"])),
                          ("station-list", dict(station, w=sizes["canvas"]["w"] - 2 * sizes["gutter"])),
                          *((name, sizes[name]) for name in ("scheduleList", "ruleList", "channelList", "seriesList", "songList", "filmList", "episodeList", "libraryList")),
                          *((name + "-lifted", sizes[name]) for name in ("songList", "filmList", "libraryList"))):
            art[f"images/{name}-{suffix}.png"] = rounded(
                round(scale * (row["w"] + 2 * row["inset"])), round(scale * row["h"]),
                (sizes["radius"] - sizes["border"]) * scale, sizes["border"] * scale, rgb("surfaceRaised"), rgb("accent") if name.endswith("-lifted") else white, filled=True)
        example = (look.CLIENT / "screens/settings/subtitle_settings.dart").read_text()
        tones = [bytes.fromhex(c) for c in re.findall(r"Color\(0xFF([0-9A-F]{6})\)", example)]
        stops = [float(s) for s in re.search(r"stops: \[(0, [\d.]+, 1)\]", example)[1].split(", ")]
        w, h = (round(scale * sizes["example"][k]) for k in ("w", "h"))
        r = scale * sizes["radius"]
        def screen(x, y):
            at = (y + .5) / h
            i = 0 if at < stops[1] else 1
            share = (at - stops[i]) / (stops[i + 1] - stops[i])
            out = math.hypot(max(0, r - min(x, w - 1 - x) - .5), max(0, r - min(y, h - 1 - y) - .5))
            return *(round(a + (b - a) * share) for a, b in zip(tones[i], tones[i + 1])), round(255 * min(1, max(0, r + .5 - out)))
        art[f"images/example-{suffix}.png"] = png(w, h, screen)
        for name, corner in (("offerPicture", sizes["radius"] / 2), ("chapterPicture", sizes["radius"] / 2), ("queueStill", sizes["songRadius"]), ("aboutPicture", sizes["radius"] / 2), ("announced", sizes["radius"])):
            art[f"images/mask-{name}-{suffix}.png"] = rounded(
                round(scale * sizes[name]["w"]), round(scale * sizes[name]["h"]), scale * corner, 0, white, None)
        art[f"images/mask-rulePicture-{suffix}.png"] = rounded(
            round(scale * sizes["rulePicture"]), round(scale * sizes["ruleHeight"]), scale * sizes["badgeRadius"], 0, white, None)
        for name, size in (("songEntry", dict.fromkeys(("w", "h"), sizes["songEntry"])), ("filmEntry", sizes["filmEntry"]), ("episode", sizes["episode"]), ("libraryEntry", sizes["libraryEntry"])):
            art[f"images/mask-{name}-{suffix}.png"] = rounded(
                round(scale * size["w"]), round(scale * size["h"]), scale * sizes["rowRadius"], 0, white, None)
        radius = sizes["guideMark"]
        for plan in ("single", "series"):
            def mark(x, y):
                x, y = (x + .5) / scale - 2 * radius - 1, (y + .5) / scale - radius - 1
                inside = radius - math.hypot(x, y)
                if plan == "series" and x < -radius:
                    inside = max(inside, 1 - abs(math.hypot(x + radius, y) - radius))
                return *white, round(255 * min(1, max(0, inside * scale + .5)))
            art[f"images/plan-{plan}-{suffix}.png"] = png(round(scale * (3 * radius + 1)), round(scale * 2 * (radius + 1)), mark)
        radius = round(scale * sizes["radius"])
        for corner in ("tl", "tr", "bl", "br"):
            def bend(x, y):
                dx = radius - x - .5 if corner[1] == "l" else x + .5
                dy = radius - y - .5 if corner[0] == "t" else y + .5
                return *white, round(255 * min(1, max(0, radius + .5 - math.hypot(dx, dy))))
            art[f"images/corner-{corner}-{suffix}.png"] = png(radius, radius, bend)
        for tone in ("surface", "surfaceRaised", "focus"):
            h = round(scale * (sizes["guideRow"] - sizes["guideGap"]))
            r = round(scale * sizes["guideRadius"])
            for side in ("left", "right"):
                def guide_end(x, y):
                    dx = r - x - .5 if side == "left" else x + .5
                    dy = max(0, r - min(y, h - 1 - y) - .5)
                    return *rgb(tone), round(255 * min(1, max(0, r + .5 - math.hypot(dx, dy))))
                art[f"images/guide-{tone}-{side}-{suffix}.png"] = png(r, h, guide_end)
        for tone in ("surface", "surfaceRaised", "focus", "behindHdr", "behindCinemaSound"):
            badge = tone not in ("surfaceRaised", "focus")
            height = round(scale * sizes["badgeHeight" if badge else "buttonHeight"])
            radius = round(scale * sizes["badgeRadius" if badge else "radius"])
            for side in ("left", "right"):
                def cap(x, y):
                    dx = radius - x - .5 if side == "left" else x + .5
                    dy = max(0, radius - min(y, height - 1 - y) - .5)
                    return *rgb(tone), round(255 * min(1, max(0, radius + .5 - math.hypot(dx, dy))))
                art[f"images/{tone}-{side}-{suffix}.png"] = png(radius, height, cap)
    for w in (sizes["navWidth"], sizes["faceButton"], sizes["buttonWidth"]):
        art[f"images/button-{w}.png"] = rounded(w, sizes["buttonHeight"], sizes["radius"], 0, black, black)
    for kind, colour in (("sign", "scrim"), ("tick", "accent")):
        d = int(sizes["tick" if kind == "sign" else "count"])
        value = rgb(colour)
        art[f"images/{kind}.png"] = png(d, d, lambda x, y: (*value[:3], (value[3:] or b'\xff')[0] if math.hypot(x+.5-d/2,y+.5-d/2)<d/2 else 0))
    return art
