' How words are laid out. The widths of the letters come from the font, as Roku tells them only of what is drawn already.
function textWidth(words as string, style as object) as integer
    widths = m.look.advances[style.fontWeight.toStr()]
    total = 0
    for i = 1 to len(words)
        code = asc(mid(words,i,1))
        if code = 8226
            code = 127
        else if code = 8230
            code = 128
        else if code < 32 or code > 126
            code = 110
        end if
        total += widths[code - 32]
    end for
    return int(total * style.fontSize / 1000 + 0.5)
end function

function storyLines(text as dynamic, width as integer, limit as integer, style = invalid as dynamic) as object
    if style = invalid then style = m.t.body
    lines = []
    if text = invalid then return lines
    line = ""
    used = 0
    space = textWidth(" ", style)
    for each word in text.replace(chr(10)," ").split(" ")
        if word = "" then continue for
        advance = textWidth(word, style)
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
    if line <> "" then lines.push(line)
    return lines
end function

' What does not fit ends with a sign for that, at whatever letter it is.
function shortened(text as string, width as integer, style as object) as string
    while text <> "" and textWidth(text + "…", style) > width
        text = left(text, len(text) - 1)
    end while
    return text + "…"
end function
