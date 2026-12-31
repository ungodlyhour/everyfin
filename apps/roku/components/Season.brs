' The page of a season: what it is and what can be done with it at the left, all of its episodes with what they are about at
' the right. season_screen.dart in the client.
sub drawSeason()
    s = m.s
    page = m.details
    episodes = page.episodes
    m.detailsView = {}
    titleFace(m.page)
    facts = []
    if m.item.productionYear <> invalid then facts.push(m.item.productionYear.toStr())
    facts.push(countText(episodes.items.count(),m.words.episode_count_one,m.words.episode_count_other))
    head = splitHead(m.item.seriesName,s.poster,"poster",m.icons.series)
    head.facts.text = facts.join(" · ")
    page.options = newOptions(m.page,s.gutter-s.optionInset,head.below,"sideRow",s.sideRow,s.optionHeight)
    page.agenda = newAgenda(m.page,"episodeList",s.cornerSpace,s.titleTop,[])
    page.agenda.index = episodes.column
    if episodes.items.count() = 0
        area = page.agenda.area
        label(m.page,m.words.library_empty,area.x,(s.canvas.h-m.t.heading.fontSize)/2,area.w,m.t.heading).horizAlign = "center"
    end if
    seasonActions()
    refreshSeason()
end sub

sub seasonActions()
    page = m.details
    page.choices = []
    for each action in titleActions(m.item,m.words,page.target)
        choice = {key:action.key,icon:action.icon,name:action.label}
        if action.key = "watched" then choice.name = watchedChoice(m.item,m.words).name
        page.choices.push(choice)
    end for
    if page.action >= page.choices.count() then page.action = 0
    paintSeason()
end sub

' The episodes may have changed as well.
sub refreshSeason()
    for each episode in m.details.episodes.items
        numberEntry(episode)
    end for
    paintSeason()
end sub

sub paintSeason()
    page = m.details
    index = page.action
    if page.inList or inCorner() then index = -1
    paintOptions(page.options,page.choices,index)
    page.agenda.entries = page.episodes.items
    paintAgenda(page.agenda,page.inList and not inCorner())
end sub

function seasonKey(key as string) as boolean
    page = m.details
    row = page.episodes
    if key = "left"
        page.inList = false
    else if key = "right"
        page.inList = row.items.count() > 0
    else if key = "OK" or key = "play"
        if page.inList
            openRelated(row.items[row.column],key = "play")
        else if key = "play"
            if page.target <> invalid then startFilm(false,page.target)
        else
            runAction(page.choices[page.action].key)
        end if
        return true
    else if page.inList
        if not moveAgenda(page.agenda,key)
            if key = "up" then enterCorner()
            return key = "up" or key = "down"
        end if
        row.column = page.agenda.index
    else if key = "up" and page.action > 0
        page.action--
    else if key = "down" and page.action+1 < page.choices.count()
        page.action++
    else
        if key = "up" then enterCorner()
        return key = "up" or key = "down"
    end if
    paintSeason()
    return true
end function
