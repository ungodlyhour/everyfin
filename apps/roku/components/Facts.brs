' The font of the texts has no star, so that stands between two labels.
function factsLine(parent as object, x as float, y as float, width as float, style = invalid as dynamic) as object
    if style = invalid then style = m.t.fact
    root = place(parent, "Group", x, y)
    line = {root:root, width:width, style:style}
    line.before = label(root, "", 0, 0, width, style)
    line.star = label(root, chr(m.icons.star), 0, (style.fontSize * style.height - m.t.star.fontSize) / 2, m.t.star.fontSize, m.t.star)
    line.after = label(root, "", 0, 0, width, style)
    return line
end function

sub forgetColours()
    serial = 0
    if m.colours <> invalid then serial = m.colours.serial + 1
    m.colours = {known:{},asked:invalid,serial:serial}
end sub

' One request at a time, however fast somebody goes through the rows.
sub askColours()
    if m.colours.asked <> invalid or m.rows.count() = 0 then return
    ids = unknownColours(m.rows,m.row,m.colours.known)
    if ids.count() = 0 then return
    m.colours.asked = ids
    ask("colours","/Items?ids=" + ids.join(",") + "&userId=" + m.user + "&fields=MediaStreams&enableImages=false&enableUserData=false&enableTotalRecordCount=false",invalid,m.colours.serial)
end sub

sub coloursReply(reply as object, ok as boolean)
    if reply.index <> m.colours.serial then return
    asked = m.colours.asked
    m.colours.asked = invalid
    if not ok then return
    for each id in asked
        found = reply.data[id]
        ' One that is gone from the server is not asked for again.
        if found = invalid then found = {}
        m.colours.known[id] = found
    end for
    if m.pageName <> "home" or m.rows.count() = 0 then return
    row = m.rows[m.row]
    item = row.items[row.column]
    if reply.data.doesExist(item.id) then tellFacts(m.facts,homeFacts(item))
    askColours()
end sub

function homeFacts(item as object) as object
    facts = []
    if item.type = "Program"
        addKnown(facts,airing(item))
        addKnown(facts,item.channelName)
    end if
    colours = m.colours.known[item.id]
    if colours <> invalid then item.append(colours)
    facts.append(cardFacts(item,m.words))
    return facts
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
    x = textWidth(before, line.style)
    line.before.text = before
    line.star.visible = hasStar
    line.star.translation = [x * m.scale, line.star.translation[1]]
    x += m.t.star.fontSize + m.s.starGap
    line.after.text = after
    line.after.translation = [x * m.scale, 0]
    line.after.width = (line.width - x) * m.scale
end sub
