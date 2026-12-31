' What the screensaver goes by: idle_watch.dart, picture_show.dart and screensaver.dart in the client.

' How many milliseconds are left before it comes. Less than nothing is never. A song that plays stands still on the screen, so
' that is not up to those who want no screensaver. What is on the screen may take a while to read.
function restLeft(here as dynamic, waited as integer, isSong as boolean, songLimit as integer, read = 0 as integer) as integer
    limit = -1
    if hereSetting(here,"screensaver") <> "off" then limit = val(hereSetting(here,"screensaver_minutes"),10)*60000
    if isSong and (limit < 0 or songLimit < limit) then limit = songLimit
    if limit < 0 then return -1
    if isSong and read > songLimit then read = songLimit
    return intAtLeast(intAtLeast(limit,read)-waited,0)
end function

function showPath(user as string, isForAllAges as boolean) as string
    path = "/Items?userId="+user+"&recursive=true&includeItemTypes=Movie,Series,MusicArtist&imageTypes=Backdrop&enableImageTypes=Backdrop&imageTypeLimit=1"
    path += "&sortBy=Random&enableUserData=false&enableTotalRecordCount=false&limit=60"
    ' The server knows how this compares with the ratings of other countries.
    if isForAllAges then path += "&maxOfficialRating=PG-13"
    return path
end function

' The server lets through what has no rating at all. Artists never have one.
function shownTitles(items as object, isForAllAges as boolean) as object
    kept = []
    for each item in items
        if backdropOf(item) = "" then continue for
        if isForAllAges and item.type <> "MusicArtist" and not isRated(item) then continue for
        kept.push(item)
    end for
    return kept
end function

function isRated(item as object) as boolean
    if not usableText(item.officialRating) then return false
    rating = lcase(item.officialRating.trim())
    return rating <> "" and rating <> "n/a" and rating <> "unrated" and rating <> "not rated" and rating <> "nr"
end function

' Where the caption of a picture is. It goes from corner to corner.
function captionCorner(count as integer) as object
    corners = [{right:false,foot:true},{right:true,foot:false},{right:true,foot:true},{right:false,foot:false}]
    return corners[count mod corners.count()]
end function

' Something that is so large, anywhere but at the very edge. The chance is from 0 to 1.
function placeAnywhere(room as float, size as float, chance as float) as integer
    return int((room-size)*(1+(chance*2-1)*.85)/2+.5)
end function

' After how many milliseconds the next picture comes. What cannot be shown is passed over quickly, but not without end.
function untilNextPicture(here as dynamic, failures as integer, durations as object) as integer
    if failures = 0 then return val(hereSetting(here,"screensaver_seconds"),10)*1000
    if failures < 3 then return durations.screensaverFade
    return durations.screensaverRetry
end function
