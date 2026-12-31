function channelKey(key as string) as string
    if left(key,4) = "Lit_" then key = mid(key,5)
    if len(key) = 1 and instr(1,"0123456789.-",key) > 0 then return key
    return ""
end function

sub showNumber(pad as boolean)
    tv = m.tv
    s = m.s
    height = s.guideRow*3
    if pad then height += (s.pinHeight+s.pinGap)*4
    root = panel(m.page,s.canvas.w-s.menuWidth-s.gutter,s.gutter,s.menuWidth,height)
    dial = {root:root,pad:pad,text:"",index:0,pick:0,buttons:[]}
    tv.dial = dial
    dial.number = label(root,"",s.actionInset,s.gridGap,s.side,m.t.title)
    dial.name = label(root,"",s.actionInset,s.guideRow,s.side,m.t.label)
    dial.logo = picture(root,s.menuWidth-s.channelArt-s.actionInset,s.guideRow,s.channelArt,s.playerLine)
    dial.parts = label(root,"",s.actionInset,s.guideRow*2,s.menuWidth-2*s.actionInset,m.t.small)
    if pad
        w = (s.menuWidth-2*s.actionInset-2*s.pinGap)/3
        for i = 0 to 11
            key = mid("123456789.0",i+1,1)
            if i = 11 then key = m.words.ok
            fill = panel(root,s.actionInset+(i mod 3)*(w+s.pinGap),s.guideRow*3+int(i/3)*(s.pinHeight+s.pinGap),w,s.pinHeight)
            text = label(fill,key,0,(s.pinHeight-s.factHeight)/2,w,m.t.label)
            text.horizAlign = "center"
            dial.buttons.push({background:fill,caption:text})
        end for
    end if
    drawNumber()
end sub

sub drawNumber()
    tv = m.tv
    dial = tv.dial
    for i = 0 to dial.buttons.count()-1
        highlight(dial.buttons[i],i = dial.index)
    end for
    matches = numberMatches(tv.all,dial.text)
    dial.matches = matches.rows
    dial.more = matches.more
    dial.number.text = dial.text
    write(dial.name, m.words.channel_number_type)
    dial.logo.visible = false
    dial.parts.text = ""
    if dial.text = "" then return
    if matches.rows.count() = 0
        if dial.unknown = true then write(dial.name, m.words.channel_number_unknown)
        return
    end if
    station = tv.all[matches.rows[dial.pick]]
    write(dial.name, station.name)
    dial.logo.visible = true
    bindStation({logo:dial.logo,number:{}},station)
    parts = []
    for i = int(dial.pick/4)*4 to int(dial.pick/4)*4+3
        if i >= matches.rows.count() then exit for
        value = tv.all[matches.rows[i]].number
        if dial.pick = i then value = "[" + value + "]"
        parts.push(value)
    end for
    dial.parts.text = parts.join("     ")
end sub

sub numberKey(key as string)
    tv = m.tv
    dial = tv.dial
    digit = channelKey(key)
    if key = "back"
        closeNumber()
        return
    end if
    if key = "OK"
        if not dial.pad or dial.index = 11
            acceptNumber()
            return
        end if
        digit = mid("123456789.0",dial.index+1,1)
    end if
    now = tv.watch.totalMilliseconds()
    if key = "backspace" and dial.text <> ""
        if dial.unknown = true or len(dial.text) = 1
            numberKey("back")
            return
        end if
        dial.text = left(dial.text,len(dial.text)-1)
    else if digit <> ""
        if dial.unknown = true and (now >= dial.again or dial.text = "." or dial.text = "-") then dial.text = ""
        if len(dial.text) >= 6 then return
        dial.text += digit
        dial.again = now+1000
    else if dial.pad
        if key = "left" and dial.index mod 3 > 0 then dial.index--
        if key = "right" and dial.index mod 3 < 2 then dial.index++
        if key = "up" and dial.index > 2 then dial.index -= 3
        if key = "down" and dial.index < 9 then dial.index += 3
        if dial.matches.count() > 0 then dial.due = now+2000
        drawNumber()
        return
    else
        count = dial.matches.count()
        if count < 2 then return
        if key = "up" or key = "left" then dial.pick = (dial.pick+count-1) mod count
        if key = "down" or key = "right" then dial.pick = (dial.pick+1) mod count
        dial.due = now+2000
        drawNumber()
        return
    end if
    dial.unknown = false
    dial.pick = 0
    dial.due = now+2000
    drawNumber()
    if not dial.more then acceptNumber()
end sub

sub closeNumber()
    if m.tv.dial = invalid then return
    m.page.removeChild(m.tv.dial.root)
    m.tv.dial = invalid
end sub

sub acceptNumber()
    tv = m.tv
    dial = tv.dial
    if dial.matches.count() = 0 and dial.unknown <> true and dial.text <> ""
        dial.unknown = true
        dial.due = tv.watch.totalMilliseconds()+2000
        drawNumber()
        return
    end if
    closeNumber()
    if dial.matches.count() = 0 then return
    index = dial.matches[dial.pick]
    if tv.filter
        clearChannelFilter()
        if tv.list <> invalid then showListing()
    end if
    tv.row = index
    tv.focus = "cells"
    if tv.list <> invalid or tv.side <> invalid
        tv.moved = true
        drawListing()
    else
        chooseStation(tv.all[index],false)
    end if
end sub
