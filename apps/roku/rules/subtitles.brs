' What subtitles say at a moment, and how somebody wants to see them: packages/core/lib/src/playback/subtitles.dart and
' subtitle_view.dart. The texts are those of source/captions.brs.
function linesAt(cues as object, at as double) as object
    found = []
    i = lastBefore(cues.from, at)
    while i >= 0 and cues.reach[i] > at
        if cues.until[i] > at then found.unshift(i)
        i--
    end while
    return found
end function

' The last one that begins by then, or -1.
function lastBefore(starts as object, at as double) as integer
    low = 0
    high = starts.count()
    while low < high
        middle = int((low + high) / 2)
        if starts[middle] <= at then low = middle + 1 else high = middle
    end while
    return low - 1
end function

' When something else has to be shown. Invalid when nothing follows.
function changeAfter(cues as object, at as double) as dynamic
    found = invalid
    i = lastBefore(cues.from, at)
    if i + 1 < cues.from.count() then found = cues.from[i + 1]
    while i >= 0 and cues.reach[i] > at
        if cues.until[i] > at and (found = invalid or cues.until[i] < found) then found = cues.until[i]
        i--
    end while
    return found
end function

' How far the subtitles of a file were moved in time, in milliseconds: subtitle_shifts.dart. The mistake is in the file, so it is
' still there the next evening. A Roku has little room, so only the latest are kept. With a mark for the name, because files put
' beside the video later change the numbers.
function shiftKey(source as object, index as dynamic) as string
    if source.id = invalid or index = invalid then return ""
    for each track in itemsOf(source.mediaStreams)
        if isMap(track) and track.index = index then return source.id + " " + index.toStr() + " " + titleMark(track.displayTitle).toStr()
    end for
    return ""
end function

function shiftOf(kept as dynamic, key as string) as integer
    if not isMap(kept) then return 0
    for each shift in itemsOf(kept.subtitle_shifts)
        if type(shift) = "roArray" and shift.count() = 2 and shift[0] = key then return shift[1]
    end for
    return 0
end function

function shiftsWith(kept as dynamic, key as string, moved as integer) as object
    shifts = []
    if isMap(kept)
        for each shift in itemsOf(kept.subtitle_shifts)
            if type(shift) = "roArray" and shift.count() = 2 and shift[0] <> key then shifts.push(shift)
        end for
    end if
    if moved <> 0 then shifts.push([key, moved])
    while shifts.count() > 20
        shifts.shift()
    end while
    return shifts
end function

function shiftText(moved as integer, words as object) as string
    if moved = 0 then return words.subtitles_as_written
    amount = oneDecimal(abs(moved) / 1000)
    if moved < 0 then return words.subtitles_later.replace("{seconds}", amount)
    return words.subtitles_earlier.replace("{seconds}", amount)
end function

' Overlapping lines are shown together, the earliest first. Styled files repeat a line for its shadow or glow, so every text is
' taken once. Effects that place every syllable by itself make no sense as text.
function wordsAt(cues as object, lines as object) as object
    said = {main:[], top:[]}
    seen = {main:{}, top:{}}
    for each i in lines
        spot = "main"
        if cues.top[i] then spot = "top"
        runs = readWords(cues.text[i])
        plain = plainWords(runs)
        if seen[spot].doesExist(plain) then continue for
        seen[spot][plain] = true
        said[spot].push(runs)
    end for
    if said.top.count() > 4 then said.top = []
    return {main:joinWords(said.main), top:joinWords(said.top)}
end function

function plainWords(runs as object) as string
    text = ""
    for each piece in runs
        text += piece.text
    end for
    return text
end function

' Each of the blocks on lines of its own.
function joinWords(blocks as object) as object
    joined = []
    for each block in blocks
        for i = 0 to block.count() - 1
            piece = block[i]
            if i = 0 and joined.count() > 0
                piece = {}
                piece.append(block[0])
                piece.text = chr(10) + piece.text
            end if
            joined.push(piece)
        end for
    end for
    return joined
end function

' The styling codes that SRT, VTT and ASS files carry in their text. Colours come only from SRT and VTT, where they tell who
' speaks. In ASS they belong to a design that is not drawn here.
function readWords(written as string) as object
    runs = []
    if instr(1, written, "\p") > 0
        shapes = CreateObject("roRegex", "\{[^}]*\\p[1-9][^}]*\}.*?(?:\{[^}]*\\p0[^}]*\}|$)", "s")
        written = shapes.replaceAll(written, "")
    end if
    codes = CreateObject("roRegex", "^(?:\{\\[^}]*\}|</?[a-zA-Z][^>]*>)", "")
    look = {italic:false, bold:false, colors:[]}
    at = 1
    start = 1
    while true
        sign = nextCode(written, at)
        if sign = 0 then exit while
        code = codes.match(mid(written, sign))
        if code.count() = 0
            at = sign + 1
            continue while
        end if
        addWords(runs, mid(written, start, sign - start), look)
        obeyCode(code[0], look)
        at = sign + len(code[0])
        start = at
    end while
    addWords(runs, mid(written, start), look)
    return trimmedWords(runs)
end function

function nextCode(written as string, at as integer) as integer
    tag = instr(at, written, "<")
    block = instr(at, written, "{\")
    if tag = 0 or (block > 0 and block < tag) then return block
    return tag
end function

sub addWords(runs as object, text as string, look as object)
    if text = "" then return
    piece = {text:readLetters(text), italic:look.italic, bold:look.bold}
    if look.colors.count() > 0 and look.colors.peek() <> "" then piece.color = look.colors.peek()
    runs.push(piece)
end sub

sub obeyCode(code as string, look as object)
    small = lcase(code)
    if small = "<i>" or small = "</i>"
        look.italic = small = "<i>"
    else if small = "<b>" or small = "</b>"
        look.bold = small = "<b>"
    else if small = "</font>"
        if look.colors.count() > 0 then look.colors.pop()
    else if left(small, 5) = "<font"
        found = CreateObject("roRegex", "color=[" + chr(34) + "']?#([0-9a-f]{6})\b", "").match(small)
        colour = ""
        if look.colors.count() > 0 then colour = look.colors.peek()
        if found.count() > 1 then colour = found[1]
        look.colors.push(colour)
    else if left(small, 1) = "{"
        for each found in CreateObject("roRegex", "\\(?:([ib])(\d+)|r)", "").matchAll(code)
            if found.count() < 3 or not usableText(found[1])
                look.italic = false
                look.bold = false
            else if found[1] = "i"
                look.italic = found[2] <> "0"
            else
                look.bold = found[2] <> "0"
            end if
        end for
    end if
end sub

function readLetters(text as string) as string
    text = text.replace(chr(13) + chr(10), chr(10)).replace(chr(13), chr(10))
    if instr(1, text, "\") > 0 then text = text.replace("\N", chr(10)).replace("\n", chr(10)).replace("\h", " ")
    if instr(1, text, "&") > 0
        for each found in CreateObject("roRegex", "&#(x[0-9a-f]+|[0-9]+);", "i").matchAll(text)
            code = found[1]
            number = 0
            if lcase(left(code, 1)) = "x" then number = val(mid(code, 2), 16) else number = val(code, 10)
            if number > 0 and number <= 1114111 and (number < 55296 or number > 57343) then text = text.replace(found[0], chr(number))
        end for
        names = {lt:"<", gt:">", quot:chr(34), apos:"'", nbsp:" ", hellip:"…", ndash:"–", mdash:"—", lsquo:"‘", rsquo:"’", ldquo:"“", rdquo:"”"}
        for each name in names
            text = text.replace("&" + name + ";", names[name])
        end for
        text = text.replace("&amp;", "&")
    end if
    return text.replace(chr(160), " ")
end function

' Files put spaces and empty lines around their words.
function trimmedWords(runs as object) as object
    while runs.count() > 0 and runs[0].text.trim() = ""
        runs.shift()
    end while
    while runs.count() > 0 and runs.peek().text.trim() = ""
        runs.pop()
    end while
    if runs.count() = 0 then return runs
    edges = CreateObject("roRegex", "^\s+", "")
    runs[0].text = edges.replace(runs[0].text, "")
    edges = CreateObject("roRegex", "\s+$", "")
    runs.peek().text = edges.replace(runs.peek().text, "")
    return runs
end function

' The pieces of every line, where a line ends where the file says so.
function wordLines(runs as object) as object
    lines = [[]]
    for each piece in runs
        parts = piece.text.split(chr(10))
        for i = 0 to parts.count() - 1
            if i > 0 then lines.push([])
            if parts[i] = "" then continue for
            part = {}
            part.append(piece)
            part.text = parts[i]
            lines.peek().push(part)
        end for
    end for
    return lines
end function

function subtitleLook(who as dynamic, look as object) as object
    style = {}
    style.append(look.styles.subtitle)
    style.fontSize = style.fontSize * val(setting(who, "subtitle_size")) / 100
    style.fontWeight = 400
    if setting(who, "subtitle_bold") = "on" then style.fontWeight = 600
    color = setting(who, "subtitle_color")
    style.color = look.subtitles[color]
    if style.color = invalid then style.color = look.palette.focus
    return {style:style, colored:color = "original", background:setting(who, "subtitle_background"), edge:setting(who, "subtitle_edge"), higher:val(setting(who, "subtitle_height")) / 100}
end function

' Copies of the words behind them. Roku cannot blur letters, so a soft shadow is many faint ones around them.
function subtitleEdges(edge as string) as object
    light = "#FFFFFF99"
    dark = "#000000FF"
    if edge = "raised" then return [[-1, -1, light], [1, 1, dark], [2, 2, dark]]
    if edge = "depressed" then return [[1, 1, light], [-1, -1, dark], [-2, -2, dark]]
    if edge = "none" then return []
    copies = []
    if edge = "outline"
        for x = -2 to 2 step 2
            for y = -2 to 2 step 2
                if x <> 0 or y <> 0 then copies.push([x, y, dark])
            end for
        end for
        return copies
    end if
    for each ring in [[5, "#0000001F"], [2.5, "#00000047"]]
        for each way in [[1, 0], [.7, .7], [0, 1], [-.7, .7], [-1, 0], [-.7, -.7], [0, -1], [.7, -.7]]
            copies.push([way[0] * ring[0], way[1] * ring[0] + 1, ring[1]])
        end for
    end for
    copies.push([0, 2, "#000000B3"])
    return copies
end function

' Blue and black tell speakers apart as well, but could not be read over a dark picture.
function readableColor(hex as string) as string
    parts = [val(mid(hex, 1, 2), 16), val(mid(hex, 3, 2), 16), val(mid(hex, 5, 2), 16)]
    shares = [.2126, .7152, .0722]
    light = 0
    for i = 0 to 2
        part = parts[i] / 255
        if part <= .03928 then part = part / 12.92 else part = ((part + .055) / 1.055) ^ 2.4
        light += part * shares[i]
    end for
    if light >= .2 then return "#" + hex
    text = "#"
    for each part in parts
        half = strI(int((part + 255) / 2 + .5), 16)
        text += right("0" + half.trim(), 2)
    end for
    return text
end function
