function channelRows(view as dynamic) as integer
    if view = invalid or view.y = invalid then return 1
    return intAtLeast(int((m.s.canvas.h-view.y+m.s.channelGap)/m.s.channelRow),1)
end function

sub drawChannels(view as object, side as boolean)
    tv = m.tv
    s = m.s
    leftEdge = s.gutter
    width = s.canvas.w-2*s.gutter
    if side
        leftEdge = s.titleTop
        width = s.channelPanel-2*leftEdge
    end if
    for i = 0 to channelRows(view)
        index = tv.top+i
        if view.rows.count() = i
            root = place(view.root,"Group",leftEdge,view.y+i*s.channelRow)
            inset = s.gridGap
            h = s.channelRow-s.channelGap
            shape = "list"
            if side then shape = "side"
            outer = picture(root,-inset,0,width+inset*2,h,"station-"+shape+"-"+m.density)
            row = {root:root,outer:outer}
            centre = (h-s.factHeight)/2
            row.number = label(root,"",0,centre,s.channelWidth,m.t.label)
            row.logo = picture(root,s.channelWidth+inset,(h-s.playerLine)/2,s.channelArt,s.playerLine)
            x = s.channelWidth + s.channelArt + 2*inset
            if side
                row.name = label(root,"",x,s.gap,width-x,m.t.small)
                y = s.avatar
            else
                share = (width-x-2*inset)/18
                row.name = label(root,"",x,centre,5*share,m.t.label)
                x += 5*share + inset
                y = s.actionInset-s.border
                row.until = label(root,"",x+s.channelProgress+s.guideInset,s.buttonHeight-s.border,s.station,m.t.detail)
                row.next = label(root,"",x+7*share+inset,centre,6*share,m.t.small)
            end if
            row.title = label(root,"",x,y,width-x,m.t.label)
            if not side then row.title.width = 7*share*m.scale
            row.back = panel(root,x,y+s.playerIcon+s.smallGap,s.channelProgress,s.smallGap)
            row.back.color = m.c.ahead
            row.played = panel(root,x,y+s.playerIcon+s.smallGap,s.channelProgress,s.smallGap)
            row.played.color = m.c.accent
            view.rows.push(row)
        end if
        row = view.rows[i]
        row.root.visible = index < tv.channels.count()
        if not row.root.visible then continue for
        station = tv.channels[index]
        if row.id <> station.id then bindStation(row,station)
        row.number.color = m.c.text
        if tv.player <> invalid and tv.player.station.id = station.id then row.number.color = m.c.accent
        row.outer.visible = index = tv.row and (side or tv.focus = "cells") and m.menu = invalid
        write(row.name, station.name)
        shows = showsBetween(tv,index,tv.now,guideSpan())
        current = atTime(shows,tv.now)
        write(row.title, m.words.no_guide)
        row.back.visible = current <> invalid
        row.played.visible = current <> invalid
        if not side
            row.until.text = ""
            write(row.next, "")
            for each after in shows
                if after.first > tv.now
                    write(row.next, slotTime(after.first) + "   " + after.name)
                    exit for
                end if
            end for
        end if
        if current <> invalid
            write(row.title, current.name)
            row.played.width = s.channelProgress*m.scale*(tv.now-current.first)/(current.last-current.first)
            if not side then row.until.text = m.words.until_time.replace("{time}",slotTime(current.last))
        end if
    end for
end sub

function moveLiveBar(key as string) as boolean
    index = m.tv.place
    if key = "left" then index--
    if key = "right" and index < m.libraries.count()+3 then index++
    if index = m.tv.place then return false
    exitLive(index)
    return true
end function

sub listingKey(key as string)
    tv = m.tv
    tv.moved = true
    if tv.focus = "cells" and tv.list.shelves <> invalid
        liveRowKey(key)
        return
    else if tv.focus = "cells" and tv.list.agenda <> invalid
        planKey(key)
        return
    end if
    if key = "play" and (tv.tab = "guide" or tv.tab = "channels") and tv.channels.count() > 0
        watchSelection(true)
        return
    end if
    if key = "back"
        if tv.player <> invalid
            hideListing()
            tv.row = stationIndex(tv.channels,tv.player.station.id)
            if tv.row < 0 then clearChannelFilter()
            showStrip()
            return
        else if tv.focus = "bar" or not hasBar()
            exitLive()
            return
        end if
        tv.focus = "bar"
    else if tv.focus = "bar"
        if moveLiveBar(key) then return
        if key = "OK" or key = "down" then tv.focus = "tabs"
    else if tv.focus = "tabs"
        tabs = tv.list.tabs
        index = tabIndex(tabs,tv.tab)
        if key = "left" and index > 0 then index--
        if key = "right" and index < tabs.count()-1 then index++
        if tabs[index].key <> tv.tab
            tv.tab = tabs[index].key
            tv.tool = 0
            liveNow(tv)
            showListing()
            return
        end if
        if key = "up" and hasBar() then tv.focus = "bar"
        if key = "down" or key = "OK"
            tv.focus = "tools"
            if tv.tab <> "channels" or key = "OK" then tv.focus = "cells"
        end if
    else if tv.focus = "tools"
        if key = "left" and tv.tool > 0 then tv.tool--
        if key = "right" and tv.tool < tv.list.tools.count()-1 then tv.tool++
        if key = "up" then tv.focus = "tabs"
        if key = "down" then tv.focus = "cells"
        if key = "OK" then liveTool(tv.list.tools[tv.tool].key)
    else
        if key = "up" and tv.row = 0
            tv.focus = "tools"
            if tv.tab = "guide" then tv.focus = "tabs"
        else if key = "up" or key = "channelup"
            if tv.row > 0 then tv.row--
        else if key = "down" or key = "channeldown"
            if tv.row+1 < tv.channels.count() then tv.row++
        else if (key = "left" or key = "right") and tv.tab = "guide"
            direction = 1
            if key = "left" then direction = -1
            cells = showsBetween(tv,tv.row,tv.start,guideSpan())
            target = guideStep(cells,tv.cursor,direction)
            if target < tv.now and tv.cursor <= tv.now
                tv.focus = "tools"
            else if target < tv.limit
                tv.cursor = intAtLeast(target,tv.now)
                while tv.cursor >= tv.start+guideSpan()
                    tv.start += 1800
                end while
                while tv.cursor < tv.start
                    tv.start -= 1800
                end while
            end if
        else if key = "OK" and tv.channels.count() > 0
            cell = atTime(showsBetween(tv,tv.row,tv.cursor,1),tv.cursor)
            if cell <> invalid and cell.first > tv.now
                programmePage(cell)
            else
                watchSelection(false)
            end if
            return
        end if
    end if
    if tv.channels.count() = 0 and tv.focus = "cells" then tv.focus = "tools"
    drawListing()
end sub

' All of them, or those somebody likes.
sub filterChannels()
    tv = m.tv
    tv.channels = []
    for each station in tv.all
        if not tv.filter or station.favorite then tv.channels.push(station)
    end for
end sub

sub clearChannelFilter()
    tv = m.tv
    tv.filter = false
    tv.channels = tv.all
    tv.blocks = {}
    if tv.player <> invalid then tv.row = stationIndex(tv.all,tv.player.station.id)
end sub

sub hideListing()
    tv = m.tv
    if tv.list <> invalid then m.page.removeChild(tv.list.root)
    tv.list = invalid
    if tv.navigation <> invalid
        m.page.removeChild(tv.navigation)
        tv.navigation = invalid
        m.navRoot = m.page
        m.nav = invalid
        m.time = invalid
    end if
    closePages()
    if tv.side <> invalid then m.page.removeChild(tv.side.root)
    tv.side = invalid
end sub

sub liveTool(key as string)
    tv = m.tv
    if key = "number"
        showNumber(true)
        return
    end if
    if key = "date"
        choices = []
        for each stamp in guideDays(tv.now,tv.start,tv.limit,wallTime)
            choices.push({name:dayName(stamp),stamp:stamp})
        end for
        openMenu(m.words.guide,choices)
    else if key = "filter"
        chosen = 0
        if tv.filter then chosen = 1
        openMenu(m.words.channels,[{name:m.words.all_channels},{name:m.words.favorites}],chosen)
    else
        openMenu(m.words.guide_settings,[{name:m.words.guide_badge_live,key:"showLive",isOn:tv.showLive},{name:m.words.guide_badge_new,key:"showNew",isOn:tv.showNew}])
    end if
    m.menu.action = key
end sub

sub listingMenuKey(key as string)
    tv = m.tv
    menu = m.menu
    if menu.card <> invalid
        cardMenuKey(key)
        return
    end if
    if recordingMenuKey(key) then return
    ' What stands under More over a channel, and what the menu of a card leads to.
    if menu.action = invalid and menu.answers = invalid
        menuKey(key)
        if m.menu = invalid and stationAlone() then showStrip()
        return
    end if
    if menu.action = "watchRecording" and key = "back"
        closeMenu()
        if tv.list = invalid and tv.player = invalid and tv.pages.count() = 0 then exitLive()
        return
    end if
    if questionKey(key) then return
    ' What is chosen here can be seen in the guide beside the panel, which stays for the next choice.
    if menu.action = "settings" and (key = "OK" or key = "play")
        chosen = menu.choices[menu.index]
        chosen.isOn = not chosen.isOn
        tv[chosen.key] = chosen.isOn
        tv.version++
        paintMenu()
        drawListing()
        return
    end if
    if key <> "OK" or menu.lines <> invalid
        menuKey(key)
        return
    end if
    closeMenu()
    if menu.action = "watchRecording"
        if menu.index = 1 then fromBeginning(menu.cell) else watchShowing(menu.cell)
        return
    end if
    if menu.action = "date"
        tv.cursor = menu.choices[menu.index].stamp
        tv.start = tv.cursor-tv.cursor mod 1800
        while tv.start+guideSpan()-1800 >= tv.limit and tv.start-1800 >= tv.now
            tv.start -= 1800
        end while
    else if menu.action = "filter"
        tv.filter = menu.index = 1
        filterChannels()
        tv.row = 0
        tv.top = 0
        tv.blocks = {}
    end if
    showListing()
end sub
