' How words are laid out. The widths of the letters come from the font, as Roku tells them only of what is drawn already.
function textWidth(words as string, style as object) as integer
    return int(lettersWidth(words, style) + 0.5)
end function

function lettersWidth(words as string, style as object) as float
    face = "ordinary"
    if m.readable = true then face = "readable"
    widths = m.look.advances[face][style.fontWeight.toStr()]
    total = 0
    for i = 1 to len(words)
        code = asc(mid(words,i,1))
        if code = 8226
            code = 127
        else if code = 8230
            code = 128
        else if code < 32 or code > 126
            ' Accents make no letter wider. From Hangul and Kana on each takes a square.
            if code >= 4352 and code < 65536 and not (code >= 7680 and code < 11904)
                total += 1000
                continue for
            end if
            code = 110
        end if
        total += widths[code - 32]
    end for
    return total * style.fontSize / 1000
end function

function storyLines(text as dynamic, width as integer, limit as integer, style = invalid as dynamic) as object
    if style = invalid then style = m.t.body
    lines = []
    if text = invalid then return lines
    line = ""
    used = 0
    space = lettersWidth(" ", style)
    for each word in text.replace(chr(10)," ").split(" ")
        if word = "" then continue for
        advance = lettersWidth(word, style)
        ' Some scripts have no spaces. A line of theirs ends at any letter.
        while advance > width and lines.count() + 1 < limit
            room = width - used
            if used > 0 then room -= space
            part = beginning(word, room, style)
            if part <> ""
                if used > 0 then line += " "
                line += part
                word = mid(word, len(part) + 1)
                advance = lettersWidth(word, style)
            else if used = 0
                exit while
            end if
            lines.push(line)
            line = ""
            used = 0
        end while
        if used > 0 and used + space + advance > width
            if lines.count() + 1 = limit
                lines.push(shortened(line + " " + word, width, style))
                return lines
            end if
            lines.push(line)
            line = ""
            used = 0
        end if
        if used > 0
            line += " "
            used += space
        end if
        used += advance
        line += word
    end for
    if used > width then line = shortened(line, width, style)
    if line <> "" then lines.push(line)
    return lines
end function

' What is left of Markdown or HTML when it can only be read: plainText in packages/core.
function unformatted(text as dynamic) as string
    if not usableText(text) then return ""
    for each change in [
        ["<br ?/?>|</p>","",chr(10)],["<[^>]*>","",""],["!?\[([^\]]*)\]\(([^)]*)\)","","\1"],["^\s{0,3}(#{1,6}|>)\s+","m",""]
        ["(?<!\w)(\*\*|__|[*_`])(?=\S)(.+?)(?<=\S)\1(?!\w)","","\2"]
    ]
        text = CreateObject("roRegex",change[0],change[1]).replaceAll(text,change[2])
    end for
    return text.trim()
end function

' As many lines as there is room for. Each paragraph begins a new one.
function noticeLines(text as string, width as integer, limit as integer, style as object) as object
    lines = []
    paragraphs = text.split(chr(10))
    for i = 0 to paragraphs.count() - 1
        lines.append(storyLines(paragraphs[i],width,limit - lines.count(),style))
        if lines.count() >= limit
            last = lines[limit - 1]
            if i + 1 < paragraphs.count() and right(last,1) <> "…" then lines[limit - 1] = shortened(last,width,style)
            exit for
        end if
    end for
    return lines
end function

function beginning(word as string, width as integer, style as object) as string
    part = ""
    for i = 1 to len(word)
        if textWidth(part + mid(word, i, 1), style) > width then return part
        part += mid(word, i, 1)
    end for
    return part
end function

' The file with the letters for this, for a label that takes no other.
function letterFile(text as string, file as string, weight as integer) as string
    if not isForeign(text)
        if m.readable = true and isOrdinary(text) then return file.replace("atkinson","figtree")
        return file
    end if
    if weight > 500 then return "font:BoldSystemFontFile"
    return "font:SystemFontFile"
end function

' Whether some of the letters are not in our font, which has those of most languages in Latin letters: tool/fonts. Written as an
' address, a letter begins with one byte of its own.
function isForeign(text as string) as boolean
    if m.foreign = invalid then m.foreign = CreateObject("roRegex", "%(C[67A9DEF]|C8%(?!9[89AB])|D|E[03-9A-F]|E1%(?!BA%(8[0-5]|9E)|BB%B[23])|E2%(?!80|82%AC|84%A2|86%9|88%92|89%A[45])|F)", "")
    return m.foreign.isMatch(text.encodeUriComponent())
end function

' Letters of a few names, such as Shōgun, that the typeface which is easier to read lacks.
function isOrdinary(text as string) as boolean
    if m.ordinary = invalid then m.ordinary = CreateObject("roRegex", "%(C2%B5|C4%(8[89]|9[CD]|A[45]|B[45])|C5%(8[A-D]|9[67CD]|A[CD])|E2%86%9)", "")
    return m.ordinary.isMatch(text.encodeUriComponent())
end function

' What does not fit ends with a sign for that, at whatever letter it is.
function shortened(text as string, width as integer, style as object) as string
    while text <> "" and textWidth(text + "…", style) > width
        text = left(text, len(text) - 1)
    end while
    return text + "…"
end function

' How a line goes past that is so much too long: to its end, slowly enough to read along, a rest there, and back.
function passingPath(beyond as float, speed as float, durations as object) as object
    there = 1000 * beyond / speed
    total = there + durations.runPause + durations.runReturn
    rest = (there + durations.runPause) / total
    path = {duration:total / 1000, key:[0,there / total,rest], places:[[0,0],[-beyond,0],[-beyond,0]]}
    ' Back as Curves.easeInOut, whose way in time bends at .42 and .58.
    for i = 1 to 8
        t = i / 8
        path.key.push(rest + (1 - rest) * (3 * (1 - t) * t * (.42 * (1 - t) + .58 * t) + t * t * t))
        path.places.push([-beyond * (1 - t * t * (3 - 2 * t)),0])
    end for
    return path
end function
