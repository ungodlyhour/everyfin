sub buildStrip()
    s = m.s
    root = m.page.createChild("Group")
    bar = {root:root,buttons:[]}
    m.tv.player.bar = bar
    bar.y = s.canvas.h-s.playerBottom-s.playerButtons
    y = bar.y-s.playerGap-s.playerLine/2
    bar.middle = y
    bar.x = s.gutter+s.playerBefore
    bar.width = s.canvas.w-2*s.gutter-s.playerBefore-s.playerAfter
    height = s.playerHead+s.playerLine+s.playerGap+s.playerButtons+s.playerBottom+s.programmeBand
    picture(root,0,s.canvas.h-height,s.canvas.w,height,"player-"+m.density)
    bar.station = label(root,"",s.gutter,y-s.channelRow-s.playerLine,s.titleWidth,m.t.heading)
    bar.logo = picture(root,0,0,s.stripLogo,s.stripLogoHeight)
    bar.title = label(root,"",s.gutter,y-s.channelRow-s.smallGap,s.titleWidth,m.t.title)
    bar.next = label(root,"",s.gutter,y-s.playerLine-s.badgeGap,s.titleWidth,m.t.small)
    bar.clock = label(root,"",s.canvas.w-s.gutter-s.side,y-s.playerLine-s.badgeGap,s.side,m.t.label)
    bar.clock.horizAlign = "right"
    bar.sign = label(root,"",s.gutter,y-s.playerIcon/2,s.playerIcon,m.t.playerIcon)
    bar.before = label(root,"",s.gutter+s.buttonHeight,y-s.factHeight/2,s.playerBefore-s.buttonHeight,m.t.label)
    bar.after = label(root,"",bar.x+bar.width,y-s.factHeight/2,s.playerAfter,m.t.label)
    bar.after.horizAlign = "right"
    bar.base = panel(root,bar.x,y-s.playerThickness/2,bar.width,s.playerThickness)
    bar.base.color = m.c.track
    bar.fill = panel(root,bar.x,y-s.playerThickness/2,bar.width,s.playerThickness)
    bar.fill.color = m.c.accent
    bar.dot = picture(root,0,0,s.playerDot*2,s.playerDot*2,"dot-"+m.density)
    bar.row = root.createChild("Group")
end sub

sub showStrip()
    p = m.tv.player
    p.hide = m.tv.watch.totalMilliseconds()+m.look.durations.controlsTimeout
    p.bar.root.visible = m.tv.list = invalid
    updateStrip()
end sub

sub hideStrip()
    p = m.tv.player
    p.bar.root.visible = false
    p.active = false
    p.button = -1
    p.hide = invalid
end sub

sub updateStrip()
    tv = m.tv
    p = tv.player
    if p = invalid or tv.list <> invalid or not p.bar.root.visible then return
    bar = p.bar
    s = m.s
    at = shownTime(tv)
    row = stationIndex(tv.channels,p.station.id)
    if bar.id <> p.station.id
        bar.id = p.station.id
        bar.station.text = (p.station.number+"   "+p.station.name).trim()
        bindStation({logo:bar.logo,number:{}},p.station)
        x = s.gutter+textWidth(bar.station.text,m.t.heading)+s.actionSpace
        bar.logo.translation = [x*m.scale,(bar.middle-s.channelRow-s.playerLine-s.lineInset)*m.scale]
    end if
    shows = showsBetween(tv,row,at,10800)
    cell = atTime(shows,at)
    bar.clock.text = slotTime(tv.now)
    bar.title.text = m.words.no_guide
    bar.next.text = ""
    bar.before.text = slotTime(at)
    bar.after.text = ""
    fraction = 0
    if cell <> invalid
        bar.title.text = cell.name
        bar.after.text = slotTime(cell.last)
        fraction = (at-cell.first)/(cell.last-cell.first)
    end if
    for each nextShow in shows
        if nextShow.first > at
            bar.next.text = m.words.next_at.replace("{time}",slotTime(nextShow.first)).replace("{name}",nextShow.name)
            exit for
        end if
    end for
    if p.message <> "" then bar.next.text = p.message
    if p.error then bar.next.text = m.words.player_error_channel
    behind = not p.pending and (p.behind > 1 or p.paused)
    if behind then bar.after.text = "-" + clockLabel(int(p.behind))
    bar.sign.text = chr(m.icons.play)
    if p.paused then bar.sign.text = chr(m.icons.pause)
    thick = s.playerThin
    if p.button < 0 and p.active = true and tv.side = invalid then thick = s.playerThickness
    bar.base.height = thick*m.scale
    bar.fill.height = thick*m.scale
    bar.base.translation = [bar.x*m.scale,(bar.middle-thick/2)*m.scale]
    bar.dot.visible = p.active = true and p.button < 0 and tv.side = invalid
    began = 0
    if cell <> invalid and p.openedAt <> invalid and p.openedAt > cell.first
        began = (p.openedAt-cell.first)/(cell.last-cell.first)
        if began > fraction then began = fraction
    end if
    bar.fill.translation = [(bar.x+bar.width*began)*m.scale,(bar.middle-thick/2)*m.scale]
    bar.fill.width = bar.width*(fraction-began)*m.scale
    bar.dot.translation = [(bar.x+bar.width*fraction-s.playerDot)*m.scale,(bar.middle-s.playerDot)*m.scale]
    choices = [{key:"list",icon:"channels",label:m.words.channels},{key:"number",icon:"number",label:""}]
    if p.error then choices.unshift({key:"retry",icon:"refresh",label:m.words.try_again})
    if behind then choices.unshift({key:"live",icon:"now",label:m.words.go_to_live})
    recording = recordChoice(tv,cell)
    if recording <> invalid then choices.push(recording)
    choices.push({key:"guide",icon:"guide",label:m.words.guide})
    if p.previous <> invalid then choices.push({key:"last",icon:"lastChannel",label:m.words.last_channel})
    heart = "favoriteBorder"
    if p.station.favorite then heart = "favorite"
    choices.push({key:"favorite",icon:heart,label:""})
    choices.push({key:"about",icon:"more",label:m.words.more})
    signature = formatJson(choices)
    if bar.signature <> signature
        bar.signature = signature
        key = ""
        if p.button >= 0 then key = bar.buttons[p.button].key
        p.button = -1
        if bar.row.getChildCount() > 0 then bar.row.removeChildrenIndex(bar.row.getChildCount(),0)
        bar.buttons = []
        x = s.gutter-s.actionInset
        for each choice in choices
            if choice.key = key then p.button = bar.buttons.count()
            b = actionButton(bar.row,choice,x,bar.y,true)
            bar.buttons.push(b)
            x += b.width+s.quietGap
        end for
    end if
    for i = 0 to bar.buttons.count()-1
        focusAction(bar.buttons[i],i = p.button)
    end for
end sub

sub stationAction(key as string)
    tv = m.tv
    p = tv.player
    s = m.s
    if key = "list"
        root = panel(m.page,s.canvas.w-s.channelPanel,0,s.channelPanel,s.canvas.h)
        label(root,m.words.channels,s.titleTop,s.navHeight,s.side,m.t.title)
        tv.side = {root:root,y:s.topBar+s.gridGap,rows:[]}
        tv.row = intAtLeast(stationIndex(tv.channels,p.station.id),0)
        p.button = -1
        drawListing()
    else if key = "record"
        cell = atTime(showsBetween(tv,tv.row,shownTime(tv),1),shownTime(tv))
        if cell <> invalid then requestTimer(cell)
    else if key = "guide"
        hideStrip()
        tv.row = intAtLeast(stationIndex(tv.channels,p.station.id),0)
        liveNow(tv)
        tv.tab = 0
        showListing()
        return
    else if key = "last"
        chooseStation(p.previous,false)
    else if key = "number"
        showNumber(true)
    else if key = "favorite" and tv.marking <> true
        change = markRequest({id:p.station.id,userData:{isFavorite:p.station.favorite}},"favorite")
        tv.marking = true
        ask("stationMark",change.path+"?userId="+m.user,{},stationIndex(tv.all,p.station.id),change)
    else if key = "live"
        goLive()
        p.button = -1
    else if key = "retry"
        toggleStation()
    else if key = "about"
        cell = atTime(showsBetween(tv,tv.row,shownTime(tv),1),shownTime(tv))
        if cell <> invalid
            programmePage(cell)
            return
        end if
        stationAction("list")
    end if
    showStrip()
end sub

sub watchKey(key as string)
    tv = m.tv
    p = tv.player
    if p = invalid then return
    if tv.side <> invalid
        if key = "up" and tv.row > 0 then tv.row--
        if key = "down" and tv.row+1 < tv.channels.count() then tv.row++
        if key = "back"
            m.page.removeChild(tv.side.root)
            tv.side = invalid
            tv.row = stationIndex(tv.channels,p.station.id)
            showStrip()
        else if key = "OK" or key = "play"
            chooseStation(tv.channels[tv.row],key = "play")
        else
            drawListing()
        end if
        return
    end if
    if key = "back"
        if p.seek <> invalid
            p.seek = invalid
            p.behind = intAtLeast(int(p.edge-p.position-3),0)
            showStrip()
            return
        end if
        if p.bar.root.visible and p.active = true
            hideStrip()
        else
            stopStation()
        end if
        return
    end if
    if key = "play"
        toggleStation()
    else if key = "OK"
        if p.seek <> invalid
            p.seekAt = 0
            return
        end if
        if (p.bar.root.visible and p.active = true) or p.error or p.sleeping = true
            if p.button >= 0
                stationAction(p.bar.buttons[p.button].key)
                return
            end if
            toggleStation()
        end if
        p.active = true
    else if key = "down" and p.active = true and p.button < 0
        p.button = 0
    else if key = "up" and p.button >= 0
        p.button = -1
    else if key = "up" or key = "down" or key = "channelup" or key = "channeldown"
        count = tv.channels.count()
        row = stationIndex(tv.channels,p.station.id)
        direction = 1
        if key = "up" or key = "channeldown" then direction = -1
        chooseStation(tv.channels[(row+count+direction) mod count],false,true)
        return
    else if (key = "left" or key = "right") and p.button >= 0
        if key = "left" and p.button > 0 then p.button--
        if key = "right" and p.button+1 < p.bar.buttons.count() then p.button++
    else if key = "left" or key = "rewind" or key = "replay"
        windStation(-10)
    else if key = "right" or key = "fastforward"
        windStation(30)
    end if
    showStrip()
end sub
