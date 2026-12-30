' An album or an artist, whose page has songs in rows.
function recordPage(item as dynamic) as boolean
    return validCard(item) and (item.type = "MusicAlbum" or item.type = "MusicArtist")
end function

function pictured(path as string, user as string) as string
    return path+"&userId="+user+"&enableImageTypes=Primary&imageTypeLimit=1"
end function

function albumOrder() as string
    return "ParentIndexNumber,IndexNumber,SortName"
end function

' The songs come first in the list, and what stands below them after that.
function recordPaths(item as object, user as string, words as object) as object
    found = pictured("/Items?recursive=true&enableTotalRecordCount=false",user)
    records = found+"&includeItemTypes=MusicAlbum&sortBy=PremiereDate,ProductionYear,SortName&sortOrder=Descending"
    clips = found+"&includeItemTypes=MusicVideo&sortBy=SortName&limit=20"
    similar = {kind:"music",title:words.more_like_this,shape:"square",path:pictured("/Items/"+item.id+"/Similar?limit=20",user)}
    if item.type = "MusicArtist"
        similar.shape = "round"
        return [
            {path:found+"&includeItemTypes=Audio&artistIds="+item.id+"&sortBy=PlayCount,Name&sortOrder=Descending&limit=50"}
            {kind:"albums",title:words.albums,shape:"square",path:records+"&albumArtistIds="+item.id+"&limit=100"}
            {kind:"music",title:words.appears_on,shape:"square",path:records+"&contributingArtistIds="+item.id+"&limit=100"}
            {kind:"clips",title:words.music_videos,shape:"wide",path:clips+"&artistIds="+item.id}
            similar
        ]
    end if
    paths = [{path:found+"&includeItemTypes=Audio&parentId="+item.id+"&sortBy="+albumOrder()+"&fields=MediaStreams"}]
    artist = mainArtist(item)
    if artist <> invalid then paths.push({kind:"music",title:words.more_from.replace("{artist}",artist.name),shape:"square",path:records+"&albumArtistIds="+artist.id+"&excludeItemIds="+item.id+"&limit=20"})
    paths.push({kind:"clips",title:words.music_videos,shape:"wide",path:clips+"&albumIds="+item.id})
    paths.push(similar)
    return paths
end function

' Everything that plays when an album, an artist, a genre or a playlist does. Of what does not fit, the server mixes a part.
function holderPath(item as object, user as string, mixed = false as boolean) as string
    if item.type = "Playlist" and not mixed then return partOf(entriesPath(item.id,user),0,300)
    source = "parentId="
    order = "Album,"+albumOrder()
    if item.type = "MusicArtist" then source = "artistIds="
    if item.type = "MusicGenre" or item.type = "Genre" then source = "genreIds="
    if item.type = "MusicAlbum" then order = albumOrder()
    if mixed then order = "Random"
    return pictured("/Items?recursive=true&enableTotalRecordCount=false&includeItemTypes=Audio&"+source+item.id+"&sortBy="+order+"&limit=300",user)
end function

function mixPath(item as object, user as string) as string
    return pictured("/Items/"+item.id+"/InstantMix?limit=200",user)
end function

' The one to open for a song or an album. Guests on a song come after its first artist.
function mainArtist(item as object) as dynamic
    for each list in [item.albumArtists,item.artistItems]
        for each artist in itemsOf(list)
            if validCard(artist) then return artist
        end for
    end for
    return invalid
end function

function artistLine(item as object) as string
    names = []
    if item.type = "Audio"
        for each name in itemsOf(item.artists)
            if usableText(name) then names.push(name)
        end for
    else
        for each artist in itemsOf(item.albumArtists)
            if isMap(artist) and usableText(artist.name) then names.push(artist.name)
        end for
    end if
    if names.count() = 0 and usableText(item.albumArtist) then names.push(item.albumArtist)
    return names.join(", ")
end function

function recordActions(item as object, hasSongs as boolean, words as object) as object
    actions = []
    isArtist = item.type = "MusicArtist"
    if hasSongs
        actions.push({key:"play",icon:"play",label:words.play})
        actions.push({key:"shuffle",icon:"shuffle",label:""})
        actions.push({key:"mix",icon:"mix",label:""})
        if isArtist
            actions[1].label = words.shuffle
            actions[2].label = words.instant_mix
            actions.push({key:"songs",icon:"queue",label:words.all_songs})
        end if
    end if
    heart = "favoriteBorder"
    if isMap(item.userData) and item.userData.isFavorite = true then heart = "favorite"
    actions.push({key:"favorite",icon:heart,label:""})
    return actions
end function

' What can be done with music while other music plays.
function queueChoices(playing as boolean, words as object) as object
    if not playing then return []
    return [{entry:"next",name:words.play_after_this,icon:"next"},{entry:"queue",name:words.queue_add,icon:"queue"}]
end function

function songChoices(song as object, playing as boolean, page as string, words as object) as object
    choices = [{entry:"play",name:words.play,icon:"play"}]
    choices.append(queueChoices(playing,words))
    choices.push({entry:"mix",name:words.instant_mix,icon:"mix"})
    if isMap(song.userData) and song.userData.isFavorite = true
        choices.push({entry:"favorite",name:words.favorite_remove,icon:"favorite"})
    else
        choices.push({entry:"favorite",name:words.favorite_add,icon:"favoriteBorder"})
    end if
    if usableText(song.albumId) and song.albumId <> page then choices.push({entry:"open",name:words.go_to_album,icon:"album",id:song.albumId})
    choices.append(artistChoices(song,page,words))
    return choices
end function

function artistChoices(item as object, page as string, words as object) as object
    choices = []
    seen = {}
    seen[page] = true
    for each list in [item.albumArtists,item.artistItems]
        for each artist in itemsOf(list)
            if not validCard(artist) or seen.doesExist(artist.id) or choices.count() = 3 then continue for
            seen[artist.id] = true
            choices.push({entry:"open",name:words.go_to_artist.replace("{name}",artist.name),icon:"person",id:artist.id})
        end for
    end for
    return choices
end function

function recordFacts(album as object, songs as object, words as object) as string
    facts = []
    if album.productionYear <> invalid then facts.push(album.productionYear.toStr())
    count = words.song_count_other
    if songs.count() = 1 then count = words.song_count_one
    facts.push(count.replace("{count}",songs.count().toStr()))
    length = 0#
    for each song in songs
        if song.runTimeTicks <> invalid then length += song.runTimeTicks
    end for
    if length > 0 then facts.push(durationText(length,words))
    for each genre in itemsOf(album.genres)
        if usableText(genre)
            facts.push(genre)
            exit for
        end if
    end for
    return facts.join("   ")
end function

' Whether the songs need their artists named, because they are not simply the album's own.
function hasGuests(album as object, songs as object) as boolean
    owners = {}
    for each artist in itemsOf(album.albumArtists)
        if isMap(artist) and usableText(artist.id) then owners[artist.id] = true
    end for
    for each song in songs
        performers = {}
        for each artist in itemsOf(song.artistItems)
            if isMap(artist) and usableText(artist.id) then performers[artist.id] = true
        end for
        if performers.count() <> owners.count() then return true
        for each id in performers
            if not owners.doesExist(id) then return true
        end for
    end for
    return false
end function

' The heading of each disc by its first song. There is none where there is only one disc.
function discHeadings(songs as object, words as object) as object
    headings = []
    before = -1
    for i = 0 to songs.count()-1
        disc = 1
        if songs[i].parentIndexNumber <> invalid then disc = songs[i].parentIndexNumber
        if disc <> before then headings.push({index:i,disc:disc,name:words.disc.replace("{number}",disc.toStr())})
        before = disc
    end for
    if headings.count() = 1 and headings[0].disc <= 1 then return []
    return headings
end function

function headingsUpTo(headings as object, index as integer) as integer
    count = 0
    for each heading in headings
        if heading.index <= index then count++
    end for
    return count
end function

function songPlace(index as integer, headings as object, s as object) as float
    return index*s.songRow+headingsUpTo(headings,index)*s.songHeading
end function

' The highlighted song is in the middle. Without headings the list moves by whole rows, so that none is cut in half.
function songsOffset(list as object, count as integer, s as object) as float
    headings = list.songs.headings
    offset = list.top+songPlace(list.index,headings,s)+s.songRow/2-list.height/2
    if headings.count() = 0 then offset = int(offset/s.songRow+.5)*s.songRow
    most = list.top+count*s.songRow+headings.count()*s.songHeading+list.songs.below-list.height
    if offset > most then offset = most
    if offset < 0 then return 0
    return offset
end function

function firstSong(offset as float, count as integer, list as object, s as object) as integer
    headings = list.songs.headings
    first = int((offset-list.top)/s.songRow)-headings.count()
    if first < 0 then first = 0
    while first < count-1 and list.top+songPlace(first,headings,s)+s.songRow <= offset
        first++
    end while
    return first
end function

' What all songs of an album have in common. One of which nothing is known has nothing in common with the others.
function songBadges(songs as object) as object
    shared = {}
    for i = 0 to songs.count()-1
        sound = invalid
        for each track in itemsOf(songs[i].mediaStreams)
            if isMap(track) and track.type = "Audio"
                sound = track
                exit for
            end if
        end for
        facts = {name:"",bits:0,rate:0,kilobits:0}
        if sound <> invalid
            facts.name = soundName(sound)
            if sound.bitDepth <> invalid then facts.bits = sound.bitDepth
            if sound.sampleRate <> invalid then facts.rate = sound.sampleRate
            if sound.bitRate <> invalid
                facts.kilobits = int(sound.bitRate/1000)
                if i = 0 then shared.speed = rateText(sound.bitRate)
            end if
            if i = 0 then shared.special = cinemaSound(sound)
        end if
        for each key in facts
            if i = 0
                shared[key] = facts[key]
            else if shared[key] <> facts[key]
                shared[key] = invalid
            end if
        end for
    end for
    badges = []
    if usableText(shared.name) then badges.push({text:shared.name,special:shared.special = true})
    finesse = []
    if shared.bits <> invalid and shared.bits > 0 then finesse.push(shared.bits.toStr()+"-bit")
    if shared.rate <> invalid and shared.rate > 0 then finesse.push(shortNumber(shared.rate/1000)+" kHz")
    if finesse.count() > 0 then badges.push({text:finesse.join(" / "),special:false})
    if shared.kilobits <> invalid and shared.kilobits > 0 then badges.push({text:shared.speed,special:false})
    return badges
end function

' Nearly every song is in stereo, so only more channels than that are worth a word.
function soundName(sound as object) as string
    codec = ""
    if usableText(sound.codec) then codec = lcase(sound.codec)
    name = codecName(codec)
    if left(codec,4) = "pcm_" then name = "PCM"
    if codec = "eac3" then name = "Dolby Digital+"
    if codec = "dts" and usableText(sound.profile) and left(sound.profile,6) = "DTS-HD" then name = sound.profile
    if sound.audioSpatialFormat = "DolbyAtmos" then name = "Dolby Atmos"
    if sound.audioSpatialFormat = "DTSX" then name = "DTS:X"
    if name = "" or sound.channels = invalid then return name
    if sound.channels = 6 then name += " 5.1"
    if sound.channels = 8 then name += " 7.1"
    return name
end function

function cinemaSound(sound as object) as boolean
    if sound.audioSpatialFormat = "DolbyAtmos" or sound.audioSpatialFormat = "DTSX" then return true
    if not usableText(sound.codec) then return false
    codec = lcase(sound.codec)
    return codec = "ac3" or codec = "eac3" or codec = "truehd" or codec = "dts"
end function

function shortNumber(value as float) as string
    return (int(value*10+.5)/10).toStr()
end function

function rateText(bits as double) as string
    if bits >= 1000000 then return shortNumber(bits/1000000)+" Mbps"
    return int(bits/1000).toStr()+" kbps"
end function
