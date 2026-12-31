' The font of the texts has no star, so that stands between two labels.
function factsLine(parent as object, x as float, y as float, width as float) as object
    root = place(parent, "Group", x, y)
    line = {root:root, width:width}
    line.before = label(root, "", 0, 0, width, m.t.fact)
    line.star = label(root, chr(m.icons.star), 0, (m.t.fact.fontSize * m.t.fact.height - m.t.star.fontSize) / 2, m.t.star.fontSize, m.t.star)
    line.after = label(root, "", 0, 0, width, m.t.fact)
    return line
end function

sub tellFacts(line as object, facts as object)
    before = ""
    after = ""
    hasStar = false
    for each fact in facts
        space = "     "
        if before = "" and after = "" then space = ""
        if fact.isRating
            hasStar = true
            before += space
            after = fact.text
        else if hasStar
            after += space + fact.text
        else
            before += space + fact.text
        end if
    end for
    x = textWidth(before, m.t.fact)
    line.before.text = before
    line.star.visible = hasStar
    line.star.translation = [x * m.scale, line.star.translation[1]]
    x += m.t.star.fontSize + m.s.starGap
    line.after.text = after
    line.after.translation = [x * m.scale, 0]
    line.after.width = (line.width - x) * m.scale
end sub
