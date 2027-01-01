#!/usr/bin/env python3
"""Read the shared TV theme. Run without arguments to update the Roku source, or use css for a stylesheet."""
import argparse
import ast
from functools import partial
import json
import math
from pathlib import Path
import re
import sys
import struct

ROOT = Path(__file__).resolve().parents[1]
CLIENT = ROOT / "apps/client/lib"
OUTPUT = ROOT / "apps/roku/rules/look.brs"
CONSTANTS = ROOT / "packages/core/lib/src/constants.dart"
CODES = ROOT / "packages/core/lib/src/language/language_codes.dart"
LANGUAGES = ROOT / "apps/roku/rules/languages.brs"
FONTS = ROOT / "tool/fonts"


def require(pattern, text, what):
    match = re.fullmatch(pattern, text)
    if not match:
        raise ValueError(f"Cannot read {what} in the client. Update tool/look.py for this form.")
    return match


def fields(source, name):
    found = re.search(r"abstract final class " + name + r" \{([^{}]*)\}", source)
    if not found:
        raise ValueError(f"Cannot find the declarations of {name}.")
    body = " ".join(re.sub(r"//[^\n]*", "", found[1]).split())
    for declaration in body.split(";"):
        if declaration.strip():
            yield require(r"static (?:const|final) (\w+) = (.+)", declaration.strip(), name).groups()


def colour(value, palette):
    if value in palette:
        return palette[value]
    if value == "Color(ground)":
        return palette["ground"] + "00"
    match = require(r"Color\(0x([0-9A-F]{2})([0-9A-F]{6})( \| ground)?\)", value, "a colour")
    rgb = int(match[2], 16)
    if match[3]:
        rgb |= int(palette["ground"][1:], 16)
    return f"#{rgb:06X}" + (match[1] if match[1] != "FF" else "")


def styles(theme, palette):
    result = {}
    for name, expr in fields(theme, "TextStyles"):
        match = require(r"(?:TextStyle|(\w+)\.copyWith)\((.*)\)", expr, name)
        style = result[match[1]].copy() if match[1] else {}
        body = match[2].strip().rstrip(",")
        if "shadows:" in body:
            body, shadows = body.split(", shadows: ")
            require(r"const \[ Shadow\(color: Color\(0xFF000000\), blurRadius: 4, offset: Offset\(0, 2\)\), "
                    r"Shadow\(color: Color\(0xFF000000\), blurRadius: 10\), \]", shadows, "subtitle shadows")
            style["shadow"] = "0 2px 4px black, 0 0 10px black"
        for entry in body.split(", "):
            key, value = require(r"(\w+): (.+)", entry, name).groups()
            if key in ("fontSize", "height", "letterSpacing"):
                style[key] = float(require(r"\d+(?:\.\d+)?", value, name)[0])
            elif key == "fontWeight":
                style[key] = int(require(r"FontWeight.w([4567]00)", value, name)[1])
            elif key == "color":
                style[key] = palette[require(r"Palette\.(\w+)", value, name)[1]]
            elif (key, value) != ("decoration", "TextDecoration.none"):
                raise ValueError(f"Cannot read {name}'s {key} in TextStyles.")
        result[name] = style
    del result["_base"]
    return result


def cmap(font):
    def short(offset):
        return struct.unpack_from(">H", font, offset)[0]

    for at in range(12, 12 + short(4) * 16, 16):
        if font[at:at + 4] != b"cmap":
            continue
        start = struct.unpack_from(">I", font, at + 8)[0]
        for table in range(start + 4, start + 4 + short(start + 2) * 8, 8):
            base = start + struct.unpack_from(">I", font, table + 4)[0]
            if short(table) not in (0, 3):
                continue
            if short(base) == 12:
                groups = struct.unpack_from(">I", font, base + 12)[0]
                for at in range(base + 16, base + 16 + groups * 12, 12):
                    first, last, glyph = struct.unpack_from(">III", font, at)
                    for code in range(first + (glyph == 0), last + 1):
                        yield code, glyph + code - first
                continue
            if short(base) != 4:
                continue
            size = short(base + 6)
            for end in range(base + 14, base + 14 + size, 2):
                first = short(end + size + 2)
                delta = short(end + 2 * size + 2)
                pos = end + 3 * size + 2
                for code in range(first, short(end) + 1):
                    glyph = short(pos + short(pos) + (code - first) * 2) if short(pos) else code
                    if glyph and (glyph + delta) % 65536:
                        yield code, (glyph + delta) % 65536


def advances(face, weight):
    """The ASCII advances in thousandths of an em for the TV's buttons and short lines, that of the dot for a secret and
    that of the sign for what does not fit."""
    font = (FONTS / f"{face}-{weight}.ttf").read_bytes()
    offsets = {font[i:i+4]: struct.unpack_from(">I", font, i+8)[0]
               for i in range(12, 12 + struct.unpack_from(">H", font, 4)[0] * 16, 16)}
    units = struct.unpack_from(">H", font, offsets[b"head"] + 18)[0]
    metrics = struct.unpack_from(">H", font, offsets[b"hhea"] + 34)[0]
    glyphs = dict(cmap(font))
    def width(code):
        offset = offsets[b"hmtx"] + 4 * min(glyphs[code], metrics - 1)
        return round(1000 * struct.unpack_from(">H", font, offset)[0] / units)
    return [width(code) for code in (*range(32, 127), 0x2022, 0x2026)]


def measurement(client, file, pattern, label):
    text = (client / (file + ".dart")).read_text()
    match = re.search(pattern, text)
    if not match:
        raise ValueError(f"Cannot read {label} in {file}.dart.")
    return int(match[1])


def read(client=CLIENT):
    theme = (client / "theme.dart").read_text()
    palette, sizes, durations, icons = {}, {}, {}, {}
    for name, value in fields(theme, "Palette"):
        if name == "ground":
            palette[name] = "#" + require(r"0x([0-9A-F]{6})", value, name)[1]
        elif name == "people":
            palette[name] = [colour(c, palette) for c in require(r"\[ (.+), \]", value, name)[1].split(", ")]
        else:
            palette[name] = colour(value, palette)
    for name, value in fields(theme, "Sizes"):
        if value.startswith("Size("):
            w, h = require(r"Size\(([\d.]+), ([\d.]+)\)", value, name).groups()
            sizes[name] = dict(w=float(w), h=float(h))
        else:
            sizes[name] = float(require(r"\d+(?:\.\d+)?", value, name)[0])
    constants = (client / "constants.dart").read_text() + CONSTANTS.read_text()
    for name in ("backdropDelay", "backdropFade", "focusDuration", "scrollDuration", "searchDelay"):
        m = re.search(r"^const " + name + r" = Duration\(milliseconds: (\d+)\);$", constants, re.M)
        if not m:
            raise ValueError(f"Cannot read {name} as milliseconds in constants.dart.")
        durations[name] = int(m[1])
    for name in ("screensaverFade", "screensaverRetry", "musicRestDelay", "restStep", "readingLimit"):
        m = re.search(r"^const " + name + r" = Duration\((milliseconds|seconds|minutes): (\d+)\);$", constants, re.M)
        if not m:
            raise ValueError(f"Cannot read {name} in constants.dart.")
        durations[name] = int(m[2]) * {"milliseconds": 1, "seconds": 1000, "minutes": 60000}[m[1]]
    for name, expr in fields((client / "icons.dart").read_text(), "AppIcons"):
        if (name, expr) != ("_family", "'MaterialIcons'"):
            icons[name] = int(require(r"IconData\(0x([a-f0-9]+), fontFamily: _family(?:, matchTextDirection: true)?\)", expr, name)[1], 16)
    for file, pattern, key in (("backdrop", r"const _size = Size\((\d+), (\d+)\);", "backdrop"),
                               ("shelves_with_heading", r"final top = min\(([\d.]+),", "rowsTop"),
                               ("item_heading", r"const widest = ([\d.]+);", "summaryWidth"),
                               ("room", r"get headTop => topBar \+ (\d+);", "headGap"),
                               ("focus_frame", r"isFocused \? ([\d.]+) : 1,", "zoom"),
                               ("focus_frame", r"color: Palette.focus, width: (\d+),", "border"),
                               ("play_picture", r"const _sign = ([\d.]+);", "sign")):
        found = re.search(pattern, (client / "components" / (file + ".dart")).read_text())
        if not found:
            raise ValueError(f"Cannot read {key} in {file}.dart.")
        sizes[key] = dict(w=int(found[1]), h=int(found[2])) if key == "backdrop" else float(found[1])
    measure = partial(measurement, client)
    durations["finsRound"] = measure("components/spinner", r"round = Duration\(milliseconds: (\d+)\)", "round of the fins")
    durations["finsDelay"] = measure("constants", r"spinnerDelay = Duration\(milliseconds: (\d+)\)", "time before the fins")
    sizes["fins"] = measure("components/spinner", r"this.size = (\d+)", "fins")
    sizes["statusFins"] = measure("screens/connect_screen", r"_isSearching\) const Spinner\(size: (\d+)\)", "fins beside a line")
    sizes["statusGap"] = measure("screens/connect_screen", r"return Row\(\s+spacing: (\d+)", "space before those")
    question = "components/question"
    sizes.update(
        questionWidth=measure(question, r"const _width = (\d+)\.0;", "question width"),
        questionRadius=measure(question, r"const _radius = (\d+)\.0;", "question radius"),
        questionInset=measure(question, r"horizontal: (\d+), vertical:", "question inset"),
        questionTop=measure(question, r"horizontal: \d+, vertical: (\d+)", "question top"),
        questionGap=measure(question, r"spacing: (\d+),\s+children: \[\s+MarkableLine", "question text spacing"),
        questionActions=measure(question, r"SizedBox\(height: (\d+)\),\s+below", "question actions"),
    )
    people = "screens/people_screen"
    door = "screens/sign_in_screen"
    connect = "screens/connect_screen"
    guests = "screens/device_request_view"
    code_share = measure(connect, r"flex: (\d+),\s+child: StayAwake", "width of the code for a phone")
    list_share = measure(connect, r"Expanded\(flex: (\d+), child: _buildList", "width of the servers beside it")
    sizes.update(
        entryLeft=measure(connect, r"EdgeInsets.fromLTRB\((\d+), \d+, \d+, \d+\)", "left inset"),
        entryTop=measure(connect, r"TextStyles.display\),\s+const SizedBox\(height: (\d+)\),\s+Expanded\(\s+child: Row", "space above the code"),
        entrySpace=measure(connect, r"const SizedBox\(width: (\d+)\),\s+Expanded\(flex", "space beside the servers"),
        entryGap=measure(connect, r"spacing: (\d+),\s+children: \[\s+Text\(t\('entry_title'\)", "space below its title"),
        entryInset=measure(connect, r"static const _codeSpace = (\d+)\.0;", "space beside the code"),
        pairGap=measure(connect, r"spacing: (\d+),\s+children: \[\s+PairNumber", "space below the number of both"),
        entryCode=measure(connect, r"static const _codeSize = (\d+)\.0;", "code for a phone"),
    )
    sizes["serverSide"] = round((sizes["canvas"]["w"] - 2 * sizes["entryLeft"] - sizes["entrySpace"])
                                * list_share / (code_share + list_share))
    play = "components/play_picture"
    card = "components/item_card"
    sizes.update(
        face=measure(people, r"sizeIn\(Room room\) => room.isLow \? \d+ : (\d+);", "face diameter"),
        faceGap=measure(people, r"static const gap = (\d+)\.0;", "face spacing"),
        faceWords=measure(people, r"static const wordsHeight = (\d+)\.0;", "name height"),
        peopleGap=measure(people, r"const Flexible\(child: SizedBox\(height: (\d+)\)\)", "people spacing"),
        addSize=measure(people, r"Icon\(AppIcons.add, size: (\d+),", "add icon"),
        serversTop=measure(connect, r"const SizedBox\(height: (\d+)\),\s+Text\(t\('connect_title'\)", "servers title"),
        serversGap=measure(connect, r"TextStyles.display\),\s+const SizedBox\(height: (\d+)\),\s+Expanded\(child: _buildList", "space above the servers"),
        serverStatus=measure(connect, r"SizedBox\(height: (\d+), child: _status", "line above the servers"),
        serverSpace=measure(connect, r"child: _status\(\)\),\s+const SizedBox\(height: (\d+)\)", "space below that line"),
        serverRow=measure(connect, r"PageColumn\(\s+width: (\d+),", "list of servers"),
        signInLeft=measure(door, r"const EdgeInsets.fromLTRB\((\d+),", "left inset"),
        signInTop=measure(door, r"const EdgeInsets.fromLTRB\(\d+, (\d+),", "top inset"),
        guestFace=measure(guests, r"_faceSize = (\d+)\.0;", "face of a guest"),
        guestWidth=measure(guests, r"static const _width = (\d+)\.0;", "place of a guest"),
        guestGap=measure(guests, r"spacing: (\d+),\s+children: \[\s+Semantics", "space around the guests"),
        guestSpace=measure(guests, r"spacing: (\d+),\s+runSpacing", "space between guests"),
        guestRows=measure(guests, r"runSpacing: (\d+)", "space between rows of guests"),
        guestName=measure(guests, r"spacing: (\d+),\s+children: \[\s+Avatar", "space above the name of a guest"),
        codeWidth=measure(door, r"static const _codeWidth = (\d+)\.0;", "code width"),
        signInCode=measure(door, r"RequestPicture\(server: widget.server, quickConnect: _quickConnect, size: (\d+)\)", "QR code"),
        helpGap=measure(door, r"spacing: (\d+),\s+children: \[\s+RequestPicture", "space beside the QR code"),
        codeGap=measure(door, r"get _gap => SizedBox\(height: _isTight \? \d+ : (\d+)\);", "code spacing"),
        sign=measure(play, r"static const _sign = (\d+)\.0;", "play sign"),
        icon=measure(play, r"Icon\(AppIcons.play, size: (\d+),", "play icon"),
        lineInset=measure(card, r"Positioned\(left: (\d+), right:", "line inset"),
        barHeight=measure(card, r"ProgressLine\(.*this.height = (\d+)\}", "line height"),
        tick=measure(card, r"Icon\(AppIcons.watched, size: (\d+),", "watched icon"),
        count=measure(card, r"BoxConstraints\(minWidth: (\d+)\)", "count"),
    )
    sizes["faceSlot"] = sizes["face"] + sizes["faceGap"]
    ahead = re.search(r"static const ahead = (.+);", (client / "components/item_card.dart").read_text())
    if not ahead:
        raise ValueError("Cannot read the progress colour in item_card.dart.")
    palette["ahead"] = colour(ahead[1], palette)
    palette["songMain"] = colour(re.search(r"button.isMain \? const (Color\(0x\w+\)) : Palette.clear", (client / "screens/music/transport.dart").read_text())[1], palette)
    palette["nothing"] = palette["text"] + f"{round(255 * float(re.search(r'button.isFaint => color.withValues\(alpha: ([\d.]+)\)', (client / 'screens/music/transport.dart').read_text())[1])):02X}"
    # SceneGraph line boxes and space for the native keyboard, in units of the TV canvas.
    page = "screens/details/details_page"
    head = "screens/details/details_heading"
    badge = "components/file_badges"
    buttons = "components/button_row"
    sizes.update(
        headingHeight=measure(head, r"heightOf\(BuildContext context\) => (\d+) \*", "heading height"),
        logoWidth=measure(head, r"const _logo = Size\((\d+),", "logo width"),
        logoHeight=measure(head, r"const _logo = Size\(\d+, (\d+)\)", "logo height"),
        starGap=measure("components/facts_line", r"only\(end: (\d+)\)", "gap behind a star"),
        factHeight=measure(head, r"const _smallLine = (\d+)\.0;", "facts line"),
        actionHeight=measure(page, r"const _buttonsHeight = (\d+)\.0;", "actions"),
        choiceHeight=measure(page, r"const _choicesHeight = (\d+)\.0;", "choices"),
        sectionGap=measure(page, r"const _space = (\d+)\.0;", "section gap"),
        peek=measure(page, r"const _peek = (\d+)\.0;", "previous section"),
        actionSpace=measure(buttons, r"get _gap => widget.isQuiet \? \d+ : (\d+);", "button spacing"),
        iconGap=measure(buttons, r"static const _gap = (\d+)\.0;", "icon spacing"),
        actionInset=measure(buttons, r"when widget.isQuiet => margin,\s+_ => (\d+),", "button inset"),
        badgeHeight=measure(badge, r"const _height = (\d+)\.0;", "badge height"),
        badgeGap=measure(badge, r"const _gap = (\d+)\.0;", "badge gap"),
        badgeRadius=measure(badge, r"const _radius = (\d+)\.0;", "badge corners"),
        sharedInset=measure("screens/details/shared_row", r"padding: const EdgeInsets.all\((\d+)\)", "list inset"),
    )
    sizes.update(
        choicesHeight=measure("screens/details/details_page", r"_choicesHeight = (\d+)\.0;", "line of choices"),
        seasonHeight=measure("screens/details_screen", r"id: 'seasons',\s+height: (\d+),", "season line"),
        side=measure("components/split_page", r"_sideWidth = (\d+)\.0;", "season column"),
        splitGap=measure("components/split_page", r"copyWith\(start: (\d+)\)", "column gap"),
        settingsTop=measure("screens/settings/settings_page", r"_buildHead\(top: (\d+), bottom: \d+\)", "settings title"),
        settingsGap=measure("screens/settings/settings_page", r"_buildHead\(top: \d+, bottom: (\d+)\)", "settings text spacing"),
        asideGap=measure("screens/settings/settings_page", r"spacing: (\d+),\s+children: \[\s+Expanded\(child: words\)", "space beside a text"),
        noticeGap=measure("screens/settings/settings_page", r"only\(top: (\d+), bottom: bottom\)", "space above a notice"),
        aboutCode=measure("screens/settings/about_page", r"const _codeSize = (\d+)\.0;", "QR code"),
        logoWide=measure("screens/settings/about_page", r"TmdbLogo\(width: (\d+)\)", "TMDB logo"),
        logoSpace=measure("screens/settings/about_page", r"spacing: (\d+),\s+children: \[\s+const TmdbLogo", "space below the TMDB logo"),
        readingWidth=measure("components/reading_page", r"static const _width = (\d+)\.0;", "reading width"),
        readingTop=measure("components/reading_page", r"static const _around = (\d+)\.0;", "space above a text"),
        readingGap=measure("components/reading_page", r"this\.spacing = (\d+)", "space between paragraphs"),
        formatName=measure("screens/settings/device_formats", r"SizedBox\(width: (\d+), child: name\)", "name of a format"),
        optionWidth=measure("screens/settings/settings_page", r"static const width = (\d+)\.0;", "settings width"),
        settingsAlone=measure("screens/settings/settings_page", r"_buildHead\(top: (\d+), bottom: \d+\), if", "title of a page of settings by itself"),
        settingsBelow=measure("screens/settings/settings_page", r"_buildHead\(top: \d+, bottom: (\d+)\), if", "space below that title"),
        namesWidth=measure("screens/settings/settings_view", r"_listWidth = (\d+)\.0;", "names of the settings"),
        namesGap=measure("screens/settings/settings_view", r"_between = (\d+)\.0;", "space beside the names of the settings"),
        namesCalm=measure("screens/settings/settings_view", r"_calm = Duration\(milliseconds: (\d+)\)", "wait before a page of settings is shown"),
        nameRow=measure("components/setting_list", r"names\((\d+)\)", "name of a page of settings"),
        cardRow=measure("components/setting_list", r"cards\((\d+)\)", "setting on a card"),
        cardSide=measure("components/option_menu", r"static const _side = (\d+)\.0;", "side of a card"),
        cardSpace=measure("components/option_menu", r"/// Between two cards.\s+static const _gap = (\d+)\.0;", "space between cards"),
        cardTitle=measure("components/option_menu", r"_titleGap = (\d+)\.0;", "space above the heading of a card"),
        cardsFoot=measure("components/edges", r"static const space = (\d+)\.0;", "space below a list that goes on to the foot of the screen"),
        cardUnder=measure("components/option_menu", r"_underTitle = (\d+)\.0;", "space below the heading of a card"),
        optionAir=measure("components/option_menu", r"static const _air = (\d+)\.0;", "space above the words of a setting"),
        optionArrow=measure("components/option_menu", r"_arrowSize = (\d+)\.0;", "arrow of a setting"),
        flag=dict(w=measure("components/flag_switch", r"size = Size\((\d+),", "switch"), h=measure("components/flag_switch", r"size = Size\(\d+, (\d+)\)", "switch")),
        flagOn=measure("components/flag_switch", r"_knobOn = (\d+)\.0;", "knob of a switch that is on"),
        flagOff=measure("components/flag_switch", r"_knobOff = (\d+)\.0;", "knob of a switch that is off"),
        flagLine=measure("components/flag_switch", r"static const _line = (\d+)\.0;", "edge of a switch"),
        optionIcon=measure("components/option_menu", r"static const iconSize = (\d+)\.0;", "option icon"),
        optionGap=measure("components/option_menu", r"const inset = \d+\.0;\s+static const _gap = (\d+)\.0;", "option icon gap"),
        optionHeight=measure("components/option_menu", r"defaultRowHeight = (\d+)\.0;", "option height"),
        optionInset=measure("components/option_menu", r"const inset = (\d+)\.0;", "option inset"),
        listExtra=measure("components/row_list", r"picture.height \+ \(Room.of\(context\).isNarrow \? \d+ : (\d+)\)", "episode spacing"),
        episode=dict(w=measure("screens/details/episode_row", r": const Size\((\d+),", "episode width"),
                     h=measure("screens/details/episode_row", r": const Size\(\d+, (\d+)\)", "episode height")),
    )
    sizes["longName"] = measure(head, r"const _longName = (\d+);", "long name")
    sizes["storyInset"] = measure("screens/details/story", r"const inset = (\d+)\.0;", "story inset")
    sizes["storySpace"] = measure("screens/details/story", r"const _space = (\d+)\.0;", "story spacing")
    sizes.update(overlap=2, avatar=30, navHeight=44, navWidth=88, navTop=28, cardTop=40, captionTop=12,
                 detailTop=31, rowExtra=108, factsTop=63, overviewTop=95, episodeGap=30, titleWidth=840,
                 buttonWidth=280, buttonHeight=44, summaryHeight=200, storyTop=277,
                 smallGap=4, gap=12, faceButton=234, actionGap=40, titleLine=476, summaryLeading=25, menuWidth=480, menuRow=58)
    sizes.update(
        gridBottom=measure("components/item_grid", r"_bottom = (\d+)\.0;", "grid bottom"),
        maxCount=measure(card, r"_most = (\d+);", "largest count"),
        gridTop=measure("components/item_grid", r"_top = (\d+)\.0;", "grid top"),
        gridGap=measure("components/item_grid", r"_rowGap = (\d+)\.0;", "grid gap"),
        gridCaption=measure("components/picture_card", r"labelHeightOf\(BuildContext context\) => (\d+) \*", "grid caption"),
        sectionInset=measure("components/tabbed_view", r"const SizedBox\(height: (\d+)\)", "section spacing"),
        toolGap=measure("screens/item_list_view", r"const SizedBox\(height: (\d+)\)", "tool spacing"),
        lettersFrom=measure("screens/item_list_view", r"_lettersFrom = (\d+);", "letters threshold"),
        headingGap=measure("screens/item_list_view", r"textBaseline: TextBaseline.alphabetic,\s+spacing: (\d+)", "space beside the title of a list"),
        musicTitleGap=measure("screens/music/music_list_view", r"copyWith\(bottom: (\d+)\),\s+child: Text\(title", "space below the title of a list of music"),
        musicToolGap=measure("screens/music/music_list_view", r"copyWith\(bottom: (\d+)\),\s+child: Row", "space below the tools of a list of music"),
        songsEnd=measure("screens/music/song_list", r"inset: SongRow.inset\).copyWith\(bottom: (\d+)\)", "space below a list of songs"),
        cornerWidth=measure("screens/screen_corner", r"class _Person [\s\S]*?static const width = (\d+)\.0;", "person in the corner")
        + measure("screens/screen_corner", r"static const _gap = (\d+)\.0;", "space beside the corner"),
        namedInset=measure(card, r"padding: const EdgeInsets.all\((\d+)\),\s+alignment", "margin of a name as a picture"),
        allIcon=measure("components/shelf_row", r"Icon\(AppIcons.look, size: (\d+)", "icon of the way to a whole row"),
        allGap=measure("components/shelf_row", r"spacing: (\d+),\s*children: \[\s*Icon\(AppIcons.look", "space below that icon"),
        rail=measure("components/letter_rail", r"_seenWidth = (\d+)\.0;", "letters width"),
    )
    sizes.update(
        pinLength=measure("constants", r"const pinLength = (\d+);", "PIN length"),
        pinWidth=measure("components/digit_input", r"_keyboardWidth = (\d+)\.0", "PIN width"),
        pinHeight=measure("components/digit_pad", r"bestKey = (\d+)\.0", "PIN keys"),
        pinGap=measure("components/digit_pad", r"gap = (\d+)\.0", "PIN key spacing"),
        pinDot=measure("screens/pin_screen", r"const size = (\d+)\.0", "PIN dots"),
        pinStroke=measure("screens/pin_screen", r"Palette.textMuted, width: (\d+)\)", "PIN outline"),
        pinSpace=measure("screens/pin_screen", r"spacing: (\d+),", "PIN spacing"),
        pinMessage=measure("screens/pin_screen", r"_messageHeight = (\d+)\.0", "PIN message"),
        pinTitleGap=measure("screens/pin_screen", r"const SizedBox\(height: (\d+)\)", "PIN title"),
        codeLength=measure("constants", r"const quickConnectLength = (\d+);", "length of a code"),
        digitCell=dict(w=measure("screens/settings/approve_device_screen", r"build\(BuildContext context\) => Container\(\s+width: (\d+),\s+height: height", "digit of a code"),
                       h=measure("screens/settings/approve_device_screen", r"class _Digit [\s\S]+?height = (\d+)\.0", "digit of a code")),
        digitSpace=measure("components/digit_input", r"this\.spacing = (\d+),", "space between the digits of a code"),
        approveTop=measure("screens/settings/approve_device_screen", r"const SizedBox\(height: (\d+)\),\s+SizedBox\(", "space above the help for a code"),
        approveHelp=measure("screens/settings/approve_device_screen", r"SizedBox\(\s+width: (\d+),", "help for a code"),
        approveGap=measure("screens/settings/approve_device_screen", r"\),\s+const SizedBox\(height: (\d+)\),\s+\]\),", "space above a code"),
        approveMessage=measure("screens/settings/approve_device_screen", r"_messageHeight = (\d+)\.0", "message below a code"),
        approveBelow=measure("screens/settings/approve_device_screen", r"isTight \? \d+ : (\d+)\)", "space below the keys for a code"),
        profileFace=measure("screens/settings/profile_page", r"_pictureSize = (\d+)\.0", "face above the profile"),
        profileSpace=measure("screens/settings/settings_page", r"spacing: isTight \? \d+ : (\d+)", "space beside that face"),
        doorGap=measure(door, r"SizedBox\(width: _isTight \? \d+ : (\d+)\)", "sign-in columns"),
        doorInset=measure(door, r"const SizedBox\(height: (\d+)\)", "sign-in options"),
        doorEnd=measure(door, r"const EdgeInsets.fromLTRB\(\d+, \d+, \d+, (\d+)\)", "bottom inset"),
        doorBusy=measure(door, r"spacing: (\d+),\s+children: \[\s+Flexible\(\s+child: Text\(t\(_hasCode", "space before the fins of a sign-in"),
        doorMessage=measure(door, r"const EdgeInsets.only\(bottom: (\d+)\)", "space below why nobody came in"),
        doorNotice=measure(door, r"const EdgeInsets.only\(top: (\d+)\)", "space above the notice of the server"),
        listFace=measure("components/avatar", r"inList = (\d+)\.0", "list face"),
    )
    sizes["round"] = sizes["square"]
    keyboard = "components/tv_keyboard"
    line_input = "components/text_input"
    sizes.update(
        searchSide=measure("screens/search_view", r"_besideKeyboard\(\) => Row\([\s\S]+?width: (\d+),", "search column"),
        searchLine=measure(line_input, r"class TypedLine[\s\S]+?height = (\d+)\.0", "search line"),
        searchInset=measure(line_input, r"padding: const EdgeInsets.symmetric\(horizontal: (\d+)\)", "typing margin"),
        caret=measure(line_input, r"Container\(width: 2, height: (\d+)", "caret"),
        typingWidth=measure("screens/text_entry_screen", r"PageColumn\(\s+width: (\d+)", "width of a page with a keyboard"),
        typingDetail=measure("screens/text_entry_screen", r"only\(top: (\d+)\)", "space above its help"),
        typingTop=measure("screens/text_entry_screen", r"const SizedBox\(height: (\d+)\)", "space above its line"),
        typingGap=measure(line_input, r"crossAxisAlignment: CrossAxisAlignment.start,\s+spacing: (\d+)", "space below its line"),
        keyGap=measure(keyboard, r"const _gap = (\d+)\.0", "key spacing"),
        keyHeight=measure(keyboard, r"const _keyHeight = (\d+)\.0", "letter height"),
        keyRadius=measure(keyboard, r"BorderRadius.circular\((\d+)\)", "key corners"),
        padHeight=measure(keyboard, r"const _padHeight = (\d+)\.0", "digit height"),
        searchSpace=measure("components/guessed_input", r"const SizedBox\(height: (\d+)\)", "space above keyboard"),
        wordHeight=measure("components/guessed_input", r"const _wordsHeight = (\d+)\.0", "word choices"),
        faint=measure(keyboard, r"color.withValues\(alpha: 0\.(\d+)\)", "faint letters") / 100,
    )
    controls = "screens/player_controls"
    music = "screens/music/now_playing_screen"
    cover = "screens/music/cover"
    shade = re.search(r"this.shade = const Color\(0xFF([0-9A-F]{2})\1\1\)", (client / (cover + ".dart")).read_text())
    if not shade:
        raise ValueError("Cannot read the cover shade in cover.dart.")
    palette["coverShade"] = "#" + shade[1] * 3
    transport = "screens/music/transport"
    sizes.update(
        glowWidth=measure(cover, r"_width = (\d+);", "blurred cover width"),
        glowBlur=measure(cover, r"_blur = (\d+);", "cover blur"),
        songSign=measure("screens/music/music_sign", r"width = (\d+)\.0;", "music sign"),
        songThumb=measure("screens/music/music_sign", r"_coverSize = (\d+)\.0;", "music sign cover"),
        songCover=measure(music, r"size: _coverSize\(\s+(\d+),", "song cover"),
        lyricSpace=measure(music, r"crossAxisAlignment: CrossAxisAlignment.start,\s+spacing: (\d+),", "cover beside lyrics"),
        lyricInset=measure("screens/music/lyrics_panel", r"_inset = EdgeInsets.symmetric\(horizontal: (\d+),", "lyrics inset"),
        lyricGap=measure("screens/music/lyrics_panel", r"vertical: Hands.canTouch\(context\) \? \d+ : (\d+)", "lyrics gap"),
        songSpace=measure(music, r"spacing: (\d+),", "cover spacing"),
        songSide=measure(music, r"_sideWidth = (\d+)\.0;", "small cover"),
        songBeside=measure(music, r"_sideWidth = (\d+)\.0;", "words below the small cover"),
        songWidth=measure(music, r"_titleWidth = (\d+)\.0;", "song title"),
        songTimeline=measure(music, r"_timelineWidth = (\d+)\.0;", "song timeline"),
        songTop=measure(music, r"sidesOf\(context, top: (\d+),", "song top"),
        songBottom=measure(music, r"sidesOf\(context, top: \d+, bottom: (\d+)\)", "space below the buttons of a song"),
        songLineGap=measure(music, r"_buildTimeline\(\)\),\s+const SizedBox\(height: (\d+)\)", "space between the timeline and the buttons of a song"),
        songUnderCover=measure(music, r"crossAxisAlignment: CrossAxisAlignment.start,\s+spacing: (\d+),\s+children: \[\s+if \(cover > 0\)", "words below the small cover of a song"),
        songWordsBig=measure(music, r"spacing: isBig \? (\d+) : \d+,", "space between the words of a song"),
        songWordsSmall=measure(music, r"spacing: isBig \? \d+ : (\d+),", "space between the words below a small cover"),
        songSoundBig=measure(music, r"only\(top: isBig \? (\d+) : \d+\)", "space above the sound of a song"),
        songSoundSmall=measure(music, r"only\(top: isBig \? \d+ : (\d+)\)", "space above the sound below a small cover"),
        songLabel=measure(transport, r"_labelHeight = (\d+)\.0;", "height of the name of a song button"),
        songMainIcon=measure(transport, r"size: button.isMain \? _RoundButton.mainSize : size,\s+iconSize: button.isMain \? (\d+) : size / 2,", "sign of the pause button"),
        songTimeGap=measure(transport, r"_buildRow\(style, gap: (\d+), before: \d+, after: \d+\)", "space beside the line of a song"),
        songBefore=measure(transport, r"_buildRow\(style, gap: \d+, before: (\d+), after: \d+\)", "time of a song"),
        songAfter=measure(transport, r"_buildRow\(style, gap: \d+, before: \d+, after: (\d+)\)", "rest of a song"),
        songLine=measure(transport, r"thickness: isLit \? \d+ : (\d+)", "line of a song"),
        songLineLit=measure(transport, r"thickness: isLit \? (\d+) : \d+", "line of a song with the remote on it"),
        songKnob=measure(transport, r"_knob = (\d+)\.0;", "mark on the line of a song"),
        songGap=measure(transport, r"_usualGap = (\d+)\.0;", "transport spacing"),
        songMain=measure(transport, r"mainSize = (\d+)\.0;", "pause button"),
        songButton=measure(transport, r"usualSize = (\d+)\.0;", "song buttons"),
        songName=measure(transport, r"_labelWidth = (\d+)\.0;", "name of a song button"),
        songNameGap=measure(transport, r"mainAxisSize: MainAxisSize.min,\s+spacing: (\d+),\s+children: \[\s+SizedBox\(\s+height: mainSize", "space above the name of a song button"),
    )
    album = "screens/music/album_screen"
    artist = "screens/music/artist_screen"
    songs = "screens/music/song_list"
    person = "screens/details/person_screen"
    sizes.update(
        personRoom=measure(person, r"_roomForLife = (\d+)\.0;", "room for a life"),
        personWork=measure(person, r"id: 'instead', height: (\d+)", "room for what somebody is in before it is there"),
        personBottom=measure(person, r"copyWith\(bottom: (\d+)\),\s+alignment: AlignmentDirectional.bottomStart", "space below a portrait"),
        personGap=measure(person, r"spacing: (\d+) - Story.inset", "space beside a portrait"),
        personWords=measure(person, r"SizedBox\(\s+width: (\d+),", "words beside a portrait"),
        personLife=measure(person, r"SizedBox\(height: (\d+)\),\s+for \(final line in life\)", "space above a life"),
        personStory=measure(person, r"SizedBox\(height: (\d+)\),\s+\?_story", "space above the story of a person"),
        albumTop=measure(album, r"_top = (\d+)\.0;", "album top"),
        albumCover=measure(album, r"_coverSize = (\d+)\.0;", "album cover"),
        albumSide=measure(album, r"_sideWidth = (\d+)\.0;", "album column"),
        albumHeight=measure(album, r"_height = (\d+)\.0;", "album height"),
        albumGap=measure(album, r"top: _top, end: (\d+)\)", "space beside an album"),
        albumPicture=measure(album, r"SizedBox\(height: (\d+)\),\s+Text\(_album.name", "space below the cover"),
        albumArtist=measure(album, r"SizedBox\(height: (\d+)\),\s+Text\(\s+_album.artistLine", "space above the artist"),
        albumFacts=measure(album, r"SizedBox\(height: (\d+)\),\s+Text\(_facts", "space above the facts of an album"),
        albumBadges=measure(album, r"EdgeInsets.only\(top: (\d+)\), child: FileBadges", "space above the sound"),
        albumActions=measure(album, r"SizedBox\(height: (\d+)\),\s+ButtonRow", "space above the buttons of an album"),
        albumEnd=measure(album, r"top: _top, bottom: (\d+)\)", "space below the songs"),
        recordPeek=measure(album, r"_peek = (\d+)\.0;", "what stays of an album"),
        artistPhoto=measure(artist, r"_photoSize = (\d+)\.0;", "photo of an artist"),
        artistHeight=measure(artist, r"_headingHeight = (\d+)\.0;", "heading of an artist"),
        artistSongs=measure(artist, r"_shownSongs = (\d+);", "songs of an artist"),
        artistTop=measure(artist, r"copyWith\(top: (\d+)\)", "artist top"),
        artistGap=measure(artist, r"spacing: (\d+),\s+children: \[\s+_photo", "space beside a photo"),
        artistActions=measure(artist, r"spacing: (\d+),\s+children: \[\s+SizedBox\(\s+height: _photoSize", "space above the buttons of an artist"),
        artistWords=measure(artist, r"SizedBox\(\s+width: (\d+),", "words beside a photo"),
        artistGenres=measure(artist, r"SizedBox\(height: (\d+)\),\s+Text\(_genres", "space above the genres"),
        artistStory=measure(artist, r"SizedBox\(height: (\d+)\),\s+Text\(overview", "space above the story of an artist"),
        artistEnd=measure(artist, r"SongList.rowHeightOf\(context\) \+ (\d+)", "space below the songs of an artist"),
        songRow=measure(songs, r"isNarrow \? \d+ : (\d+)\) \*", "song row"),
        songHeading=measure(songs, r"=> (\d+) \* RoomText", "heading of a disc"),
        songHeadingEnd=measure(songs, r"start: SongRow.inset, bottom: (\d+)\)", "space below the heading of a disc"),
        songInset=measure(songs, r"inset = (\d+)\.0;", "margin of a song"),
        songMargin=measure(songs, r"margin: const EdgeInsets.symmetric\(vertical: (\d+)\)", "space between songs"),
        songPicture=measure(songs, r"_cover = Size.square\((\d+)\)", "cover of a song"),
        songWords=measure(songs, r"SizedBox\(width: isTight \? \d+ : (\d+)\)", "words beside a cover"),
        songAlbum=measure(songs, r"width: (\d+),\s+padding: const EdgeInsetsDirectional.only\(start: \d+\)", "album of a song"),
        songAlbumInset=measure(songs, r"width: \d+,\s+padding: const EdgeInsetsDirectional.only\(start: (\d+)\)", "margin of the album of a song"),
        songHeart=measure(songs, r"width: room.isTight \? \d+ : (\d+)", "heart of a song"),
        songLength=measure(songs, r"width: room.isTight \? null : (\d+)", "length of a song"),
        songRadius=measure(songs, r"ClipRRect\(\s+borderRadius: BorderRadius.circular\((\d+)\)", "corners of a small cover"),
        shelfTitle=measure("components/shelf_row", r"heightOf\(BuildContext context\) => (\d+) \*", "heading of a shelf"),
    )
    timeline = "screens/player/timeline"
    sizes.update(
        playerHead=measure(controls, r"_headRoom = (\d+)\.0;", "player heading"),
        playerLine=measure(controls, r"_timelineRoom = (\d+)\.0;", "player timeline"),
        playerButtons=measure(controls, r"_buttonsRoom = (\d+)\.0;", "player buttons"),
        playerBottom=measure(controls, r"marginsOf\(context, bottom: (\d+)\)", "player inset"),
        playerGap=measure(controls, r"const SizedBox\(height: (\d+)\)", "player gap"),
        playerTitleGap=measure(controls, r"maxLines: 1, overflow: TextOverflow.ellipsis\),\s+const SizedBox\(height: (\d+)\)", "title gap"),
        playerBefore=measure(timeline, r"_besideLine = \(before: (\d+)\.0", "time before"),
        playerAfter=measure(timeline, r"_besideLine = .*after: (\d+)\.0", "time after"),
        playerIcon=measure(timeline, r"AppIcons.pause, size: (\d+)", "player icon"),
        playerDot=measure(timeline, r"true => isForFingers \? \d+ : (\d+),", "player mark"),
        playerThickness=measure(timeline, r"_thickness => switch \(hasFocus\) \{\s+true => (\d+),", "timeline thickness"),
        playerThin=measure(timeline, r"false => isForFingers \? \d+ : (\d+),", "quiet timeline"),
        playerPreview=measure("screens/player/seek_preview", r"usualWidth = (\d+)\.0;", "seek preview"),
        quietGap=measure(buttons, r"get _gap => widget.isQuiet \? (\d+) :", "quiet spacing"),
        iconInset=measure(buttons, r"name == null \? (\d+) : inset;", "icon inset"),
        queueStill=dict(w=measure(songs, r"_still = Size\((\d+), \d+\)", "picture in the queue"), h=measure(songs, r"_still = Size\(\d+, (\d+)\)", "height of a picture in the queue")),
        queueTop=measure("screens/music/queue_panel", r"fromLTRB\(SongRow.inset, 0, SongRow.inset, (\d+)\)", "space below the heading of the queue"),
        queueEnd=measure("screens/music/queue_panel", r"padding: const EdgeInsets.only\(bottom: (\d+)\),", "space below the last song of the queue"),
        songStageGap=measure("screens/music/now_playing_screen", r"SizedBox\(height: (\d+)\),\s+SizedBox\(width: _timelineWidth", "space above the timeline of a song"),
        queueCount=measure("screens/music/queue_panel", r"spacing: (\d+),\s+children: \[\s+Text\(t\('queue'\)", "space beside the heading of the queue"),
        infoEdge=measure("screens/player/playback_info", r": const EdgeInsets.all\((\d+)\),", "place of the playback information"),
        infoWidth=measure("screens/player/playback_info", r"static const _width = (\d+)\.0;", "playback information"),
        infoLabel=measure("screens/player/playback_info", r"_labelWidth = (\d+)\.0;", "names in the playback information"),
        infoInset=measure("screens/player/playback_info", r"fromLTRB\((\d+), \d+, \d+, \d+\)", "side of the playback information"),
        infoTop=measure("screens/player/playback_info", r"fromLTRB\(\d+, (\d+), \d+, \d+\)", "top of the playback information"),
        infoGap=measure("screens/player/playback_info", r"static const _gap = (\d+)\.0;", "lines of the playback information"),
        graphHeight=measure("screens/player/live_graphs", r"static const height = (\d+)\.0;", "graph"),
        graphGap=measure("screens/player/live_graphs", r"only\(top: (\d+)\)", "space above a graph"),
        graphNumber=measure("screens/player/live_graphs", r"width: (\d+),\s+height: LiveGraph.height", "number beside a graph"),
        timingInset=measure("screens/player/subtitle_timing", r"symmetric\(horizontal: (\d+), vertical: \d+\)", "side of the box for the timing"),
        timingTop=measure("screens/player/subtitle_timing", r"symmetric\(horizontal: \d+, vertical: (\d+)\)", "top of the box for the timing"),
        timingGap=measure("screens/player/subtitle_timing", r"mainAxisSize: MainAxisSize.min,\s+spacing: (\d+),\s+children: \[\s+Text\(t\('subtitle_timing'\)", "lines of the box for the timing"),
        sleepIcon=measure("screens/player/offer_view", r"AppIcons.sleep, size: (\d+)", "sign of the sleep timer"),
        chapterRow=measure("screens/player/playing_choices", r"rowHeight: hasPictures \? (\d+) :", "row of a chapter"),
        chapterPicture=dict(w=measure("screens/player/playing_choices", r"picture = Size\((\d+), \d+\)", "picture of a chapter"),
                            h=measure("screens/player/playing_choices", r"picture = Size\(\d+, (\d+)\)", "height of the picture of a chapter")),
        aboutGap=measure("screens/player/about_panel", r"spacing: (\d+),\s+children: \[\s+if \(item.seriesName", "lines about what plays"),
        aboutFoot=measure("screens/player/about_panel", r"fromLTRB\(16, 0, 16, (\d+)\)", "space below what a title is about"),
        aboutRow=measure("screens/player/about_panel", r"_rowHeight = (\d+)\.0;", "row of somebody in a title"),
        aboutStep=measure("screens/player/about_panel", r"_step = (\d+)\.0;", "a press in what a title is about"),
        aboutPicture=dict(w=measure("screens/player/about_panel", r"_picture = Size\((\d+), \d+\)", "picture of somebody in a title"),
                          h=measure("screens/player/about_panel", r"_picture = Size\(\d+, (\d+)\)", "height of the picture of somebody in a title")),
        errorSign=measure("components/load_view", r"Icon\(AppIcons.error, size: (\d+)", "sign of a failure"),
        errorGap=measure("components/load_view", r"mainAxisSize: MainAxisSize.min,\s+spacing: (\d+),\s+children: \[\s+if \(!Room", "lines about a failure"),
        holdGap=measure("components/dialog", r"spacing: (\d+),\s+children: \[\s+const Spinner\(\)", "words below the fins that hold a page"),
        controlsHeight=measure(controls, r"const height = (\d+)\.0;", "height of the controls"),
        liveControlsHeight=measure(controls, r"const height = (\d+)\.0;", "height of the controls")
        + measure("screens/live_tv/live_controls", r"height = PlayerControls.height \+ (\d+);", "height of the controls of a channel"),
    )
    offer, announced = "screens/player/offer_view", "screens/player/cover"
    sizes.update(
        offerWidth=measure(offer, r"=> Container\(\s+width: (\d+),", "card of the next episode"),
        offerInset=measure(offer, r"padding: const EdgeInsets.all\((\d+)\)", "margin of the next episode"),
        offerPicture=dict(w=measure(offer, r"_pictureWidth = (\d+)\.0;", "picture of the next episode"),
                          h=measure(offer, r"SizedBox\(height: (\d+), child: picture\)", "height of the picture of the next episode")),
        offerSpace=measure(offer, r"child: Row\(\s+spacing: (\d+),", "space beside the next episode"),
        offerGap=measure(offer, r"crossAxisAlignment: CrossAxisAlignment.start,\s+spacing: (\d+),", "lines of the next episode"),
        offerFoot=measure(offer, r"const SizedBox\(height: (\d+)\),\s+ButtonRow", "space above the buttons of the next episode"),
        announced=dict(w=measure(announced, r"_picture = Size\((\d+), \d+\)", "picture of what comes next"),
                       h=measure(announced, r"_picture = Size\(\d+, (\d+)\)", "height of the picture of what comes next")),
        announcedGap=measure(announced, r"spacing: compact \? \d+ : (\d+),", "lines of what comes next"),
        announcedFoot=measure(announced, r"SizedBox\(height: (\d+)\)\],", "space above the buttons of what comes next"),
    )
    words, page = "screens/player/subtitle_view", "screens/settings/subtitle_settings"
    sizes.update(
        noteGap=measure(controls, r"_noteGap = (\d+)\.0;", "space below a note"),
        subtitleMargin=measure(words, r"_margin = (\d+)\.0;", "subtitles from the edge"),
        subtitleWidth=round(sizes["canvas"]["w"] * (1 - 2 * measure(words, r"_sides = 0\.(\d{3});", "sides of subtitles") / 1000), 2),
        subtitleBeside=measure(words, r"_sidesBesideMenu = (\d+)\.0;", "subtitles beside a menu"),
        subtitleSecond=measure(words, r"_secondSize = 0\.(\d\d);", "size of the second subtitles") / 100,
        subtitleGap=measure(words, r"mainAxisSize: MainAxisSize.min,\s+spacing: (\d+),", "space between two subtitles"),
        subtitleInset=measure(words, r"padding: const EdgeInsets.symmetric\(horizontal: (\d+), vertical: \d+\)", "space beside subtitles"),
        subtitlePad=measure(words, r"padding: const EdgeInsets.symmetric\(horizontal: \d+, vertical: (\d+)\)", "space above subtitles"),
        subtitleRadius=measure(words, r"BorderRadius.circular\((\d+)\)", "corners of subtitles"),
        exampleBelow=measure("screens/settings/settings_page", r"only\(bottom: (\d+)\),\s+child: ConstrainedBox", "space below the example"),
        restCaption=measure("screens/screensaver", r"BoxConstraints\(maxWidth: (\d+)\)", "caption of the screensaver"),
        restName=measure("screens/screensaver", r"overPicture.copyWith\(fontSize: (\d+)\)", "name on the screensaver"),
        restCover=measure("screens/music/music_rest", r"_coverSize = (\d+)\.0", "cover on the screensaver"),
        restSong=measure("screens/music/music_rest", r"width: (\d+),\s+child: Column", "song on the screensaver"),
        restGap=measure("screens/music/music_rest", r"spacing: (\d+),\s+children: \[\s+Row", "space around that cover"),
        restLines=measure("screens/music/music_rest", r"spacing: (\d+),\s+children: \[\s+Text\(song", "space between its lines"),
        restVerse=measure("screens/music/music_rest", r"_height = (\d+)\.0", "line of the song on the screensaver"),
    )
    share = measure("screens/settings/settings_page", r"_mostBeside = 0\.(\d\d);", "height of the example") / 100
    sizes["example"] = dict((side, round(sizes["canvas"][side] * share)) for side in ("w", "h"))
    guide = "screens/live_tv/guide_painter"
    channels = "screens/live_tv/channel_list"
    rows = "screens/live_tv/programme_rows"
    sizes.update(
        guideRow=measure(guide, r"const rowHeight = (\d+)", "guide row"),
        guideHeader=measure(guide, r"const headerHeight = (\d+)", "guide times"),
        programmeBand=measure("screens/live_tv/programme_band", r"const height = (\d+)", "programme heading"),
        guideLeft=measure("screens/live_tv/guide_view", r"const inset = (\d+)", "channel inset"),
        channelWidth=measure(channels, r"width: (\d+),", "channel number"),
        channelArt=measure(channels, r"ChannelLogo.*Size\((\d+),", "channel image"),
        channelPanel=measure("components/panel", r"_ => (\d+),", "list over a channel"),
        guideRadius=measure(guide, r"const Radius.circular\((\d+)\)", "guide corners"),
        guideGap=measure(guide, r"const gap = (\d+)", "guide spacing"),
        guideInset=measure(guide, r"const _inset = (\d+)", "programme margin"),
        guideBadge=measure(guide, r"const _roomForBadges = (\d+)", "programme badges"),
        guideMark=measure(guide, r"const radius = (\d+)", "mark for a recording"),
        guideMarkTop=measure(guide, r"Offset\(right, box.top \+ (\d+)\)", "height of that mark"),
        station=measure(guide, r"const _usual = (\d+)", "channel column"),
        channelRow=measure(channels, r"const extent = (\d+)", "channel row"),
        channelGap=measure(channels, r"margin: const EdgeInsets.only\(bottom: (\d+)\)", "channel row spacing"),
        channelProgress=measure(channels, r"width: (\d+), child: ProgressLine", "channel progress"),
        plainLine=measure("screens/live_tv/on_channel", r"ProgressLine\(progress: .*, height: (\d+)\)", "line of a channel without its picture"),
        plainLineGap=measure("screens/live_tv/on_channel", r"=> Row\(\s+spacing: (\d+),\s+children: \[\s+Text\(formatTime\(programme.start", "space beside the line of a channel without its picture"),
        stripLogo=measure("screens/live_tv/live_controls", r"size: const Size\((\d+),", "channel logo width"),
        stripLogoHeight=measure("screens/live_tv/live_controls", r"size: const Size\(\d+, (\d+)\)", "channel logo height"),
        programmeRow=measure(rows, r"_extent = (\d+)", "showing"),
        programmeGap=measure(rows, r"margin: const EdgeInsets.only\(bottom: (\d+)\)", "space between showings"),
        whenWidth=measure(rows, r"_whenWidth = (\d+)", "time of a showing"),
        planMark=measure(rows, r"size: (\d+),\s+color: plan", "mark for a recording"),
        timerInset=measure("screens/live_tv/schedule_view", r"const inset = (\d+)", "showing's margin"),
        ruleWidth=measure("screens/live_tv/series_rule_screen", r"_optionsWidth = (\d+)", "series options"),
        rulePicture=measure("screens/live_tv/series_rules_view", r"_picture = Size\((\d+)", "series picture width"),
        ruleHeight=measure("screens/live_tv/series_rules_view", r"_picture = Size\(\d+, (\d+)", "series picture height"),
        rowInset=measure("components/row_list", r"static const _padding = (\d+)\.0;", "picture row margin"),
        rowSpace=measure("components/row_list", r"spacing: isNarrow \? \d+ : (\d+),\n          children: \[\n            ClipRRect", "words beside a picture"),
        rowRadius=measure("components/row_list", r"ClipRRect\(\s+borderRadius: BorderRadius.circular\((\d+)\)", "corners of a picture in a row"),
        tagInset=measure("components/item_card", r"class _Tag [\s\S]*?horizontal: (\d+), vertical: 4\)", "sign of a missing episode"),
        tagPad=measure("components/item_card", r"class _Tag [\s\S]*?horizontal: 8, vertical: (\d+)\)", "sign of a missing episode"),
        rowLine=measure("components/row_list", r"spacing: isTight \? _tightGap : (\d+)", "lines beside a picture"),
        songEntry=measure("screens/details/playlist_screen", r"_square = Size.square\((\d+)", "song in a playlist"),
        libraryEntry=dict(w=measure("screens/settings/libraries_page", r"_picture = Size\((\d+), \d+\)", "picture of a library"),
                          h=measure("screens/settings/libraries_page", r"_picture = Size\(\d+, (\d+)\)", "height of the picture of a library")),
        filmEntry=dict(w=measure("screens/details/playlist_screen", r"_wide = Size\((\d+)", "film in a playlist"),
                       h=measure("screens/details/playlist_screen", r"_wide = Size\(\d+, (\d+)", "height of a film in a playlist")),
        splitPicture=measure("components/split_page", r"SizedBox\(height: (\d+)\),\s+_buildWords", "space below the picture"),
        splitFacts=measure("components/split_page", r"SizedBox\(height: (\d+)\),\s+DetailText\(widget.facts", "space above the facts"),
        splitActions=measure("components/split_page", r"EdgeInsetsDirectional.only\(start: 16, bottom: (\d+)\)", "space above the actions"),
        pictureGap=measure("components/row_list", r"margin: EdgeInsets.only\(bottom: isNarrow \? \d+ : (\d+)\)", "space between picture rows"),
        channelPicture=dict(w=measure("screens/live_tv/channel_screen", r"_picture = Size\((\d+)", "channel picture width"),
                            h=measure("screens/live_tv/channel_screen", r"_picture = Size\(\d+, (\d+)", "channel picture height")),
        panelInset=measure("components/panel", r": const EdgeInsets.fromLTRB\((\d+), 44, 24, 24", "panel margin"),
        panelTop=measure("components/panel", r": const EdgeInsets.fromLTRB\(24, (\d+), 24, 24", "panel title"),
        messageIcon=measure("components/message_panel", r"Icon\(icon, size: (\d+), color: Palette.textMuted\)", "icon of an empty list"),
        messageGap=measure("components/message_panel", r"spacing: (\d+),\s+children: \[\s+if \(icon", "space in an empty list"),
        cornerSpace=measure("screens/screen_corner", r"_ => const SizedBox\(height: (\d+)\)", "space below the corner"),
        noticeTop=measure("components/toasts", r"isAtFoot \? null : (\d+)", "message"),
        noticeInset=measure("components/toasts", r"horizontal: 20, vertical: (\d+)", "message margin"),
        noticeWidth=measure("components/toasts", r"const _width = (\d+)\.0;", "message width"),
        noticeSpace=measure("components/toasts", r"mainAxisSize: MainAxisSize.min,\s+spacing: (\d+),\s+children: \[\s+\?picture", "space beside its sign"),
        signGap=measure("screens/home_shell", r"UnnotedSign\(padding: EdgeInsetsDirectional.only\(start: (\d+)\)\)", "space around the sign in the bar"),
        signSpace=measure("screens/player_controls", r"spacing: (\d+),\s+children: \[\s+Expanded\(child: heading", "space around the sign over a video"),
        songNoteGap=measure("screens/music/now_playing_screen", r"child: Row\(\s+spacing: (\d+),\s+children: \[\s+if \(note case", "space beside the sound of a song"),
    )
    # The rows stand beside a menu on two of the four pages with such a list.
    right = sizes["canvas"]["w"] - sizes["gutter"]
    showing = dict(inset=sizes["timerInset"], extent=sizes["programmeRow"], h=sizes["programmeRow"] - sizes["programmeGap"])
    beside = sizes["gutter"] + sizes["splitGap"] + sizes["timerInset"]
    sizes.update(
        panelRow=sizes["channelPanel"] - 2 * sizes["panelInset"],
        sideRow=sizes["side"] + sizes["optionInset"],
        scheduleList=dict(showing, x=sizes["gutter"], w=right - sizes["gutter"]),
        ruleList=dict(showing, x=beside - sizes["optionInset"] + sizes["ruleWidth"], w=right - beside + sizes["optionInset"] - sizes["ruleWidth"]),
        channelList=dict(showing, x=beside + sizes["side"], w=right - beside - sizes["side"] - sizes["timerInset"]),
        seriesList=dict(x=sizes["gutter"], w=right - sizes["gutter"], inset=sizes["gap"], extent=sizes["ruleHeight"] + sizes["listExtra"],
                        h=sizes["ruleHeight"] + sizes["listExtra"] - sizes["pictureGap"]),
        **{name: dict(x=sizes["gutter"] + sizes["side"] + sizes["splitGap"], w=right - sizes["gutter"] - sizes["side"] - sizes["splitGap"], inset=0,
                      extent=high + sizes["listExtra"], h=high + sizes["listExtra"] - sizes["pictureGap"])
           for name, high in (("songList", sizes["songEntry"]), ("filmList", sizes["filmEntry"]["h"]), ("episodeList", sizes["episode"]["h"]))},
        libraryList=dict(x=(sizes["canvas"]["w"] - sizes["optionWidth"]) / 2, w=sizes["optionWidth"], inset=0,
                         extent=sizes["libraryEntry"]["h"] + sizes["listExtra"], h=sizes["libraryEntry"]["h"] + sizes["listExtra"] - sizes["pictureGap"]),
    )
    row = dict(inset=0, extent=sizes["songRow"], h=sizes["songRow"] - 2 * sizes["songMargin"])
    end = right + sizes["songInset"]
    start = sizes["gutter"] + sizes["albumSide"] + sizes["albumGap"]
    sizes.update(
        albumSongs=dict(row, x=start, w=end - start),
        songRows=dict(row, x=sizes["gutter"] - sizes["songInset"], w=end - sizes["gutter"] + sizes["songInset"]),
        queueList=dict(row, x=sizes["gutter"] + sizes["songSide"] + sizes["lyricSpace"], w=right - sizes["gutter"] - sizes["songSide"] - sizes["lyricSpace"]),
    )
    subtitles = {}
    for kind, name, value in re.findall(r"Subtitle(Color|Background)\.(\w+): (Color\(0x\w+\))", (client / (words + ".dart")).read_text()):
        (subtitles if kind == "Color" else palette)[name if kind == "Color" else "subtitle-" + name] = colour(value, palette)
    if len(subtitles) != 4 or "subtitle-solid" not in palette:
        raise ValueError("Cannot read the colours in subtitle_view.dart.")
    durations["infoRefresh"] = measure("constants", r"const infoRefresh = Duration\(seconds: (\d+)\);", "refresh of the playback information") * 1000
    for name, unit in (("liveStatsWindow", "seconds"), ("incomingSpan", "seconds"), ("stallLimit", "seconds"), ("droughtLimit", "seconds"), ("droughtMemory", "minutes"), ("picturesApart", "seconds"), ("convertedSeekLimit", "seconds"),
                       ("sleepWarning", "minutes"), ("sleepExtension", "minutes"), ("sleepGrace", "minutes")):
        found = int(re.search(r"const " + name + r" = Duration\(" + unit + r": (\d+)\);", CONSTANTS.read_text())[1])
        durations[name] = found * (1000 if unit == "seconds" else 60000)
    durations["speedTestLifetime"] = int(re.search(r"const speedTestLifetime = Duration\(hours: (\d+)\);", CONSTANTS.read_text())[1]) * 3600000
    durations["tooMuchRest"] = int(re.search(r"const tooMuchRest = Duration\(minutes: (\d+)\);", CONSTANTS.read_text())[1]) * 60000
    durations["provenAfter"] = int(re.search(r"const provenAfter = Duration\(seconds: (\d+)\);", CONSTANTS.read_text())[1]) * 1000
    durations["subtitlePatience"] = int(re.search(r"const subtitlePatience = Duration\(seconds: (\d+)\);", CONSTANTS.read_text())[1]) * 1000
    durations["subtitleArrival"] = int(re.search(r"const subtitleArrivalInterval = Duration\(seconds: (\d+)\);", CONSTANTS.read_text())[1]) * 1000
    timeout = measure("constants", r"const controlsTimeout = Duration\(seconds: (\d+)\);", "controls timeout")
    durations["controlsTimeout"] = timeout * 1000
    durations["offerTimeout"] = measure("constants", r"const offerTimeout = Duration\(seconds: (\d+)\);", "time of an offer") * 1000
    durations["upNextCountdown"] = int(re.search(r"const upNextCountdown = Duration\(seconds: (\d+)\);", CONSTANTS.read_text())[1]) * 1000
    durations["retryDelay"] = int(re.search(r"const retryDelay = Duration\(seconds: (\d+)\);", CONSTANTS.read_text())[1]) * 1000
    durations["outageLimit"] = int(re.search(r"const outageLimit = Duration\(minutes: (\d+)\);", CONSTANTS.read_text())[1]) * 60000
    durations["holdDelay"] = measure("constants", r"const holdDelay = Duration\(milliseconds: (\d+)\);", "press and hold")
    durations["runDelay"] = measure("constants", r"const runDelay = Duration\(seconds: (\d+)\);", "rest before a long name goes past") * 1000
    for name in ("runPause", "runReturn"):
        durations[name] = measure("constants", r"const " + name + r" = Duration\(milliseconds: (\d+)\);", "how a long name goes past")
    durations["noticeDuration"] = measure("constants", r"const noticeDuration = Duration\(seconds: (\d+)\);", "message time") * 1000
    line = (client / (timeline + ".dart")).read_text()
    for key, pattern in (("track", "line"), ("trackRange", r"between\(first, last\)")):
        match = re.search(r"drawRect\(" + pattern + r", Paint\(\)\.\.color = const Color\(0x([A-F\d]{2})([A-F\d]{6})\)", line)
        if not match:
            raise ValueError("Cannot read the timeline colours in timeline.dart.")
        palette[key] = "#" + match[2] + match[1]
    alpha = measure(timeline, r"Palette.accent.withValues\(alpha: 0\.(\d\d)\)", "target colour")
    palette["target"] = palette["accent"] + f"{round(255 * alpha / 100):02X}"
    typefaces = styles(theme, palette)
    typefaces["guideName"] = dict(typefaces["label"], fontSize=measure(guide, r"_Ink.name: .*fontSize: (\d+)", "guide name"))
    typefaces["guideDay"] = dict(typefaces["small"], fontWeight=700, color=palette["text"],
                                  fontSize=measure(guide, r"_Ink.day: .*fontSize: (\d+)", "guide day"))
    typefaces["guideTime"] = dict(typefaces["small"], fontSize=typefaces["guideDay"]["fontSize"])
    typefaces["day"] = dict(typefaces["small"], fontWeight=700, color=palette["accent"])
    typefaces["programme"] = dict(typefaces["heading"], height=1.2,
                                   fontSize=measure("screens/live_tv/programme_band", r"heading.copyWith\(fontSize: (\d+)", "programme title"))
    inset = measure(buttons, r"vertical: (\d+)\)", "button padding")
    sizes["gridButton"] = round(2 * inset + typefaces["label"]["height"] * typefaces["label"]["fontSize"])
    typefaces["fact"] = dict(typefaces["small"], fontSize=measure("components/facts_line", r"small.copyWith\(fontSize: (\d+)\)", "facts"))
    typefaces["strongFact"] = dict(typefaces["fact"], fontWeight=700)
    typefaces["detail"] = dict(typefaces["small"], fontSize=13)
    typefaces["icon"] = dict(typefaces["label"], fontSize=sizes["icon"], fontWeight=0, height=1)
    typefaces["star"] = dict(typefaces["icon"], fontSize=measure("components/facts_line", r"AppIcons.star, size: (\d+)", "star"), color=palette["accent"])
    typefaces["key"] = dict(typefaces["label"], fontSize=measure(keyboard, r"label.copyWith\(fontSize: (\d+), color", "key letters"))
    typefaces["digit"] = dict(typefaces["label"], fontSize=measure(keyboard, r"label.copyWith\(fontSize: (\d+), height: 1.1", "key digits"), height=1.1)
    typefaces["alphabet"] = dict(typefaces["label"], fontSize=measure(keyboard, r"label.copyWith\(fontSize: (\d+), height: 1.2", "pad letters"), height=1.2)
    typefaces["messageIcon"] = dict(typefaces["icon"], fontSize=sizes["messageIcon"], color=palette["textMuted"])
    typefaces["all"] = dict(typefaces["icon"], fontSize=sizes["allIcon"])
    typefaces["planMark"] = dict(typefaces["icon"], fontSize=sizes["planMark"], color=palette["recording"])
    typefaces["optionIcon"] = dict(typefaces["icon"], fontSize=sizes["optionIcon"])
    typefaces["arrow"] = dict(typefaces["icon"], fontSize=sizes["optionArrow"])
    typefaces["missingSmall"] = dict(typefaces["icon"], fontSize=measure("components/artwork_image", r"< _smallest => min\(width \* 0\.55, (\d+)\)", "missing small picture icon"), color=palette["textMuted"])
    typefaces["missing"] = dict(typefaces["icon"], fontSize=measure("components/artwork_image", r"< _large => (\d+)", "missing picture icon"), color=palette["textMuted"])
    typefaces["numberIcon"] = dict(typefaces["icon"], fontSize=measure(keyboard, r"Icon\(icon, size: (\d+)", "number pad icon"))
    typefaces["playerIcon"] = dict(typefaces["icon"], fontSize=sizes["playerIcon"])
    typefaces["songIcon"] = dict(typefaces["icon"], fontSize=sizes["songButton"] / 2)
    typefaces["songMainIcon"] = dict(typefaces["icon"], fontSize=sizes["songMainIcon"])
    typefaces["add"] = dict(typefaces["icon"], fontSize=sizes["addSize"])
    typefaces["watched"] = dict(typefaces["icon"], fontSize=sizes["tick"], color=palette["accent"])
    typefaces["count"] = dict(typefaces["small"], fontWeight=700, height=1, color=palette["onFocus"])
    typefaces["longTitle"] = dict(typefaces["display"], fontSize=measure(head, r"display.copyWith\(fontSize: (\d+)\)", "long title"))
    typefaces["credit"] = dict(typefaces["small"], fontSize=measure(head, r"small.copyWith\(fontSize: (\d+)", "credits"))
    typefaces["life"] = dict(typefaces["small"], fontSize=measure("screens/details/person_screen", r"small.copyWith\(fontSize: (\d+)", "life of a person"))
    typefaces["tag"] = dict(typefaces["small"], color=palette["text"],
                             fontSize=measure("components/item_card", r"small.copyWith\(fontSize: (\d+), color: Palette.text\)\),\n  \);\n\}\n\nclass ProgressLine", "sign of a missing episode"))
    typefaces["rowStory"] = dict(typefaces["small"], height=1.35,
                                  fontWeight=measure("components/row_list", r"FontWeight.w(\d+), height: isTight \? 1\.25 : 1\.35", "what a row is about"))
    typefaces["badge"] = dict(typefaces["small"], color=palette["text"], fontWeight=600)
    typefaces["songTitle"] = dict(typefaces["title"], fontSize=measure(music, r"title.copyWith\(fontSize: (\d+)", "small song title"))
    typefaces["verse"] = dict(typefaces["title"], fontSize=measure("screens/music/lyrics_panel", r"title.copyWith\(fontSize: (\d+)", "lyrics type size"))
    # The sign in a small picture goes by its width.
    share = measure("components/artwork_image", r"min\(width \* 0\.(\d+), \d+\)", "sign in a small picture") / 100
    for shape in ("queueStill", "aboutPicture"):
        typefaces[shape] = dict(typefaces["missing"], fontSize=min(round(sizes[shape]["w"] * share), typefaces["missingSmall"]["fontSize"]))
    typefaces["cover"] = dict(typefaces["icon"], fontSize=measure("components/artwork_image", r"_ => (\d+),\s+\};", "icon of a large picture"), color=palette["textMuted"])
    typefaces["sleep"] = dict(typefaces["icon"], fontSize=sizes["sleepIcon"], color=palette["accent"])
    typefaces["error"] = dict(typefaces["icon"], fontSize=sizes["errorSign"], color=palette["textMuted"])
    typefaces["track"] = dict(typefaces["small"], fontSize=measure(songs, r"faint.copyWith\(fontSize: (\d+)\)", "number of a song"))
    typefaces["playing"] = dict(typefaces["icon"], fontSize=measure(songs, r"AppIcons.playing, size: (\d+)", "sign of what plays"), color=palette["accent"])
    typefaces["heart"] = dict(typefaces["icon"], fontSize=measure(songs, r"AppIcons.favorite,\s+size: (\d+)", "heart in a row"), color=palette["textMuted"])
    typefaces["person"] = dict(typefaces["icon"], fontSize=38, color=palette["textMuted"])
    return dict(palette=palette, sizes=sizes, styles=typefaces, durations=durations, icons=icons, subtitles=subtitles)


def limits():
    """What the client decides about the line to the server, in bits a second."""
    text = CONSTANTS.read_text()
    found = {}
    for name in ("qualitySteps", "musicQualitySteps"):
        found[name] = [int(step) for step in re.search(r"const " + name + r" = \[([\d,\s]+)\];", text)[1].split(",") if step.strip()]
    for name in ("qualityDrop", "usableSpeed"):
        found[name] = float(re.search(r"const " + name + r" = ([\d.]+);", text)[1])
    found["mostDroughts"] = int(re.search(r"const mostDroughts = (\d+);", text)[1])
    found["subtitleTries"] = int(re.search(r"const subtitleArrivalTries = (\d+);", text)[1])
    found["displayLevels"] = display_levels()
    found["runSpeed"] = int(re.search(r"const runSpeed = (\d+);", (CLIENT / "constants.dart").read_text())[1])
    return found


def display_levels():
    """How large everything can be on a TV, in percent, by the names under which the devices of a person tell each other."""
    zoom = (CONSTANTS.parent / "display_zoom.dart").read_text()
    names = {int(level): name for name, level in re.findall(r"'(\w+)': (\d+)", re.search(r"_oldNames = \{([^}]+)\}", zoom)[1])}
    usual = int(re.search(r"usual = (\d+);", zoom)[1])
    levels = [usual if level == "usual" else int(level) for level in re.search(r"levels = \[([^\]]+)\]", zoom)[1].split(", ")]
    names = {min(levels, key=lambda level: abs(level - percent)): name for percent, name in names.items()}
    sizes = read()["sizes"]
    largest = 100 * sizes["canvas"]["h"] / sizes["smallestCanvas"]["h"]
    smallest = measurement(CLIENT, "components/tv_canvas", r"_smallestZoom = (\d+);", "smallest size")
    return [[names.get(level, str(level)), level] for level in levels if smallest <= level <= largest]


def brs(data):
    lines = ["' Made by tool/look.py from the client. Change the client first.", "function clientLook() as object", "    return {"]
    weights = {style["fontWeight"] for style in data["styles"].values()} - {0}
    data = dict(data, advances={name: {str(weight): advances(face, weight) for weight in sorted(weights)}
                               for name, face in (("ordinary", "figtree"), ("readable", "atkinson"))}, fins=fins(data["palette"]["onFocus"]), limits=limits())
    for name, values in data.items():
        lines.append(f"        {name}: {{")
        for key, value in values.items():
            lines.append(f'            "{key}": {json.dumps(value)}')
        lines.append("        }")
    return "\n".join([*lines, "    }", "end function", ""])


def ease(share):
    """Curves.easeInOut."""
    low, high = 0, 1
    for _ in range(40):
        t = (low + high) / 2
        if 3 * .42 * t * (1 - t) ** 2 + 3 * .58 * t * t * (1 - t) + t ** 3 < share:
            low = t
        else:
            high = t
    return 3 * low * low * (1 - low) + low ** 3


def fins(ink, client=CLIENT):
    """How the light goes over the three fins while something loads, the largest first, as in spinner.dart. On a ground
    that does not go with their colours they have the one of the [ink], and more or less of it."""
    source = (client / "components/spinner.dart").read_text()
    def find(pattern):
        found = re.search(pattern, source)
        if not found:
            raise ValueError("Check the fins in spinner.dart.")
        return found
    colour_at = lambda text: [int(text[i:i + 2], 16) for i in (0, 2, 4)]
    unlit = colour_at(find(r"_unlit = Color\(0xFF([0-9A-F]{6})\)")[1])
    pairs = re.findall(r"_roundOf\(const Color\(0xFF([0-9A-F]{6})\), _unlit, const Color\(0xFF([0-9A-F]{6})\)\)", source)
    own = [[(*colour_at(plain), 255), (*unlit, 255), (*colour_at(lit), 255)] for plain, lit in pairs]
    strengths = re.findall(r"_roundOf\(const Color\(0x(..)000000\), const Color\(0x(..)000000\), const Color\(0x(..)000000\)\)", source)
    inked = [[(*colour_at(ink[1:]), int(alpha, 16)) for alpha in fin] for fin in strengths]
    step = float(find(r"_step = ([\d.]+);")[1])
    weights = [float(w) for w in find(r"\(plain, unlit, ([\d.]+)\), \(unlit, lit, ([\d.]+)\), \(lit, plain, ([\d.]+)\)").groups()]
    if len(own) != 3 or len(inked) != 3 or sum(weights) != 100:
        raise ValueError("Check the fins in spinner.dart.")
    count = 36
    def colour_of(tones, index, light):
        plain, dark, lit = tones[index]
        place = (light - (2 - index) * step) % 1 * 100
        for start, end, weight in ((plain, dark, weights[0]), (dark, lit, weights[1]), (lit, plain, weights[2])):
            if place <= weight:
                share = ease(place / weight)
                return "0x" + "".join(f"{round(a + (b - a) * share):02X}" for a, b in zip(start, end))
            place -= weight
    def rounds(tones):
        return [[colour_of(tones, index, i / count) for i in range(count + 1)] for index in range(3)]
    return {"moments": [round(i / count, 4) for i in range(count + 1)], "colours": rounds(own), "inked": rounds(inked)}


def languages(source):
    """What files call a language, and what it calls itself."""
    lines = ["' Made by tool/look.py from language_codes.dart in the core. Change that first."]
    for name, table in (("languageCodes", "_short"), ("ownLanguages", "ownLanguageNames")):
        body = re.search(r"const " + table + r" = \{(.*?)\n\};", source, re.S)
        pairs = re.findall(r"'([^']+)': '([^']+)'", body[1]) if body else []
        if not pairs:
            raise ValueError(f"Cannot find {table}.")
        lines += [f"function {name}() as object", "    return {",
                  *(f'        "{key}": {json.dumps(value, ensure_ascii=False)}' for key, value in pairs), "    }", "end function", ""]
    return "\n".join(lines)


PHOTOS = [(name, "../screens/photos/" + file, pattern) for file, found in {
    "photo_grid": (
        ("photoHeight", r"static const height = (\d+)"),
        ("photoWidth", r"pictureWidth = (\d+)"),
        ("photoColumns", r"_onTv = (\d+)"),
        ("photoGap", r"_gap = (\d+)"),
        ("photoTop", r"_topSpace = (\d+)"),
        ("photoEnd", r"bottom: (\d+) \+ _scroll.lower"),
        ("photoRadius", r"_radius = (\d+)"),
        ("photoIcon", r"AppIcons.favorite, size: (\d+)"),
        ("photoHeart", r"top: isTight \? null : (\d+)"),
        ("photoSide", r"fromLTRB\((\d+), \d+, \d+, \d+\)"),
        ("photoShade", r"fromLTRB\(\d+, (\d+), \d+, \d+\)"),
        ("photoFoot", r"fromLTRB\(\d+, \d+, \d+, (\d+)\)"),
        ("photoSpace", r"spacing: (\d+),\s*children: \[\s*Icon\(icon"),
        ("photoProgress", r"ProgressLine\(progress: progress, height: (\d+)"),
    ),
    "photo_list": (
        ("photoTitleGap", r"spacing: (\d+),\s*overflowSpacing"),
        ("photoTools", r"const SizedBox\(height: (\d+)\),\s*Expanded\(child: _content"),
    ),
    "photo_controls": (
        ("photoBottom", r"marginsOf\(context, bottom: (\d+)\)"),
        ("photoUnder", r"copyWith\(top: (\d+)\)"),
        ("photoBeside", r"CrossAxisAlignment.end,\s*spacing: (\d+)"),
        ("photoActions", r"const SizedBox\(height: (\d+)\),\s*ButtonRow"),
    ),
    "photo_page": (
        ("photoPlay", r"_icon = (\d+)"),
        ("photoPlayInset", r"_inset = (\d+)"),
        ("photoMissing", r"AppIcons.photo, size: (\d+)"),
        ("photoMissingGap", r"mainAxisSize: MainAxisSize.min,\s*spacing: (\d+)"),
    ),
    "photo_info": (
        ("photoFact", r"spacing: (\d+)"),
        ("photoFactSide", r"horizontal: (\d+)"),
        ("photoStep", r"_step = (\d+)"),
    ),
    "../screen_corner": (("cornerFace", r"class _Person [\s\S]*?width = (\d+)"), ("cornerGap", r"_gap = (\d+)"),
                         ("cornerTop", r"_topIn\(Room room\) => room.isAmple \? (\d+)"),
                         ("cornerInset", r"marginsOf\(context, inset: (\d+)\).end")),
    "../../components/zoom_hint": (
        ("zoomHint", r"only\(bottom: (\d+)\)"),
        ("zoomHintSide", r"horizontal: (\d+), vertical"),
        ("zoomHintTop", r"vertical: (\d+)"),
    ),
}.items() for name, pattern in found]


# The pages about one thing.
TITLES = [(name, "../" + file, pattern) for file, found in {
    "screens/details/details_heading": (
        ("storyAbove", r"const SizedBox\(height: (\d+)\),\s+// Below a name"),
        ("headFoot", r"inset: Story.inset\).copyWith\(bottom: (\d+)\)"),
        ("headLines", r"crossAxisAlignment: CrossAxisAlignment.start,\s+spacing: (\d+),\s+children: \[for"),
    ),
    "screens/live_tv/programme_screen": (("programmeLines", r"lineCount: (\d+)"),),
    "components/item_card": (
        ("tagRadius", r"class _Tag [\s\S]*?Sizes.radius / (\d+)"),
        ("countInset", r"class _Count [\s\S]*?horizontal: (\d+)"),
    ),
    "components/shelf_row": (("placeholders", r"_placeholders = (\d+);"),),
}.items() for name, pattern in found]


# A book and its pages.
BOOKS = [(name, "../" + file, pattern) for file, found in {
    "screens/books/reader_frame": (
        ("bookTop", r"top: ([1-9]\d*)\)\.copyWith\(bottom"),
        ("bookTopShade", r"top: [1-9]\d*\)\.copyWith\(bottom: (\d+)"),
        ("bookFoot", r"_buildControls\(\) => Container\([\s\S]*?bottom: (\d+)\)"),
        ("bookFootShade", r"_buildControls\(\) => Container\([\s\S]*?copyWith\(top: (\d+)"),
        ("unnotedGap", r"UnnotedSign\(padding: EdgeInsetsDirectional.only\(start: (\d+)"),
        ("bookButtons", r"const SizedBox\(height: (\d+)\),\s*ButtonRow\(focusNode: _buttons"),
    ),
    "screens/books/place_bar": (
        ("bookBarHeight", r"_height = (\d+)"),
        ("bookBarLit", r"height: _hasFocus \? (\d+)"),
        ("bookBarThin", r"height: _hasFocus \? \d+ : (\d+)"),
        ("bookBarRadius", r"BorderRadius.circular\((\d+)\)"),
        ("bookBarMark", r"width: (\d+),\s*height: \d+,\s*decoration"),
        ("bookBarAbove", r"bottom: _height \+ (\d+)"),
    ),
    "components/line_mouse": (
        ("bookBarWidest", r"class LineLabel [\s\S]*?maxWidth: (\d+)"),
        ("bookBarSide", r"class LineLabel [\s\S]*?horizontal: (\d+)"),
        ("bookBarPad", r"class LineLabel [\s\S]*?vertical: (\d+)"),
    ),
    "screens/books/text_page": (
        ("bookDot", r"_dot = (\d+)"),
        ("bookDots", r"_dotGap = (\d+)"),
        ("bookOverhang", r"_overhang = (\d+)"),
        ("bookBeside", r"spacing: (\d+)"),
    ),
    "screens/books/book_image": (("bookGround", r"_margin = (\d+)"),),
    "screens/books/book_screen": (
        ("bookMissing", r"AppIcons.book, size: (\d+)"),
        ("bookMissingGap", r"spacing: (\d+),\s*children: \[\s*const Icon\(AppIcons.book"),
        ("bookMissingWidth", r"width: (\d+)"),
    ),
    "screens/books/comic_page": (
        ("comicMissing", r"AppIcons.photo, size: (\d+)"),
        ("comicMissingGap", r"spacing: (\d+),\s*children: \[\s*const Icon\(AppIcons.photo"),
    ),
}.items() for name, pattern in found]


def light(data):
    """The DOM and the window of cards use the same logical pixels."""
    sizes = data["sizes"]
    sizes["pairNumber"] = round(data["styles"]["code"]["fontSize"])
    for name, file, pattern in (
        ("glowWidth", "../screens/music/cover", r"_width = (\d+)"),
        ("glowBlur", "../screens/music/cover", r"_blur = (\d+)"),
        ("panel", "panel", r"_ => (\d+),"),
        ("inList", "avatar", r"const inList = (\d+)"),
        ("guideRow", "../screens/live_tv/guide_painter", r"const rowHeight = (\d+)"),
        ("guideHeader", "../screens/live_tv/guide_painter", r"const headerHeight = (\d+)"),
        ("station", "../screens/live_tv/guide_painter", r"const _usual = (\d+)"),
        ("guideBand", "../screens/live_tv/programme_band", r"const height = (\d+)"),
        ("guideTitle", "../screens/live_tv/programme_band", r"heading.copyWith\(fontSize: (\d+)"),
        ("guideGutter", "../screens/live_tv/guide_view", r"const inset = (\d+)"),
        ("guideNumber", "../screens/live_tv/guide_view", r"width: (\d+),\s*child: Text\(\s*channel.channelNumber"),
        ("guideGap", "../screens/live_tv/guide_painter", r"const gap = (\d+)"),
        ("guideInset", "../screens/live_tv/guide_painter", r"const _inset = (\d+)"),
        ("guideRadius", "../screens/live_tv/guide_painter", r"Radius.circular\((\d+)\)"),
        ("guideLeast", "../screens/live_tv/guide_painter", r"_leastText = (\d+)"),
        ("guideName", "../screens/live_tv/guide_painter", r"_Ink.name: TextStyles.label.copyWith\(fontSize: (\d+)"),
        ("guideTime", "../screens/live_tv/guide_painter", r"_Ink.time: TextStyles.small.copyWith\(fontSize: (\d+)"),
        ("guideTextTop", "../screens/live_tv/guide_painter", r"paintName\(box.top \+ (\d+)"),
        ("guideDetailTop", "../screens/live_tv/guide_painter", r"Offset\(at, box.top \+ (\d+)"),
        ("channelInset", "../screens/live_tv/channels_view", r"marginsOf\(context, inset: (\d+)"),
        ("channelGap", "../screens/live_tv/channel_list", r"spacing: (\d+),\s*children: \[\s*Siz"),
        ("channelNumber", "../screens/live_tv/channel_list", r"width: (\d+),\s*child: Text\(\s*channel.channelNumber"),
        ("channelProgress", "../screens/live_tv/channel_list", r"width: (\d+), child: ProgressLine"),
        ("channelBottom", "../screens/live_tv/channel_list", r"margin: const EdgeInsets.only\(bottom: (\d+)"),
        ("liveExtra", "../screens/live_tv/live_controls", r"PlayerControls.height \+ (\d+)"),
        ("liveSign", "../screens/player/timeline", r"AppIcons.pause, size: (\d+)"),
        ("liveSpacing", "../screens/player/timeline", r"spacing: _isForFingers \? \d+ : (\d+)"),
        ("liveStart", "../screens/player/timeline", r"_widthOf\(_isForFingers \? 0 : (\d+)"),
        ("liveEnd", "../screens/player/timeline", r"_widthOf\(_isForFingers \? 0 : \d+\)[\s\S]+?_widthOf\(_isForFingers \? 0 : (\d+)"),
        ("liveRail", "../screens/player/timeline", r"false => isForFingers \? \d+ : (\d+)"),
        ("liveRailFocus", "../screens/player/timeline", r"_thickness => switch \(hasFocus\) \{\s*true => (\d+)"),
        ("quietGap", "button_row", r"get _gap => widget.isQuiet \? (\d+)"),
        ("noticeTop", "toasts", r"isAtFoot \? null : (\d+)"),
        ("programmeLogo", "../screens/live_tv/programme_screen", r"size: const Size\((\d+)"),
        ("programmeLogoHeight", "../screens/live_tv/programme_screen", r"size: const Size\(\d+, (\d+)"),
        ("otherPicture", "../screens/remote/control_screen", r"_pictureWidth = (\d+)"),
        ("otherSummary", "item_heading", r"_overviewLines = (\d+)"),
        ("otherRow", "../screens/remote/control_screen", r"_rowHeight = (\d+)"),
        ("otherTop", "../screens/remote/control_screen", r"_news\),\s+const SizedBox\(height: (\d+)"),
        ("otherSide", "../screens/remote/control_screen", r"spacing: (\d+),\s+children: \[\s+if \(item != null\) _picture"),
        ("otherIdle", "../screens/remote/control_screen", r"height: item == null \? (\d+)"),
        ("otherHeading", "../screens/remote/control_screen", r"height: item == null \? \d+ : (\d+)"),
        ("otherIcon", "../screens/remote/control_screen", r"Icon\(AppIcons.cast, size: (\d+)"),
        ("otherLevel", "../screens/remote/control_screen", r"builder: \(focusNode, \{required isAutofocused\}\) => Row\(\s+spacing: (\d+)"),
        ("otherTime", "../screens/remote/control_timeline", r"target \?\? position\), width: (\d+)"),
        ("otherLeft", "../screens/remote/control_timeline", r"width: (\d+), isLeft: true"),
        ("otherGap", "../screens/remote/control_timeline", r"spacing: isInHand \? \d+ : (\d+)"),
        ("padFlash", "../screens/remote/remote_pad", r"_flash = Duration\(milliseconds: (\d+)\)"),
        ("padKey", "../screens/remote/remote_pad", r"width: (\d+),\s+height: \d+,\s+margin"),
        ("padGap", "../screens/remote/remote_pad", r"margin: const EdgeInsets.all\((\d+)"),
        ("padIcon", "../screens/remote/remote_pad", r"Icon\(icon, size: (\d+)"),
        ("padTop", "../screens/remote/remote_pad", r"isLow \? \d+ : (\d+)"),
        ("channelWide", "../screens/live_tv/channel_screen", r"_picture = Size\((\d+)"),
        ("channelHigh", "../screens/live_tv/channel_screen", r"_picture = Size\(\d+, (\d+)"),
        ("channelRow", "../screens/live_tv/channel_list", r"const extent = (\d+)"),
        ("channelLogo", "../screens/live_tv/channel_line", r"_logo = Size\((\d+)"),
        ("logoLine", "../screens/live_tv/channel_line", r"_logo = Size\(\d+, (\d+)"),
        ("keyboard", "../screens/search_view", r"_besideKeyboard\(\) => Row\([\s\S]+?width: (\d+)"),
        ("keyHeight", "tv_keyboard", r"_keyHeight = (\d+)"),
        ("padHeight", "tv_keyboard", r"_padHeight = (\d+)"),
        ("keyGap", "tv_keyboard", r"_gap = (\d+)"),
        ("playingCover", "../screens/music/now_playing_screen", r"size: _coverSize\(\s*(\d+)"),
        ("largePicture", "artwork_image", r"_large = (\d+)"),
        ("personActions", "../screens/people_screen", r"if \(!_hasMenus\) \.\.\.\[\s*const SizedBox\(height: \d+\),\s*SizedBox\(\s*height: (\d+)"),
        ("actionsGap", "../screens/people_screen", r"if \(!_hasMenus\) \.\.\.\[\s*const SizedBox\(height: (\d+)"),
        ("pinWidth", "digit_input", r"_keyboardWidth = (\d+)"),
        ("pinLock", "../screens/people_screen", r"Icon\(AppIcons.lock, size: (\d+)"),
        ("settingsWidth", "../screens/settings/settings_page", r"const width = (\d+)"),
        ("playingWidth", "../screens/music/now_playing_screen", r"_titleWidth = (\d+)"),
        ("playingGap", "../screens/music/now_playing_screen", r"spacing: (\d+),\s*children: \[\s*Cover"),
        ("albumSize", "../screens/music/album_screen", r"_coverSize = (\d+)"),
        ("albumSide", "../screens/music/album_screen", r"_sideWidth = (\d+)"),
        ("songTimeline", "../screens/music/now_playing_screen", r"_timelineWidth = (\d+)"),
        ("songSide", "../screens/music/now_playing_screen", r"_sideWidth = (\d+)"),
        ("songBeside", "../screens/music/now_playing_screen", r"_sideWidth = (\d+)"),
        ("songShare", "../screens/music/now_playing_screen", r"_sideShare = 0\.(\d)"),
        ("splitLeast", "split_page", r"_leastShare = 0\.(\d)"),
        ("songTop", "../screens/music/now_playing_screen", r"sidesOf\(context, top: (\d+)"),
        ("songBottom", "../screens/music/now_playing_screen", r"sidesOf\(context, top: \d+, bottom: (\d+)"),
        ("songSpace", "../screens/music/now_playing_screen", r"spacing: (\d+),\s*children: \[\s*SizedBox\("),
        ("songTitle", "../screens/music/now_playing_screen", r"TextStyles.title.copyWith\(fontSize: (\d+)"),
        ("verseSize", "../screens/music/lyrics_panel", r"title.copyWith\(fontSize: (\d+)"),
        ("versePad", "../screens/music/lyrics_panel", r"horizontal: (\d+), vertical"),
        ("verseGap", "../screens/music/lyrics_panel", r"vertical: Hands.canTouch\(context\) \? \d+ : (\d+)"),
        ("controlGap", "../screens/music/transport", r"_usualGap = (\d+)"),
        ("controlLabel", "../screens/music/transport", r"_labelHeight = (\d+)"),
        ("controlIcon", "../screens/music/transport", r"iconSize: button.isMain \? (\d+)"),
        ("songBefore", "../screens/music/transport", r"gap: \d+, before: (\d+), after"),
        ("songAfter", "../screens/music/transport", r"gap: \d+, before: \d+, after: (\d+)"),
        ("songKnob", "../screens/music/transport", r"_knob = (\d+)"),
        ("songRail", "../screens/music/transport", r"thickness: isLit \? \d+ : (\d+)"),
        ("railLit", "../screens/music/transport", r"thickness: isLit \? (\d+)"),
        ("railDim", "../screens/player/timeline", r"false => isForFingers \? \d+ : (\d+)"),
        ("railRadius", "../screens/player/timeline", r"true => isForFingers \? \d+ : (\d+)"),
        ("mainControl", "../screens/music/transport", r"mainSize = (\d+)"),
        ("control", "../screens/music/transport", r"usualSize = (\d+)"),
        ("preview", "../screens/player/seek_preview", r"const usualWidth = (\d+)"),
        ("transport", "../screens/player_controls", r"const height = (\d+)"),
        ("clockFoot", "../screens/player_controls", r"only\(bottom: (\d+)\),\s+child: VideoClock"),
        ("clockSpace", "../screens/player_controls", r"CrossAxisAlignment.end,\s+spacing: (\d+)"),
        ("lineCut", "../screens/player/timeline", r"_cutWidth = (\d+)"),
        ("groupTop", "../screens/remote/group_badge", r"usualTop = (\d+)"),
        ("groupWidth", "../screens/remote/group_badge", r"_width = (\d+)"),
        ("groupInset", "../screens/remote/group_badge", r"symmetric\(horizontal: (\d+)"),
        ("groupSpace", "../screens/remote/group_badge", r"symmetric\(horizontal: \d+, vertical: (\d+)"),
        ("groupGap", "../screens/remote/group_badge", r"spacing: (\d+)"),
        ("groupSign", "../screens/remote/group_badge", r"AppIcons.group, size: (\d+)"),
        ("groupWords", "../screens/remote/panel_page", r"spacing: (\d+)"),
        ("groupFoot", "../screens/remote/panel_page", r"fromLTRB\(\d+, 0, \d+, (\d+)\)"),
        ("offerCard", "../screens/player/offer_view", r"cardHeight = (\d+)"),
        ("transportBottom", "../screens/player_controls", r"marginsOf\(context, bottom: (\d+)"),
        ("timeline", "../screens/player_controls", r"_timelineRoom = (\d+)"),
        ("options", "../screens/player_controls", r"_buttonsRoom = (\d+)"),
        ("seasonsHeight", "../screens/details_screen", r"id: 'seasons',\s*height: (\d+)"),
        ("detailHeight", "../screens/details/details_heading", r"heightOf\(BuildContext context\) => (\d+)"),
        ("logoWidth", "../screens/details/details_heading", r"_logo = Size\((\d+)"),
        ("logoHeight", "../screens/details/details_heading", r"_logo = Size\(\d+, (\d+)"),
        ("buttonsHeight", "../screens/details/details_page", r"_buttonsHeight = (\d+)"),
        ("detailSpace", "../screens/details/details_page", r"_space = (\d+)"),
        ("peek", "../screens/details/details_page", r"_peek = (\d+)"),
        ("entryHeight", "../screens/details/playlist_screen", r"_wide = Size\(\d+, (\d+)"),
        ("entryWidth", "../screens/details/playlist_screen", r"_wide = Size\((\d+)"),
        ("songCover", "../screens/details/playlist_screen", r"_square = Size.square\((\d+)"),
        ("libraryWidth", "../screens/settings/libraries_page", r"_picture = Size\((\d+),"),
        ("libraryHeight", "../screens/settings/libraries_page", r"_picture = Size\(\d+, (\d+)"),
        ("rowExtra", "row_list", r"picture.height \+ \(Room.of\(context\).isNarrow \? \d+ : (\d+)"),
        ("splitLeft", "split_page", r"copyWith\(start: (\d+)"),
        ("optionHeight", "option_menu", r"defaultRowHeight = (\d+)"),
        ("optionInset", "option_menu", r"const inset = (\d+)"),
        ("cardLine", "option_menu", r"const _line = (\d+)"),
        ("allIcon", "shelf_row", r"Icon\(AppIcons.look, size: (\d+)"),
        ("allGap", "shelf_row", r"spacing: (\d+),\s*children: \[\s*Icon\(AppIcons.look"),
        ("letterSize", "letter_rail", r"_size = (\d+)"),
        ("letterFont", "letter_rail", r"fontSize: isFocused \|\| isSelected \? \d+ : (\d+)"),
        ("letterLarge", "letter_rail", r"fontSize: isFocused \|\| isSelected \? (\d+)"),
        ("letterBottom", "letter_rail", r"bottom: (\d+) \+ edges.bottom"),
        ("gridBottom", "item_grid", r"_bottom = (\d+)"),
        ("gridTop", "item_grid", r"_top = (\d+)"),
        ("gridGap", "item_grid", r"_rowGap = (\d+)"),
        ("sharedPad", "../screens/details/shared_row", r"EdgeInsets.all\((\d+)\)"),
        ("badgeHeight", "file_badges", r"_height = (\d+)"),
        ("badgeGap", "file_badges", r"_gap = (\d+)"),
        ("barTop", "room", r"get barTop => isAmple \? (\d+)"),
        ("navPad", "button_row", r"name == null \? (\d+) : inset"),
        ("buttonPad", "button_row", r"_ => (\d+),\s*};\s*Widget _line"),
        ("buttonGap", "button_row", r"get _gap => widget.isQuiet \? \d+ : (\d+)"),
        ("buttonIconGap", "button_row", r"static const _gap = (\d+)"),
        ("shelfTitle", "shelf_row", r"heightOf\(BuildContext context\) => (\d+) \*"),
        ("labelHeight", "picture_card", r"labelHeightOf\(BuildContext context\) => (\d+) \*"),
        ("belowShelf", "shelf_row", r"_bottomSpace = (\d+)"),
        ("overviewSpace", "item_heading", r"_overviewSpace = (\d+)"),
        ("namePad", "item_card", r"class _NamePicture[\s\S]*?EdgeInsets.all\((\d+)\)"),
        ("songsName", "../screens/music/music_list_view", r"copyWith\(bottom: (\d+)\),\s*child: Text\(title"),
        ("waitWidth", "../screens/music/song_list", r"width: (\d+),\s*height: \d+,\s*decoration"),
        ("waitHeight", "../screens/music/song_list", r"width: \d+,\s*height: (\d+),\s*decoration"),
        *PHOTOS,
        *BOOKS,
        *TITLES,
    ):
        sizes[name] = measurement(CLIENT, "components/" + file, pattern, name)
    keyboard = (CLIENT / "components/tv_keyboard.dart").read_text()
    data["palette"]["faintKey"] = sizes["faint"]
    data["styles"]["alphabet"]["letterSpacing"] = float(re.search(r"height: 1\.2, letterSpacing: ([\d.]+)", keyboard)[1])
    sizes["pictureFins"] = measurement(CLIENT, "screens/player_screen", r"Center\(child: Spinner\(size: (\d+)\)\)", "fins over a picture")
    sizes["formatName"] = measurement(CLIENT, "screens/settings/device_formats", r"SizedBox\(width: (\d+), child: name\)", "name of a format")
    sizes["unnotedSign"] = measurement(CLIENT, "screens/unnoted", r"static const size = (\d+)\.0;", "sign for what is not noted")
    sizes["cornerGap"] = measurement(CLIENT, "screens/screen_corner", r"static const _gap = (\d+)\.0;", "space between the signs in the corner")
    sizes["caretGap"] = measurement(CLIENT, "components/text_input", r"only\(left: 2, right: (\d+)\), color: Palette.accent", "space beside the caret")
    sizes["songSignless"] = round(min(0.55 * sizes["songPicture"], data["styles"]["missingSmall"]["fontSize"]))
    levels = [level for _, level in display_levels()]
    sizes.update(growth=1, requestWidth=round((sizes["canvas"]["w"] - sizes["signInLeft"]) / 2),
                 splitSquare=sizes["square"], splitPoster=sizes["poster"], songShare=10 * sizes["songShare"], splitLeast=10 * sizes["splitLeast"],
                 leastZoom=levels[0], mostZoom=levels[-1])
    line = {name: style["fontSize"] * style["height"] for name, style in data["styles"].items()}
    # What stands above the summary of a title over the rows, without and with a second line.
    sizes.update(summaryLines=measurement(CLIENT, "components/item_heading", r"_overviewLines = (\d+)", "lines of a summary"),
                 summaryLine=line["body"], secondLine=sizes["smallGap"] + line["heading"],
                 aboveSummary=sizes["headGap"] + measurement(CLIENT, "components/shelves_with_heading", r"_headingSpace = (\d+)", "space below the heading")
                 + math.ceil(line["display"]) + sizes["gap"] + line["fact"] + sizes["overviewSpace"])
    sizes["summaryBelow"] = sizes["summaryLines"]
    # In tenths, because a page counts how many fit.
    sizes["bodyLine"] = round(10 * line["body"])
    sizes["tagRadius"] = round(sizes["radius"] / sizes["tagRadius"])
    data["palette"]["wordsShare"] = float(re.search(r"_wordsShare = ([\d.]+);", (CLIENT / "components/backdrop.dart").read_text())[1])
    tv = CLIENT / "screens/live_tv"
    for name, file, pattern in (
        ("guideLogo", "guide_view", r"size: const Size\((\d+), (\d+)\)"),
        ("listLogo", "channel_list", r"size: const Size\((\d+), (\d+)\)"),
        ("stripLogo", "live_controls", r"size: const Size\((\d+), (\d+)\)"),
    ):
        match = re.search(pattern, (tv / (file + ".dart")).read_text())
        sizes[name] = dict(w=int(match[1]), h=int(match[2]))
    painter = (tv / "guide_painter.dart").read_text()
    timeline = (CLIENT / "screens/player/timeline.dart").read_text()
    ink = re.search(r"drawRect\(line, Paint\(\)..color = const (Color\(0x\w+\))", timeline)
    data["palette"]["liveTrack"] = colour(ink[1], data["palette"])
    there = re.search(r"between\(first, last\), Paint\(\)..color = const (Color\(0x\w+\))", timeline)
    data["palette"]["lineThere"] = colour(there[1], data["palette"])
    data["palette"]["lineSought"] = float(re.search(r"Palette.accent.withValues\(alpha: ([\d.]+)\)\)\s+..drawRect\(between\(first, min", timeline)[1])
    band = (tv / "programme_band.dart").read_text()
    for name, value in re.findall(r"_Ink\.(\w+): .*?color: const (Color\(0x\w+\))", painter):
        data["palette"]["guide-" + name] = colour(value, data["palette"])
    data["palette"]["guideLine"] = float(re.search(r"Palette.accent.withValues\(alpha: ([\d.]+)", painter)[1])
    data["palette"]["guideLoading"] = float(re.search(r"surface.withValues\(alpha: ([\d.]+)", painter)[1])
    shades = re.search(r"alpha: isOn \? ([\d.]+) : ([\d.]+)", painter)
    data["palette"].update(guideCurrent=float(shades[1]), guideLater=float(shades[2]))
    data["styles"]["guideTitle"] = dict(data["styles"]["heading"], fontSize=sizes.pop("guideTitle"),
                                       height=float(re.search(r"heading.copyWith\(.*height: ([\d.]+)", band)[1]))
    data["styles"]["guideSummary"] = dict(data["styles"]["small"], height=float(re.search(r"small.copyWith\(height: ([\d.]+)", band)[1]),
                                         fontWeight=int(re.search(r"height: [\d.]+, fontWeight: FontWeight.w(\d+)", band)[1]))
    cover = (CLIENT / "screens/music/cover.dart").read_text()
    shade = colour(re.search(r"shade = const (Color\(0x\w+\))", cover)[1], data["palette"])
    data["palette"]["coverOpacity"] = int(shade[1:3], 16) / 255
    transport = (CLIENT / "screens/music/transport.dart").read_text()
    lyrics = (CLIENT / "screens/music/lyrics_panel.dart").read_text()
    data["palette"].update(
        controlGround=data["palette"].pop("songMain"),
        controlFaint=float(re.search(r"isFaint => color.withValues\(alpha: ([\d.]+)", transport)[1]),
        eyeLine=float(re.search(r"_eyeLine = ([\d.]+);", lyrics)[1]),
        quietVerse=float(re.search(r"\(([\d.]+) - distance.abs", lyrics)[1]),
        verseStep=float(re.search(r"_dimPerVerse = ([\d.]+);", lyrics)[1]),
        verseLimit=float(re.search(r"_dimmest = ([\d.]+);", lyrics)[1]),
        plainVerse=float(re.search(r"null => ([\d.]+),", lyrics)[1]),
    )
    shades = data["palette"]
    sizes["dimAfter"] = int((shades["quietVerse"] - shades["verseLimit"]) / shades["verseStep"]) + 1
    shared = (CLIENT / "screens/details/shared_row.dart").read_text()
    fade = re.search(r"colors: \[(Color\(0x\w+\)), (Color\(0x\w+\))\]", shared)
    for name, value in zip(("sharedTop", "sharedBottom"), fade.groups(), strict=True):
        data["palette"][name] = colour(value, data["palette"])
    subtitles = (CLIENT / "screens/player/subtitle_view.dart").read_text()
    for name, value in re.findall(r"Subtitle(?:Color|Background)\.(\w+): (Color\(0x\w+\))", subtitles):
        data["palette"]["subtitle-" + name] = colour(value, data["palette"])
    constants = (CLIENT / "constants.dart").read_text()
    for name in ("pinLength", "quickConnectLength"):
        sizes[name] = int(re.search(r"const " + name + r" = (\d+);", constants)[1])
    for name in ("holdDelay", "restDelay", "searchDelay"):
        data["durations"][name] = int(re.search(r"const " + name + r" = Duration\(milliseconds: (\d+)\)", constants)[1])
    for name in ("controlsTimeout", "pictureLimit", "offerTimeout", "noticeDuration", "lyricsReturnDelay", "guideTick"):
        data["durations"][name] = 1000 * int(re.search(r"const " + name + r" = Duration\(seconds: (\d+)\)", constants)[1])
    fade = (CLIENT / "components/backdrop.dart").read_text().split("class _FadeBesideWords")[1]
    for name, (colours, stops) in zip(("side", "down"), re.findall(r"colors: \[(.*?)\],\s*stops: \[(.*?)\]", fade)[:2], strict=True):
        for i, (c, stop) in enumerate(zip(colours.split(", "), stops.split(", "), strict=True)):
            data["palette"][name + str(i)] = colour(c.replace("Palette.", ""), data["palette"]) + f" {float(stop)*100:g}%"
    books(data)
    simple_home(data)
    care(data)
    screen_time(data)
    picks(data)
    # What there is outside the library.
    for name, file, pattern in (
        ("emptyHeight", "components/link_section", r"required String text\}\) => Section\(\s+id: id,\s+height: (\d+) \*"),
        ("emptyCollection", "screens/details/collection_screen", r"height: (\d+),\s+canFocus: false"),
        ("emptySpace", "screens/shelves_view", r"EdgeInsetsDirectional.only\(bottom: (\d+)\)"),
        ("stripHeight", "screens/shelves_view", r"height: (\d+) \* RoomText.growthOf"),
        ("toastWidth", "components/toasts", r"_width = (\d+)"),
        ("toastSign", "components/toasts", r"Icon\(icon, size: (\d+), color: Palette\.accent"),
        ("toastGap", "components/toasts", r"spacing: (\d+),\s+children: \[\s+for \(final toast"),
        ("standingHeight", "screens/requests/outside_screen", r"static const height = (\d+)"),
        ("standingLine", "screens/requests/outside_screen", r"_width = (\d+)"),
        ("standingWidth", "screens/requests/outside_screen", r"_widthAbove = (\d+)"),
        ("standingGap", "screens/requests/outside_screen", r"spacing: isTight \? (\d+)"),
        ("storyWidth", "components/reading_page", r"_width = (\d+)"),
        ("storyStep", "components/reading_page", r"_step = (\d+)"),
        ("storyAround", "components/reading_page", r"_around = (\d+)"),
        ("storyGap", "components/reading_page", r"this.spacing = (\d+)"),
        ("storyLabel", "components/reading_page", r"this.labelWidth = (\d+)"),
        ("storyLine", "components/reading_page", r"spacing: (\d+),\s+children: \[\s+if \(title"),
        ("seasonsWidth", "screens/requests/season_choice", r"_width = (\d+)"),
        ("seasonsMost", "screens/requests/season_choice", r"_most = (\d+)"),
        ("seasonsLeast", "screens/requests/season_choice", r"_least = (\d+)"),
        ("seasonsFrame", "screens/requests/season_choice", r"_frame = (\d+)"),
        ("seasonsMargin", "screens/requests/season_choice", r"_margin => _isLow \? \d+ : (\d+)"),
        ("seasonsSide", "screens/requests/season_choice", r"_sideWidth => _isLow \? \d+ : (\d+)"),
        ("seasonsGap", "screens/requests/season_choice", r"spacing: (\d+),\s+children: \[\s+if \(!_isLow"),
        ("seasonsInset", "screens/requests/season_choice", r"const _inset = (\d+)"),
        ("seasonRow", "screens/requests/season_choice", r"_rowHeight = (\d+)"),
        ("seasonAnswer", "screens/requests/season_choice", r"_answerHeight = (\d+)"),
        ("seasonIcon", "screens/requests/season_choice", r"Icon\(icon, size: (\d+)"),
        ("seasonWords", "screens/requests/season_choice", r"vertical: _isLow \? \d+ : (\d+)"),
        ("seasonWordsGap", "screens/requests/season_choice", r"spacing: (\d+),\s+children: \[\s+if \(_ticks.isEmpty"),
        ("arrivalDuration", "screens/requests/arrival_messages", r"duration: const Duration\(seconds: (\d+)"),
        ("arrivalRadius", "screens/requests/arrival_messages", r"BorderRadius.circular\((\d+)"),
        ("cornerTop", "screens/screen_corner", r"_topIn\(Room room\) => room.isAmple \? (\d+)"),
        ("titleAbove", "screens/under_title", r"top: \(room.isAmple \? (\d+)"),
        ("wishHeight", "screens/requests/request_screen", r"static const height = (\d+)"),
        ("wishGap", "screens/requests/request_screen", r"spacing: (\d+),\s+children: \[\s+Text\(wish"),
        ("requestRow", "screens/requests/request_list_screen", r"_rowHeight = (\d+)"),
        ("requestApart", "components/row_list", r"bottom: isNarrow \? \d+ : (\d+)"),
        ("requestGap", "components/row_list", r"spacing: isNarrow \? \d+ : (\d+)"),
        ("requestInset", "screens/requests/request_list_screen", r"inset: (\d+)"),
        ("requestSpace", "screens/requests/request_list_screen", r"spacing: isNarrow \? \d+ : (\d+)"),
        ("requestSign", "screens/requests/request_list_screen", r"Icon\(icon, size: (\d+)"),
        ("requestSignGap", "screens/requests/request_list_screen", r"spacing: (\d+),\s+children: \[\s+if \(sign"),
        ("requestLineAir", "screens/requests/request_list_screen", r"EdgeInsets.symmetric\(vertical: (\d+)"),
        ("textBar", "components/row_list", r"width: (\d+),\s+height: \d+,\s+margin: const EdgeInsets.symmetric"),
        ("textBarHeight", "components/row_list", r"height: (\d+),\s+margin: const EdgeInsets.symmetric"),
        ("textBarAir", "components/row_list", r"margin: const EdgeInsets.symmetric\(vertical: (\d+)"),
    ):
        sizes[name] = measurement(CLIENT, file, pattern, name)
    sizes["arrivalDuration"] *= 1000
    sizes["arrivalPicture"] = dict(
        w=measurement(CLIENT, "screens/requests/arrival_messages", r"width: (\d+),\s+height", "arrivalPicture"),
        h=measurement(CLIENT, "screens/requests/arrival_messages", r"width: \d+,\s+height: (\d+)", "arrivalPicture"),
    )
    sizes["requestPicture"] = dict(
        w=measurement(CLIENT, "screens/requests/request_list_screen", r"const Size\(56, 84\) : const Size\((\d+)", "requestPicture"),
        h=measurement(CLIENT, "screens/requests/request_list_screen", r"const Size\(56, 84\) : const Size\(\d+, (\d+)", "requestPicture"),
    )
    standing = (CLIENT / "screens/requests/outside_screen.dart").read_text()
    data["styles"]["tight"] = dict(data["styles"]["body"], height=float(re.search(r"body.copyWith\(height: ([\d.]+)", standing)[1]))
    return data


def on_tv(text):
    """The same source with what it decides by the size of the screen decided for a TV."""
    for test in ("room.isAmple", "wide", "large"):
        text = re.sub(r"\b" + re.escape(test) + r"\s*\?\s*(\([^()]*\)|[\w.']+)\s*:", r"\1 :", text)
    return text


def fade(text, palette, start, direction=""):
    """A gradient of the client from [start] on, as the stylesheet has them."""
    colours, stops = re.search(r"colors: (?:const )?\[(.*?)\],\s*stops: (?:const )?\[(.*?)\]", text[text.index(start):], re.S).groups()
    colours = re.findall(r"Color\((0x[0-9A-F]{8})|Palette\.(\w+)", colours)
    points = [f"{colour(f'Color({code})', palette) if code else palette[name]} {float(stop) * 100:g}%"
              for (code, name), stop in zip(colours, stops.split(","), strict=True)]
    return f"linear-gradient({direction}{', '.join(points)})"


def simple_home(data):
    """The large places, buttons and words of the simple home page."""
    sizes, palette, styles = data["sizes"], data["palette"], data["styles"]
    pages = {name: on_tv((CLIENT / "screens/simple_home" / (name + ".dart")).read_text())
             for name in ("large_buttons", "places", "everything", "title", "controls")}

    def find(page, pattern, what):
        found = re.search(pattern, pages[page])
        if not found:
            raise ValueError(f"Cannot read {what} in {page}.dart.")
        # Shares have no unit, so they come in tenths.
        return round(10 * float(found[1])) if "." in found[1] else int(found[1])

    palette["quiet"] = colour(re.search(r"const light = (Color\(0x\w+\))", pages["large_buttons"])[1], palette)
    for name, page, pattern in (
        ("largeRadius", "large_buttons", r"radius = small \? \d+\.0 : (\d+)"),
        ("largeRing", "large_buttons", r"width: small \? \d+ : (\d+)"),
        ("largeOut", "large_buttons", r"left: small \? -\d+ : -(\d+)"),
        ("largeHigh", "large_buttons", r"height = \(widget.tabs \? \d+\.0 : (\d+)\.0\)"),
        ("largeGap", "large_buttons", r"widget.tabs\s+\? \d+\.0\s+: (\d+)\.0;\s+final buttonHeight"),
        ("largePad", "large_buttons", r"widget.tabs \|\| compact\s+\? \d+\s+: (\d+)"),
        ("largeIconGap", "large_buttons", r"spacing: tight \? \d+ : (\d+)"),
        ("compactPad", "large_buttons", r"widget.tabs \|\| compact\s+\? (\d+)"),
        ("tabHigh", "large_buttons", r"height = \(widget.tabs \? (\d+)\.0"),
        ("tabGap", "large_buttons", r"widget.tabs\s+\? (\d+)\.0\s+: \d+\.0;\s+final buttonHeight"),
        ("tabShare", "large_buttons", r"bounds.maxWidth \* \.(\d+)"),
        ("compactBelow", "large_buttons", r"width < (\d+)"),
        ("placesGap", "places", r"final gap = (\d+)\.0 :"),
        ("placesHead", "places", r"final header = (\d+)\.0 :"),
        ("placesEdge", "places", r"bottom: (\d+) :"),
        ("headSpace", "places", r"spacing: (\d+) : \d+,\s+children: \[\s+Expanded\(\s+child: Align"),
        ("elseHigh", "places", r"height: (\d+) : 46"),
        ("elsePad", "places", r"symmetric\(horizontal: (\d+)\)"),
        ("elseGap", "places", r"spacing: (\d+) : \d+,\s+children: \[\s+_digit"),
        ("elseDigit", "places", r"_digit\(0, (\d+) :"),
        ("placeHigh", "places", r"min\(h / (\d+), w"),
        ("placeWide", "places", r"min\(h / \d+, w / (\d+)\)"),
        ("placeLeast", "places", r"clamp\(\.(\d+), 1"),
        ("placeInset", "places", r"inset = (\d+) \* scale"),
        ("placeName", "places", r"scale \* (\d+)\);\s+final note"),
        ("leastName", "places", r"font = max\((\d+)\."),
        ("placeNote", "places", r"note = max\(\d+\.0, scale \* (\d+)"),
        ("leastNote", "places", r"note = max\((\d+)\."),
        ("placeDigit", "places", r"_digit\(number, (\d+) \* scale"),
        ("placeSide", "places", r"start: (\d+) \* scale"),
        ("placeLines", "places", r"spacing: (\d+) \* scale,\s+children: \[\s+line\(title"),
        ("placeFace", "places", r"_portrait\(place, (\d+) \* scale"),
        ("placeFaceGap", "places", r"spacing: (\d+) \* scale,\s+children: \[\s+if \(place.isNew"),
        ("wordsFrom", "places", r"words != null && h >= (\d+)"),
        ("moreWordsFrom", "places", r"h >= (\d+) && words != null \? 2"),
        ("keepingFoot", "places", r"height: (\d+) : 34"),
        ("largeColumns", "everything", r"uprightPhone\(context\) \? \d+ : (\d+)"),
        ("largeApart", "everything", r"final gap = (\d+)\.0 :"),
        ("largeShape", "everything", r"size: Size\(wide, wide / (1\.\d)\)"),
        ("largeLabel", "everything", r"labelHeight: \((\d+) :"),
        ("largeBelow", "everything", r"SizedBox\(height: (\d+) :"),
        ("wholeTop", "everything", r"top: hasTabs \? \((\d+) :"),
        ("wholeBelow", "everything", r"bottom: (\d+) :"),
        ("titleFoot", "title", r"bottom: (\d+) : 16"),
        ("titleColumn", "title", r"maxWidth: (\d+) :"),
        ("titleGap", "title", r"spacing: (\d+) : 8"),
        ("titleButtons", "title", r"SizedBox\(height: (\d+)\),\s+LargeButtons"),
        ("storyLines", "title", r"maxLines: (\d+) :"),
        ("playingTop", "controls", r"top: (\d+) : 16"),
        ("playingFoot", "controls", r"bottom: (\d+) : 14"),
        ("hourGap", "controls", r"spacing: (\d+),\s+children: \[\s+Expanded\(child: line\(title"),
        ("lineRound", "controls", r"BorderRadius\.circular\((\d+)\)"),
        ("lineHigh", "controls", r"Container\(height: (\d+) :"),
        ("lineGap", "controls", r"spacing: (\d+) : 6"),
        ("playingButtons", "controls", r"SizedBox\(height: (\d+) : 16\)"),
        ("logoSide", "places", r"fromLTRB\(w \* \.(\d+)"),
        ("logoAbove", "places", r"fromLTRB\(w \* \.\d+, h \* \.(\d+)"),
        ("logoBelow", "places", r"w \* \.\d+, h \* \.(\d+)\)"),
    ):
        sizes[name] = find(page, pattern, name)
    palette["placeShade"] = fade(pages["places"], palette, "const DecoratedBox(")
    palette["titleSide"] = fade(pages["title"], palette, "gradient: LinearGradient(\n              begin: AlignmentDirectional", "to right, ")
    palette["titleDown"] = fade(pages["title"], palette, "const DecoratedBox(")
    palette["playingShade"] = fade(pages["controls"], palette, "child: DecoratedBox(")
    palette["lineAhead"] = colour(re.search(r"color: const (Color\(0x\w+\)),\s+child: Align", pages["controls"])[1], palette)
    sizes["playingHigh"] = measurement(CLIENT, "screens/player_screen", r"_ when _simple =>\s+Room\.of\(context\)\.isAmple\s+\? (\d+)", "room for the large buttons over a film")
    subtitles = (CLIENT / "screens/player/subtitle_view.dart").read_text()
    sizes["largeSubtitles"] = round(100 * float(re.search(r"largeSubtitleScale = ([\d.]+);", subtitles)[1]))
    box = re.search(r"maxWidth: (\d+), maxHeight: (\d+)", pages["places"])
    sizes["keepingBox"] = dict(w=int(box[1]), h=int(box[2]))
    sizes["wholeInset"] = measurement(CLIENT, "components/artwork_image", r"width < _smallest \? 0 : (\d+)\)", "space around a logo")
    corner = "screens/screen_corner"
    sizes["signWidth"] = measurement(CLIENT, "screens/music/music_sign", r"static const width = (\d+)\.0;", "music in the corner")
    sizes["signPad"] = measurement(CLIENT, "screens/music/music_sign", r"EdgeInsets\.symmetric\(horizontal: (\d+)\)", "margin of the music in the corner")
    for name, pattern in (("signCover", r"_coverSize = (\d+)\.0;"), ("signSpace", r"spacing: (\d+),"), ("signArtist", r"fontSize: (\d+)"),
                          ("signState", r"Spinner\(size: (\d+)\)"), ("signEnd", r"_State\(color: faint\),\s+const SizedBox\(width: (\d+)\)")):
        sizes[name] = measurement(CLIENT, "screens/music/music_sign", pattern, name)
    sizes["signLacking"] = round(min(0.55 * sizes["signCover"], styles["missingSmall"]["fontSize"]))
    sizes["cornerGap"] = measurement(CLIENT, corner, r"static const _gap = (\d+)\.0;", "space in the corner")
    sizes["cornerTop"] = measurement(CLIENT, corner, r"_topIn\(Room room\) => room\.isAmple \? (\d+)", "corner")
    sizes["cornerInset"] = measurement(CLIENT, corner, r"marginsOf\(context, inset: (\d+)\)", "corner beside the margin")
    sizes["aboveTop"] = measurement(CLIENT, "screens/under_title", r"top: \(room.isAmple \? (\d+) :", "name of a page")
    sizes["tones"] = len(palette["people"])
    data["durations"]["panelRefresh"] = measurement(CLIENT, "constants", r"const panelRefresh = Duration\(seconds: (\d+)\);", "a list that stays current") * 1000
    data["durations"]["reactionTime"] = measurement(CLIENT, "constants", r"const reactionTime = Duration\(milliseconds: (\d+)\);", "time after a press")
    sizes["largeOutside"] = sizes["largeRadius"] + sizes["largeOut"]
    height = float(re.search(r"height: ([\d.]+),\s+color: color", pages["large_buttons"])[1])

    def words(size, weight=700, color=palette["text"]):
        return dict(styles["title"], fontSize=size, fontWeight=weight, height=height, color=color)

    styles.update(
        large=words(find("large_buttons", r"\(widget.tabs \? \d+\.0 : (\d+)\.0\)", "large button")),
        compact=words(find("large_buttons", r": compact\s+\? min\((\d+)", "compact button")),
        tab=words(find("large_buttons", r"\(widget.tabs \? (\d+)\.0 :", "tab")),
        quietTab=words(find("large_buttons", r"action.isQuiet\s+\? min\((\d+)", "quiet tab")),
        whole=words(find("everything", r"line\(widget.title, (\d+) :", "title of a list"), 500, palette["quiet"]),
        cardName=words(find("everything", r"line\(item.name \?\? '', (\d+) :", "name of a large card")),
        cardNote=words(find("everything", r"line\(detail, (\d+) :", "line of a large card"), 500, palette["quiet"]),
        simpleTitle=words(find("title", r"item.name \?\? '',\s+(\d+) :", "large title")),
        simpleFacts=words(find("title", r"line\(facts, (\d+) :", "facts of a large title"), 500, palette["quiet"]),
        simpleStory=dict(words(find("title", r"style: largeText\((\d+) :", "story of a large title"), 500),
                         height=float(re.search(r"copyWith\(height: ([\d.]+)\)", pages["title"])[1])),
        playing=words(find("controls", r"line\(title\?\.name \?\? '', (\d+) :", "name of what plays")),
        playingHour=words(find("controls", r"line\(formatTime\(now\), (\d+) :", "time over what plays")),
        playingLeft=words(find("controls", r": formatClock\(at\),\s+(\d+) :", "what is left of it"), 500),
        asked=words(find("places", r"\}\),\s+(\d+) :", "question where to keep it")),
        room=words(find("places", r": '',\s+(\d+) :", "what makes room"), 500),
        greeting=words(find("places", r"words,\s+(\d+) :", "greeting")),
        today=words(find("places", r"formatDay\(now\),\s+(\d+) :", "date"), 500, palette["quiet"]),
        hour=words(find("places", r"formatTime\(now\),\s+(\d+) :", "clock")),
        otherwise=words(find("places", r"line\(t\('simple_else'\), (\d+) :", "everything else")),
        others=words(find("places", r"t\('simple_else_detail'\), (\d+)", "what else there is"), 500, palette["quiet"]),
        otherIcon=dict(styles["icon"], fontSize=find("places", r"AppIcons.chevron, size: (\d+) :", "arrow of everything else")),
        place=words(sizes["placeName"]),
        placeNote=words(sizes["placeNote"], 500),
    )
    sizes["storyLine"] = round(styles["simpleStory"]["fontSize"] * styles["simpleStory"]["height"])
    digit = float(re.search(r"largeText\(size \* ([\d.]+)\)", pages["places"])[1])
    palette.update({name + "Share": sizes[name] / 100 for name in ("logoSide", "logoAbove", "logoBelow")})
    palette.update(digitShare=digit, iconShare=float(re.search(r"size: font \* ([\d.]+)", pages["large_buttons"])[1]),
                   faceShare=float(re.search(r"size \* ([\d.]+)\)\),\s+\),\s+\),\s+\),", pages["places"])[1]))


def books(data):
    """The colours of pages and of what stands over them."""
    folder, palette = CLIENT / "screens/books", data["palette"]
    look = (folder / "page_look.dart").read_text()
    for name, *parts in re.findall(r"PageColours\.(\w+) => \(paper: (.+?), ink: (.+?), quiet: (.+\))\),", look):
        tones = [colour(part.removeprefix("const ").removeprefix("Palette."), palette) for part in parts]
        palette[f"page-{name}"] = dict(zip(("paper", "ink", "quiet"), tones))
    frame = (folder / "reader_frame.dart").read_text()
    palette["bookAbove"] = fade(frame, palette, "_fromTop =")
    palette["bookBelow"] = fade(frame, palette, "_fromBottom =", "to top, ")
    track = re.search(r"Color\(0x[0-9A-F]{8}\)", (folder / "place_bar.dart").read_text())
    palette["bookBarTrack"] = colour(track[0], palette)


def care(data):
    """The home page of somebody else, for whoever looks after it."""
    sizes, palette = data["sizes"], data["palette"]
    for name, file, pattern in (
        ("careBeside", "care/care_page", r"Row\(\s+spacing: (\d+),\s+children: \[\s+Expanded\(\s+flex: 3"),
        ("careApart", "care/care_page", r"crossAxisAlignment: CrossAxisAlignment\.stretch,\s+spacing: wide \? (\d+) :"),
        ("careWhere", "care/care_page", r"spacing: (\d+),\s+children: \[\s+Text\(t\('care_where'\)"),
        ("careTitle", "care/care_page", r"spacing: (\d+), children: \[picture, caption\]"),
        ("careCover", "care/care_page", r"BorderRadius\.circular\((\d+)\),\s+child: AspectRatio"),
        ("careRow", "care/care_page", r"EdgeInsets\.symmetric\(vertical: (\d+)\)"),
        ("careFlag", "care/care_page", r"child: Row\(\s+spacing: (\d+),"),
        ("careInset", "care/places", r"padding: const EdgeInsets\.all\((\d+)\)"),
        ("careFrame", "care/places", r"BorderRadius\.circular\((\d+)\),\s+\),\s+child: PlaceGrid"),
        ("careGap", "care/places", r"gap: Room\.of\(context\)\.isTight \? \d+ : (\d+)"),
        ("careOutside", "care/places", r"BoxDecoration\(\s+borderRadius: BorderRadius\.circular\((\d+)\),\s+border: Border\.all\(\s+color: focused"),
        ("careInside", "care/places", r"child: ClipRRect\(\s+borderRadius: BorderRadius\.circular\((\d+)\)"),
        ("careSign", "care/places", r"size: small \? \d+ : (\d+)"),
        ("careSignFoot", "care/places", r"EdgeInsets\.only\(bottom: small \? \d+ : (\d+)\)"),
        ("careNameSide", "care/places", r"start: small \? \d+ : (\d+)"),
        ("careNameFoot", "care/places", r"bottom: small \? \d+ : (\d+),\s+end:"),
        ("careNameEnd", "care/places", r"end: small \? \d+ : (\d+)"),
        ("careCheck", "care/places", r"color: Palette\.onFocus, size: (\d+)"),
        ("careCheckEdge", "care/places", r"top: (\d+),\s+end: \d+"),
        ("careLogo", "care/places", r"EdgeInsets\.fromLTRB\((\d+), \d+, \d+, space"),
        ("broadHigh", "../../components/button_tiles", r"static const height = (\d+)\.0;\s+static const _padding = EdgeInsets\.symmetric\(horizontal: 12"),
        ("broadGap", "../../components/button_tiles", r"/// Between the icon and the name\.\s+static const _gap = (\d+)\.0;"),
        ("broadIcon", "../../components/button_tiles", r"class _Icon [\s\S]*?static const size = (\d+)\.0;"),
        ("pickBelow", "care/pick_title", r"titleTop, bottom: (\d+)\)"),
        ("stepFoot", "../../components/step_page", r"lowerOf\(context\) \+ (\d+)\)"),
    ):
        sizes[name] = measurement(CLIENT, "screens/simple_home/" + file, pattern, name)
    # Of an icon that Flutter gives its usual size.
    sizes["careArrow"] = 24
    places = (CLIENT / "screens/simple_home/care/places.dart").read_text()
    palette["careShade"] = fade(places, palette, "const DecoratedBox(\n                    decoration")
    palette.update(
        careRing=re.search(r"width: ([\d.]+),\s+strokeAlign", places)[1] + "px",
        careShape=f"calc(100% / {re.search(r'4 / 3 : ([0-9.]+)', places)[1]})",
        careCoverShape="calc(100% * 9 / 16)",
        careLogoFoot=float(re.search(r"space\.maxHeight \* (\.\d+)\), child", places)[1]),
        missingShare=float(re.search(r"size: space\.maxHeight \* ([\d.]+)", places)[1]),
    )


def screen_time(data):
    """How long somebody may watch in a day, and the page for when that is over."""
    measure = partial(measurement, CLIENT)
    sizes = data["sizes"]
    over = "screens/limits/time_over"
    size = re.search(r"_picture = Size\((\d+), (\d+)\);", (CLIENT / (over + ".dart")).read_text())
    sizes.update(
        overPicture=dict(w=int(size[1]), h=int(size[2])),
        overGap=measure(over, r"spacing: compact \? \d+ : (\d+)", "space between the parts"),
        overAbove=measure(over, r"SizedBox\(height: (\d+)\),\s+// In a low window", "space above the picture"),
        overBelow=measure(over, r"SizedBox\(height: (\d+)\),\s+ButtonRow", "space above the buttons"),
        titleNote=measure("screens/details/details_page", r"noteHeight = (\d+),", "note above the buttons"),
        timeBefore=measure("screens/home_shell", r"TimeSign\(padding: EdgeInsetsDirectional.only\(start: (\d+)\)", "space before the time left"),
        footSpace=measure("components/panel", r"EdgeInsets.only\(top: (\d+)\), child: foot", "space above the foot of a panel"),
        noticeAbove=measure("screens/settings/settings_page", r"EdgeInsets.only\(top: (\d+), bottom: bottom\),\s+child: notice", "space above a notice"),
        timeApart=measure("screens/player_controls", r"CrossAxisAlignment.end,\s+spacing: (\d+),", "space beside the time left"),
    )
    data["palette"]["overAsleep"] = float(re.search(r"_asleep = ([\d.]+);", (CLIENT / (over + ".dart")).read_text())[1])
    data["durations"]["timeNoticeDuration"] = 1000 * int(
        re.search(r"const timeNoticeDuration = Duration\(seconds: (\d+)\)", CONSTANTS.read_text())[1])


def picks(data):
    """Who sits here, and what suits all of them."""
    measure = partial(measurement, CLIENT)
    page, people, face, mark = "screens/picks/picks_page", "screens/picks/pick_people", "components/face", "components/choice_mark"
    shrink = measure(face, r"_markSize = (\d+)\.0;", "mark of a face") / measure(mark, r"const size = (\d+)\.0;", "mark of a choice")
    data["sizes"].update(
        picksTop=measure(page, r"_top = (\d+)\.0;", "space above the people"),
        picksGap=measure(page, r"_gap = (\d+)\.0;", "space around what is said"),
        picksTools=measure(page, r"_heightOfButtons = (\d+)\.0;", "line of buttons"),
        pickWords=measure(page, r"_leastWords = (\d+)\.0;", "least room for words"),
        insteadGap=measure(page, r"spacing: (\d+),\s+children: \[\s+Text\(title, style", "space below why there is nothing"),
        picksTitle=measure(people, r"_titleWidth = (\d+)\.0;", "width of the title"),
        pickWidest=measure(people, r"_widest = (\d+)\.0;", "widest place of a face"),
        pickNarrowest=measure(people, r"_narrowest = (\d+)\.0;", "narrowest place of a face"),
        pickBelow=measure(people, r"_below = (\d+)\.0;", "space below the people"),
        pickFace=measure(face, r"const small = (\d+)\.0;", "small face"),
        pickRing=measure(face, r"_ring = (\d+)\.0;", "space around a face"),
        pickLine=measure(face, r"Border.all\(color: Palette.accent, width: (\d+)\)", "ring of a face"),
        pickSpace=measure(face, r"SizedBox\(height: (\d+)\),\s+Row", "space below a face"),
        pickName=measure(face, r"_nameHeight = (\d+)\.0;", "name of a face"),
        pickLock=measure(face, r"AppIcons.lock, size: (\d+)", "lock beside a name"),
        pickLockGap=measure(face, r"spacing: (\d+),\s+children: \[\s+if \(isLocked\)", "space beside a lock"),
        pickMark=measure(face, r"_markSize = (\d+)\.0;", "mark of a face"),
        pickMarkEnd=measure(face, r"end: -(\d+),", "how far a mark stands out"),
        pickMarkFoot=measure(face, r"bottom: -(\d+),", "how far a mark stands out below"),
        pickCheck=round(shrink * measure(mark, r"_icon = (\d+)\.0;", "tick")),
        pickMarkLine=round(shrink * measure(mark, r"_line = (\d+)\.0;", "line of an empty mark")),
        pickPlay=measure("components/play_picture", r"_sign = (\d+)\.0;", "sign that plays"),
        pickPlayIcon=measure("components/play_picture", r"AppIcons.play, size: (\d+)", "icon that plays"),
        pickPlaySide=measure("components/play_picture", r"start: (\d+),", "space beside that sign"),
        pickPlayFoot=measure("components/play_picture", r"bottom: (\d+),", "space below that sign"),
    )
    data["palette"]["pickAsleep"] = float(re.search(r"_asleep = ([\d.]+);", (CLIENT / (face + ".dart")).read_text())[1])


def example_sky():
    """Behind the example of subtitles, from subtitle_settings.dart."""
    source = (CLIENT / "screens/settings/subtitle_settings.dart").read_text()
    tones = re.findall(r"Color\(0xFF([0-9A-F]{6})\)", source)
    stops = re.search(r"stops: \[(0, [\d.]+, 1)\]", source)[1].split(", ")
    return f"linear-gradient({', '.join(f'#{tone} {float(stop):.0%}' for tone, stop in zip(tones, stops))})"


def tmdb_logo():
    """The logo of tmdb_logo.dart. Their rules keep its colours and shape."""
    source = (CLIENT / "components/tmdb_logo.dart").read_text()
    width, height = re.search(r"_size = Size\(([\d.]+), ([\d.]+)\)", source).groups()
    tones = re.findall(r"Color\(0xFF([0-9A-F]{6})\)", source)
    stops = re.search(r"const \[(0, [\d.]+, 1)\]", source)[1].split(", ")
    path = ""
    for step, inside in re.findall(r"\.\.(moveTo|lineTo|arcToPoint|close)\((.*)\)", source.split("final _logo")[1]):
        numbers = re.findall(r"\d+(?:\.\d+)?", inside)
        if step == "arcToPoint":
            path += f"A{numbers[2]} {numbers[2]} 0 0 {int('clockwise: false' not in inside)} {numbers[0]} {numbers[1]}"
        else:
            path += {"moveTo": "M", "lineTo": "L", "close": "Z"}[step] + " ".join(numbers)
    colours = "".join(f"<stop offset='{stop}' stop-color='%23{tone}'/>" for stop, tone in zip(stops, tones))
    return (f"data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 {width} {height}'>"
            f"<linearGradient id='g'>{colours}</linearGradient><path fill='url(%23g)' d='{path}'/></svg>")


def fins_picture(data):
    """The fins of the icon as its front wave leaves them, with the light going over them, as in spinner.dart. Their colours
    change in steps, because an old TV has to draw each of them."""
    source = (CLIENT / "app_icon.dart").read_text().split("final appIconParts")[1]
    paths, lines = [], []
    for step, inside in re.findall(r"\.\.(moveTo|lineTo|cubicTo|close)\((.*)\)", source):
        points = list(zip(*[(float(number) for number in re.findall(r"\d+(?:\.\d+)?", inside))] * 2))
        if step == "moveTo":
            paths.append("")
            lines.append(points)
        elif step == "cubicTo":
            a, b, c, d = lines[-1][-1], *points
            lines[-1] = lines[-1] + [tuple((1 - t) ** 3 * p + 3 * (1 - t) ** 2 * t * q + 3 * (1 - t) * t * t * r + t ** 3 * s for p, q, r, s in zip(a, b, c, d))
                                     for t in (i / 48 for i in range(1, 49))]
        paths[-1] += {"moveTo": "M", "lineTo": "L", "cubicTo": "C", "close": "Z"}[step] + " ".join(f"{x:g} {y:g}" for x, y in points)
    *fronts, wave = paths[:4]
    shore = lambda x: min(lines[3], key=lambda point: abs(point[0] - x))[1]
    across, down = zip(*((x, y) for x, y in lines[0] if y < shore(x)))
    side = max(max(across) - min(across), max(down) - min(down))
    left, top = ((min(ends) + max(ends) - side) / 2 for ends in (across, down))
    light = fins(data["palette"]["onFocus"])["colours"]
    drawn = "".join(f"<path d='{path}'><animate attributeName='fill' dur='{data['durations']['finsRound']}ms' calcMode='discrete' repeatCount='indefinite' "
                    f"values='{';'.join(f'%23{tone[2:8]}' for tone in tones)}'/></path>" for path, tones in zip(fronts, light))
    return (f"data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='{left:.1f} {top:.1f} {side:.1f} {side:.1f}'>"
            f"<mask id='m'><path fill='%23fff' d='M0 0H512V512H0Z'/><path d='{wave}'/></mask><g mask='url(%23m)'>{drawn}</g></svg>")


def sinks(styles, face):
    """How much lower the client writes a line than a browser does. What a line is higher than its letters, or lower, Flutter
    shares in proportion to what is above and below their foot. A browser does it by halves and in whole pixels."""
    font = (FONTS / f"{face}-400.ttf").read_bytes()
    tables = {font[i:i+4]: struct.unpack_from(">I", font, i+8)[0]
              for i in range(12, 12 + struct.unpack_from(">H", font, 4)[0] * 16, 16)}
    units = struct.unpack_from(">H", font, tables[b"head"] + 18)[0]
    above, below = (abs(part) / units for part in struct.unpack_from(">hh", font, tables[b"hhea"] + 4))
    for name in ("small", "label", "body", "heading", "title", "display"):
        size = styles[name]["fontSize"]
        line = size * styles[name]["height"]
        top, foot = (math.floor(part * size + .5) for part in (above, below))
        yield name, line * above / (above + below) - top - math.floor((line - top - foot) / 2)


def css(data):
    def flatten(name, value, unit):
        if isinstance(value, (dict, list)):
            for k, v in (value.items() if isinstance(value, dict) else enumerate(value)):
                yield from flatten(f"{name}-{k}", v, unit)
        else:
            yield f"  --{name}: {value}{unit};"

    yield ":root {"
    yield "  --typeface: figtree;"
    for group, unit in (("palette", ""), ("sizes", "px"), ("durations", "ms")):
        for key, value in data[group].items():
            yield from flatten(key, value, "" if key in ("zoom", "growth") else unit)
    for name, style in data["styles"].items():
        for key, value in style.items():
            yield from flatten(name + "-" + key, value, "px" if key in ("fontSize", "letterSpacing") else "")
    for key, point in data["icons"].items():
        yield f'  --icon-{key}: "\\{point:x}";'
    yield "}"
    if "guideRow" in data["sizes"]:
        painter = (CLIENT / "screens/live_tv/guide_painter.dart").read_text()
        for kind, index in re.findall(r"ProgrammeKind\.(\w+): Palette.people\[(\d+)\]", painter):
            yield f".live-cell.{kind} {{--genre: var(--people-{index})}}"
        yield f":root {{--example: {example_sky()}; --tmdb: url(\"{tmdb_logo()}\"); --finsPicture: url(\"{fins_picture(data)}\")}}"
    for face in ("figtree", "atkinson"):
        for weight in (400, 500, 600, 700):
            yield f"@font-face {{font-family:{face};src:url({face}-{weight}.ttf);font-weight:{weight}}}"
    yield "@font-face {font-family:Icons;src:url(icons.otf)}"
    for key in data["icons"]:
        yield f".glyph.{key}::before {{content:var(--icon-{key})}}"
    for root, face in ((":root", "figtree"), (":root.atkinson", "atkinson")):
        yield root + " {" + "".join(f"--{name}-sink:{low:.2f}px;" for name, low in sinks(data["styles"], face)) + "}"
    for name, _ in sinks(data["styles"], "figtree"):
        yield f".type-{name} {{--sink:var(--{name}-sink)}}"
    for name in data["styles"]:
        yield (f".type-{name} {{font:var(--{name}-fontWeight) var(--{name}-fontSize)/var(--{name}-height) var(--typeface),sans-serif;"
               f"color:var(--{name}-color)}}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("format", choices=["css", "roku", "layout"], default="roku", nargs="?")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    try:
        data = read()
        if args.format == "css":
            print("\n".join(css(light(data))))
        elif args.format == "layout":
            light(data)
            keyboard = (CLIENT / "components/tv_keyboard.dart").read_text()
            def rows(name):
                return ast.literal_eval(re.search(name + r" = (\[.+\]);", keyboard)[1])
            parts = re.search(r"shortcuts: (\['https://'.+\]),", (CLIENT / "screens/find_server.dart").read_text())[1]
            port = re.search(r"const defaultHttpPort = (\d+);", CONSTANTS.read_text())[1]
            painter = (CLIENT / "screens/live_tv/guide_painter.dart").read_text()
            sample = re.search(r"_usualName = '(.+?)'", painter)[1]
            print(json.dumps(dict(**data["sizes"], **data["durations"], guideSample=sample, letters=rows("_plain"),
                                  typedLetters=rows("_letters"), typedSymbols=rows("_symbols"),
                                  addressParts=ast.literal_eval(parts.replace("$port", port)))))
        else:
            for path, text in ((OUTPUT, brs(data)), (LANGUAGES, languages(CODES.read_text()))):
                if not args.check:
                    path.write_bytes(text.encode())
                elif not path.exists() or path.read_bytes() != text.encode():
                    sys.exit(f"{path.name} of the Roku is out of date. Run python3 tool/look.py.")
    except (KeyError, ValueError) as error:
        sys.exit(f"Cannot translate the client theme. {error}")
