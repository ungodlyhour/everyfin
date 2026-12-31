' The keys for addresses, names and passwords, as the full layout of TvKeyboard in the client. The letters stay where they are
' in every language.
function typingRows(typing as object, words as object) as object
    rows = []
    lines = [typingLine("1234567890"),typingLine("qwertyuiop"),typingLine("asdfghjkl-"),typingLine("zxcvbnm._:")]
    if typing.symbols
        lines = [typingLine("1234567890"),typingLine("!@#$%^&*()"),typingLine("+=/\|~`" + chr(34) + "'?"),typingLine("[]{}<>,;")]
        lines[3].append(["€","£"])
    end if
    for each line in lines
        row = []
        for each character in line
            if typing.shifted then character = ucase(character)
            row.push({key:"type",text:character})
        end for
        rows.push(row)
    end for
    if typing.shortcuts.count() > 0
        row = []
        for each shortcut in typing.shortcuts
            row.push({key:"type",text:shortcut})
        end for
        rows.push(row)
    end if
    other = "#+="
    if typing.symbols then other = "abc"
    rows.push([{key:"shift",text:words.shift},{key:"symbols",text:other},{key:"space",text:words.space},{key:"erase",text:words.delete},{key:"done",text:words.done}])
    return rows
end function

function typingLine(characters as string) as object
    line = []
    for i = 1 to len(characters)
        line.push(mid(characters,i,1))
    end for
    return line
end function

' The key straight above or below. Rows differ in how many they have, and all keys of a row are equally wide.
function nearestKey(column as integer, count as integer, others as integer) as integer
    centre = (column + .5) / count
    nearest = 0
    for i = 1 to others - 1
        if abs((i + .5) / others - centre) < abs((nearest + .5) / others - centre) - .0001 then nearest = i
    end for
    return nearest
end function

' The end of a line that is too long is what somebody has typed last.
function typedEnd(text as string, width as integer, style as object) as string
    while len(text) > 0 and textWidth(text,style) > width
        text = mid(text,2)
    end while
    return text
end function
