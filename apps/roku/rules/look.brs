' Made by tool/look.py from the client. Change the client first.
function clientLook() as object
    return {
        palette: {
            "ground": "#000000"
            "background": "#000000"
            "surface": "#171C26"
            "surfaceRaised": "#232A38"
            "text": "#F1F4F9"
            "textMuted": "#9BA6B8"
            "accent": "#6FE0CF"
            "focus": "#FFFFFF"
            "onFocus": "#000000"
            "scrim": "#000000D9"
            "clear": "#00000000"
            "marked": "#6FE0CF59"
            "recording": "#E5484D"
            "recordingText": "#FF7A7E"
            "problem": "#FF7A7E"
            "hdr": "#F5B66E"
            "behindHdr": "#2E1F10"
            "cinemaSound": "#9CC3FA"
            "behindCinemaSound": "#12213B"
            "black": "#000000"
            "people": ["#3D7A8C", "#8C5A3D", "#6B5BA6", "#4F8A52", "#A6506B", "#8A7A35"]
            "ahead": "#FFFFFF99"
            "songMain": "#FFFFFF33"
            "nothing": "#F1F4F959"
            "coverShade": "#5A5A5A"
            "subtitle-shaded": "#00000099"
            "subtitle-solid": "#000000"
            "track": "#FFFFFF33"
            "trackRange": "#FFFFFF4D"
            "target": "#6FE0CF73"
        }
        sizes: {
            "canvas": {"w": 1280.0, "h": 720.0}
            "smallestCanvas": {"w": 1000.0, "h": 562.5}
            "smallestNearCanvas": {"w": 320.0, "h": 320.0}
            "gutter": 56.0
            "topBar": 92.0
            "corner": 50.0
            "titleTop": 40.0
            "listTop": 8.0
            "radius": 10.0
            "widestRow": 1280.0
            "widestText": 780.0
            "cardGap": 18.0
            "poster": {"w": 146.0, "h": 219.0}
            "wide": {"w": 262.0, "h": 147.0}
            "square": {"w": 176.0, "h": 176.0}
            "strip": {"w": 262.0, "h": 60.0}
            "portrait": {"w": 128.0, "h": 168.0}
            "backdrop": {"w": 960, "h": 540}
            "rowsTop": 340.0
            "summaryWidth": 660.0
            "headGap": 14.0
            "zoom": 1.06
            "border": 3.0
            "sign": 34
            "fins": 48
            "statusFins": 22
            "statusGap": 14
            "questionWidth": 820
            "questionRadius": 16
            "questionInset": 44
            "questionTop": 40
            "questionGap": 14
            "questionActions": 30
            "entryLeft": 110
            "entryTop": 44
            "entrySpace": 70
            "entryGap": 26
            "entryInset": 28
            "pairGap": 14
            "entryCode": 230
            "serverSide": 450
            "face": 150
            "faceGap": 44
            "faceWords": 80
            "peopleGap": 54
            "addSize": 60
            "serversTop": 90
            "serversGap": 10
            "serverStatus": 34
            "serverSpace": 18
            "serverRow": 620
            "signInLeft": 110
            "signInTop": 90
            "guestFace": 88
            "guestWidth": 124
            "guestGap": 26
            "guestSpace": 12
            "guestRows": 16
            "guestName": 8
            "codeWidth": 540
            "signInCode": 230
            "helpGap": 28
            "codeGap": 26
            "icon": 22
            "lineInset": 8
            "barHeight": 5
            "tick": 24
            "count": 26
            "faceSlot": 194
            "headingHeight": 372
            "logoWidth": 400
            "logoHeight": 110
            "starGap": 4
            "factHeight": 22
            "actionHeight": 64
            "choiceHeight": 54
            "sectionGap": 18
            "peek": 60
            "actionSpace": 14
            "iconGap": 9
            "actionInset": 20
            "badgeHeight": 25
            "badgeGap": 6
            "badgeRadius": 6
            "sharedInset": 14
            "choicesHeight": 54
            "seasonHeight": 66
            "side": 360
            "splitGap": 30
            "settingsTop": 0
            "settingsGap": 20
            "asideGap": 40
            "noticeGap": 8
            "aboutCode": 180
            "logoWide": 100
            "logoSpace": 6
            "readingWidth": 860
            "readingTop": 60
            "readingGap": 24
            "formatName": 200
            "optionWidth": 680
            "settingsAlone": 60
            "settingsBelow": 24
            "namesWidth": 300
            "namesGap": 56
            "namesCalm": 120
            "nameRow": 48
            "cardRow": 54
            "cardSide": 4
            "cardSpace": 16
            "cardTitle": 26
            "cardsFoot": 24
            "cardUnder": 8
            "optionAir": 9
            "optionArrow": 20
            "flag": {"w": 46, "h": 28}
            "flagOn": 20
            "flagOff": 14
            "flagLine": 2
            "optionIcon": 24
            "optionGap": 14
            "optionHeight": 62
            "optionInset": 16
            "listExtra": 34
            "episode": {"w": 178, "h": 100}
            "longName": 44
            "storyInset": 14
            "storySpace": 8
            "overlap": 2
            "avatar": 30
            "navHeight": 44
            "navWidth": 88
            "navTop": 28
            "cardTop": 40
            "captionTop": 12
            "detailTop": 31
            "rowExtra": 108
            "factsTop": 63
            "overviewTop": 95
            "episodeGap": 30
            "titleWidth": 840
            "buttonWidth": 280
            "buttonHeight": 44
            "summaryHeight": 200
            "storyTop": 277
            "smallGap": 4
            "gap": 12
            "faceButton": 234
            "actionGap": 40
            "titleLine": 476
            "summaryLeading": 25
            "menuWidth": 480
            "menuRow": 58
            "gridBottom": 40
            "maxCount": 99
            "gridTop": 10
            "gridGap": 16
            "gridCaption": 54
            "sectionInset": 14
            "toolGap": 14
            "lettersFrom": 40
            "headingGap": 26
            "musicTitleGap": 16
            "musicToolGap": 16
            "songsEnd": 40
            "cornerWidth": 68
            "namedInset": 18
            "allIcon": 34
            "allGap": 10
            "rail": 26
            "pinLength": 4
            "pinWidth": 340
            "pinHeight": 60
            "pinGap": 8
            "pinDot": 22
            "pinStroke": 2
            "pinSpace": 22
            "pinMessage": 64
            "pinTitleGap": 30
            "codeLength": 6
            "digitCell": {"w": 54, "h": 64}
            "digitSpace": 12
            "approveTop": 10
            "approveHelp": 760
            "approveGap": 26
            "approveMessage": 54
            "approveBelow": 26
            "profileFace": 84
            "profileSpace": 24
            "doorGap": 70
            "doorInset": 16
            "doorEnd": 40
            "doorBusy": 14
            "doorMessage": 14
            "doorNotice": 16
            "listFace": 38
            "round": {"w": 176.0, "h": 176.0}
            "searchSide": 400
            "searchLine": 58
            "searchInset": 18
            "caret": 26
            "typingWidth": 760
            "typingDetail": 6
            "typingTop": 18
            "typingGap": 26
            "keyGap": 6
            "keyHeight": 52
            "keyRadius": 8
            "padHeight": 66
            "searchSpace": 18
            "wordHeight": 44
            "faint": 0.35
            "glowWidth": 80
            "glowBlur": 12
            "songSign": 260
            "songThumb": 36
            "songCover": 430
            "lyricSpace": 64
            "lyricInset": 18
            "lyricGap": 9
            "songSpace": 60
            "songSide": 350
            "songBeside": 350
            "songWidth": 560
            "songTimeline": 1040
            "songTop": 44
            "songBottom": 22
            "songLineGap": 14
            "songUnderCover": 20
            "songWordsBig": 10
            "songWordsSmall": 4
            "songSoundBig": 14
            "songSoundSmall": 2
            "songLabel": 20
            "songMainIcon": 40
            "songTimeGap": 18
            "songBefore": 74
            "songAfter": 82
            "songLine": 5
            "songLineLit": 9
            "songKnob": 18
            "songGap": 14
            "songMain": 72
            "songButton": 54
            "songName": 320
            "songNameGap": 6
            "personRoom": 178
            "personWork": 200
            "personBottom": 20
            "personGap": 26
            "personWords": 700
            "personLife": 10
            "personStory": 6
            "albumTop": 80
            "albumCover": 300
            "albumSide": 360
            "albumHeight": 640
            "albumGap": 30
            "albumPicture": 22
            "albumArtist": 4
            "albumFacts": 6
            "albumBadges": 8
            "albumActions": 20
            "albumEnd": 30
            "recordPeek": 60
            "artistPhoto": 190
            "artistHeight": 400
            "artistSongs": 5
            "artistTop": 90
            "artistGap": 32
            "artistActions": 26
            "artistWords": 640
            "artistGenres": 8
            "artistStory": 10
            "artistEnd": 20
            "songRow": 58
            "songHeading": 46
            "songHeadingEnd": 8
            "songInset": 16
            "songMargin": 2
            "songPicture": 42
            "songWords": 16
            "songAlbum": 330
            "songAlbumInset": 24
            "songHeart": 44
            "songLength": 60
            "songRadius": 5
            "shelfTitle": 40
            "playerHead": 90
            "playerLine": 42
            "playerButtons": 45
            "playerBottom": 34
            "playerGap": 10
            "playerTitleGap": 8
            "playerBefore": 136
            "playerAfter": 100
            "playerIcon": 26
            "playerDot": 11
            "playerThickness": 9
            "playerThin": 7
            "playerPreview": 256
            "quietGap": 4
            "iconInset": 13
            "queueStill": {"w": 75, "h": 42}
            "queueTop": 10
            "queueEnd": 20
            "songStageGap": 18
            "queueCount": 14
            "infoEdge": 40
            "infoWidth": 560
            "infoLabel": 130
            "infoInset": 22
            "infoTop": 16
            "infoGap": 5
            "graphHeight": 34
            "graphGap": 10
            "graphNumber": 140
            "timingInset": 32
            "timingTop": 20
            "timingGap": 8
            "sleepIcon": 44
            "chapterRow": 84
            "chapterPicture": {"w": 120, "h": 68}
            "aboutGap": 14
            "aboutFoot": 20
            "aboutRow": 80
            "aboutStep": 200
            "aboutPicture": {"w": 48, "h": 64}
            "errorSign": 52
            "errorGap": 20
            "holdGap": 26
            "controlsHeight": 230
            "liveControlsHeight": 286
            "offerWidth": 470
            "offerInset": 14
            "offerPicture": {"w": 176, "h": 99}
            "offerSpace": 16
            "offerGap": 3
            "offerFoot": 7
            "announced": {"w": 368, "h": 207}
            "announcedGap": 14
            "announcedFoot": 10
            "noteGap": 5
            "subtitleMargin": 46
            "subtitleWidth": 880.64
            "subtitleBeside": 40
            "subtitleSecond": 0.85
            "subtitleGap": 4
            "subtitleInset": 12
            "subtitlePad": 2
            "subtitleRadius": 4
            "exampleBelow": 14
            "restCaption": 460
            "restName": 18
            "restCover": 180
            "restSong": 620
            "restGap": 26
            "restLines": 6
            "restVerse": 80
            "example": {"w": 320, "h": 180}
            "guideRow": 56
            "guideHeader": 30
            "programmeBand": 118
            "guideLeft": 13
            "channelWidth": 50
            "channelArt": 84
            "channelPanel": 460
            "guideRadius": 6
            "guideGap": 4
            "guideInset": 10
            "guideBadge": 150
            "guideMark": 5
            "guideMarkTop": 17
            "station": 190
            "channelRow": 80
            "channelGap": 6
            "channelProgress": 120
            "plainLine": 7
            "plainLineGap": 18
            "stripLogo": 76
            "stripLogoHeight": 40
            "programmeRow": 84
            "programmeGap": 8
            "whenWidth": 210
            "planMark": 22
            "timerInset": 17
            "ruleWidth": 340
            "rulePicture": 110
            "ruleHeight": 62
            "rowInset": 9
            "rowSpace": 18
            "rowRadius": 6
            "tagInset": 8
            "tagPad": 4
            "rowLine": 3
            "songEntry": 64
            "libraryEntry": {"w": 128, "h": 72}
            "filmEntry": {"w": 142, "h": 80}
            "splitPicture": 16
            "splitFacts": 6
            "splitActions": 18
            "pictureGap": 10
            "channelPicture": {"w": 190, "h": 100}
            "panelInset": 24
            "panelTop": 44
            "messageIcon": 52
            "messageGap": 20
            "cornerSpace": 40
            "noticeTop": 32
            "noticeInset": 14
            "noticeWidth": 440
            "noticeSpace": 14
            "signGap": 20
            "signSpace": 24
            "songNoteGap": 10
            "panelRow": 412
            "sideRow": 376
            "scheduleList": {"inset": 17, "extent": 84, "h": 76, "x": 56.0, "w": 1168.0}
            "ruleList": {"inset": 17, "extent": 84, "h": 76, "x": 427.0, "w": 797.0}
            "channelList": {"inset": 17, "extent": 84, "h": 76, "x": 463.0, "w": 744.0}
            "seriesList": {"x": 56.0, "w": 1168.0, "inset": 12, "extent": 96, "h": 86}
            "songList": {"x": 446.0, "w": 778.0, "inset": 0, "extent": 98, "h": 88}
            "filmList": {"x": 446.0, "w": 778.0, "inset": 0, "extent": 114, "h": 104}
            "episodeList": {"x": 446.0, "w": 778.0, "inset": 0, "extent": 134, "h": 124}
            "libraryList": {"x": 300.0, "w": 680, "inset": 0, "extent": 106, "h": 96}
            "albumSongs": {"inset": 0, "extent": 58, "h": 54, "x": 446.0, "w": 794.0}
            "songRows": {"inset": 0, "extent": 58, "h": 54, "x": 40.0, "w": 1200.0}
            "queueList": {"inset": 0, "extent": 58, "h": 54, "x": 470.0, "w": 754.0}
            "gridButton": 43
        }
        styles: {
            "display": {"color": "#F1F4F9", "height": 1.1, "fontSize": 46.0, "fontWeight": 700}
            "title": {"color": "#F1F4F9", "height": 1.25, "fontSize": 30.0, "fontWeight": 700}
            "heading": {"color": "#F1F4F9", "height": 1.25, "fontSize": 21.0, "fontWeight": 600}
            "body": {"color": "#F1F4F9", "height": 1.4, "fontSize": 18.0, "fontWeight": 400}
            "label": {"color": "#F1F4F9", "height": 1.25, "fontSize": 17.0, "fontWeight": 600}
            "small": {"color": "#9BA6B8", "height": 1.25, "fontSize": 15.0, "fontWeight": 500}
            "code": {"color": "#F1F4F9", "height": 1.0, "fontSize": 76.0, "fontWeight": 700, "letterSpacing": 10.0}
            "clock": {"color": "#F1F4F9", "height": 1.05, "fontSize": 110.0, "fontWeight": 600}
            "subtitle": {"color": "#F1F4F9", "height": 1.3, "shadow": "0 2px 4px black, 0 0 10px black", "fontSize": 32.0, "fontWeight": 600}
            "overPicture": {"color": "#F1F4F9", "height": 1.3, "shadow": "0 2px 4px black, 0 0 10px black", "fontSize": 38.0, "fontWeight": 600}
            "guideName": {"color": "#F1F4F9", "height": 1.25, "fontSize": 16, "fontWeight": 600}
            "guideDay": {"color": "#F1F4F9", "height": 1.25, "fontSize": 14, "fontWeight": 700}
            "guideTime": {"color": "#9BA6B8", "height": 1.25, "fontSize": 14, "fontWeight": 500}
            "day": {"color": "#6FE0CF", "height": 1.25, "fontSize": 15.0, "fontWeight": 700}
            "programme": {"color": "#F1F4F9", "height": 1.2, "fontSize": 25, "fontWeight": 600}
            "fact": {"color": "#9BA6B8", "height": 1.25, "fontSize": 17, "fontWeight": 500}
            "strongFact": {"color": "#9BA6B8", "height": 1.25, "fontSize": 17, "fontWeight": 700}
            "detail": {"color": "#9BA6B8", "height": 1.25, "fontSize": 13, "fontWeight": 500}
            "icon": {"color": "#F1F4F9", "height": 1, "fontSize": 22, "fontWeight": 0}
            "star": {"color": "#6FE0CF", "height": 1, "fontSize": 18, "fontWeight": 0}
            "key": {"color": "#F1F4F9", "height": 1.25, "fontSize": 19, "fontWeight": 600}
            "digit": {"color": "#F1F4F9", "height": 1.1, "fontSize": 22, "fontWeight": 600}
            "alphabet": {"color": "#F1F4F9", "height": 1.2, "fontSize": 15, "fontWeight": 600}
            "messageIcon": {"color": "#9BA6B8", "height": 1, "fontSize": 52, "fontWeight": 0}
            "all": {"color": "#F1F4F9", "height": 1, "fontSize": 34, "fontWeight": 0}
            "planMark": {"color": "#E5484D", "height": 1, "fontSize": 22, "fontWeight": 0}
            "optionIcon": {"color": "#F1F4F9", "height": 1, "fontSize": 24, "fontWeight": 0}
            "arrow": {"color": "#F1F4F9", "height": 1, "fontSize": 20, "fontWeight": 0}
            "missingSmall": {"color": "#9BA6B8", "height": 1, "fontSize": 28, "fontWeight": 0}
            "missing": {"color": "#9BA6B8", "height": 1, "fontSize": 34, "fontWeight": 0}
            "numberIcon": {"color": "#F1F4F9", "height": 1, "fontSize": 24, "fontWeight": 0}
            "playerIcon": {"color": "#F1F4F9", "height": 1, "fontSize": 26, "fontWeight": 0}
            "songIcon": {"color": "#F1F4F9", "height": 1, "fontSize": 27.0, "fontWeight": 0}
            "songMainIcon": {"color": "#F1F4F9", "height": 1, "fontSize": 40, "fontWeight": 0}
            "add": {"color": "#F1F4F9", "height": 1, "fontSize": 60, "fontWeight": 0}
            "watched": {"color": "#6FE0CF", "height": 1, "fontSize": 24, "fontWeight": 0}
            "count": {"color": "#000000", "height": 1, "fontSize": 15.0, "fontWeight": 700}
            "longTitle": {"color": "#F1F4F9", "height": 1.1, "fontSize": 34, "fontWeight": 700}
            "credit": {"color": "#9BA6B8", "height": 1.25, "fontSize": 16, "fontWeight": 500}
            "life": {"color": "#9BA6B8", "height": 1.25, "fontSize": 17, "fontWeight": 500}
            "tag": {"color": "#F1F4F9", "height": 1.25, "fontSize": 13, "fontWeight": 500}
            "rowStory": {"color": "#9BA6B8", "height": 1.35, "fontSize": 15.0, "fontWeight": 400}
            "badge": {"color": "#F1F4F9", "height": 1.25, "fontSize": 15.0, "fontWeight": 600}
            "songTitle": {"color": "#F1F4F9", "height": 1.25, "fontSize": 26, "fontWeight": 700}
            "verse": {"color": "#F1F4F9", "height": 1.25, "fontSize": 28, "fontWeight": 700}
            "queueStill": {"color": "#9BA6B8", "height": 1, "fontSize": 28, "fontWeight": 0}
            "aboutPicture": {"color": "#9BA6B8", "height": 1, "fontSize": 26, "fontWeight": 0}
            "cover": {"color": "#9BA6B8", "height": 1, "fontSize": 96, "fontWeight": 0}
            "sleep": {"color": "#6FE0CF", "height": 1, "fontSize": 44, "fontWeight": 0}
            "error": {"color": "#9BA6B8", "height": 1, "fontSize": 52, "fontWeight": 0}
            "track": {"color": "#9BA6B8", "height": 1.25, "fontSize": 17, "fontWeight": 500}
            "playing": {"color": "#6FE0CF", "height": 1, "fontSize": 24, "fontWeight": 0}
            "heart": {"color": "#9BA6B8", "height": 1, "fontSize": 18, "fontWeight": 0}
            "person": {"color": "#9BA6B8", "height": 1, "fontSize": 38, "fontWeight": 0}
        }
        durations: {
            "backdropDelay": 300
            "backdropFade": 400
            "focusDuration": 130
            "scrollDuration": 220
            "searchDelay": 400
            "screensaverFade": 1500
            "screensaverRetry": 600000
            "musicRestDelay": 300000
            "restStep": 30000
            "readingLimit": 600000
            "finsRound": 1800
            "finsDelay": 400
            "infoRefresh": 3000
            "liveStatsWindow": 60000
            "incomingSpan": 12000
            "stallLimit": 15000
            "droughtLimit": 3000
            "droughtMemory": 300000
            "picturesApart": 12000
            "convertedSeekLimit": 30000
            "sleepWarning": 60000
            "sleepExtension": 600000
            "sleepGrace": 60000
            "speedTestLifetime": 3600000
            "tooMuchRest": 300000
            "provenAfter": 20000
            "subtitlePatience": 2000
            "subtitleArrival": 1000
            "controlsTimeout": 4000
            "offerTimeout": 8000
            "upNextCountdown": 8000
            "retryDelay": 5000
            "outageLimit": 600000
            "holdDelay": 500
            "runDelay": 1000
            "runPause": 1200
            "runReturn": 500
            "noticeDuration": 4000
        }
        icons: {
            "play": 58571
            "pause": 58492
            "replay": 58659
            "check": 57686
            "watched": 57689
            "favorite": 57947
            "favoriteBorder": 57948
            "search": 58727
            "numberKeys": 57806
            "microphone": 58337
            "settings": 58751
            "subtitles": 58905
            "audio": 57526
            "next": 58813
            "quality": 58127
            "person": 58513
            "add": 57415
            "server": 57829
            "error": 57912
            "star": 58873
            "movie": 58381
            "folder": 58019
            "signOut": 58291
            "lock": 58286
            "switchPerson": 58922
            "more": 58370
            "delete": 57785
            "erase": 57541
            "info": 58172
            "shuffle": 58785
            "surprise": 57667
            "repeat": 58655
            "repeatOne": 58657
            "previous": 58814
            "playlistAdd": 58578
            "filter": 57984
            "sort": 58834
            "record": 57957
            "liveTv": 58247
            "guide": 984763
            "schedule": 58710
            "scan": 58615
            "world": 58608
            "chapters": 57585
            "speed": 58848
            "aspectRatio": 57507
            "music": 58389
            "album": 57462
            "queue": 58620
            "lyrics": 985001
            "mix": 58626
            "photo": 58548
            "slideshow": 58816
            "rotate": 58688
            "zoomIn": 59133
            "book": 58333
            "group": 58091
            "sofa": 59105
            "cast": 57668
            "language": 58214
            "libraries": 59045
            "down": 57926
            "chevron": 57695
            "home": 58136
            "collection": 57723
            "trailer": 58965
            "visibility": 59069
            "visibilityOff": 59070
            "timer": 58978
            "sleep": 57563
            "stop": 58886
            "close": 57657
            "edit": 57882
            "password": 58490
            "lockOpen": 58288
            "lockClock": 58287
            "smallWindow": 58562
            "hidePicture": 58125
            "devices": 57803
            "computer": 57733
            "apps": 57487
            "gamepad": 58856
            "signOutAll": 58545
            "display": 59015
            "date": 58986
            "screensaver": 59082
            "ascending": 57504
            "descending": 57495
            "look": 58090
            "volume": 59077
            "contents": 58985
            "textSize": 58046
            "typeface": 58024
            "muted": 59076
            "genre": 58383
            "studio": 57627
            "tag": 58268
            "versions": 58221
            "series": 59015
            "move": 58919
            "moveToTop": 59037
            "moveToEnd": 59035
            "refresh": 58644
            "playlist": 58580
            "playlistRemove": 984401
            "number": 57806
            "now": 58742
            "recordSeries": 57960
            "channels": 58041
            "lastChannel": 58132
            "quieter": 59074
            "rewind": 57945
            "forward": 57944
            "remote": 58767
            "keyboard": 58193
            "send": 58737
            "message": 58336
            "disconnect": 58241
            "fullScreen": 58059
            "leaveFullScreen": 58060
            "back": 57490
            "onward": 57695
            "download": 57857
            "downloading": 57860
            "downloaded": 58453
            "cloudOff": 57715
            "grip": 57862
            "arrowUp": 58198
            "arrowDown": 58195
            "arrowLeft": 58196
            "arrowRight": 58197
            "playing": 58083
            "statistics": 57475
            "brightness": 57615
            "onItsWay": 57493
            "partlyThere": 984280
            "requests": 57439
            "ticked": 57687
            "unticked": 57688
            "fitScreen": 57996
            "turnScreen": 58719
            "phone": 58822
            "addPicture": 57416
            "selectSeveral": 57691
        }
        subtitles: {
            "grey": "#BFC4CC"
            "yellow": "#FFE45C"
            "green": "#7CF08A"
            "cyan": "#7CE8F5"
        }
        advances: {
            "ordinary": {"400": [247, 298, 320, 629, 563, 786, 644, 200, 352, 352, 481, 623, 226, 417, 208, 389, 641, 413, 559, 544, 621, 575, 566, 537, 614, 566, 253, 259, 623, 623, 623, 504, 989, 677, 611, 721, 688, 592, 543, 760, 751, 271, 515, 610, 520, 846, 774, 776, 579, 780, 626, 614, 552, 707, 693, 960, 614, 604, 641, 324, 389, 324, 551, 438, 221, 510, 586, 541, 586, 546, 369, 587, 558, 232, 269, 485, 220, 851, 558, 580, 591, 578, 338, 466, 378, 558, 520, 784, 475, 526, 491, 385, 257, 385, 567, 489, 613], "500": [244, 302, 345, 629, 561, 793, 645, 212, 360, 360, 483, 626, 235, 414, 219, 401, 643, 416, 564, 547, 624, 576, 569, 542, 614, 569, 266, 271, 626, 626, 626, 506, 990, 687, 611, 722, 691, 591, 546, 756, 751, 276, 525, 625, 524, 849, 774, 779, 586, 782, 631, 612, 561, 706, 701, 967, 632, 616, 638, 329, 401, 329, 559, 437, 233, 516, 589, 542, 588, 548, 376, 591, 561, 240, 275, 500, 227, 857, 561, 580, 594, 581, 349, 466, 384, 561, 530, 798, 492, 540, 488, 388, 257, 388, 595, 483, 640], "600": [241, 307, 376, 630, 558, 802, 646, 227, 370, 370, 485, 629, 245, 411, 232, 415, 645, 419, 571, 551, 628, 578, 574, 548, 613, 574, 282, 287, 629, 629, 629, 509, 991, 699, 612, 723, 695, 590, 550, 750, 750, 282, 537, 644, 530, 853, 774, 783, 594, 785, 637, 610, 572, 705, 711, 975, 653, 630, 635, 336, 415, 336, 569, 436, 247, 524, 592, 544, 591, 551, 384, 596, 565, 250, 282, 517, 236, 864, 564, 581, 597, 586, 363, 466, 393, 564, 542, 815, 512, 556, 483, 391, 257, 391, 628, 476, 671], "700": [238, 312, 412, 631, 554, 813, 647, 245, 382, 382, 488, 632, 257, 408, 248, 432, 648, 422, 579, 556, 633, 581, 580, 556, 612, 580, 301, 305, 632, 632, 632, 513, 992, 714, 612, 725, 700, 589, 554, 743, 750, 289, 552, 666, 537, 857, 773, 787, 603, 789, 645, 607, 584, 704, 722, 985, 679, 647, 632, 344, 432, 344, 581, 434, 263, 533, 596, 546, 595, 554, 393, 601, 570, 262, 291, 538, 246, 872, 568, 581, 601, 592, 379, 466, 402, 568, 556, 835, 536, 576, 477, 394, 256, 394, 667, 468, 709]}
            "readable": {"400": [280, 286, 301, 651, 592, 919, 731, 160, 299, 299, 485, 606, 210, 362, 210, 387, 648, 407, 548, 576, 614, 588, 598, 510, 615, 595, 210, 210, 553, 628, 553, 480, 778, 626, 613, 645, 669, 569, 552, 694, 694, 392, 512, 631, 541, 824, 693, 714, 592, 724, 614, 592, 558, 690, 593, 856, 623, 575, 607, 317, 387, 344, 552, 372, 243, 525, 566, 485, 564, 538, 314, 558, 550, 252, 245, 492, 262, 845, 550, 548, 566, 574, 349, 471, 326, 540, 461, 684, 481, 449, 460, 344, 237, 344, 555, 438, 670], "500": [293, 293, 337, 697, 599, 939, 729, 180, 313, 313, 485, 601, 235, 366, 235, 408, 653, 420, 560, 586, 618, 596, 609, 521, 619, 585, 235, 235, 560, 621, 560, 507, 779, 647, 625, 650, 677, 580, 558, 704, 697, 405, 532, 644, 545, 838, 703, 727, 607, 737, 628, 599, 578, 688, 614, 868, 648, 605, 612, 326, 408, 344, 564, 383, 261, 536, 578, 495, 577, 548, 335, 572, 559, 271, 251, 518, 285, 860, 559, 559, 578, 584, 360, 486, 346, 551, 489, 707, 505, 478, 478, 359, 244, 359, 548, 438, 715], "600": [303, 298, 362, 730, 604, 953, 727, 195, 324, 324, 485, 598, 252, 369, 253, 424, 656, 430, 569, 592, 621, 602, 617, 529, 621, 578, 253, 253, 564, 617, 564, 526, 780, 662, 634, 654, 683, 589, 562, 711, 699, 415, 546, 654, 548, 848, 710, 737, 617, 747, 639, 604, 592, 687, 628, 877, 666, 627, 615, 333, 424, 344, 573, 391, 274, 544, 587, 502, 586, 555, 349, 582, 565, 285, 255, 536, 301, 870, 565, 567, 587, 591, 368, 497, 360, 559, 509, 723, 522, 499, 492, 370, 249, 370, 543, 438, 747], "700": [312, 303, 390, 765, 610, 969, 725, 210, 335, 335, 485, 595, 271, 373, 272, 440, 659, 440, 579, 600, 624, 607, 626, 537, 624, 571, 272, 272, 569, 612, 569, 547, 781, 678, 643, 658, 688, 597, 566, 718, 701, 424, 561, 663, 552, 858, 717, 746, 629, 756, 650, 610, 607, 686, 644, 886, 685, 650, 618, 340, 440, 344, 582, 400, 288, 552, 596, 510, 596, 563, 365, 593, 571, 300, 259, 555, 318, 882, 571, 576, 596, 599, 376, 508, 376, 567, 530, 740, 539, 521, 505, 381, 254, 381, 537, 438, 780]}
        }
        fins: {
            "moments": [0.0, 0.0278, 0.0556, 0.0833, 0.1111, 0.1389, 0.1667, 0.1944, 0.2222, 0.25, 0.2778, 0.3056, 0.3333, 0.3611, 0.3889, 0.4167, 0.4444, 0.4722, 0.5, 0.5278, 0.5556, 0.5833, 0.6111, 0.6389, 0.6667, 0.6944, 0.7222, 0.75, 0.7778, 0.8056, 0.8333, 0.8611, 0.8889, 0.9167, 0.9444, 0.9722, 1.0]
            "colours": [["0xA254CDFF", "0x9E51C9FF", "0x9A4FC5FF", "0x974DC2FF", "0x934BBEFF", "0x9049BCFF", "0x8E48B9FF", "0x8C46B7FF", "0x8B46B6FF", "0x8A45B5FF", "0x8A45B5FF", "0x8744B1FF", "0x7E41A5FF", "0x6E3C8FFF", "0x593673FF", "0x442F56FF", "0x332A40FF", "0x292732FF", "0x26262EFF", "0x292732FF", "0x332B3FFF", "0x443254FF", "0x5B3B71FF", "0x754691FF", "0x8E50B0FF", "0xA158C9FF", "0xAE5DD8FF", "0xB45FDFFF", "0xB45FE0FF", "0xB35FDFFF", "0xB25EDEFF", "0xB15DDDFF", "0xAF5CDBFF", "0xAC5AD8FF", "0xA958D5FF", "0xA656D1FF", "0xA254CDFF"], ["0xDE5072FF", "0xDC4D6FFF", "0xDA4B6DFF", "0xD9496CFF", "0xD8486BFF", "0xD8486BFF", "0xD34769FF", "0xC14463FF", "0xA43E59FF", "0x7F374DFF", "0x5A3040FF", "0x3D2A36FF", "0x2B2730FF", "0x26262EFF", "0x2B2831FF", "0x3B2E38FF", "0x563845FF", "0x794657FF", "0xA1566AFF", "0xC6647CFF", "0xE36F8BFF", "0xF67794FF", "0xFF7A98FF", "0xFF7A98FF", "0xFE7997FF", "0xFD7896FF", "0xFC7694FF", "0xFA7492FF", "0xF8708FFF", "0xF56D8CFF", "0xF16988FF", "0xEE6484FF", "0xEA6080FF", "0xE75B7CFF", "0xE35778FF", "0xE05375FF", "0xDE5072FF"], ["0xFFE0A0FF", "0xF8DA9CFF", "0xE2C791FF", "0xBEA87EFF", "0x918166FF", "0x635B4EFF", "0x403D3CFF", "0x2C2B31FF", "0x26262EFF", "0x2C2B32FF", "0x3C3B3FFF", "0x575454FF", "0x7B7670FF", "0xA29C8EFF", "0xC7BEABFF", "0xE4DAC1FF", "0xF7EBD0FF", "0xFFF3D6FF", "0xFFF3D6FF", "0xFFF3D5FF", "0xFFF2D4FF", "0xFFF1D2FF", "0xFFF1CFFF", "0xFFEFCBFF", "0xFFEEC7FF", "0xFFECC3FF", "0xFFEBBEFF", "0xFFE9B9FF", "0xFFE7B4FF", "0xFFE6B0FF", "0xFFE4ACFF", "0xFFE3A8FF", "0xFFE2A5FF", "0xFFE1A3FF", "0xFFE0A1FF", "0xFFE0A0FF", "0xFFE0A0FF"]]
            "inked": [["0x0000006A", "0x00000065", "0x00000061", "0x0000005C", "0x00000058", "0x00000055", "0x00000052", "0x00000050", "0x0000004E", "0x0000004D", "0x0000004D", "0x0000004C", "0x00000047", "0x0000003F", "0x00000034", "0x00000029", "0x00000021", "0x0000001C", "0x0000001A", "0x0000001C", "0x00000024", "0x00000030", "0x00000040", "0x00000053", "0x00000065", "0x00000073", "0x0000007C", "0x00000080", "0x00000080", "0x0000007F", "0x0000007E", "0x0000007C", "0x0000007A", "0x00000076", "0x00000073", "0x0000006E", "0x0000006A"], ["0x00000079", "0x00000077", "0x00000075", "0x00000074", "0x00000073", "0x00000073", "0x00000070", "0x00000068", "0x00000059", "0x00000047", "0x00000034", "0x00000025", "0x0000001D", "0x0000001A", "0x0000001D", "0x00000026", "0x00000036", "0x0000004B", "0x00000062", "0x00000078", "0x00000089", "0x00000094", "0x00000099", "0x00000099", "0x00000098", "0x00000097", "0x00000096", "0x00000094", "0x00000092", "0x0000008F", "0x0000008C", "0x00000088", "0x00000085", "0x00000081", "0x0000007E", "0x0000007B", "0x00000079"], ["0x000000FF", "0x000000F8", "0x000000E1", "0x000000BB", "0x0000008B", "0x0000005B", "0x00000036", "0x00000020", "0x0000001A", "0x00000020", "0x00000031", "0x0000004E", "0x00000073", "0x0000009D", "0x000000C4", "0x000000E3", "0x000000F6", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF", "0x000000FF"]]
        }
        limits: {
            "qualitySteps": [120000000, 80000000, 60000000, 40000000, 20000000, 15000000, 10000000, 8000000, 6000000, 4000000, 3000000, 1500000, 720000, 420000]
            "musicQualitySteps": [2000000, 1500000, 1000000, 320000, 256000, 192000, 128000, 96000, 64000]
            "qualityDrop": 0.75
            "usableSpeed": 0.7
            "mostDroughts": 2
            "subtitleTries": 15
            "displayLevels": [["80", 80], ["90", 90], ["100", 100], ["larger", 110], ["largest", 125]]
            "runSpeed": 45
        }
    }
end function
