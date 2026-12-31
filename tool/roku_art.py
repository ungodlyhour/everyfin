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
        art[f"images/question-{suffix}.png"] = rounded(
            round(scale * sizes["questionWidth"]), round(scale * sizes["questionWidth"] / 4),
            scale * sizes["questionRadius"], 0, rgb("surface"), None)
        for key, width, high in (("subject", "optionWidth", "subjectHeight"), ("option", "optionWidth", "optionHeight"),
                                 *((width, width, "optionHeight") for width in ("panelRow", "ruleWidth", "sideRow"))):
            art[f"images/{key}-{suffix}.png"] = rounded(
                round(scale * sizes[width]), round(scale * (sizes[high] - sizes["smallGap"])),
                scale * sizes["radius"], 0, white, None)
        side = sizes["searchSide"] - sizes["gutter"]
        for name, cols, high in (("key", 6, "keyHeight"), ("long", 3, "keyHeight"), ("pad", 3, "padHeight")):
            width = round(scale * ((side + sizes["keyGap"]) / cols - sizes["keyGap"]))
            for state in ("surfaceRaised", "focus"):
                art[f"images/{name}-{state}-{suffix}.png"] = rounded(
                    width, round(scale * sizes[high]), sizes["keyRadius"] * scale, 0, rgb(state), None)
        for name, inset, tone in (("outline", 0, "surfaceRaised"), ("line", sizes["overlap"], "surface")):
            art[f"images/search-{name}-{suffix}.png"] = rounded(
                round((side - inset * 2) * scale), round((sizes["searchLine"] - inset * 2) * scale),
                (sizes["radius"] - inset) * scale, 0, rgb(tone), None)
        diameter = int(scale * sizes["pinDot"])
        for state in ("next", "empty", "filled"):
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
        w = round(scale * sizes["signInCode"])
        art[f"images/signInCode-{suffix}.png"] = rounded(w, w, scale * sizes["radius"], 0, white, None)
        w = round(scale * sizes["artistPhoto"])
        art[f"images/mask-artistPhoto-{suffix}.png"] = rounded(w, w, w / 2, 0, white, None)
        art[f"images/artistPhoto-{suffix}.png"] = rounded(w, w, w / 2, 0, black, black)
        for key in ("albumSongs", "songRows"):
            art[f"images/{key}-{suffix}.png"] = rounded(
                round(scale * sizes[key]["w"]), round(scale * sizes[key]["h"]), scale * sizes["radius"], 0, white, None)
        art[f"images/music-sign-{suffix}.png"] = rounded(
            round(scale * sizes["songSign"]), round(scale * sizes["corner"]), scale * sizes["radius"], 0, rgb("surface"), None)
        for key in ("songMain", "songButton"):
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
        for shape in ("listFace", "poster", "square", "round", "wide", "portrait", "episode", "face", "avatar"):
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
                          *((name, sizes[name]) for name in ("scheduleList", "ruleList", "channelList", "seriesList", "songList", "filmList")),
                          *((name + "-lifted", sizes[name]) for name in ("songList", "filmList"))):
            art[f"images/{name}-{suffix}.png"] = rounded(
                round(scale * (row["w"] + 2 * row["inset"])), round(scale * row["h"]),
                (sizes["radius"] - sizes["border"]) * scale, sizes["border"] * scale, rgb("surfaceRaised"), rgb("accent") if name.endswith("-lifted") else white, filled=True)
        art[f"images/mask-rulePicture-{suffix}.png"] = rounded(
            round(scale * sizes["rulePicture"]), round(scale * sizes["ruleHeight"]), scale * sizes["badgeRadius"], 0, white, None)
        for name, size in (("songEntry", dict.fromkeys(("w", "h"), sizes["songEntry"])), ("filmEntry", sizes["filmEntry"])):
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
        height = round(scale * (data["styles"]["label"]["height"] * data["styles"]["label"]["fontSize"] + 2 * sizes["noticeInset"]))
        radius = round(scale * sizes["radius"])
        for side in ("left", "right"):
            def notice(x, y):
                dx = radius - x - .5 if side == "left" else x + .5
                dy = max(0, radius - min(y, height - 1 - y) - .5)
                return *rgb("surfaceRaised"), round(255 * min(1, max(0, radius + .5 - math.hypot(dx, dy))))
            art[f"images/notice-{side}-{suffix}.png"] = png(radius, height, notice)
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
