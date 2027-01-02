# Requirements for every client

What each client has to do, whatever it is written in. A client is not finished until every check here passes on a real device of its kind. Rules that can be written as data are in `conformance/` as well.

If a device cannot do something the usual way, the client finds another way. "This device does not support it" is not an accepted result for anything on this page.

Everyfin looks and behaves the same on every device. A page has the same words, pictures, layout and way through it on screens of the same size, including where the app is written separately. Keep a list of any differences and the reason for each with the requirements for that device.

**Check:** open the same library as the same person on two devices. Compare the pages side by side at the same size and follow the same presses, including Back. Check where the highlight rests after each press.

## Speed

It has to feel excellent: as quick as it can be made without anything that could make the client less reliable. There are no fixed limits. Times are taken on a real device before and after a change, to know that it helped, and a change that makes one of these moments slower is a fault like any other. Where speed and reliability pull apart, reliability wins: nothing here may show something wrong, hang, or lose someone's place.

### SPD-1: opening the client

- The first thing to see is there as soon as the device can draw, and the home screen follows without waiting for anything it does not show. What only other pages need is loaded later.
- The highlight can be moved as soon as the home screen stands, also while its rows are still loading. Rows that arrive later do not move what someone is looking at.
- The tabs are those from last time until the server has said which libraries there are. What is in a library waits for that answer, because the server also hands it out to people who may no longer see it. When libraries have come, gone or moved meanwhile, the highlight and the open tab stay on the same one.
- When the server takes longer than a second, the first rows of the home screen are those from last time as well, each until it has its answer. A row that has answered by then is left alone, and the highlight stays on its title whatever comes. None of their titles shows before the server has said that this person may still see it, and none at all when what they may see has changed since. What is on TV is never shown from last time, only its place is held open. A server that answers within half a second is not even asked about them.
- When the answers come, nothing jumps: the highlight stays on its title, others come beside it, and what has gone leaves without a word. A press in that moment is for what was there before it. OK opens the title that had the highlight, also when that has just gone. A mouse or a finger opens the card that was under it, and does nothing where another row has come.
- Someone else never sees the tabs and rows of the person before, and nothing of them is read before a PIN has been given. Whoever signs out or is removed leaves none on the device.

**Check:** close the client completely and open it, five times, and note the time to the home screen, to its first row and to its last picture. Do it again with every answer of the server delayed by 200 ms: the time grows by a few answers, not by one for each row. The tabs are there before the first answer. Do it once more with a delay of a second: after that second the rows are those from last time. Finish a film on another device, begin another there and open the client with that delay: the rows are those from last time, then the finished one goes and the other comes before the highlighted title. Press OK in the moment they change. Set an age limit for that person and open it again: nothing shows from last time. Take a library away from someone, add one and open the client as that person: its tab goes once the server has answered, nothing from it is ever seen, and the remote stays where it was. With the server switched off, the message to try again takes the place of the tabs. Come back to it from another app.

### SPD-2: moving around

- A press shows its effect in the next picture the screen draws. It never waits for the server, for a file, for a picture or for the player.
- A page opens at once with what is known about it already, such as the title and picture of the card that was pressed, and fills up. Going back shows the page as it was left.
- Until the server has told the rest, the name and the facts stand where they stay, and the picture behind them stays too. Nothing is said that a card may have wrong, such as the number of seasons or when a film ends. When it takes long, the fins of the icon light up one after the other where the buttons will be, as they do wherever a wait is long, and Back leads away. A press on OK does nothing before there is a button. An episode hands on the logo and the picture of its series. It does not know whether that has a tagline, so there the line for it keeps its room.
- A mark, such as watched or favourite, shows as soon as the server has taken it, without loading the page again first. A refusal leaves the button as it was and says so.
- What a page asks for goes out together, and each part stands as soon as it is known. The slowest answer, such as similar titles, holds nothing else up, and a part that arrives later does not move what stands already.
- What is loaded again behind the screen and says the same as before leaves the screen alone: nothing is drawn again for it.
- While a film plays and nothing lies over its picture, the client draws nothing. Each page it draws there is one more for the device to put over the film.
- After a video, only the rows that show it and those about what someone is watching are loaded again. A song that is over makes nothing load again.
- Holding an arrow runs through rows, lists and the guide evenly, also the first time and while pictures load. The picture of a card that has been seen is there at once the next time.
- A card keeps its shape from the first moment on: it is a plain surface until its picture is there. A newer picture of the same title takes the place of the older one without a gap, and the picture of one title never stands over the name of another.
- In a long list, the titles before and after those in sight are there before the remote gets to them. When they cannot be had, nothing is said about it until someone gets there.
- Whoever comes back to one of the last three libraries finds its titles there at once, from the top. What was watched, added or deleted meanwhile shows with the first answer of the server. A library in a random order is shuffled again, and one whose order or filters were changed meanwhile starts anew, as does one left more than a thousand titles down.

**Check:** hold right in a long row and down in a library with thousands of titles, and count the pictures the screen missed. Open a film, go back, and open it again. Do the same with every answer delayed by 200 ms: nothing takes longer to react, only to fill up. Holding down in the library, no card is empty, and none is a hole in the row on a slow line either. Go back to the home screen, mark a film as watched on a phone and return to the library: its titles are there with the tab, and the mark follows. Open films, series, seasons, people and collections from the home screen, from a library and from a row of another page, and a series from the menu of its episode, with and without a tagline and with a short story: the name is there at once and does not move. Mark a film and a series as watched and as a favourite there: the button changes with the first answer and never changes back. With an answer that takes 3 seconds, the fins light up after half a second. With the server switched off, the message to try again takes the place of the page, and the page comes by itself when the server is back. Open a series: its title, its Play button and the episodes of the season it is at are there after two answers, also when the similar titles take seconds.

### SPD-3: starting something

- Between OK and the first picture there is nothing that could have been done before, or at the same time as something else. The screen answers the press at once.
- The next episode, the next channel and a jump in a film count as starting something as well.
- A film that the server converts or repackages, and that goes on in the middle, begins there: the server makes nothing of its start and begins only once. Where nobody can tell for sure where that would be, as in a recording in a transport stream, the right place goes before the quick start.
- The next channel waits until the server has the tuner of the last one back, and for nothing the server does after that, such as deleting files. The place in a film is noted before the server ends its conversion, so the page behind it is right at once.
- What is prepared before someone asks for it costs the server next to nothing, holds no tuner and starts no conversion, and is thrown away when it no longer fits.
- Someone who has stayed on the page of a film or an episode for a moment, or to whom the next episode is offered, waits for no answer of the server any more. Changing the version or a track, marking the title as watched, watching some of it on another device or choosing another quality between the two counts all the same.

**Check:** note the time from OK to the first picture for a film, for one that is continued in the middle, for the next episode, for a channel and for the change to another. Continue a film in the middle that the server converts, on each kind of device: the log folder of the server has one new `FFmpeg` file, with the place in it. Subtitles, chapters and the time are right there. Jump back to before that place and on again, change the sound and the quality, and let it end. Do it again with every answer delayed by 200 ms: from a page that has been open for two seconds, a film starts later only by what the video itself is delayed. Then stay on the page of a film for a few seconds, choose another sound and press Play at once: it plays with that one. Watch some of it on a phone and stop, wait until the page shows the new place, and press Resume: it goes on there. The server shows no conversion and nothing playing while a page is only open. Change channels and look at the log of the server: it hears of the next one about half a second after the last one was left. Do it with a tuner that allows one stream, also passing over some channels: none is refused in the end.

### SPD-4: leaving a video

- The page behind a video is there at once and answers every key, whatever the player is busy with at that moment, and however many times in a row that happens.
- Everything the client has in memory for a video goes with it, also when the next one follows by itself: preview images, lists and pieces. While it plays there is a fixed limit to that, however long the video is and however large its picture.
- No picture is unpacked much larger than it is shown, whatever size the server sends it in.

**Check:** take a film in 4K with chapters and preview images, and a line that is slower than the film. Jump, leave a second later, and move about on its page. Do that five times in a row, leave it five times while it simply plays, and open another film straight after. Every key is answered within half a second. The log of a build for development says at each leaving what the client holds: the same each time, and no preview images afterwards.

## Live TV

### LTV-1: go to a channel by typing its number

Works while watching live TV, in the guide and in the channel list, on every device with number keys.

- A small box shows the number typed so far, with the name and logo of the channel it matches.
- It goes to the channel about 2 seconds after the last digit. It goes at once on OK, or when no longer number can match.
- Back cancels. An unknown number says so, and the channel stays, also when more digits follow at once. Whoever begins again a second later types another number.
- Numbers with a part after the point, such as 10.1, can be reached. Leading zeros do not matter. After "10." all channels below 10 are there to choose from, and the first one is where it goes by itself.
- Over a video it changes the channel. In the guide and the list it moves to that channel, also from the buttons above them.
- Without an answer from the server the box goes by the numbers it had. If it has none, it says that the server cannot be reached.
- Not every remote has digits. A button in the guide and over the video opens the same box with keys on the screen.
- In the search the number keys are letters instead, and it looks like that (FND-1).
- For fingers there is a sheet with large digits, see PHN-22.

**Check:** with channels 1, 10, 10.1 and 10.2, reach each of them from all three places. Type a number that does not exist, such as 777 where there is a 7 and a 70: the channel stays. Cancel halfway. Reach one of them with the arrows and OK alone.

### LTV-2: watch a recording while it is still being made

- It starts at the **beginning** of the recording, not at live.
- It can be opened from the recordings, from the programme in the guide, and from the channel that is showing it. A programme that is being recorded offers both "from the start" and "live".
- A programme that has a recording planned counts as being recorded as soon as it is on. The server never says when a recording begins, and lists it only some seconds later. Until then the client keeps asking for up to 10 seconds. After that it says that this is live, and plays it live.
- A film that was recorded before gets the new recording as another version of it. The server leaves that version out of its list of running recordings, and gives it no date. The client finds it by its timer, and it behaves like any other.
- The time line covers the whole programme and marks how much has been recorded, which keeps growing. Right after opening, the server is still handing over what it recorded before, for up to half a minute. The line has its full length from the start all the same.
- A player that refuses to go to the beginning is asked once more. If that does not work either, the client says so, because the video then plays from somewhere near live. The same goes for a place that someone left the recording at.
- "Go to live" gets there during that half minute too. It goes as far as it can at once, and on to live when the rest is there.
- Pausing, skipping and scrubbing work anywhere in the recorded part, in both directions. A video that was paused while it opened, or paused and then opened again in another quality, goes on from where someone skipped to, and the clock shows that place until it plays there.
- Scrubbing to the end of that part, or choosing "go to live", shows what is being broadcast now.
- A player needs some of the video ahead of it, so a jump ends a few seconds before the end of what there is. The clock and the mark show that place at once, and never one further on that they then fall back from. When more has come by then than was certain, the jump ends that much closer to live, and they move on with it. Someone who is closer to the end already stays there.
- In the first seconds of a channel there is no closer place yet. Then the picture stays where it is, and the clock says so.
- A player looks every few seconds for what is new, and refuses to go to what it does not know yet. It is asked again until it gets there, for up to 8 seconds. Someone who wants to go elsewhere meanwhile gets there and stays there, also right after opening. If it never works, the clock shows where the picture really is.
- If the recording ends meanwhile, the video plays on to its end. Skipping past the end then ends it, as in a film.
- When it has to be opened again after that, such as for another quality, it goes on at the same place in what the recording has become.
- A recording that somebody stops ends in the middle of a picture. A browser calls that a broken video, but within the last 3 seconds it counts as the end, also when the recording is watched later. A picture that is broken before that, or while more is still to come, is tried again as in every video.
- Under a finger the same line can be pulled from the beginning to live, and says in words how far behind that is. Someone who is behind when the programme ends stays where they are, and what was the way to live is gone (PHN-18).
- Leaving early does not mark it as watched. Playing on to its end does.

**Check:** start a recording, wait two minutes, then open it. It begins at 0:00. Scrub to the middle, back to the start, and to live, where the clock goes on from what the mark said. Pause for a minute and carry on. Pause, choose another quality, skip ahead three times and carry on: the clock counts every skip, and the picture goes on from there. Watch past the moment the recording ends. Leave another one early and see that it is still unwatched. Record the same film once more, and open that one from the start as well.

### LTV-3: pause and rewind a channel

- Pausing, skipping and scrubbing work back to the moment the channel was opened.
- "Go to live" is always offered when the picture is behind.
- When the picture is behind, the end of the time line says how far, like "-0:24", and so it does for the mark while scrubbing. At live it says when the programme ends. A running recording says "Live" there instead.
- The time line shows the programme that belongs to the picture, also after rewinding into the one before.
- Under a finger it says in words how far behind the picture is, like "10 min behind live". "Go to live" stands on the picture as a white button for 8 seconds, and after that whenever the controls are there. Pulled beyond live, the line stays at it.

**Check:** open a channel, wait two minutes, rewind to the start and see how far behind live that is, scrub forward, then go to live. Pause for a minute and carry on. Open another one, and after about ten seconds go to the start and then to live: the clock goes on from where it says it is.

### LTV-4: from channel to channel

- OK shows what is on and what comes next, with the buttons. It does not pause. A second OK on the time line does.
- Up and down open the list of channels with what is on each of them, starting at this one. At a desk they are for how loud it is (DSK-8), and the list has its button.
- The channel keys show the next channel at once, with its name and programme. Several presses in a row open only the last one.
- One button leads back to the channel before, and then forth again.
- The guide opens over the video, which plays on. It goes away when a channel is chosen in it, and so does everything else that is open over the video, wherever the channel was chosen.
- What was chosen last is what plays. An answer that comes late changes nothing, and neither does one that comes after someone has left.
- All of this works while a channel is still opening, and after one could not be opened.
- A channel may take more than a minute to open. Its name and programme are on the screen meanwhile.
- The server has the tuner back as soon as someone leaves a channel. Most servers have only a few. It can need several seconds for that, so a channel that is refused meanwhile is asked for again as soon as one is really over.
- A provider that allows one connection may take seconds to notice that the last one is over, and the server then has nothing to play. The client finds that out at once, whatever the player says, and tries three times the same way before it has the channel converted. From the second refusal on it says that nothing is coming from the channel yet and that it tries again. Once the last way is refused, it says so without another wait: nothing is coming right now, and it may be back later. That is no matter for a report, and no other way of playing it is offered. It only says so of a channel that the server would have passed on as it is sent: where it has to convert the picture, that may be what fails, and then the channel can't be opened.
- A channel that was still opening goes back as well, however long the server takes for it. After three minutes the client says that it does not work, but it never hangs up on that request, not even when someone leaves, changes the channel or the person, or signs out: only the answer says what to give back, and without it the channel stays open for hours. None of this keeps the next channel waiting.
- A channel goes back as well when the app ends without a word, because the system ended it or somebody pulled the plug. The server takes it back by itself within two minutes. When the app starts again sooner, it goes back then. The first page does not wait for that, and the first channel plays as soon as it always does.
- The server counts how often a channel is open, and knows nobody by name: given back once too often, the channel is gone for someone else who is watching or recording it. So the app gives back only what the server surely still counts for this device, and leaves the rest to the server. Three cases remain in which a channel stays open until the server is restarted: when the app ends while the server is still opening it or in the hundredth of a second after that, when the app ends twice within two minutes on the same channel while someone else has that as well, and when the app ends between two messages with which somebody goes to another channel or stops watching, which follow each other as closely. On a slow line both take as long as a message does. The last also holds for a line that breaks there. A channel also stays open when the device falls asleep, or loses its line for a minute, in the moment after the channel opened and before the player has asked for the picture. An app that goes out of sight, as when the TV is switched off, needs only one message, so that is none of these.
- The server converts a channel once, however many parts of the client ask for it. While it opens they ask one after another, so that nothing is converted for someone who has left meanwhile.
- A channel has its sound also after the broadcaster has changed it to another kind. The server looks at a channel once and keeps what it saw, so what it says of the sound can be wrong.
- After an hour of pause the tuner goes back as well. Carrying on opens the channel again.
- Leaving a channel that is being recorded leaves the recording alone, also when someone leaves the whole app. The server counts a viewer twice who closes the web socket before it has dealt with the last report, which takes it about two seconds, and then takes the stream away from the recording. So the report goes first, and the socket is closed when it has been answered, or after 3 seconds. Closing the app waits for the same, so it can take that long.

**Check:** with two tuners, go up five channels quickly, then back to the first. Give a channel AAC that had E-AC-3 when the server first opened it, and hear it. Leave a channel before its picture is there, once also one that another device is watching and leaves afterwards, and see on the server that no tuner is taken. Leave one that is being recorded a second after choosing it: a minute later the recording is still growing, and nothing is being converted. Do the same with a channel that the server examines for more than three minutes, once after it says that it does not work, and once by going to another person at once. Choose a channel that does not work, and go on from there with the channel keys. Go through five channels of a provider that allows one connection: each plays within 15 seconds. While a channel plays, see on the server that one `ffmpeg` runs for it. Leave the app on a channel that is being recorded, and see on the server that the recording keeps growing. End the app hard (`kill -9`) a second after choosing a channel, once a minute later, once right after choosing the next one, once in the moment of leaving it, and once as it goes out of sight, each time alone and with another device on the same channel: the other one plays on, and two minutes after everybody has left at the latest, the log of the server says for each channel that its `consumer count` is 0. Do it again, start the app at once and choose the same channel: the same holds. Do it with a channel that is being recorded, a second after choosing it and once while it plays: two minutes later the recording is still growing.

### LTV-5: the guide

- Going up and down stays at the same time, also past programmes of any length.
- OK on something that is on watches it. On something that comes later it opens its page.
- A finger opens a sheet for either of them first (PHN-21): a box is small under one, and watching the wrong channel costs a tuner.
- What is being recorded asks whether to start at the beginning or live.
- The play key goes to the highlighted channel, also over a channel that is on, and from the list of channels too. On the channel that is on already it pauses, and carries on.
- It stays quick with hundreds of channels: only what is on the screen, and a little around it, is asked for.
- On a TV it shows two and a half hours. At a desk it shows as much time as fits, in half hours that are wide enough for a name of about 18 letters, so a larger window or a lower zoom level shows more.
- Channels without a guide can be watched like all others.
- A programme of a minute or less has a box as well, however narrow. The arrows stop at it, and what it is stands above the guide.
- Someone who comes back from a channel finds the highlight on it.
- Everything goes by the clock of the server, see ENV-4.

**Check:** with 200 channels, hold down for five seconds, and right until tomorrow. Go down from a short programme past a long one, and see that the time stays. Do it again on the days when the clocks change. On a computer, make the window wide and narrow, and go through the zoom levels: names can be read at each of them.

### LTV-6: recording

- One press on the page of a programme, in its menu, in the guide's menu or over the video records it. A second press takes that back.
- The series can be recorded too. Its rule says which episodes, on which channels, how many to keep, and how much to add before and after.
- Stopping something that is being recorded asks first, and says that what is there is kept.
- Everything on the screen follows at once, also when it was changed in another app.
- Someone who may not record sees what is recorded, but no buttons for it, and nothing says how to record. For them the parts Recordings, Schedule and Series are there only while something is in them, or where they have chosen to begin. The server says who may record (`Policy`). A part that empties stays until live TV is opened again, and one that fills comes at the end of the others.

**Check:** record one programme and one series, and see both in the schedule. Take one back in the web app, and see it go from the guide on the TV. Do it all as someone without the right to record: with nothing recorded there are only the guide, the programmes and the channels, and once something is recorded there are the recordings too. Go to Home, delete that recording in the web app, and open live TV again, on a TV and on a phone: the recordings are gone.

### LTV-7: see why a channel stops

- The playback information of a channel or a running recording shows what it shows of every video, see PLY-15, and between the two how far the picture is behind live.
- "Behind live" goes from the picture to the newest there is on the server. For a healthy channel it stays the same. It shrinks when the channel reaches the server too slowly. When only the way from the server to the device is too slow, the buffer shrinks alone.
- The newest there is on the server is the end of the last piece in its list, plus the time since that piece came. A piece came when it was due, as long after the one before as it is itself, unless the list shows otherwise. The list is read every 2 seconds.
- The server never shortens that list. Reading all of it every 2 seconds takes more than 1 Mbps after three hours, from the very line that is looked at. So the client reads only what is new, with a `Range` from its last entry on, out of the file behind the list. For the piece `hls/<id>/<id>7.ts` that is `hls/<id>/<id>.m3u8`. It reads all of the list only where that does not work, or where the answer does not begin with that entry.
- A channel lags when its list has grown by a whole piece less than the clock went on, over about the last 30 seconds. Then only what is in the list counts, so "Behind live" goes down to nothing together with the buffer. Some channels bring several pieces at once and then none for a while. They lag only when they lack more than that, or more than 10 seconds.
- The server only guesses the bitrate of a channel. The client learns the size of each new piece by asking for its first byte, and shows the real bitrate of the last half minute instead.

**Check:** open the information on a channel, pause for 15 seconds, and carry on for a minute: "Behind live" stays the same to within a second. Slow the channel down to a quarter on its way to the server: "Behind live" and the buffer both shrink, down to nothing when the picture stops. Put that right, and slow down the device instead: only the buffer shrinks, until the picture stops. Jump back, and see a gap instead of a leap.

### How to rewind where the player cannot

Some players cannot move around in a stream that is still growing. The platform reports whether its player can. If not, the client opens the stream again at the wanted point. The viewer sees the same time line and the same buttons either way.

## Playing videos

### PLY-1: moving through a video

- Left and right move a mark along the time line first, with its picture and time. The video goes there when the hand rests for a moment, or at once on OK. That moment is shorter for a file that is played as it is, because one that is converted starts anew with every jump. Back puts the mark back where the video is.
- Holding the key runs along the line, faster and faster. It begins with half a minute of the video in a second, and at full speed the whole video would be over in five. That goes by time and not by how often a remote repeats its keys, so it is the same on every TV and every keyboard. A short video never rushes by.
- The mark moves evenly then, with its picture and its time, and one to three arrows beside the time say how fast it goes. The video stays where it is, and the server is asked for one jump, at the end.
- Letting go puts the mark at what was to be seen a quarter of a second before, because every hand is late by that much. Where a chapter or an intro begins or ends just there, it stands exactly at that. A key that was held only a little too long was one press.
- After that, presses are for coming closer. The first is as long as that speed asks for, 60, 30 or 10 seconds, and each turn makes them shorter, down to 2. A smaller, darker picture on each side of the one above the mark shows where the next press leads, or only its time where the server has no other picture for that. The video goes there a little later than after a press by itself, and then a press is as long as the person has chosen again.
- While a key is held, the other arrow ends that and is the first turn. OK goes there at once, and Back leaves everything as it was. The key does nothing more after those two until it is pressed again. When a TV never says that a key was let go, the mark stands half a second later, where it was last heard of. After one press the video goes there two seconds later then.
- A remote with a touch surface moves the mark by that as well (APT-2).
- The mark stops a little before the end, because the end itself starts the next video.
- Pause and play count at any time, also while the video is still on its way to another place. Players that refuse them then are told once they have got there.
- A jump back never ends later than the place it was made for by more than two seconds, so pressing it again and again always gets further back. Some videos can only start every ten seconds, and there it goes a little further back. The same goes for a video that is resumed: a few seconds are seen again, and none are missed.
- A jump ahead misses nothing either. The player of a Samsung TV begins with the next picture it can start with, up to ten seconds after the place. When that is more than two seconds too late, it is sent to the same place once more and goes to the picture before. On a line so slow that the jump took more than a second, it stays where it is.
- Every press ahead gets ahead, and several in a row add up: each goes on from the place that the last one was to go to, not from the picture a little before it. Where the picture before the place is one from before the press, as with a short press in a video that can only start every ten seconds, the video goes on from the later one. The first time in such a video, the picture from before the press may be there for a moment.
- Someone who went to a chapter is in it from then on, also while the last seconds before it are still to be seen.
- The channel keys go to the next chapter and back to the start of this one, then to the one before. The mark shows the name of the chapter, and quick presses together are one jump.
- The length of one press is the setting the person has in every app (`skipBackLength` and `skipForwardLength`).
- Someone who wants to can have a video start 5, 10 or 30 seconds before the place it was left at, whenever they open it again later ("Go back when you reopen a video"). The page still shows the exact place. This is not for music, for a chosen chapter, or for a group. A pause is another matter (PLY-17).
- The picture comes from the preview images of the server, or from the chapter when it has none. The next ones are fetched ahead, and until they are here the last one stays, rather than an empty box. Those around the present place are fetched as the controls come, unless the video has only just begun or its line hardly carries it, so the first press shows its picture at once. After a jump they wait until enough of the video is there. While a key is held the pictures are less sharp, and never stand still.
- The keys for play, pause, stop, next and previous work whatever is in front of the video, such as a menu. Holding one down counts once.
- Someone who comes back to the app sees that the video is paused, and where. A film that was still loading waits for Play too.
- However long the player takes over something, every key works meanwhile and the light in the fins goes on. Back leaves the video at once. The next one waits until the player has let go of the last one, which nearly always takes less than a second, and for 40 seconds at the most. It says that it loads, and can be left as well.
- A jump takes as long as the player needs for it, also in a video whose quality has changed on the way.

**Check:** in a film of two hours, go to the middle by holding the key, and then two presses back. Move the mark and press back. Hold the key until the end, and see that nothing else starts. Press channel up three times quickly in a film with chapters. Open a menu and press pause. Leave the app and come back. Do the same while the server is still finding the film. Check that it waits for Play. In a film whose sound is converted, press back five times, waiting for the picture each time, and see that each press gets further back. On a line hardly faster than the video, jump far ahead in a transport stream, and pause, open a menu and leave while the picture is not there yet: nothing stands still. Open another video straight away. On a Samsung TV, go ahead by 100 seconds five times in a film: each time the place is reached or a few seconds before it are seen, and the picture is there as soon as before. Set a press to 5 seconds and press ahead ten times, waiting for the picture each time, and ten times quickly: every press gets ahead. Go from chapter to chapter with the channel key, waiting each time: none comes twice. In a film with preview images, press OK, wait a second and press ahead: the picture is there with the mark. Hold the key to the end: the picture changes all the time, and is sharp once the key is let go. In a film that has just changed its quality on a slow line, jump ahead three times and back three times, press Back in the middle of the last one, and open another film: every key is answered within half a second.

### PLY-2: passing over intros, recaps, credits, previews and commercials

- Each kind has a choice of its own: ask, skip or nothing. Asking shows a button for 8 seconds, and with the controls for as long as that part is on. Back takes it away for this part only.
- A part that is skipped by itself is shown to someone who goes back into it. What counts is the place they asked for, because the video may begin a little before that (PLY-1). In the same way a part that somebody has passed over is not offered again while its last seconds are still to be seen.
- Credits up to the end of a video end it at once, so that it counts as watched and the next one starts. That goes for a jump that is still under way as well, and for a player that is just being opened again. Black and logos of up to 10 seconds after the credits are not worth waiting for. What is longer is shown, because it can be a scene, and so is a shorter part that is known to be something else, such as a preview.
- What ended that way is over everywhere: watched in whichever version of it was on, with no place to resume from, and gone from "Continue watching". Its page shows so before the server has heard of it. A server that did not hear is told twice more.
- Two parts of the same kind that overlap count as one, because servers can have two detectors that disagree about a second.
- What the server did not find is looked for in the names of the chapters. In an episode the words may be part of a longer name, as in "Opening Theme", "Part 1 - Opening" or "Ending Song". "OP" and "ED" count only as words of their own in capitals. A name from the story such as "The Opening Night" or a mark such as "Intro End" begins no such part. In a film only whole names such as "End credits" that mean nothing else count. The limit is 3 minutes, except for credits at the very end. Such a part is only offered, never skipped by itself.
- Nothing is skipped by itself while people watch together.

**Check:** set intros to skip and credits to ask. Play an episode, go back into its intro, and watch it through. Where the server found no intro, play an episode with chapters called "Part 1 - Opening", "Intro End" and "The Opening Night". Only the first shows "Skip intro", and the intro plays through. Try the same names in a film. No button appears. Set intros to ask. Choose an episode that the server has as a link and resume halfway through an intro the server knows. The button is there. Play a film with long credits, rewind a little before them and skip them, once as soon as the button is back and once after the jump: its page says that it was watched and offers nothing to resume, and "Continue watching" does not have it. Do that with the shorter of two versions on a server before version 12 too, and with a film that a Chromecast plays.

### PLY-3: the next episode

- It is offered when the credits start. Without credits it is offered 30 to 40 seconds before the end of an episode of at least 10 minutes. Saying no holds until the end of that episode.
- Whoever did not get an offer sees which episode is next for 8 seconds before it starts. The parts of one film, and songs, go on without that. The keys for play and next start it at once, pause makes it wait.
- With "play the next episode by itself" off, it waits until someone asks for it.
- After two and a half hours without a key press, on the remote or on a phone, the client asks whether anyone is still watching, instead of starting another episode. How long that takes can be chosen, also never.
- When the video closes, the page behind it is ready for what comes next. The page of the episode has a button for the next one beside "Play", with the highlight on it, and the play key starts that one too. The list of a season, a row of episodes and the rows of the home screen stand on it. After several in a row it is the one after the last. An episode that was left halfway is the next one itself.
- An episode counts as watched here with less than a tenth of it left, as on the server.
- The page of an episode that was watched before has the same button, but the highlight starts on "Play". Marking something as watched by hand, watching it on another device, and music that ends behind the page move no highlight. A video that waited here and was finished on another device is another matter (PLY-18).
- "Queue" under "More" lists what is lined up whenever that is more than one video: episodes, a playlist, or either of them shuffled. It is the same list as for music (MUS-1). The one that is on is marked and has the highlight, and OK goes to another. OK on the one that is on only closes the list. Holding OK moves it, takes it out, plays it next, or clears the rest. What would open a page is left out, because that would cover the video.

**Check:** play the last minute of an episode with credits, of one without, and of one with playing on turned off. Set asking to the shortest time and touch nothing for that long. Open an episode from its season, watch three in a row, leave the fourth halfway, and press OK without looking. Go back to the season. Mark the one with the highlight as watched, and see that it stays there. Shuffle a playlist of films, open the queue, move the last one up to second place, take one out, and go to another.

### PLY-4: what was chosen goes for the next episode

- The next episode gets the same version, audio and subtitles, found by language and title. Their numbers mean nothing in another file.
- What someone chooses by hand in an episode, or on its page, also goes for the whole series on another day. It is kept for each person, as language, title and format, and wins over what the server would choose. What merely happened to be on is not kept, so an episode without the wished language changes nothing for the ones after it.
- What someone chooses by hand also goes for all that follows until they ask for something else to play: the other films of a playlist, a series they chose nothing for yet, and episodes while nothing is noted (PPL-8). A series they chose something for before keeps that.
- When an episode does not have the wished language and plays in another one, the next that has it goes back to it. That is only for what merely happened to be on. What was chosen by hand stays.
- Turning subtitles off is a choice as well. The server hears it as subtitle number -1. Leaving the number out makes it turn them on again.
- Both follow the settings of the person on the server ("remember audio" and "remember subtitles").
- When a file with subtitles is added or removed, the server renumbers all other tracks of that video. What is on stays on.
- Beside the wished language, which the server keeps for every app, someone can name up to three more for sound and three for subtitles. They are for videos that do not have the first, in that order, and they follow the person (PPL-5). They are offered once there is a first one, and not for "original language".
- Sound in one of them goes before the track the file starts with, even where the person prefers that one. A commentary is only taken when nothing else is left.
- Subtitles go by the same rule of the person as before ("always", "when the audio is in another language", "only forced", "as the file says"), with the whole list in place of one language. With "in another language" the sound that is really heard counts, and nobody gets subtitles in a language they want less than that one.
- What someone picks, what they chose for the series, and what the server remembers of a video that was played before all come first. A channel keeps what the server opens it with.

**Check:** play a series in the second language with subtitles in the third, and let it go on to an episode that has its tracks in another order. Turn the subtitles off and let it go on again. Close the client, open a later episode the next day from "Next up", and see that it starts in the same languages. Do the same with someone else, who chose nothing. Put a film that has only English subtitles before one that has the wished ones in a playlist, turn the subtitles off in the first, and go on: they stay off. Wish for German, then English, then French, and play a film in Japanese and English with subtitles in French. The page says before playing what it will be.

### PLY-5: subtitles

- The client draws text itself, so that size, colour, background, edge and height can be chosen, and the video need not be converted.
- It also draws the pictures of Blu-ray discs (PGS) itself, so that the film is not converted for them and HDR stays. They are where the film puts them, in the colours of the disc and as large as the film is shown, and they fade when the disc has them fade. Pictures from DVDs and from broadcasts are drawn in by the server.
- When controls, a menu or the edge of a zoomed film would cover such a picture, it moves out of the way. A line that is too long for the room beside a menu gets smaller.
- On Android and on a computer the subtitles come out of the film as it plays, so they are there at once in a film of any size. On Android the server is not asked for words and pictures, except in a film with so many subtitles that the client cannot keep all that comes next, and for styled ones only so that all of them can take over (PLY-13). On a computer the picture stands still for a moment as they are turned on, so there the server is asked as well: when it has them within a second they are its own and nothing stands still, and otherwise they come out of the film until it has them. That goes for the words and the styled ones of a film that plays as it is, and on Android for the pictures too. What a player cannot hand out comes from the server, and so do the subtitles of a converted video, those in a file of their own and those of a DVD. A track is only read when somebody has subtitles on, and two languages can be on at once.
- Where they come from the server, the film starts at once, and the subtitles follow when the server has got them out of the file, which takes minutes for a large one. It is asked for them when somebody turns them on, or when their settings do so at the start, and not before. Two seconds after that, if the server does not have them yet, one small line with the controls says so. It names no time, which would read as what is left. It stands right above them, or among them where they are below the picture, and comes and goes with them: subtitles on their way never bring anything onto the picture. Only whoever has just chosen them in the menu keeps the controls until the line was there for as long as those usually stay. Nothing moves for it. It gives way to the pictures and times along the timeline, and to what is offered where there is no room for both. Someone who has the app read aloud hears it once, also without the controls. As long as they are not there, or when they cannot be had, the menu of subtitles offers to have the server draw them in, for this video. It does not for someone whose videos the server may not convert.
- Our own plugin (SRV-6) has them ready beforehand, and so has Jellyfin's plugin "Subtitle Extract". An administrator who waits for subtitles is told so by one quiet sentence at the foot of the menu of subtitles, if their server has neither. It names ours, which can be had since version 0.4.0. The sentence goes when the subtitles come, also from a menu that is open, and no row moves then. The server is asked for that once each time that an administrator waits, after the two seconds. Nobody else hears of it, nothing is said when the answer is missing or is no list of plugins, and the client installs nothing. The README says how to set it up.
- A file with pictures is read a piece at a time, near the place that is watched. One that is damaged costs the pictures that are broken, never the video.
- Subtitles that bring a look of their own, such as ASS, are shown as the file has them (PLY-13). For those who want all subtitles in their own look they are readable text, and signs that belong at the top stay at the top.
- Italics, bold letters and, in SRT, the colours of the file are kept, because they tell who speaks and from where. A colour too dark to read is made lighter. Whoever chooses a colour gets that one for everything.
- A line that would stay for less than a second after the next one has come goes when that one comes. People who talk at the same time are shown together.
- A second language can be shown together with the first, smaller and above it.
- The timing can be shifted while watching. The shift belongs to this track of this file, and is there again the next time. Pictures can be shifted as well, as long as the client draws them. A second language goes with text only.
- While a menu is open the subtitles move beside it.
- Whoever may manage subtitles on the server can search for them from the video and from the menu of a title. They turn on in the video as soon as the server has them. The results say what decides: made for this very file, which come first, translated by a machine or by AI, forced, for the hard of hearing.

**Check:** play a video with subtitles as SRT, ASS and PGS, and turn on each. Shift the timing, stop, and resume. Show two languages at once. Find new subtitles while watching. Play an SRT file with italics and two colours, then choose yellow. With PGS in a film in HDR the TV keeps showing HDR, and the server does not convert. Jump half an hour ahead, open the controls and a menu, zoom in, and switch from one PGS track to another. Play a film of 30 GB or more that nobody has played with subtitles yet. On Android, and with words on a computer, a line that is due comes within a second, on a computer within three. On Android the server shows no ffmpeg for words and pictures, and nothing stutters as the subtitles are turned on, changed and off again. On a computer nothing stands still the second time. Elsewhere the line comes after two seconds, goes with the controls and is there again with them, and is gone when the subtitles are there. Turn them on in the menu and touch nothing: the line is to be seen for four seconds. Without a choice nothing comes onto the picture. Play another one and let the server draw them in. On a Samsung TV, an iPhone or an LG TV, play one that is new to the server with subtitles off, and open the menu of subtitles: the server shows no ffmpeg that reads the file before they are turned on. While an administrator waits for them, the menu names the plugin. It does not for somebody else, nor once the server has the plugin.

### PLY-6: before and after the film

- What the server wants shown first, such as trailers, comes before a film or episode that starts from the beginning. It does not come when someone resumes, and "previous" does not bring it back. One that cannot be played is passed over.
- A film in several files plays them one after another. Its first file knows how many there are.

**Check:** with an intro set up on the server, play a film from the start, skip the intro, and press "previous". Resume it. Play a film in two files through the end of the first.

### PLY-7: a connection that is not good enough

- When the picture stands still for 15 seconds, the video goes on at a lower quality from the same place, and the client says so. It also does when a line that is a little too slow stops the picture for the third time within five minutes, and then after 3 seconds. Such a line brings something in with every second, and it is still not enough. A gap in a fast one does not count, and neither does the wait after a jump. Where there is no lower one, it is opened again as it is, in case the player hangs. That comes first, and without a word, for a video that goes on in the middle and whose picture never moved there, unless the line is what is too slow. While video still comes in, but less than it needs, that takes twice as long, because it would throw away what has come.
- "Quality" is kept apart for at home, away, and on mobile data. On each of them it can be the best there is, as fast as the connection allows, or up to a number (PHN-5). Where it follows the connection it changes before the picture stops, and nobody is told. The rules above are for all others, and for what no lower quality can help.
- A player that never comes back from a seek is opened again at the place that was asked for last, or, where the picture can only start every few seconds, at the start before it: after 10 seconds, or after 30 in a video that the server converts, because the server may have to start anew at that place. The new one begins there as in SPD-3, and the server makes nothing of the start of the film for it. What the last player takes to close does not count. When it hangs there again, the client goes one step further: an original file is repackaged by the server, which leaves its picture as it is, or converts one that it cannot copy, such as MPEG-2.
- A file without an index of its pictures (transport streams, MPEG and FLV) is repackaged by the server from the start when it goes on somewhere in the middle, and when someone jumps within the first 10 seconds. An FLV file is with the first jump whenever that comes, because players read those from the beginning up to there. The client says nothing about it, because nothing went wrong. It does so only where the server leaves the picture as it is and this person may have videos repackaged and converted, and never to a file that someone chose to see as it is. Where the server's version does not come, does not begin or stands still on a line that is good enough, the file itself plays after all, and has 30 seconds to find its way. When that fails as well, the server converts it.
- Some players do not find their way in some files. A jump in an original file goes to a repackaged one instead when the player refuses it, when it takes more than 5 seconds in a file without an index that the server may help with, or more than 10 when someone chose the original, or when it is more than 15 seconds from where it should be, twice in a row. The same goes for a picture that stands still after a jump, unless the line is what is too slow: then something came in, but less than the video needs. The client says that it is another stream once the server has handed it out. When the server is at another of its addresses by then, the file is not to blame. It is opened there as it would be from any other place.
- A player that goes back to the start by itself, as some do when the network was gone for a moment, is opened again at the last good place. The server never hears of the start, because that would wipe out where someone was.
- When the server or the network goes away, a video or a song says so and waits. As soon as the server answers again it goes on by itself from the same place, in the quality it had before. When that took a minute or more, a video goes back a little (PLY-17). When someone pressed pause meanwhile, it stays paused. Trying again by hand plays. After ten minutes it waits for a key press instead, because nobody expects a picture or a sound any more.

**Check:** play a large film and slow the connection down to a tenth of what it needs. Do the same with eight tenths: after two short stops, the third one lowers the quality. On a fast line, take the connection away for eight seconds three times: the quality stays. In a film with ten seconds between the places where its picture can start, go back on a line that is just fast enough. Do the same with nine tenths and an account for which the server converts nothing: the picture stops now and then, and from the second time on it comes back without the film being opened again. Seek ten times in a row. On a slow line, press back while a seek hangs, and once more while the video is opened again: it goes to where the last press led. Press pause straight after a seek and see that the picture stands still. In a film that the server repackages after a jump, jump again and see that it stays at that place with the full picture. In a recording in MPEG-2, hold the connection up for 10 seconds during a jump, and see that the original file plays on. On a line that is just fast enough, go on in the middle of a recording in a transport stream, and jump in an FLV file: the picture is there within a few seconds, and the playback information says that the server repackages it. Take the network away for a minute during a film, and during a song, and touch nothing.

### PLY-8: what this device can play

- The client asks the device itself which video, sizes, frame rates, sound and HDR it plays. There is no list per model. Where a device does not answer, the client goes by what every device of its kind plays, and asks the server for the rest.
- That can change while the client runs, when a receiver is switched on or a window moves to another screen. The next video goes by what is true then, and the one that plays is left alone.
- Sound that a receiver decodes is known apart from sound the device decodes, with the channels each of them takes.
- What is known to be true of all devices of a platform, and cannot be asked for, stands in one place in that platform's code, with the reason.
- A video in HDR plays untouched where the screen shows it as HDR, and is converted to ordinary colours where not: by the player where that looks right, which spares the server, and otherwise by the server. The playback information says when the player did. Dolby Vision plays as HDR10 or HLG where the file has one of them inside. Dolby Vision without either is converted.
- Dolby Vision with a second layer (7), as copies of discs have it, plays untouched as the HDR10 of its first layer where nothing decodes both. So does a file that only says that it has two layers, because somebody has made the picture anew. Samsung TVs, LG TVs, computers and everything with Android do this. Where a device with Android has a decoder for one layer and its screen shows Dolby Vision, it shows the first layer in Dolby Vision (ATV-6). Where the server has to pack such a file anew because the device has no decoder for it, the playback information says so.
- A device may say it plays a video and then show its HDR in pale colours. Where the device can say what it is showing, the client checks once a second of video was seen, and once more after another second, because a screen can take a moment to change. Then it has the video converted from the same place. After two such titles it no longer tries that kind of file, until the software of the device or the app changes.
- A server that cannot convert such a video, or not fast enough, is not asked again for it: pale colours are better than a picture that stands still.
- A video that stands on its side, as those made with a phone may, plays as it is where the device takes the size that way round too. Without a word about it, one of 1080 by 1920 is too high for a decoder that goes up to 1920 by 1080.
- A video whose length the server does not know, such as one that was cut off or that a browser recorded, plays to its end as well, also after another sound or quality was chosen in the middle.
- Only what does not fit is converted: the sound alone, or the packaging alone, where that is enough.
- Files of older kinds play as they are too where the device decodes them: DVD copies, Windows Media, Flash and DivX. What the device is known to refuse goes to the server at once, instead of failing first.
- Sound with more than two channels is converted to Dolby Digital where the device plays that, because soundbars and receivers often get only stereo from AAC. Music and stereo become AAC. Whoever chose a kind of sound in the settings gets that.
- The largest picture and the number of audio channels in the settings hold for what the server converts anyway. Each has a switch, off at first, that makes them hold for files this device would play by itself. The picture fits onto a screen of that size, and one that stands on its side onto a screen on its side: with 720p, a film in 4K comes with 1280 points across, and what a phone filmed upright with 720.
- The audio track someone picks is the one they hear, also in a file with tracks that the device cannot play.
- A video that plays badly without an error, such as without sound or in wrong colours, or that does not play at all, can be played another way: "How it is played" under "More", and a button where a failure is explained, offer the original file, repackaged by the server, or converted. That goes for this video only. The original file is then played even when the device should not know it. When a video does not play in the chosen way, or the connection is too slow for the original file, it goes on as always. A channel can only be converted, and nobody sees what they may not do.
- A file the player itself refused, and that then played for 20 seconds with help from the server, begins that way the next time. A bad connection, or a player that does not answer, is never remembered like that. It is forgotten when the software of the device or the app changes, and when someone chooses the original file and that plays after all.
- Settings shows what the device said, or that it was not asked. The playback information shows what the video is and what is on the screen. Kinds of HDR have the names that people know from their TV, such as "Dolby Vision (HDR10)" for a file that has both. On a computer and on Android TV it also says how many pictures came too late. On Android TV it names the decoder too, and how many pictures the screen shows a second.

**Check:** open "What this TV can play" and compare it with the maker's specifications. Play one video each of HDR10, HDR10+, HLG and Dolby Vision 5, 7 and 8, in HEVC and AV1, and HDR10 in VP9, and compare "On screen" with the file. For Dolby Vision 7 "Playing" says "The original file" and "On screen" HDR10, or Dolby Vision as in ATV-6. It always says HDR10 in a film whose second layer was taken out while the file still speaks of it (`ffmpeg -i film.mkv -map 0 -c copy -strict unofficial -bsf:v 'filter_units=remove_types=62|63' other.mkv`). Play a film with DTS or TrueHD and see that only the sound is converted. In a film with TrueHD, Dolby and a commentary, pick each of them and listen. Set the audio channels to stereo, and see that a film with Dolby 5.1 still plays as the original file, and no longer after switching it on for all sound. Set the largest picture to 720p, have a film in 4K and an upright video converted, and read their sizes in the playback information. During a film, have it repackaged, converted, and played as the original file again, and see each time that it goes on from the same place and that the playback information says so. Play a file that the device refuses twice, 20 seconds each, and see that it starts without the detour the second time. Make a film that does not say how long it is (`ffmpeg -i film.mkv -map 0 -c copy -f matroska -live 1 - | cat > other.mkv`), have the server convert it, and choose another sound after five minutes: it goes on from there, and plays to its end.

### PLY-9: not blinding anyone in HDR

- While the screen shows HDR, everything the client draws is darker: subtitles, controls, menus and messages. White there would be as bright as the brightest light in the film.
- What counts is what the screen shows, not what the file is. A film the server converts to ordinary colours keeps ordinary white.
- The colours get darker, not see-through. Letters that overlap, as in Arabic, would show through each other.
- How bright is one choice, beside the look of the subtitles. It starts at 60 % and only shows on devices with HDR. A computer never does this (DSK-9).

**Check:** in a dark room, play a film in HDR10 with white subtitles, and open the menu. Compare with an ordinary film. Change the brightness while the film plays.

### PLY-10: the shape of the picture

- The picture has the shape it was made for. The pixels of DVDs, of channels in standard definition and of some in HD are not square: 720 × 576 can mean 16:9 as well as 4:3.
- Players and files count pixels. Where the server names another shape, and the two differ by more than 5 %, the server is right. Below that it is only rounding.
- A stream the server has converted may have square pixels already, or not. Comparing with the size that the player reports gets both right.
- This holds for files, channels and running recordings, in each of the picture sizes, and for the frame that is left free for the picture.

**Check:** play a DVD in 16:9 and one in 4:3, a channel in standard definition, and a broadcast with 1440 × 1080 pixels. A circle has to be round in each, also at a lower quality. A film in 2.40:1 has bars above and below, and no thin line at its edges.

### PLY-11: what is this about, and who is that

- "About this title" in the menu of a video opens beside it, with the description and everyone who is in it: pictures, names and roles, guest stars of an episode included. The video goes on.
- A long description scrolls first. After it, each press goes to the next person.
- Selecting someone opens their page. The video waits meanwhile, and goes on when they come back. In a group it does not wait.
- Nothing opens by itself, also not after a long pause.

**Check:** open it in an episode with guest stars and a long description. Read to the end, select someone, and go back. Do the same while the video is paused, and see that it stays paused.

### PLY-12: sleep timer

- "More" over a video and in the screen for music can stop what plays after 30, 60 or 90 minutes, or at the end of this episode, film or song. It says when that will be.
- In the last minute it asks, with "10 more minutes" under the remote. Putting the question away changes nothing about the end. Whoever listens to music on another page is only told.
- Stopping by itself is the same as pressing stop: the place is kept, and a channel gives its tuner back.
- The time runs on when someone starts something else, and a pause does not stop it. "At the end of this episode" ends with the episode: the next one is not announced, but whoever chooses it by hand still gets it, and then it stops after that one. Trailers and the parts of one film count as one.
- When the TV was off as the time came, or nothing played, it is forgotten. What someone starts then is not stopped.

**Check:** set 30 minutes during an episode, wait for the question, take ten more minutes, and let it run out. Resume the episode at the same place. Choose the end of the episode and watch it through. Do both with music, and with a channel.

### PLY-13: styled subtitles

- Subtitles in ASS and SSA, as anime has them, look as their makers meant them: their fonts, colours, edges and glows, signs in their place in the picture, also at an angle and from top to bottom, shapes, movement, fading, and songs that change colour as they are sung. The client draws them itself, so that the video need not be converted and HDR stays. libass, which most other players use, is the measure: where the two differ, this client is wrong.
- One choice stands with the look of subtitles, in the settings and during a video: "As the file has them", which it starts with, or "In my own look". It belongs to the person and works at once. Size, colour, background, edge and height, and how large everything is (ENV-6), are for the second one. The timing and the brightness in HDR are for both.
- The fonts come from the video or from the file itself, and are found by the names within them, not by the names of their files. Those that the lines ask for are fetched first and no others are kept, 32 MB at most for a video. Where a client cannot give fonts back while it runs, it takes 96 MB at most of all videos together, each font once. Those that come after that are left out until the app is started again, and the log says which. Subtitles wait up to 8 seconds for them, the video never does. A font that cannot be read is passed over, and letters that no font has come in the typeface of everything else (ENV-7), bold and leaning where the file wants them so.
- Colours are those that other players show. Files made for older video, or that do not say what they are made for, have theirs fitted to a video in HD, so that what covers a wall in the picture has the colour of the wall.
- The canvas of the file lies exactly over the video, also when that is zoomed or has black bars. When controls, a menu or the edge of a zoomed video are in the way, lines without a place of their own move, and get smaller where there is no room. Signs stay. What runs out of the video is meant to.
- A second language is plain text, at the top, as the bottom belongs to the file.
- The video never waits for subtitles. Lines that stand still, or only move or fade, are drawn once. When too much has to be drawn at once for the device, glows go first, then shadows and the edges of shapes, then shapes. Words stay, and so does what has been drawn already.
- What the client does not know in a file it leaves out, and never shows it as text. A damaged file costs what is damaged. When the file cannot be had at all, its words are shown as plain text, without a notice.
- On Android and on a computer they come out of the film at first (PLY-5), in their whole look. Once the server has all of them those take their place, and nobody sees the change. When it has none, or too many, those out of the film stay.
- A file of more than 24 MB is not read, because a TV has no room for it beside the video. The words alone, as the server hands them out, take about as much. So the client says that the subtitles could not be loaded, and offers to have the server draw them in (PLY-5). Servers send such a file and the fonts whole, whatever part is asked for, so the client looks at the size before it fetches them.

**Check:** play an episode of an anime with signs and a song, and compare it with VLC or mpv on a computer, at the same moments: dialogue, a sign that moves with the picture, and the song. Open the controls and a menu, zoom in, and jump back and forth. Change to "In my own look" and back while it plays. Show a second language. Shift the timing. Do it with a film in HDR as well: the TV keeps showing HDR, and the server does not convert. Take subtitles that lie beside the video, and an old file in SSA. Stay on a busy scene: the video does not stutter.

### PLY-14: when the device takes the sound away

- Where other apps play as well, a call, another app or pulling out the headphones pauses the video or the music at once. The screen, the server and the remotes on phones say so, and nothing is opened again because it stands still.
- When the device gives the sound back, as Android does after a call, it goes on by itself from the same place. When the device says nothing of the kind, as after the headphones were pulled out or another app has taken over for good, it waits for someone.
- Whoever presses Pause meanwhile is not overruled when the sound comes back. Whoever presses Play asks the device for the sound again, and when that is refused it stays paused.
- What was opened again or chosen meanwhile does not go on by itself because a call ends.
- A call often hides the app as well, which gives the player back to the device where nothing plays out of sight. Music then goes on when someone comes back within ten minutes (MUS-1), or once the call is over if that is later. A video waits for someone. After the headphones were pulled out or another app took over for good, music waits as well.
- A theme song is over then and does not come back.

**Check:** on a phone or an Android TV, play a film and a song, and for each take a call and end it, start music in another app, and pull out the headphones. Do the first again and press Pause during the call, and once more and press Play. Each time look at the dashboard of the server: it says paused while it is. Wait a minute before going on: the video is not opened again. With music, open the screen of the call so that it hides the app, and come back after the call, and once more during it. Pull out the headphones, leave the app for a minute and come back: it stays silent.

### PLY-15: see why a video stops

- Once somebody has turned the playback information on, it is there in every video and channel that they play on this device, also after a restart, until they turn it off in the same menu. Back leaves the video and does not turn it off. Other people on the device do not get it.
- The playback information of every video shows how much is coming in and how much is in the buffer: films and episodes, as the original file or converted, recordings and channels. Each is a number with one decimal and a graph of the last minute, new once a second.
- The buffer is the video that has reached the device and was not shown yet. It shrinks when the way from the server to the device is too slow for the video, and is empty when the picture stops. As long as it is full, no more comes in than the video needs, however fast the connection is.
- "Coming in" is an average, because pieces come one at a time with nothing in between. It goes from the moment a piece began to come to the moment another did, at least 12 seconds apart, so that it stays the same whatever the length of the pieces. A piece begins after a second in which less than a quarter of the usual came. When the next one is later than any of those before, the average goes on to now, and falls to nothing when nothing comes. A jump, another channel or a player that was opened again starts it afresh, without a leap.
- What is unknown for a while is a gap in the graph, and better than a wrong number. Where the client has to work out the buffer, there are more of those: on a line that is about as fast as the video needs, and with a server that converts about as fast as the video is watched. What a device never says, and nobody can work out, is left out.
- A server says how far it is with a film only while it converts it. Once it is through, it falls silent. The buffer stays known then, and the information says that 100 % is converted.
- Whoever opens the information after a film stopped sees the minute before, with what led to it. So the client notes once a second what has come in and where the picture is, from the start of every film on. That takes no request and no time worth mentioning.
- "You hear" is the sound that the player decodes: the codec, the channels and the rate, wherever the device tells. A player only counts the channels, so more than two are called 5.1 or the like when the server has seen as many, and "6 channels" otherwise. The server looks at a channel once and keeps what it saw, so the sound can be another than it says. It is missing when no sound comes out.
- Everything else waits until someone looks: the list of the pieces of a converted film, how far the server is with it, and all about channels and running recordings. Of those, the time in which the information was closed is a gap, and "Coming in" starts afresh after it.

**Check:** turn the information on in a film, leave it with Back, close the app, and play a channel: it is there. Switch to someone else: it is not. Turn it off, and it stays off. Open the information on a large film: the buffer stays about the same, and "Coming in" is about the bitrate of the file. Slow the connection down to half of that: the buffer shrinks by about half a second each second, and the picture stops when nothing is left. Put it right, and see the buffer grow again. Jump, and see a gap instead of a leap. Do the same with a film that the server converts. Go on until the server has all of a short one ready, long before its end: "Converted" says 100 %, and the graph of the buffer goes on. Take the connection away with the information closed, open it once the picture stands still, and see the buffer shrink to nothing in the graph. Play a channel whose sound has changed since the server looked at it (LTV-4): "You hear" and "Sent as" name the new one.

### PLY-16: a quality of one's own

- Beside the list of qualities somebody can put one together: a codec, the most lines and a bitrate. Each can be left to the server. The codecs have their names, and only those are offered that this device plays in what a server sends: H.264, HEVC and AV1. Whoever never opens this sees nothing new, and their servers are asked the same as before, to the letter.
- **Custom…** stands at the end of the list of qualities in the player, and of those in the settings: at home, away from home and on mobile data. In the player it is there for every video that the server may convert, also for one so small that the list has nothing less. While it counts, the list and the menu say what it is, such as "Custom: AV1 · 1080p · 4 Mbps". Music has none of it.
- Its page has three rows. Left and right go through what there is on a remote and a keyboard, and arrows do that for a finger and a mouse. OK, or a press beside the arrows, shows all codecs or resolutions with what each means. The bitrate goes from 0.3 to 120 Mbps, in steps that are smaller where there is little, and faster while the key is held. It can also be typed, with the digits of a remote or a keyboard, or on the screen. Beside it stands how much that is in an hour.
- One button takes it. Back leaves everything as it was. Whoever put one together before finds it there again, with the highlight on the button, so it takes one press.
- Before anything begins, the app says what this server makes of this very title: the codec, the size, and about how large it is. That comes from the server, and it starts nothing there. Where that is not what was chosen, a sentence says why: the server's owner has switched the codec off, so few bits are too little for so many lines, the file has no more than this, the server converts nothing for this person, or this device does not play it. A codec that is switched off stays in the list with that reason, and somebody who runs the server is told where the switch is. The app changes nothing there. When the server does not answer within a few seconds, or does not say what it makes, the page says so, and the choice can be used all the same. It follows each change after a short moment. In the settings no title is meant, so there it says what holds for all, and which codecs are switched off.
- It holds where it was chosen, as every other quality does: at home, away, or on mobile data. The app remembers what each person last put together on this device, also after they went back to another quality.
- The server makes a new picture for it, unless the file already has all of it: then it comes as it is. The sound is only converted where that is needed. When the player finds no sound in what comes, that is converted as well, and the picture stays what was chosen.
- A codec that the server's owner has switched off is not used. The server takes the next one it may. It always hears the wish together with the others, because it would make one that is named alone although that is switched off.
- The size is the one of a screen: with 720p, a film comes with 1280 points across, and an upright video with 720. The settings under "Converting" are for everything else.
- It does not follow the connection. When the line is too slow, the bitrate goes down as in PLY-7, and the codec stays.
- When the server cannot convert as fast as the video plays, it goes on with what the server makes by itself, in the same size and with the same bitrate, and the app says that the codec was the reason. That is so whatever codec the settings under "Converting" have. It begins that way with the next video that is as much work, and says so again, until somebody chooses that codec once more or the app is started anew. With H.264, which it makes by itself anyway, the bitrate goes down instead. A slow line is never taken for a slow server. Whoever opens the page again reads that the codec was too slow, and that choosing it tries it once more.
- The playback information says that the quality is a custom one and which, and beside it what really comes, as the server tells it: codec, size and bitrate. When the codec was too slow, that stands there as the reason. For a smaller copy on this device it says how that was chosen and what it is.
- When nothing comes of it at all, the video plays as it would without, and says so.
- A channel can come in H.264 or HEVC. There is no AV1 in what servers send of channels, so with AV1 chosen the server makes what it always does.
- A Chromecast has formats of its own. It gets the bitrate, and neither codec nor size. The same goes for another device that somebody controls from here.
- A title that is on this device plays from here, and the list begins with that and what it is, such as "On this phone" with "AV1 · 1080p · 3.8 Mbps". Somebody can have it from the server for this time, in any quality: the next one plays from here again, and so does the same one later. Another version of it, which is not here, comes from the server as it was put together. Its list begins with the one that is here as well, and whoever takes that goes on in it from the same place. What is here is only offered while it has the sound that is on and the subtitles can be shown without the server.

**Check:** choose HEVC, 720p and 3 Mbit/s in a film in 4K, and read codec and size in the playback information. See that the app said the same before. Do it with AV1 on a server that has it switched off, with 1080p and 1 Mbit/s, and with a file that is H.264 in 1080p already and exactly that chosen. Go to another person and back: what was put together is still there. Slow the line down to 1 Mbit/s: it is still HEVC. Give the server two threads only and choose AV1: after a short while it plays in H.264, and the app says why. Do that once more with HEVC under "Converting". Take a film along in its 1080p version, choose 720p, and play its 4K version: it comes in 720p. Put it together on a channel, on a phone at home and then on mobile data. Do it with a remote, a mouse, a keyboard and a finger, also in large texts and on a phone that lies on its side: nothing is out of reach. Type 4.5 as a bitrate, and then 500. Change something and go back: nothing has changed. Read the page in the settings with a codec switched off. Play a title that is here, go over to the server and back, and do it without the server. Play a version of it that is not here, and go over to the one that is: it goes on from the same place, from the device. Put a quality together for a video of 400 kbit/s. Choose 720p on a channel whose sound has changed since the server first looked at it: it is heard.

### PLY-17: back into the film after a pause

- After a short pause a video goes on at the very spot. After a minute it goes back about 3 seconds, after five minutes 6, and after twenty 10, because by then the thread is lost. It is never more than 10. A video that can only start every few seconds takes the nearest of those places, and where there is none in reach it stays where it is.
- An audiobook does the same. Music does not, with a picture or without, nor does radio, nor a group that watches together. A film that is only listened to goes on at the very spot as long as the server makes its sound for that.
- It is the same whatever ends the pause: a key or a finger here, headphones, the lock screen, another device, the end of a call, the server that answers again, or somebody who comes back to the app. What made the pause does not matter either. It happens once for each pause.
- Whoever went somewhere else during the pause goes on exactly there.
- It never goes back before the place where someone began, jumped to, or was taken to past an intro, a recap or the credits. On a channel it stays in the programme, as far as the guide knows when that began.
- Play is as quick as after a short pause, to within two tenths of a second. Players that can be told to keep the last seconds go back when play is pressed. Those of Samsung and LG TVs keep nothing, and the one of Apple's devices cannot be relied on for it, so they go back while the video is still paused: the picture changes then, up to three times. What is too large to be kept on a small device does the same.
- Until play is pressed, the clock, the page of the title and the server have the place where it was paused, and whoever stops there finds it there again. After that the clock, the subtitles and the server have the new place at once. Nothing is marked as watched or unwatched by it.
- The server never has to convert anything again for this.
- "Go back after a long pause" in the settings for playback switches it off. It is on by default, and follows the person (PPL-5).
- What plays on a Chromecast goes on at the very spot. So does another device, unless it has this app.

**Check:** pause a film for half a minute and carry on: not a word is heard twice. Pause for two minutes, and for six: it goes back by about 3 and 6 seconds, the lines on screen are right at once, and the dashboard of the server shows the place on the clock. Do it with a file that is played as it is and with one that is converted, and look for a second ffmpeg on the server: there is none. Pause for two minutes, jump ahead, and carry on: it goes on there. Skip an intro, pause five seconds later for two minutes, and carry on: nothing of the intro comes. Do it with a call instead of the pause, with the screen of a phone off, in an audiobook, in a song, and in a channel right after a programme has begun. Pause for two minutes and stop: the page has the place of the pause. Switch it off, and pause again.

### PLY-18: watched on elsewhere

- A video can wait here: paused, with the TV switched off, behind another app, on a computer that sleeps, in an app that the device has ended, cut off by an outage, or held back because the time for today was over. Before it is shown again or goes on, the app asks the server what has become of it on other devices. Nobody waits for that longer than 5 seconds, however often they press a key. Whoever was away for less than 15 seconds waits for nothing.
- **Finished elsewhere, it is over here too.** The video closes, and the page behind it is ready for what comes next (PLY-3), past all that was seen since. An app that the device had ended starts with its first page. It stays watched, and stays out of "Continue watching".
- **Watched further elsewhere, or gone back in, it waits at the newest place**, and Play goes on from exactly there. A line says so once somebody is there to read it: when the picture comes back after the TV was off, or with Play where it was only paused. Less than 15 seconds make no difference.
- **Taken out of "Continue watching" elsewhere, marked as not watched, or begun anew for a moment, it stays out of there.** It waits where it was, and the server hears nothing of it unless it goes on here.
- What is paused with the screen on does the same as soon as the server says so, and after the line to the server was gone.
- While the same person is in the title on another device, the one that waits here no longer tells the server where it is. Until it goes on, other apps and the dashboard do not show it here. Where it waits on both, that is the one that was paused first.
- The card with the next episode goes as well when that one was seen or begun elsewhere since, also while it is in sight. Its countdown stands still while the server is asked. An episode that it goes on to all the same begins at the newest place.
- Whoever goes to a place by hand stays there. What plays is left alone: two people with one sign-in do not disturb each other before one of them pauses.
- When the server cannot be asked, the video waits at its old place. It is asked again every ten seconds and before the video goes on, and hears nothing of that place before it has answered. What an outage had cut off goes on by itself only after that, and not where somebody has turned to it elsewhere meanwhile: then it waits at the newest place for whoever comes back to it.
- What was watched on this device while the server was out of reach is newer than what the server has, until it has heard of that.
- An audiobook does the same, also where it would go on by itself. Songs, channels, recordings that are still running, a group, and what is not to be noted (PPL-8) stay as they are. So does what was left in its last tenth, which the server calls watched by itself, or in whatever its owner has chosen for that.
- **What the server does by itself is not taken for another device.** A mark that it made because somebody here was close to the end once is none, also after they went back. Before version 12 the server counts on for up to ten minutes when a device that plays falls silent. And a device that was in the title before, and whose battery died or that is closed late, has its old place noted only then. The title stays where it is here in all three, and the server hears of that place again.

**Check:** watch an episode halfway and switch the TV off. Finish it on another TV, then switch the first one on: the page is there with the highlight on the next episode, the one that was finished has its tick, and after a minute it is still not in "Continue watching" on the other TV. Do it again and stop the second TV a few minutes before the end: the first one waits there, and says why. Do both with the first TV only paused. Do it with the app ended by the device meanwhile, with a film in two versions, with one in two files, with an audiobook, and with the network of the first TV back only ten seconds after its picture. Pause the first TV, take its network away, finish the episode, and give the network back. Watch it on both at once, and pause the first. Let an episode end on the first TV with playing on turned off, and watch the next one elsewhere while the card is there. Take the episode out of "Continue watching" on a phone while the TV is off. Download a film to a phone, watch on without a network, close the app, and open it again at home. On one TV alone: look at the last minute, go back to the middle, take the network away for a minute, and see that it goes on there. Take the network of a TV away while it plays, watch on with a phone over its own line, and give the network back: the TV stays silent, and waits where the phone has got to. With a server before version 12, pull the plug of a TV that plays and switch it on a quarter of an hour later: it waits where it was.

## Music

### MUS-1: music goes on while someone does something else

- Leaving the screen of what is playing leaves the music on. A small sign of it stays on every other screen, except over a video, a photo or a book, and can be reached with the arrow keys. On a page that scrolls under it, it goes with the top of the page and comes back with it. For a finger, and where a page is narrow, a strip at the lower edge takes its place (PHN-7).
- The keys for play, pause, stop, next and previous work on every screen while music plays, also in photos and books, where they otherwise turn pages and run the slideshow. On a list they start what is highlighted only while nothing plays. The keys for forward and rewind go as far as PLY-1 says.
- On the line of a song or an audiobook the keys do what they do in a video (PLY-1): a press is ten seconds and goes there at once, a held key runs, and presses after that get shorter. Nothing is heard of the places in between, also with a keyboard that begins to repeat a key late. A key that is still down when the next title begins does nothing there. What stands above the mark is the time, and where the next presses lead.
- Starting a video ends the music. Opening a page with a theme song does not.
- A song that cannot be played is passed over. After several in a row the music stops and says why, on whatever screen someone is, and the sign shows it. While the server is only out of reach, it waits.
- An audiobook plays on the same screen, from where it was left, without what only makes sense for songs: lyrics, shuffling, repeating and instant mixes. How far someone got shows in the lists as soon as it stops.
- When a TV hides the app, the music pauses. It goes on by itself when the app is back within ten minutes, and stays silent after that. Where PPL-1 asks who is there first, it does not go on. On phones, tablets and computers it plays on out of sight (PHN-30, IOS-9).

**Check:** start an album, go back twice and move through a library with the sign on screen. Press pause and next there, and once more on a photo and in a book. Reach the sign with the arrow keys and open it. Start a film. Play an audiobook that was begun, and stop it. Hide the app for a minute, and for a quarter of an hour. In a long audiobook hold right for two seconds on the line, let go, and press left twice: it goes on from there after a moment. Do it again and press Back: it plays on where it was. Hold right in the last seconds of a song until the next one plays: that begins at its start.

### MUS-2: what a selected song does

- In an album, a playlist or a list, it plays from that song, and the rest follows in the order on screen. In a list of thousands the music starts at once and the rest is added while it plays.
- A song on its own, such as one in a row on the home screen, is where an instant mix starts.
- Shuffling can be turned off again while the music plays, and the songs go back to their order.
- The queue can be changed while it plays: move, take out, play next, clear, save as a playlist. The song that plays is not interrupted.
- What is like an album or an artist stays in its order for as long as their page is open. The server makes up another order each time it is asked.

**Check:** select the third song of an album, shuffle, and turn shuffling off. In a library of 20,000 songs hold the down key, then select a song. Press the heart of an album, go straight down to "More like this" and wait a few seconds: the same albums stand there in the same order.

### MUS-3: lyrics

- With times, the line being sung stays at the same height and the words move. Where each word has its own time, the words light up one by one.
- Moving through them stops the following, and selecting a line goes to it in the song. Eight seconds after the last key press they follow the song again. The wheel does the same: one can read ahead with it, and click a line.
- Without times they stay still and are read with the arrow keys. Words that fit on the screen do not take the remote.
- Whether they are shown is remembered for the person.

**Check:** a song with times per line, one with times per word, one with 40 lines without times, one with three, and one without any. Let one run into the next while the remote is in the lyrics.

### MUS-4: every song equally loud

- Follows the gain the server knows. Song by song uses that of the song, album by album that of its album, so that quiet songs stay quiet there. Without one, the other counts. Without either, the song plays as it is.
- Never makes anything louder than the volume of the device allows, only quieter.

**Check:** play a loud and a quiet song with it off, song by song and album by album. Change it while a song plays.

### MUS-5: nothing burns in

- Five minutes after the last key press, however many songs have come and gone meanwhile, what is playing becomes small, on black, and moves every half minute. The line being sung stays with it. Any key brings the screen back and does nothing else. On a computer only in full screen (DSK-9).

**Check:** leave the screen of what is playing alone for ten minutes, with a song that has lyrics. Do the same with an album of short songs, also on the home page where ATV-4 asks for it.

## In the car

How to try this, with a car or without one, is in [car.md](car.md).

### CAR-1: what is there to choose

- Four places: Home, Music, Books, and Films & TV (CAR-5). Below each there are at most three levels, and no list has more than 200 entries, because cars cut longer ones off without a word. No car has room for a fifth place, so the playlists stand first in Music.
- Home plays with one touch, whatever is chosen: everything mixed, the favourites mixed, or a mix that starts from the song heard last, then what was on last at its place, the books someone has begun, and the albums and playlists heard last. It is there at once, from what the device remembers, and corrected when the server has answered.
- What has an order plays when it is chosen: an album, a playlist, a book. What is a heap opens, with Shuffle on top: an artist, a genre, the favourites. A song from a playlist takes the list along, and of a playlist with videos in it their sound plays. A playlist opens with Shuffle and In order above its songs, and an artist or a genre with its albums, the newest first.
- A list of up to 200 names is one list. A longer one is cut by letter, and a letter with more than 200 names once more, such as "Sa – Sh". Below a letter an artist or a genre plays at once, because another level would be one too many. The favourites are cut by letter from 50 of a kind on.
- A queue has room for 300 titles. Of a longer playlist the first ones play, of a book in more files those around the place someone is at, and Shuffle picks from all of it.
- Playlists begin with those used last on this device, because the server does not know which those were. Books begin with those someone has begun, and say how far they are. A book has Go on and From the start above its chapters or files.
- Whoever has written audiobooks only is not among the artists.
- An entry that a car has kept still works after the app or the device was started again. A book that is on this device goes on without the server.
- There is never an empty list. One sentence says that nobody is signed in, that the server cannot be reached, or that nothing is there. An answer that takes longer than eight seconds counts as a server that cannot be reached.

**Check:** with a library of thousands of albums, artists and songs, walk through every place to its end, choose something on every level and read the names while the car stands. Do it with a small library, with one without books or playlists, and with an artist who only sings along on the albums of others. End the app, start it again and choose something from a list that is still on the screen. Hear half of a book in several files on another device and choose it at Home. Switch the server off: Home still shows what was heard last, and every other place says why it is empty.

### CAR-2: asking for something

- Someone says the name of a song, an album, an artist, a playlist, a book, a film, a series or a channel, in this order where a name is that of several. What is called exactly that comes before what only begins with it, and that before what has it somewhere. Of several songs with the same name, the favourite plays, or else the one heard most.
- "Home by Someone" finds the song or album of that artist. "Stand by Me" is a name all the same.
- Accents, capitals, signs and a "the" in front make no difference. "Simon and Garfunkel" finds "Simon & Garfunkel", and "dont stop" finds "Don't Stop".
- A song goes on with others like it, an artist plays mixed, an album and a playlist in their order, and a book or a film where it was left. A series goes on with the episode that is next.
- "Play jazz" plays a genre mixed when the device understood it as one, and only where a genre is called exactly that.
- When nothing goes by that name, it says so. It never plays something else instead.
- The list of channels is only waited for where nothing else is called what was said, and then for a few seconds at most. Without it everything else is still found.
- "Play" and nothing more goes on with what was on last, at its place. Where this device knows of nothing, it is the album, playlist or book heard last on any device, and else the whole library mixed.

**Check:** ask for each of the eight kinds, for a song by its artist, for a name with an accent without saying it, and for a name that is both a song and an album. Ask for something that is not there. Pause a song in the middle, end the app and say "play".

### CAR-3: the car, with Android Auto

- The four places stand at the top with a sign each. Albums, playlists, artists and books are shown by their pictures, songs and letters as lines. Headings part what belongs together, and a book shows how far someone is in it.
- What plays has its picture, its line, pause, the songs before and after, the heart, Shuffle and Repeat. The queue can be opened, and a touch on one of its songs plays that. An audiobook has 30 seconds back and on and its speed instead (PHN-30).
- Nothing has to be opened on the phone first, and it can stay locked. A list is there within a second and music within two, also when the app was not running. While one waits, what was chosen has its name and picture in the car, unless Android has ended the app since the list was shown.
- It never begins by itself. A car that is plugged in shows what was heard last, and it goes on with one touch.
- The car has the music of whoever used the app on the phone last, also where the phone would ask for a PIN: nobody can enter one while they drive. Nothing there says who that is or that there are others. For somebody with a PIN who was never let in on this phone (PHN-4) the car says the same as when nobody is signed in, until they have entered it. Once somebody else is chosen on the phone, every list in the car is theirs.
- Pictures come from the phone. The car never learns the address of the server. Lists and pictures go only to Android Auto and to what Android trusts, and every other app is turned away (PHN-30).
- What Bluetooth alone can do is what headphones can: the title, pause, and the songs before and after. It gets no lists, because it would ask for them each time that the phone is switched on.

**Check:** restart the phone, leave it locked and plug it into the car. Choose an album, an artist, a letter and a song of a playlist, and see how long each takes. Open the queue and take its tenth song. Press the heart, Shuffle and Repeat, and see them in the app. Look for something by its name, where the car offers that. Play a book, go back and on in it, change its speed, and look at how far it is in the list afterwards. Choose another person on the phone while the car shows Home. Unplug it, plug it in again: it is silent until somebody presses play. Look at all of it by day and by night.

### CAR-4: when something is missing

- When nobody is signed in, the car says so over its whole screen, and that one has to park and sign in on the phone. The lists are there as soon as somebody has.
- When the server cannot be reached, or a place is empty, the list has that sentence as its only line. A touch on it tries again.
- When something that was chosen or said cannot be played, the car shows the sentence for a moment. What was on before plays on, and its line stays where it is.
- When Android has ended the app meanwhile, the next touch begins it again, and the lists that the car still shows work.
- No sentence asks anybody to do something on the phone while they drive.

**Check:** sign out on the phone while the car shows a list, touch something, and sign in again. Switch the server off, open Playlists, switch it on and touch the sentence. Ask for something that is not there while a song plays. `adb shell am kill org.everyfin` while nothing plays, and choose an album in the car.

### CAR-5: films, series and channels, to listen to

- All that has a picture can be listened to in the car: films, series, music videos and other videos, channels and recordings, also one that is still being made. Never does any of it show a picture, or begin to when the car is parked.
- Films & TV begins with what someone has begun, then the next episodes, then the favourite channels, each under its heading. Below stand Films, Series, Videos, Channels and Recordings, and only those that hold something for this person.
- A film, a channel or a recording plays when it is chosen. A series opens, with Go on above its episodes, which stand by season with the specials last. A channel says what is on right now.
- Everything goes on where it was left on any device, a film as well as an episode. The server hears where someone is and what they have finished, so it goes on from there at home.
- What someone finished elsewhere in the meantime is over. Go on takes what comes next, past everything they saw since, and begins anew where nothing comes next. A film in several files goes on in the file that was on.
- An episode is followed by the next one, unless this person has switched that off (Settings, Playback). There is no question and nothing to skip, and no trailer comes first.
- What plays says the name and the series with the number of the episode, on the car, the lock screen and in the app. There it looks like music, and has the buttons for back and on by some seconds, as far as this person has set them.
- What was begun for its sound stays that. When somebody opens such a title in the app, it has the button "Watch": the picture comes at the place the sound has, and what follows has one too.
- Only sound comes over the line: at most about 90 MB an hour, however large the film is. The server makes it on the way, as a radio station does. Where it cannot leave the picture out, which are channels, running recordings and another language than the usual one, it sends one the size of a stamp, and the phone does not even decode it. A server that may not convert for this person sends the file as it is.

**Check:** begin a film at home and stop in the middle, choose it in the car, listen for five minutes and go on with it at home. Let an episode end in the car. Jump back and on, and look at the data that the phone has used after an hour. Choose a favourite channel, a recording that is still running, and a film of which you usually hear another language. Search for a series by its name. Leave an episode in the middle in the car, watch it and the next one to the end at home, and press play in the car. Go through a tunnel with a film: it goes on where it was, and nothing from before is heard.

### CAR-6: the app on the screen of a car

- In a car with Android built in, the app itself is on the car's screen while that is parked, with all its pages and with films in their picture. It looks like on a tablet, and has no small window, no button to turn the screen, and nothing that opens another app, such as a trailer that only YouTube has.
- Once the car leaves park, the picture is gone, within half a second. The sound goes on where it is and does not begin anew. The car shows the name, pause, and the buttons for back and on by some seconds. Everything that follows is only listened to as well.
- Never is there a moving picture while the car drives, whatever a car allows. The car itself says when it is parked. As long as it does not, or never does, there is sound and no picture.
- Where a car leaves the app uncovered while it drives, there is only the sentence that it is back once the car is parked. No touch does anything then, and the buttons on the wheel still do.
- Parked again, the picture is back at the place that the sound has by then, as soon as somebody sees the app. Some cars want a tap on "Exit Drive View" first.
- A film that was paused stays paused, also when it is parked again, until somebody presses play. Then it is heard while the car drives, and seen while it is parked. The same goes for one that somebody had left before the car drove off.
- When a film is over while the car drives, the next episode follows as sound, and has its picture once the car is parked. Where nothing follows, the app is as it was before the film.
- After ten seconds of driving only the sound comes over the line, as in CAR-5, and the player decodes no picture from the start. The change may be heard as a short break. A channel and a recording that is still being made stay as they are, because they would have to begin anew.
- What was begun in the car's own lists stays sound when the car is parked, until somebody presses "Watch" in the app (CAR-5).
- With Android Auto, where a phone does the work, there are only lists and sound, unless somebody has installed the file of CAR-7.

**Check:** begin a film while the car is parked, drive off, listen for a minute and park. Drive off while a film still loads, right after a jump, while it is paused, with a channel, and with a recording that is still running. Leave the film for the car's map, drive off, press play on the wheel, park and open the app. Drive off a minute before the end of an episode. Drive off on the home page after a film was on. Without a car: [car.md](car.md).

### CAR-7: the app on the screen of a car, from a phone

- Android Auto can have the app with all its pages on the car's screen while that is parked, films in their picture included. Google does not support that for films, so it takes an app of its own, "Everyfin video", which is in every release and which people install by hand ([car.md](car.md)). What everybody gets, and what a shop would get, is not offered there. Phones with Android 15 or newer.
- What is open on the phone goes over to the car as it is, with its page, the film, its place and the queue, and the phone shows its home screen. Opened on the phone it comes back the same way.
- When the car is gone, because somebody pulls the cable or the connection ends, a film is paused, and the phone has it at its place. That is so as well where Android puts the app in front on the phone by itself. Music is not paused by that.
- When Android Auto only takes its screen away and the car is still there, the sound goes on. An app that lands on the phone by that has no picture either until somebody asks for it with "Watch".
- It has the whole screen from the first moment, also when it is opened for the first time. Where the car keeps a bar at any edge, or one comes and goes, nothing that can be read or pressed is ever below it, and the pages take the room back when it goes.
- Its pages take the room that they get, low, wide or upright, and all of it works with a finger. There is no small window, no button to turn the screen, and nothing that opens another app, such as a trailer that only YouTube has. New versions are offered and installed on the phone (VER-2).
- Never is there a moving picture while the car drives. Two things have to be so for one, and neither knows of the other: Android Auto shows the app and nothing in front of it, and the phone has lain still for eight seconds. When one of them is not so, or nobody can tell, there is only the sound, which goes on where it is. The pages themselves only Android Auto keeps from whoever drives, because the phone cannot tell a car from a hand.
- The app needs no permission for that, and asks for none. Whoever holds the phone in their hand gets no picture either, and the page of what plays says so.
- The picture comes by itself only where the phone lies still from the moment that the app is on the car's screen. Once the phone has moved, or the car has shown something else meanwhile, there is the sound until somebody asks for the picture with "Watch", because a car that waits at a light is as still as a parked one. One touch is enough until the phone moves again.
- That goes for whatever plays there and whoever began it: the next episode, a title that a group goes on to, a video in a slideshow, a theme video behind a page.
- While the car shows something else, whatever that is, the sound goes on, as in CAR-6. Music, and what was begun in the car's own lists, is as it is in CAR-3 and CAR-5.
- On any other screen, such as a monitor, nothing of this happens, unless Android Auto says later that there is a car. On a phone without a car nothing is asked and nothing listens.

**Check:** plug the phone in and open the app on the car's screen, for the first time after it was installed, and look at every page for a bar that lies over something. Leave the app for the car's map, come back and look again. Then begin a film on the phone, plug it into a parked car and open the app on its screen: the sound goes on, the picture follows, and the phone shows its home screen. Take the phone into your hand: the picture is gone and a sentence says why. Put it down, and touch "Watch" when it is offered. Open the car's map, come back, and touch "Watch" again. Pull the cable while the phone is awake and unlocked: the film is paused. Open the app on the phone. Then with a passenger who watches the screen: put the car in gear, drive off, wait at a light, open the car's map, drive on, come back to the app at the next light, and park again. At no moment of that is there a picture that moves, and the sound does not stop. Without a car: [car.md](car.md).

### CAR-8: Everyfin video beside Everyfin

- Both are on the phone at the same time, each with its people, settings and downloads, and with an icon and a name that nobody takes for the other. Links, the lists of Android Auto and what a TV shows belong to Everyfin. Everyfin video ignores even a link sent straight to it. What was watched in one is there in the other.
- Where nobody is signed in yet and Everyfin is on the phone, "Sign in with Everyfin on this phone" is the first thing that is offered. Everyfin opens and asks who. One more press signs in those who were ticked. Going back, or a no, leaves everything as it was.
- The first person ticked watches. If only some get in, Everyfin video says so and keeps their sign-ins. If the first person is missing, it asks "Who's watching?", even with only one other person signed in. Nobody watches until someone chooses.
- Each of the two has a sign-in of its own at the server, which its dashboard lists by the name of the app. Signing out in one leaves the other alone.
- No other app gets in that way, or finds out who is there: it takes the same key, and somebody's yes in Everyfin.
- Where that cannot be, it says why and what to do: nobody is signed in there, or that Everyfin is too old. On a server without Quick Connect it asks for a password. Either way it keeps all the addresses Everyfin has checked, even one that does not answer in time. It leaves out any where a different server answers (PPL-7).
- After the first sign-in the app says once, on the phone, that the phone has to be restarted before Android Auto finds it.
- On the screen of the car it says that all of this is easier on the phone, and never opens Everyfin there.
- Whoever has the file for the car from 0.5.0 or before gets the usual Everyfin with the next update. It says once that the car has an app of its own now, and leads to it. It waits until the home page is in view and nothing plays, even across a restart or another update.

**Check:** with two people in Everyfin, install Everyfin video, open it and press the first button: say no, then press it again, tick both and say yes. Both are there with one press each, and the dashboard of the server lists the app for each. It asks for a restart, once. Watch a film to its middle in one and go on in the other. Sign out in one: nobody leaves the other. Try again twice, with the server refusing one sign-in each time. Only when the first fails does it ask who is watching. Send links for a title and for Quick Connect straight to Everyfin video. Neither opens.

Open Everyfin video before Everyfin has anybody and with an Everyfin of 0.5.0. Give Everyfin one address that works only at home and another that works only outside. Sign in at home and leave the home network. The films are there. Do that with Quick Connect on and off. Try an address where another server answers. It is left out. Remove both apps, then install the file for the car of 0.5.0, sign in and take the update it offers. Open another page at once, play music and update again. Everyone stays signed in. Go home and stop the music. It says where the car's screen has gone, once.

## Without the server

### OFF-1: what can be taken along

- Films, episodes and other videos, songs, books and audiobooks, and as a whole a season, an album or a playlist. Or the next episodes of a series, which move on with what is watched on any device (OFF-8).
- Only what the server lets this person download. Without that right nothing is offered.
- It is the file as it is on the server whenever this device plays that by itself, with the sound that would play now, unless somebody wants it smaller (OFF-6). With several versions the first such one is taken, unless someone chooses another. A version that someone chose stays the one that comes, for as long as the server has it.
- When it plays none of them, as an iPhone does with most MKV films, the server makes a copy that it does play. That is one tap like any other download, and stands in the same list with the same signs. The picture stays as it is wherever the device can show it, sound is converted only where it cannot be played, and the picture only when nothing else is left. The size is said as "about". It has one sound: the one that would play now, unless someone chooses another, and only those are offered that the server may make. When it may not make the one that would play, nobody gets another without choosing it. With the server there, the other tracks of the file are still there to choose. What breaks off goes on where it was. Someone whom the server does not let convert is told so before anything is fetched, and of a season or an album those titles are left out, and it says how many.
- Its subtitles come along, its pictures, chapters, seek pictures and lyrics, and all that its page says, also about the season, series, album or artist it belongs to. Pictures of people do not.
- Videos come one after another and songs three at a time, in the order they were asked for. What somebody pressed for comes before the episodes that the app fetches by itself, because others of their series were watched. Those stop for it, in the middle too, and go on from there afterwards. When somebody presses for one that comes by itself already, or lets it come over mobile data, it goes on without a break, and is theirs from then on. That what comes by itself waits for a slow server keeps nobody waiting who presses for something else. The server converts one thing at a time for a device, songs included. What broke off goes on from the same byte, also after the app was ended or the device was started again. It only begins again when the server has another file by now.
- Without a word it uses networks that cost nothing by the byte. The others have to be allowed, for everything in the settings or for each title or season by itself. What is under way stops when the device changes over to one. What is wanted twice, such as an episode by itself and as one of its series, may use them as soon as either was allowed to.
- Whoever takes something again, such as a season with a new episode, keeps what is here, and only the rest comes. A title comes again when someone chooses another version, other sound or another quality, or when the server has another file by now. One title can be here with two sounds, and each plays without the server.
- 1 GB always stays free on the device. When there is no room it waits, and goes on once there is.
- When the server is away or the line breaks, it tries again after half a minute, then after twice as long each time, up to an hour, and at once when someone asks for it, when there is another network, or when the app sees that the server is back. When the server refuses or no longer has the file, it says so and stops trying. A file that is missing is asked for once more whenever the app comes into view, as long as the server lists the title.
- Two people on one device who want the same title share the file. Each sees only their own, and the file goes with the last of them. Whoever signs out takes theirs along. When the server ends a sign-in, everything stays until that person is back.
- One title can be taken away, a season, everything, or all that was watched. An episode that someone took away does not come back with the next three. Nothing is left behind that belongs to nobody.
- A title that is gone on the server stays here, with the place someone is at. One that this person may not see or download any more goes as soon as the server has said so, also when a whole library was taken from them. What was only ordered for the night stays in the list, and says so (OFF-7).

**Check:** take a film along and pull the network out in the middle, then end the app in the middle, then restart the device: each time it goes on where it was, and the film plays to its end. Take a season, an album of several hundred songs, a playlist and a book. Fill the device up to 2 GB and take a long film. Take the same film as two people and remove it as one of them. Choose the next three episodes of a series, watch one here and one on a TV: two more come. Take the right to download away from someone in the dashboard and open the app as them. Do the same with the library a film is from. On an iPhone take an MKV film with HDR and DTS along, and a season of MKV episodes: each plays without the server in full length, with jumps, subtitles and the right sound, and HDR is still HDR. Do the same with a recording in TS, pull the network out in the middle, and look at its last minute. Take a film in its second language, put a subtitle file beside it on the server, and play it again: it is still in that language, and the menu says so.

### OFF-2: watched here, told later

- A title that is on this device plays from it, also when the server is there, with its subtitles, chapters and seek pictures. It starts without waiting for the server, and without the trailers that would come first when the server does not name them within a second. When the server has another file by now, the one that is here plays as it came, with its own tracks.
- Where someone stopped, what they have watched and what they marked as a favourite is written down here at once, and shown everywhere on this device. The server hears of it at once when it is there, and otherwise as soon as it is back, with the day and time it happened.
- When the same title was watched elsewhere meanwhile, the later one holds, in both directions. A clock of the device that is wrong changes nothing about that.
- A film or episode that was watched before and is only looked at stays watched.
- How many are left in a series, a season or a playlist of videos goes on from there without the server too: what the server said last, less what was watched here since, and more by what was marked as not watched. It counts all episodes that the server has, and not only those that are here. It is the same number on every picture and page, and the tick comes with the last one. Songs, albums and audiobooks have no such number.
- On a phone it is told without anybody opening the app, see OFF-4.
- None of it is lost when the app is ended, the device is started again or the title is taken away before the server is back.
- A server that says nothing for a second counts as away for what is here. Nobody has to choose between "online" and "offline".

**Check:** switch the network off, watch half of a film, a whole episode and mark a song. End the app, start it, and switch the network on: a TV goes on at the same place, and the dashboard has the right times. Take a season along, switch the network off and watch an episode: the numbers on the series and the season go down by one, on On this phone and on their pages, and are the same with the network back. Switch it off again, watch a quarter of a film here, then half of it on a TV, and switch it on: both go on in the middle. Do it the other way round. Set the clock of the device back by a day and do it once more.

### OFF-3: On this phone

- "Download" is on the page and in the menu of everything that can be taken along, and for several titles that were chosen in a list. Where nothing is to be chosen, one tap is all, and a line says that it is on its way. Otherwise a sheet comes first, with the versions of a film and their size, the quality (OFF-6), the sound where there are several, whether it may only come over Wi-Fi, what the server makes of it, and how much is free. It also comes when something will be missing, when there is no room, and on mobile data.
- A series that is chosen among others means the next episodes of it (OFF-8), and the sheet says so.
- **On this phone** (On this tablet) is behind the picture of whoever is watching. As soon as they have something here, it is also a line above the libraries and a place that the search can look in. It shows how much room is left and what these downloads take of it, what is on its way, films and series, and music and books, each with its size.
- What is on its way has a line that fills up, how much there is of it, and how long it still takes. When it waits, it says for what: Wi-Fi, a network, the server, its turn, room, or the card. Beside it is one button, to have it wait or go on, or to take away what will not come. Its menu lets it come over mobile data after all, or only over Wi-Fi again, for this one alone.
- An episode or a song that is here has a small sign in its list, which a screen reader says too. On the page of a title, a season, an album and a playlist, and in the menu, the button says whether it is on its way or here, and then takes it away again.
- "Remove what you've watched" has the size that it frees. It means films, episodes and other videos, never songs and books. By itself that only happens when somebody has switched it on, only for what was watched since it was taken along, and never while something plays. A film that somebody has seen before and watches again counts once they have come to its end again.
- Among the settings: mobile data, off until somebody wants it. That holds at once for everything on its way, and for what comes later, except where somebody chose otherwise for one alone. Also among them: where files go when there is a card, what was watched, and removing everything. Files that were on another place stay there and play from there. What is only half here goes on where it is while there is room, and otherwise where files go now, with what there is of it.
- When the card is taken out, the list stays, says that it waits for the card, and goes on once it is back. Nothing is fetched anew in the meantime, wherever new files go by then, and also after a restart. Whoever does not have that card any more removes the title and downloads it again.
- It goes on when the app is put away, swiped away or ended by the phone, and after the phone was started again. On Android that is a right of what somebody pressed for. Episodes that the app fetches by itself come at full speed while somebody looks at it. Otherwise Android decides when, for some minutes at a time, and may take hours. A line of the phone shows what comes and how far it is, or what it waits for, with "Pause". Pressing it opens On this phone. The phone is asked whether that line may be shown at the first download, and a no changes nothing else.
- What somebody with a PIN takes along nobody else gets to see: not on this page, not in the search, and that line has only their number in it.
- There is none of this on TVs and computers.

**Check:** on a phone, take a film with two versions, a season, an album and a playlist along. Swipe the app away and look at the line of the phone, press "Pause" there, and press the line. On Android 16 and on 13, take the next three episodes of a series, watch two of them elsewhere, and open the app: two more come. Press for a film meanwhile, swipe the app away and switch the screen off: the film comes whole, and then the episodes go on where they were. Press for one of those while it comes by itself, swipe the app away, and start the phone again: it comes whole. Do that once more with a series that may come over mobile data, and start the phone without Wi-Fi: it comes whole then, too. Take the series away in the middle of an episode: it stops, its line goes, and what else was pressed for stays. Go on, switch to plane mode in the middle and back, and start the phone again in the middle. Turn Wi-Fi off: everything waits, except what was allowed to come. Choose the card, take a season along, and take the card out in the middle. Fill the phone up. Do it as somebody with a PIN, and then look for a trace of it as somebody else. Hold a series and two films, and take them along together. Look at everything on a small phone, one on its side and a tablet, in large texts and with a screen reader.

### OFF-4: without the server

- Whoever has something here sees the first page of the app within a second, whether the server is there or not. Without the server that is On this phone: at once when there is no network, and a second later when the server says nothing. It is the same for whoever is chosen later.
- "No connection to …" stands at the top of the places, above what is still here. A press on it tries again. The other places say in a sentence that they need the server, instead of waiting for it. What somebody had open before stays.
- The search finds what is here, and says that it looks only there.
- Everything here plays as it always does: on the page of a title, in the queue, as a mix, from the lock screen and in the car, where On this phone comes first then. Its pages have their texts and pictures.
- The page of a series offers the episode that it would with the server, as far as that is here: the first unwatched one behind the last that was watched, whatever was left out before or begun elsewhere. A special counts only where its data say between which episodes it belongs. When nothing comes next, the series begins anew at the first episode that is here (TTL-4), so there is always something to play.
- The app sees by itself that the server is back, within five seconds, also when nobody presses anything, and everything is as before. A page that somebody is reading does not go away.
- A single list that fails or takes too long is no reason to do without the server. Only that one says so, as for somebody who has nothing here.
- When a film was watched meanwhile, or something marked, its page says "Your server hears of this once it can be reached". That goes once the server has it. **Nobody has to open the app for that:** the phone tells the server as soon as it has any network, also over mobile data, because it is so little. When the server does not answer then, it tries again after ten minutes, and then after ten minutes more each time, also after a restart of the phone. When everything is told, the app is ended again.
- Whoever has nothing here sees what they always saw.

**Check:** put the phone into plane mode and end the app. Open it: the first page is there within a second, and a film from it plays. Mark another as a favourite and go to its page. Swipe the app away and end plane mode, on mobile data and without the charger: within a few seconds the film is a favourite in a browser, with the app still closed. Do the same with the server switched off, start the phone again, and switch the server on after a quarter of an hour: it is told within half an hour more. With the app open, unplug the server and plug it in again without touching the phone. Start the car without the server and play an album from it. Take episodes 4 to 6 of a series along and watch them without the server, one after the other from its page: it offers 4, 5, 6 and then 4 again.

### OFF-5: downloads while an iPhone or iPad sleeps

OFF-3 and OFF-4 hold here too, with what iOS makes different: it has no line for what comes and no card, and it decides by itself when the server hears what it has missed.

- What was taken along goes on coming while the app is out of sight, while the screen is off, and after iOS has ended the app to make room. Whoever opens the app again finds all of that here within a few seconds, a film of several gigabytes included. That is so on mobile data and without the server, too.
- The same holds out of sight as in sight: only networks that cost nothing by the byte unless someone allowed others, one video and three songs at a time, and 1 GB stays free. That goes for copies that the server makes, too.
- A server that is away for a while, such as while it starts anew, costs no more than that while. As soon as more of a film comes again, all that is left of it is ordered once more, so it goes on coming while the device sleeps.
- When the server is reached at another address by then, or the person has signed in anew, everything that has come still counts. At most the last 64 MB are loaded once more. The same goes for what someone has wait.
- Someone who closes the app by hand stops all of it, as iOS has it for every app. It goes on when they open it.
- A copy that the server makes (OFF-1) comes while the app is open, and for half a minute after. It goes on where it was as soon as somebody opens the app.
- When iOS has nothing left to load, it wakes the app to order more, also when it had ended it before. How soon that is, iOS decides, and it takes longer each time. So of a very large order the rest may come only once the app is open again.
- When somebody watched or marked something without the server, the app asks iOS for half a minute later on, to tell it. iOS gives that when it likes, sooner to an app that is opened often, and never to one that was closed by hand. When the server does not answer then, the app asks again. Whoever opens the app has it told at once.

**Check:** on an iPhone, take a film of 3 GB along that it plays as it is, and an album. Switch the screen off at once, wait until they could be here, and open the app without the server: both play to their end. The same with the app opened on mobile data only. Do the same and start a game that needs much memory meanwhile. Do it once more, swipe the app away in the middle, and open it: it goes on. Leave the house in the middle, without mobile data allowed: nothing comes until there is Wi-Fi. Do that with a film in MKV and the app open: that stops as well, and the page says that it waits for Wi-Fi. Start the server anew in the middle of a film, wait until more of it comes, and switch the screen off: it comes to its end. Take a film in MKV along, switch the screen off for five minutes, and open the app: it goes on where it was. Mark a film as a favourite in plane mode, leave the app without closing it, end plane mode, and leave the device alone for a night: in the morning it is a favourite in a browser.

### OFF-6: smaller downloads

- Whatever is taken along can come smaller: the file as it is, which is what comes when nobody chooses, no more than a bitrate, or a quality of one's own (PLY-16) with a codec, the most lines and a bitrate. The same goes for one title, for a season or a playlist, for several titles, and for the next three episodes of a series, where those that come later have the quality of the first ones.
- Before anything comes, the app says what this server makes of it: the codec, the size, and about how much room it takes. Where that is not what was chosen, it says why, in the words of PLY-16. When the server converts nothing for this person, the file comes as it is, and that is said as well.
- A file that is no more than was chosen comes as it is. Of several versions the first one that is no more than that is taken.
- After the first piece it is known what really comes. The codec, the size and the bitrate stay with the title. Where that is not what was promised, such as when the server's owner has switched a codec off since, the app says what came instead.
- Taking the same again in another quality takes the place of what is here. That one plays until the other is here, song by song and episode by episode, also after a restart. Until then both need room. Whoever goes back before that keeps what they have, and nothing is fetched anew.
- Two people with one title in two qualities have two files. In the same quality it is one.
- Songs come with no more than a bitrate, with the steps that music has. There is no quality of one's own for them. Books and audiobooks come as they are.
- What breaks off goes on where it was, also a picture that is converted.
- One tap is still enough where nothing is to be chosen. It takes the quality from the settings. **Download as…** is in the same menus as "Download", for one title and for several, and opens the sheet with all qualities, also for what is here or on its way. Whoever chose to be asked every time gets that sheet with every tap. A book has none of this, and nor has somebody for whom the server makes nothing smaller.
- The sheet lists the file as it is with its size, then only what is smaller, each with about how large it will be, and at the end **Custom…**, a quality of one's own (PLY-16) that begins with what somebody last made for downloads. The page for that says what comes of it before it is used: of one title, or of all videos that were chosen, with the codec and the lines where those are the same of all and the size of them together. Why something else comes is said with the numbers of the video that it is about. Of more than 50 videos it only says what holds for all, and the sheet says the rest once it is used. Of a title by itself, each says how large it really gets and how many lines it has as soon as the server has been asked, because fewer bits do not always mean fewer lines. Until then, and for several titles, it is a guess. Choosing one changes the size on the button and what stays free at once, and a moment later both follow what the server says. Where there is no room, the list is open by itself. "Download" does not begin before it is known what comes: when that is something else than was chosen, the sheet says so and waits for another press. Whoever goes on choosing or goes back before that has nothing come.
- A codec that is switched off on the server stays in the list, with the reason, also where the default is set, which is about no title. An administrator also reads where the switch is. A plain number of bits a second does not call fewer lines a deviation, because that is the server's own way to keep to it.
- What is here says what it is, such as "AV1 · 1080p · 3 Mbps", on On this phone and on its own page, also on that of a season, an album or a playlist, and what is on its way says what it will be. While the server converts, the time that is left goes by how fast it really is.
- When something else came than was chosen, a line below it says so, and one press takes the file as it is instead, with its size on the button. Of a season or a playlist that is only what came as something else, under its own series. The rest stays in the quality that was chosen, and what was taken away stays away. The copy plays until the file is here.
- Each person has a quality on this device in which things come unless they say otherwise, one for videos and one for music: the file as it is, no more than a bitrate, one of their own, or to be asked every time. What they last put together for downloads is remembered apart from the one for watching. The bitrates there end at 20 Mbps, because more makes only the largest films smaller.
- A smaller copy that is here plays from here, also when the server is there. Somebody can have it from the server for this time (PLY-16).
- What was taken along before there was a choice stays as it is, and counts as the file as it is.

**Check:** take a film of 8 Mbit/s along with no more than 2 Mbit/s, and one in AV1, 720p. Read before what comes, and compare it with what is here afterwards. Pull the network out in the middle of each, and end the app. Take the film as it is, and then smaller: it plays all the time, and in the end there is one file. Do that with a season and an album in the middle of playing them. Take the same film as two people in two qualities and in one. Take the next three episodes with 2 Mbit/s, watch one, and look at the one that comes. Do it all as somebody for whom the server converts nothing. Switch HEVC off in the dashboard while a film in HEVC waits for its turn: what comes is H.264, and the app says so. Take the original from there. Do the same with a playlist that has episodes of two series, one of them in HEVC already, after taking one episode away: only what came as H.264 is offered, and nothing else comes. Open "Download as…" for a film, a season, an album, a book and two films that were chosen, on a phone and a tablet, also in large texts. Choose something before the server has answered, and press "Download" at once. Do it again and open Custom, and once more and go back: nothing comes. Open "Download as…" with a keyboard for a film that is here, and choose another quality. Choose Custom there with a codec that is switched off, as an administrator and as somebody else, go back once and use it once, and look for it the next time. Set the quality to be asked every time, and tap "Download" on a film and on a book.

### OFF-7: made overnight

With the plugin (SRV-8), the server can make a smaller film while nobody watches. In the morning it is a file like any other: it comes as fast as the line is, goes on where it was after a break, and on an iPhone or iPad while that sleeps.

- Whoever takes a film or episodes along whose picture the server has to convert chooses between **Overnight** and **Now**. The sheet says by when it is about ready, what that is good for, and that the phone loads it while it charges. Of a season it says so of the first one, and what comes as it is comes at once. It goes by the version and the sound that somebody chooses there: a film that is here already can be made overnight with another one. The first time the sheet comes by itself. After that one tap does what somebody chose last, where nothing else is to be chosen. It says "Comes overnight", and the sheet is in "Download as…".
- What waits stands in On this phone among everything else that is on its way: "Overnight" and by when it is about ready, or how much of it is made. Its page and the menu say that it comes overnight. Beside it is "Download now", which takes it out of the night and has it come at once. Whoever takes it away takes the order back as well.
- What is made is loaded by itself while the app is open, by the same rules as every download: Wi-Fi and mobile data, room, its turn. The server is told once it is here, or at the next start if the line broke just then, and deletes its own.
- **It comes while the phone or tablet sleeps, too,** and nobody has to open the app for it: on its charger, over Wi-Fi, or over mobile data where somebody allowed that. The app is begun at about the time at which the film should be ready, asks, loads what is there, and ends. When the first film is ready at two and another at three, it is begun twice, and never more than every half hour. When the server does not answer, that is two hours, also when the system has ended the app since.
- **Nothing shows and nothing sounds at night.** On Android one quiet line at seven in the morning says what has come, once, however quickly it came, and only where the phone lets the app say something. A phone that was off at seven, or is in another part of the world by then, says it between seven in the morning and ten in the evening by its own clock, and never at night. Whoever has opened the app before that is told nothing. On an iPhone or iPad there is no such line, because the app never asks whether it may send any.
- Off the charger, the app is not begun for it, and nothing comes until it is back on it or somebody opens the app. That holds as well when the app is there for something else meanwhile, such as music, or to tell the server what was watched. Only on an iPhone or iPad, iOS may go on with what it has begun while the app sleeps. What is half there goes on from the same byte.
- On Android an alarm has the app begin at its time, or a few minutes later where Android gathers alarms. Without it a sleeping phone may leave the work waiting even on its charger. An iPhone does it when it likes, rather at night while nobody uses it, and never for somebody who has closed the app by hand. What did not come at night comes as soon as the app is opened, as before.
- **It never ends without a word.** Each of these is a line below the title, or what stands there instead of the time:

| What has happened | What becomes of it |
| --- | --- |
| The feature was turned off, or the plugin is gone | It comes now, by itself, and says why. At night it comes without a line and on the charger, like all else then |
| The server could not make it, cannot, or takes no more of theirs | It says so, with "Download now" |
| There is no room for it on the server | It waits, and goes on once there is |
| The film is another file by now | It is ordered anew |
| The server has lost what it had made, and has made it again | It is loaded from its beginning, whatever is here of the one before |
| The film is gone | It says so. It goes on if the film is back |
| Somebody may not download or convert any more | It says so. It goes on when they may again |

- The server is asked how it stands while somebody looks at the app: at every start after the first page, once a minute, and every ten seconds on On this phone. That is one question for everything together. Nobody who has ordered nothing asks anything.
- Signing out takes the orders back, also one that the server took while the line broke. Two people on one phone who want the same film in the same quality have one file, and each has an order. Whoever may not download it any more does not have it through the other one either.
- Without the plugin, with the feature off, or for somebody who may not have films converted, everything is as in OFF-6.

**Check:** with the plugin and its hours set to all day, take a film along with no more than 3 Mbit/s: the sheet comes, and says when. Choose Overnight, look at the list while it is made, and leave it open: the film comes by itself, and is gone from the server's cache. Do it again, end the app while it loads, and open it: it goes on where it was. Set the hours to an hour of tomorrow, take a season along overnight, and press "Download now" for it. Do that with a film, and take it away instead. Take the film that is here along again with another sound: the sheet offers both once more. Order one each and then turn the feature off, take the right to download away, and the right to convert, delete the film, and replace it. Do it on mobile data: what is made waits for Wi-Fi. Order one with the hours of the server set to two hours from now, close the app, put the phone on its charger on Wi-Fi and let it sleep. On Android, look on the server: the app asks at its time or a few minutes later, without anybody touching the phone. The film comes without a line or a sound, and at seven there is one line. Do it again after a restart of the phone, and once each with the charger and Wi-Fi back only later in the night: the film comes then. Take the phone off the charger in the middle, once with music on: nothing more comes, and it goes on from there on the charger. Turn the feature off while the phone sleeps with an order: the film comes on the charger, without a line. Set the phone to another time zone after a film has come, in which it is night when the line is due: it comes at seven there. Do that for a night with an iPhone. Look at the sheet and the list on a small phone, on its side, on a tablet and in large texts, and with a keyboard.

### OFF-8: the next episodes ready

- **Keep the next episodes ready** has so many episodes of a series on the phone or tablet, from the one that somebody is at: 1, 2, 3, 5 or 10. Once one was watched, on any device, the next one comes by itself. The server says which one that is, as in "Next up".
- It is off until somebody wants it for a series. It is the first line for a series that is downloaded, and a line in the sheet for an episode or a season, where it says "Off" at first. Without the sheet nothing changes: one tap on an episode brings that episode. As soon as anything of a series is here or on its way, the line is in the menu of the series, its seasons and its episodes as well, and changes the number or turns it off.
- The number that somebody chose last is offered for the next series. The first time that is 3.
- The size on the button is that of everything together, and each episode counts once. An episode that is here already, or comes with its season, does not come a second time, in whatever quality it is. The size leaves it out, and the sheet says that it stays as it is.
- The next ones come in the quality of the first ones, only over networks that these may use, and only while there is room. Where the server makes films overnight (OFF-7) and has to convert them, it does so for those that come later, also when somebody wanted the first ones at once. Everywhere else they come at once.
- **Nobody has to open the app for it.** Whoever watches on a TV in the evening finds the next episode on the phone in the morning. For that the phone asks its server at night, between 22:00 and 6:00, about every two hours, and only on its charger and over a network that it may use. That is so with every server. As in OFF-7, the system decides when exactly, and an iPhone may leave it until the app is opened.
- **Remove episodes once watched** makes room for the next ones. It stands below the number and in the menu, for this series alone. Until somebody says otherwise there, it is as "Remove what was watched" in the settings. It means every episode of the series that was watched since it was taken along, on any device, and happens at night, too, but never while something plays. It happens for everybody who has something on the phone, whoever used it last.
- An episode that somebody takes away goes at once, however often it was asked for: by itself, with its season and as one of the next. When they have not watched it, it does not come back, also when they choose another number or quality for the series. One that they have watched does once they begin the series anew.
- Turning it off leaves what is here, and what somebody has pressed for still comes. What the app has found by itself and is not here yet does not come any more, and is taken back from the server.
- On this phone says "keeps 3 ready" for the series. What comes with its season has no second line there.
- For somebody who may only watch for so long each day episodes come by themselves on their one device alone (OFF-9).

**Check:** with the plugin and its hours set to all day, open "Download as…" for an episode: the line says "Off". Choose the next 2 and "Remove episodes once watched", and press "Overnight": two episodes come. Close the app, put the phone on its charger in the evening, and watch the first one on a TV: in the morning the third is there and the first is gone, and nobody has opened the app. Turn the feature off on the server and do it once more: the next one is there, too. Do both on Jellyfin 12 and 10.11. Take a season along in a small quality and turn it on from the menu of the series, then in another quality from "Download as…": nothing comes twice. Watch the season to its last episode: the first ones of the next season come. Choose 5 and then 1, turn it off and on again, and look each time at what stays. Take one away that you have not seen, and one that you have, and mark that as not watched. Leave the phone with somebody else chosen in the evening, and the one that you watched on a TV is gone in the morning, too. Do it on mobile data: the next one waits for Wi-Fi. Look at the sheet on a small phone, on its side, on a tablet and in large texts.

### OFF-9: a child's films on the way

Whoever may only watch for so long each day (SRV-7) can take films along on one device, which an administrator chooses (PPL-10).

- On that device they have all that everybody has: downloads, smaller ones, films made overnight, the next episodes, and all of it plays without the server. What was taken along there before there was a limit plays again. On every other device nothing changes, and in no other app.
- **Without the server the device counts by itself**, by what it last heard: the minutes of each day of the week, and what was given for today. It says how much is left in the same places as with the server, and when ten minutes are left and one is. At the end the same page comes, and an episode with ten minutes left at most may finish. Music and books go on.
- The device notes when each video plays, with or without a connection. The server hears of it with the places in films. **Each moment counts once**, even with two devices playing together, a late report or a lost answer. It counts on its own day, which turns at 4 am, also when the clocks change.
- Until they meet again, the device and the server can each let somebody spend what was left. Setting the date gives nobody more time. After a restart the time the device was off is missing until the server answers. An app that is ended in the middle can lose up to ten seconds since the last save.
- A plan covers 30 days including today. When it ends, they sign out, the server takes the device away or an older plugin says it has no such feature, an open local film stops at its place within two seconds. What was watched is still told when possible. A lost connection alone ends nothing. Lifting the limit leaves the film playing. Before a film starts, and after waiting for an answer, the time of the day that it is now decides.
- Where the plan or the count is missing or damaged, films need the server until it answers. The files stay and say "Needs your server" (PPL-9).
- The device says it in a line when films can be downloaded there from now on, and when they no longer can.
- Nothing starts later, and whoever has no limit has nothing of it.

**Check:** `tool/test_plugin.sh`. Leave a tablet offline overnight before a day with no minutes and try to start an episode near its end. Nothing starts. On a day with time, lift the limit while a film plays. It goes on. Then give somebody ten minutes, sign in as them on a phone and choose it for them. Take a film and an episode along. Turn on airplane mode and watch the film: the line comes with the last minute, and the page at the end. Press play again: the same page. Set the clock a day ahead and then back, close the app from the list and open it, and restart the phone: there is no more time. As another person on the same phone, films play. Turn airplane mode off: the administrator sees the ten minutes, once, and on a TV there is no time left either. Do it again on the next day, and turn the server off while the phone tells it. Then choose another device while the film plays. The film stops, says "Needs your server" and goes on from the same place with it. Choose the phone again, and it plays without it. In Jellyfin's own app on that phone, a download is refused all the time.

## People

### PPL-1: switch between people

- What is said here about being asked again goes for devices that are shared, such as TVs and computers. On phones and tablets PHN-4 counts.
- Several people can be signed in on one device. Switching takes a few presses, from the picture of the person. That is at the start of the top bar, and in the corner of every other screen, where up from the top of the screen leads to it. Only the button for casting (CST-12) stands further out. It is only missing where something fills the screen: over a photo, a book, a video and the music. On a page that scrolls under it, it goes with the top of the page and comes back with it.
- Over a video it is in "More". The video waits while someone enters a PIN, unless others are watching along.
- With one person signed in the app opens on the home screen, except when somebody else was chosen to watch and could not sign in (CAR-8).
- The page with everyone is also where PINs are set and people are removed. On a TV the buttons for that are below, for whoever has the highlight. At a desk each person has a menu for it: a small button under them shows while the mouse or the highlight is there, and the other button of the mouse, the menu key or holding Enter open it too. Down leads to the button, and Up back. A click on a person is always them, also when the highlight is on that button. On phones and tablets, and in a small window, that page has another form (PHN-27). There someone also finds their own PIN in their profile, in the settings (PHN-35).
- A PIN is optional for each person. With a PIN, nobody gets in as that person without it, also not by signing in again without a password, or by removing them first. Someone the server has signed out can be removed without it.
- When the device has no room to keep a change to a PIN, the client says so, and everything stays as it was.
- The number keys of a remote type the PIN, and digits wherever else there is a keyboard on screen.
- Removing someone also forgets what they chose and searched for on this device. Someone the server has signed out keeps that.
- What someone did just before a switch still happens, but nobody else is told whether it worked.
- What someone has cast plays on after a switch, and nothing of it is here until they are back (CST-4). That goes for Google's code as well, which would otherwise go on with it for whoever is next.
- Whoever comes to the device later has to say who they are, as at the start. When the app was out of sight, someone with a PIN has to enter it after one minute, and several people are asked who is watching after ten. A trailer that the client opened in another app does not count for its first 15 minutes (TTL-8). When the app stayed in view, only a PIN is asked for: at the first press after ten minutes in which nobody pressed anything and nothing played, a slideshow included. While something plays, that is after four hours, because music and slideshows can go on all night. An episode that follows by itself does not start them again. Neither does leaving the app for less than that one minute. Keys, words and places sent from a phone count as presses here. What someone plays or shows from their phone does not ask, because they have signed in there. Nothing of the person before shows or sounds until then. One person without a PIN is never asked anything.

**Check:** start the app with one person, and with three. Switch with and without a PIN, from the page of a season, and during a video. Enter the PIN with the number keys once. At a desk, set a PIN for the second of three people and remove it again, once with the mouse alone and once with the keys. Point at someone, press Down, and click without moving the mouse: it is them. With a PIN, hide the app for two minutes, turn the device off and on again, and leave the app in view for a quarter of an hour, once with the first press on the remote and once with it on a phone. Do that once more without a screensaver, and leave the app and open it again at once before the first press. Do the same with one person without a PIN, and with a long film running.

### PPL-2: people the server has signed out

- They stay on the list with their name, picture and PIN, marked as signed out. Nobody else is affected.
- Choosing them goes straight to signing in, with them at the top. A password or a code lets them in without their PIN, which stays as it was.
- Someone who forgot their password can have the server write down a PIN and enter it here. That PIN is their password from then on.
- A server may refuse to change, remove or reset a password, or to sign out other devices, and so may a proxy in front of it. Everyfin then says that this server doesn't allow that, and for a forgotten password, whom to ask. It only says that a password was wrong when the server gave that as the reason.

**Check:** end someone's sign-in in the dashboard of the server while they are using the client. Sign in again and look at their PIN. Let a proxy answer `/Users/Password` and `/Users/ForgotPassword` with 403, and try all four: each says that the server doesn't allow it. Without the proxy, a wrong password is still called one.

### PPL-3: a server that does not answer, or has moved

- While the server cannot be reached, the client tries again by itself every few seconds. Switching to another person stays possible.
- A server that is still starting answers with status 503, for up to minutes. That counts as one that cannot be reached, and so do the other answers above 501.
- "Find the server" looks for it on the network. When the same server answers at another address, the client asks before it uses that address, because anything on the network can claim to be it. The new address then counts for everyone on that server, and takes the place of one at home where it no longer answers (PPL-7). Back calls the search off at once.
- The page for choosing a server looks for some at home every few seconds, for as long as it is in sight and has found none. After the first few seconds it says that there are none, and one that comes later is listed all the same. A server or the network may still be starting, and some systems ask first whether the client may look around at home (DSK-12).
- A firewall on the computer is no reason to find none, not even one that only lets answers in from those who were asked by name, such as `ufw` on Linux. In most homes every server is listed within two seconds then. Without a firewall it is there at once, as ever. Nobody is asked by themselves in networks that are no home: those of Docker, of virtual machines and of a VPN, not even where the VPN uses the same addresses as the home. When the firewall forbids asking one device, all others are still found. On Windows the servers of every network are found that the PC is in, whichever of its network cards Windows likes best.
- An address can also be entered. One that belongs to a different server is refused, with its name.
- Something else can come to live at the old address, and it refuses everyone. A sign-in only counts as ended when the answer comes from the server it belongs to, by the ID it gives without a sign-in.

**Check:** stop the server, start the client, then start the server and touch nothing. Give the server another address, start the client and choose "Find the server". Do the same from "Add someone", and see that the page for signing in stays. Put another Jellyfin server at the old address: nobody is signed out. Open the client for the first time while the server is off, wait until it says that there is none, and start the server: it is listed without a key press. On Linux, do it with `ufw` switched on and with it switched off, with `ufw deny out to` some other device, and with a VPN connected.

### PPL-4: people with an age limit

- Nothing above their limit shows up anywhere: not in lists, rows, search, genres, people, collections, similar titles or the screensaver.
- The server does the filtering, and mostly knows the person from their sign-in. The request for suggestions (`/Items/Suggestions`) is an exception: without a `userId` it answers with everything. A client that uses it always sends one.

**Check:** sign in as someone with a limit and look for a title above it by name, by genre, by one of its actors and in a collection that holds it.

### PPL-5: settings that follow the person

- What someone has chosen for themselves goes with them to every TV they sign in on: language, clock and dates, the further languages for sound and subtitles, how large everything is on a TV, the typeface, how subtitles look, what happens at intros and credits and after a long pause, loudness, theme songs, what the page of a title says of its file, the next episode, books and slideshows. It is also back after the app was removed and installed again.
- Not what belongs to the device: bitrates, sound, the picture, the screensaver, the brightness of texts in HDR, and how large everything is at a desk. Nor PINs and sign-ins, what was searched for, the tracks chosen for a series, and how a list was sorted and filtered.
- The newest change wins, setting by setting. A change is sent at once. Those from other TVs arrive when the app starts, when it comes back into view, and when the line to the server is back after an outage. A TV that was offline sends its changes then.
- Nobody is told about any of this. A server that refuses is no error: the TV goes by its own settings.
- The server keeps them in the display preferences of the person: ID `settings`, client `everyfin`, in one entry `settings` of `CustomPrefs`. Its text is JSON with `[value, milliseconds since 1970]` for each setting, with null for what the app starts with. Entries and values a client does not know stay as they are. The zoom level (`display_size`) is a number in percent, but 110 % is called `larger` and 125 % `largest`, because clients from before the levels know only these. The settings of the official apps are elsewhere and are not touched.

**Check:** change the size of the subtitles and the clock on one TV, then start the app on another where the same person is signed in: both are there. Change one of them there, bring the app back into view on the first TV, and see it change. Take the second TV off the network, change something, connect it again: the first TV has it the next time the app comes into view. Remove the app, install it and sign in: everything is as it was.

### PPL-13: finding a setting

- The settings are pages about one subject each: Profile, then Home, Display and Screensaver, then Playback, Subtitles, Music and Downloads, then Requests and Server, and About last. What a device does not have is not there.
- Where there is room for both, the list stands at the left and the page of the highlighted subject beside it: on a TV, in a large window and on a tablet held either way. A TV shows each page as the highlight comes to it. Right or OK goes over to the page, Left or Back returns to the list, and only Back from there leaves the settings. On a phone and in a small window the list has the whole width, says below each subject what is there, and opens it as a page of its own.
- On a page the settings stand in groups on a surface, each with a heading that says what they are about. What is most used comes first.
- What is on or off is a switch. What has several choices shows the chosen one at the end of its line, or below its name where there is no room for it. An arrow at the end says that something opens. So everybody sees before pressing what a press does.
- A setting whose name alone does not tell what it does has a line below it that says so, in words that need no knowledge of files or servers.
- Whoever looks for a setting and does not know its page types a word of it wherever somebody sits near the screen (PHN-35).
- Turning a tablet, a smaller window or larger texts leave people on the page where they are.
- Tab goes to the field, the open name in the list and then the page. It opens no other page; the arrows do that. A screen reader says of each switch whether it is on.
- On all platforms these are the same settings in the same groups with the same names.

**Check:** with a remote, go down the list without pressing anything: each page is there a moment later, and the highlight stays in the list. Press Right, change a switch, press Left and then Back. Do the same with a mouse, with fingers on a tablet held both ways, and with Tab in a window. Open Playback on a tablet and turn it, and make a window smaller while a page is open: the page stays. Ask somebody who has not seen it to turn off the offer of the next episode, to make subtitles larger, to hide a library and to give a child an hour a day, and count where they look first.

### PPL-6: signing in with a phone

- Where the server has Quick Connect, its number is the first thing on the page for signing in, in two groups of three. Beside it is a QR code that leads over our page `https://everyfin.org/in`. On Android, an iPhone or an iPad the camera opens Everyfin where it is installed and allowed to open the link (PHN-34). Otherwise it opens Jellyfin in the browser with the number filled in (`<server>/web/#/quickconnect?code=<number>`), after a sign-in if nobody is signed in there. One press on "Authorise" signs in the TV.
- On a computer, a phone or a tablet, a button above the QR code opens the same page in the browser there, whose password manager can do the rest. Left from the list of people leads to it. When no browser opens, the address is shown.
- The number stays in sight. The phone may not reach the server at the address the TV uses, the server may have no web client, and people with the app on their phone enter the number there.
- A number that has expired is replaced, and so is the QR code.
- The QR code can let in several people at once. Behind the number it has five more, how the ID of the server begins and the name of the device. Jellyfin's page passes over all of that and signs in one person as before. The app on a phone uses it (PHN-34).
- Beside the code stands how to use it: with any phone, with this app on a phone, or with the number.
- While several people come in, their faces and names take the place of the number. In a small window of a computer they shrink until all of them and the button are in sight. A screen reader says who is there each time somebody comes. The device goes on by itself two seconds after the last of them, or six seconds after one who was not the last, or at once with "Continue". The first one who was chosen on the phone is the one who watches. Whoever is let in later, for as long as the server keeps the numbers (ten minutes), is added within seconds, and a message says so. One person alone goes in at once. Whoever is let in by two phones is there once.
- Nobody brings a PIN along. Whoever had one on this device keeps it, because an administrator may have let them in. The one who watches is in without it this once, and is asked for it the next time. Whoever forgot theirs signs in with their password, which takes the PIN away.
- Beside that are the people the server shows to anyone (`/Users/Public`), for whoever would rather type a password. A space before or after a typed name does not count, because the keyboard of a phone puts one after every word it suggests. They have their pictures, or the first letter of their name in the same colour as in "Who's watching?" (PPL-1). When nobody here is on that server in the end, those pictures do not stay on the device.
- The same kind of QR code stands in About, for the source code. On a phone, on a tablet and in a small window a line there opens that page instead, because nobody can scan their own screen.
- Whoever is signed in on a phone or a tablet signs in a TV with "Sign in a TV", on the sheet under their face. It takes the six digits that the TV shows, on keys as large as those for a channel (PHN-22), all of them in sight at every size. The sixth digit sends the number. A wrong one says so and makes room for the next. An administrator can choose somebody else to be signed in there. The camera reads the code instead, on the same page (PHN-33).
- On a phone, on a tablet with a touchscreen and in a small window none of this comes first. There it goes by PHN-27.

**Check:** scan the TV from the couch with the camera of an Android phone, an iPhone and an iPad. Sign in through Everyfin, then without it, once with a browser that is signed in and once with one that is not. Do it again with a Jellyfin app on the phone and the number. On a computer, do it in the browser. Look at the list with someone who has a picture and someone who has none, and at the whole page in the largest size. On a phone, open the sheet under your face and sign in a TV by its number, with a wrong one first, held upright and on its side.

### PPL-12: a phone brings the server to a new TV

- A TV that is on no server shows a QR code beside the list of servers. A phone with Everyfin that reads it, with its own camera or in the app (PHN-33), asks whether both show the same number, and then who is to be in there (PHN-34). After that the TV knows every address of the server, and everybody who was ticked is signed in, with a sign-in of their own. Nobody types anything on either of the two.
- The server is that of whoever is watching on the phone. Where it lets nobody in without a password, the phone says so, and the TV gets only the address and shows the page for signing in.
- The phone says that somebody is signed in there only once the TV has the answer. If the TV does not answer, it says so and can try again.
- At home the phone goes straight to the TV, and only to an address of a home network. Where it cannot, such as with a VPN, on mobile data or in a network for guests, both meet at `https://meet.everyfin.org`. That hands on what the phone says to the TV that waits at that moment. It keeps nothing.
- Both show the same four digits before the phone says anything about its server or its people, at home too. The phone asks whether they are on the screen that was scanned, and the TV has them in large beside its code. Anybody can make a code for a device of theirs and send it to somebody as a link, but then the TV in front of that person shows no number. The name of the device is not in that question, because it comes from the code too. After "No" nothing is sent, and the TV begins with another code.
- The number comes of two parts, one drawn by the phone and one by the TV. The phone promises its own before it hears that of the TV. So nobody between the two can choose a part until both numbers are the same: they would have to guess, with one chance in ten thousand each time. After five phones the TV takes another code. A number stands for ten minutes, and the code beside it stays good, so that another phone can scan it. The number is then that of the phone that came last. When somebody goes back on the phone after "Yes", or its server does not answer, the number goes at once.
- Nobody else can read or change what is said, not even whoever runs that place or the network: it is sealed with a key that stands only in the code, and after the number with one that both have made up. The key in the code is a new one each time the page opens, comes back into view, or was used. Whoever has seen the code on the screen could read along only if they were between the two at that very moment as well.
- A phone and a TV of which one has a version from before the number do not get together. The one that is newer says that the other has to be updated.
- On a phone without Everyfin the code opens our page `https://everyfin.org/in`. It compares the number first, like the app. Then one can type the address of the server, which goes to the TV in the same way, and the TV goes on as if it had been typed there. The code stays in the browser. When there is no server at the address, the page says so and has them type it again, without another scan or number, until their number is ten minutes old. That goes for all their tries together. For that it hears where the TV waits now, and not the key in the new code: only whoever sees the screen may begin with one. When somebody chooses a server on the TV instead, the page hears nothing of it.
- That page then goes on by itself to where the server lets the TV in, as soon as the TV has a number for that. Nobody scans a second code. It does so only for the very server that was typed: the same host and folder, the same port or, without one, a usual one of Jellyfin, and never without encryption where `https` was typed. For any other, such as after a redirect, the page shows the whole address and waits for a press. The TV tells it in the same way, sealed and through the meeting point. A phone that loses its line in between, or looks at something else for a moment, still hears it: the page comes back for a minute, and the TV tries again for 20 seconds. Where nothing comes, such as with Quick Connect switched off, the page says to go on at the TV.
- A computer has the code too, but only for the meeting point: it would ask its owner whether something may come in from outside. Without a way for a phone there is no code, and the page is as before. When the network comes later, so does the code. A phone and a tablet show none, and neither does a window that is as narrow as one.
- While the page is out of sight or behind another one, nothing waits for anybody.

**Check:** take the sign-ins off a TV and start it. Scan it with the camera of an Android phone, then an iPhone, and sign in two people, one of them with a PIN on the phone. Do it again from the page "Sign in a TV". Do it with the Wi-Fi of the phone off, and with the TV on the network for guests. Each time both show the same number before anything else, and "No" leaves the TV as it was, with another code. Scan the code with two phones: the TV shows the number of the second. Scan it with a phone that has version 0.13.0, and scan a TV of that version with a new phone: the newer one of the two says what to update. Start the TV with the network off and turn that on after a minute. Do it with Quick Connect switched off on the server. Wait on the sheet, press Home on the TV, and then the button on the phone: it says that the TV does not answer. Open the TV's page again and scan its new code. Without the app, choose "No": the TV stays as it was. Scan again, choose "Yes" and type a wrong address and then the right one, with one scan: the page of the server opens on the phone, and "Authorise" there signs the TV in. Do that with a server that sends whoever comes to another address, and with Quick Connect switched off. Read along between the two, such as with `tcpdump -A`: there is no address and no name in it.

### PPL-7: one server with an address at home and one outside

- A server can have several addresses. They belong to the server on this device, not to a person. Settings > Server shows them, says which one is in use, and adds and removes them. The last one stays. Signing in at another address of a server that is known adds that one.
- An address is checked by the ID of the server that answers there. For Everyfin video the check already made by Everyfin counts too (CAR-8). There is one for each host: another one for the same host takes the place of the first, and only when someone says so. So the client never goes from `https` to `http` on a host by itself.
- With several addresses, no request goes to any of them before the server has said its ID there, at each start and each time the app comes back into view. All are asked side by side (`/System/Info/Public`, without the sign-in). The first that answers is used. One at home (no dots in the name, a name that is only used at home such as `.local` or `.lan`, or an address of a home network) may answer 0.3 seconds later than the others and still comes first. A server with one address is asked straight away, as ever.
- When the address in use does not answer, the others are asked at once and the client goes on there without a word. Questions that were waiting for an answer are asked again there. What changes something is only sent again when the server cannot have heard it, which is when there was no connection. Opening a channel is asked again as well. The server then counts two viewers of it, so when the first answer still comes, what it opened is given back (`/LiveStreams/Close`). A question without an answer for 2 seconds is reason enough to look. An address that still answers within a second is not left, because the server may only be busy.
- Nobody is moved while the address in use answers, not even home. Someone who is outside gets back to the address at home at the next start, or when the app comes back into view.
- A video, a song or a channel whose line breaks is opened at the new address, at the same place and in the same quality. If it only stops, that takes a second once the new address is known. What still plays from the old one is left alone. The line for events, pictures, books and picture subtitles follow as well. How good videos may be goes by where the server says that the client is, and that is asked again at each address.
- When the server is gone altogether, a question fails as soon as it would with one address, or at most 2 seconds later when the other addresses say nothing.

**Check:** add the address for outside at home. Take the TV to another network, or block the address at home in the router: start the client, and see "Settings > Server" say which one is in use. Block it while a film plays, while a channel plays and while music plays: each goes on by itself. Unblock it: nothing moves until the client was out of view for a moment. Stop the server: the message comes as fast as it did with one address. Enter the address of another Jellyfin server: it is refused with its name.

### PPL-8: watching without a note

- "Don't note what I watch" is in the menu of the person, under "More" over a video, and in the menu of the music. While it is on, the server keeps no place, no watched mark, no day and no count for what this person plays here, its activity log stays empty, and others who are signed in do not see what it is. Someone who may see all devices can still see that the server converts something for this one. In a group, the others see what the group watches (DEV-3). A phone that controls this device is not told what plays, the media controls of the device only say that something does (DEV-5), and what someone sends to another device is noted there (DEV-2).
- It counts for everything that plays or is read: videos, channels, recordings, music, audiobooks, books and comics. The place in a book stays where it was, too.
- Switched on in the middle, it counts for the whole title: what the server noted since it was opened is taken back, down to the day it was last played. That goes for a title that waits as well, such as one that was paused when the app went out of sight, or during an outage. What was noted of a title that is over stays. Of a film in several versions that is not possible, because the server gives the marks of one only. There, what was noted until then stays. Switched off in the middle, it is noted from there on, from the place it is at.
- This client agrees with it. Tracks chosen meanwhile go for what follows (PLY-4) but are not kept for the series, and the pages behind the video do not move on to the next episode (PLY-3). A playlist that is started meanwhile is not among those used last in a car (CAR-1). What this device learned about a file is kept, such as that it cannot play it: that belongs to the TV and names nobody. A favourite, a mark or a playlist that someone sets by hand is still set.
- A sign, an eye with a line through it, stands beside the clock in the top bar, beside the picture of the person elsewhere (and, like that, gone while a page is scrolled under it), with the controls of a video, with the song and in the bar of a book.
- It is for this person on this device, and is not stored. It ends when the app starts again, when the person changes, and after ten minutes out of view, whatever played meanwhile: when the app comes back into view, or before that when something is asked for from elsewhere, such as from a car. Only when something is still on or was left halfway, it goes on with that. So nobody loses their place for weeks.
- People with an age limit do not get it. Tags are none (REQ-4).
- For whoever builds it: a report of any kind makes the server note a title. Without reports it ends a conversion after a minute, a paused one as well. `POST /Sessions/Playing/Ping` with the `playSessionId` every ten seconds keeps it going. A channel is claimed as soon as it is open, without its title (see "Server support" in [design.md](design.md)). At the end, `DELETE /Videos/ActiveEncodings` ends the conversion, and `POST /Sessions/Playing/Stopped` with only `LiveStreamId` and `Failed`, and no item, gives back the tuner. A file that the player reads by itself needs neither. To take back what was noted, send a stop with the item and `Failed` but without the play session, so that the stream goes on, then the marks the title had before (`POST /UserItems/{id}/UserData`). The day can only be emptied with `DELETE /UserPlayedItems/{id}`.

**Check:** switch it on and watch ten minutes of a film that the server has to convert, five of them paused. Look at the dashboard of the server from another device meanwhile. Stop: the film is not under "Continue watching", and its page looks as before. Do the same with a channel, a song and a book. Start an episode that was left halfway, watch a minute, switch it on: the old place is back. Do it again, but hide the app and come back before switching it on. Close the app, start it: the sign is gone. On a phone or a tablet, switch it on, play a single song, leave the app and come back after more than ten minutes, when the song is over: the sign is gone. Do it as someone with an age limit: it is not offered. Do it as someone with a blocked tag: it is.

### PPL-9: how much time is left today

For whoever may only watch for so long each day (SRV-7). Everybody else sees nothing of it, and the client asks the server nothing more for them.

- How much is left stands beside the clock at the top of the first screen, and on phones below their face. It is right again after each video, after a cut of the line, and every five minutes, as they may watch elsewhere.
- The page of a title says when it does not end today: "This takes 2h 10m. You have 48 min left today." It counts from where somebody goes on, and an episode that may finish is no reason. When the time is over, it says that, and when there is more.
- When ten minutes are left and when one is, a line stands over the film for ten seconds, in words of the client and not in those that the server sends to other apps. The film goes on. From a quarter of an hour on, the controls say as well how much is left.
- The last episode that may finish is announced as that. The next one then neither starts by itself nor is offered.
- **At the end there is a page in the place of the film**, and never "Your account isn't allowed to play this": that it is over for today, when there is more, and which film waits where it was stopped. The same page comes for whoever presses play after that, in any way.
- As soon as there is more time, that page says so by itself, with the highlight on "Keep watching". One press goes on from the same place. Nothing starts on its own, so that nobody's time runs while they are gone.
- Downloads of films and episodes are not offered, those of music and books are. What was taken along before there was a limit stays on the device, where it can be removed, and says "Needs your server": it plays from there, which counts it, and without a connection not at all. Once there is no limit any more it plays from the device as before. All of that is otherwise on the one device that an administrator has chosen for them (OFF-9). Neither is it offered to have nothing noted (PPL-8), and whoever had that on before is noted again.
- Nothing starts later because of it: the client asks how much is left once everything on the first screen is there.

**Check:** give somebody five minutes on the page of the plugin, and sign in as them. Look at the first screen, at the page of a film and of an episode. Play the film: the line comes with the last minute, and the page at the end. Press play once more, on another title and on a channel: the same page. Raise the limit meanwhile, or wait for the next minute: "Keep watching" has the highlight, and goes on where it was. Do it with the end of an episode, too: it finishes, and then the page comes instead of the next one. Then sign in as somebody without a limit: nothing of it is there.

### PPL-10: screen time for children

Whoever looks after a server sets here how long the others may watch (SRV-7), without a computer. Only administrators see it, and only on a server with the plugin.

- It is "Screen time for children" on the page of the server in the settings. Once somebody has a limit it is behind one's own face as well, on every device.
- Everybody who can have a limit is there, with how much they have watched today and how much is left. It goes on by itself.
- "15 more minutes" is the first thing on the page of a child, and one press does it. It is for today alone. What was given can be taken back there.
- Below that is the time for every day, and for each day of the week that has another: from nothing up to six hours, or no limit. What is chosen counts at once, and nothing on the way there does.
- **"Downloads" chooses the one device on which they can take films along** (OFF-9), or none. It is there for whoever has a limit. The phones and tablets on which they have opened the client are the choices, by the names that Jellyfin has for them, with when each was last used. Before there is one it says how to get it there. They can change it at once. Until each previous device confirms it has no plan or its plan ends, the page and the app say until when films may still play there without the server.
- A child who waits in front of the TV sees within a second that there is more, and goes on with one press (PPL-9).
- **At their TV:** an administrator who has signed in there and has a PIN gives 15 minutes more on the page that says it is over. The child stays signed in, and nothing else opens with that PIN. Without a PIN nobody is offered.
- When somebody else has changed the same meanwhile, it says so and shows what is there now. When the server does not take something, what was there before comes back.

**Check:** as an administrator, give somebody one minute for today's day of the week, on a phone. Have them watch a film on a TV until it is over. Press "15 more minutes" on the phone: the TV offers to keep watching. Take it back, wait for the end once more, and give them more at the TV with a PIN. Set another day, no time at all and no limit. Do it all with a remote, a finger and a mouse. Choose a phone for their downloads. Take it offline and choose another. Check the date and time shown in the app and on the page, then bring the phone back and check that the warning goes. Sign in as somebody who is no administrator, and take the plugin away: nothing of it is there. Without a limit for anybody it is in the settings alone.

### PPL-11: picking for several people

People who sit together in front of one device, each signed in on it, get films and series that suit all of them, on a server with the plugin (SRV-9).

- "Pick for us" is a sofa right after one's own face in the line at the top, and the first option in the menu of that face. Across the room it is also below the faces on "Who's watching?", for the one who has the highlight. It is there only when the server offers it and a second person of the same server is signed in on the device.
- **From the button to the first films is one press.** Whoever was there the last time is ticked already, and it looks at once. Only somebody with a PIN is not: they press their face and enter it, once each time.
- As long as nobody has chosen anything together, somebody is ticked only if there is just one other person, without a PIN.
- Whoever is signed in is always there, because it plays in their name. Pressing their face says so.
- With a remote or a mouse there are five films next to each other. OK plays the one with the highlight, and its name, facts and picture are above and behind it. "Others" brings the next five at once, and from the end it goes on with the first ones. Holding OK opens the menu of the film, which plays the same version as OK does, also on another device.
- With a finger they are pulled past one by one, without an end. The picture opens the page of the film, and the button below it plays. When no more of them come, a card behind the last one says why and tries again.
- Films or series, and how long it may be, have one button each. A film stands there with the length of the version that will play, and a series with the length of its first episode.
- It says why something is there only when it is a genre that all of them watch.
- It says for whom it will count before anybody presses play: for all of them, for one alone while it plays on another device, and for nobody while nothing is noted (PPL-8).
- **If somebody has a limit**, it says that one of them has that much time left today and that nothing here takes longer. It never says who.
- Seen to its end it counts as watched for all of them, also when it was started from the page of the film and also after a trailer. The next film and the next episode do not. If another version plays than one that suits all of them, it says that it counts for one alone. It says so too when the server does not count a film for all of them that was started from its own page, such as after a night in which the device slept.
- It counts for those who are ticked when the film begins. Whoever ticks somebody else or leaves the page before the server has answered has changed their mind, and nothing plays.
- Back from a film it is where it was. What was begun or marked as watched, here or on its own page, is gone from it, and what is left of the time is asked anew.
- When the server does not answer, it says so and can try again. After it has started again, there are others without anybody doing anything. While the page of a film is open, or a film from here plays, it does not forget who is there.
- Nothing is asked of the server for it until somebody presses the button.

**Check:** with a remote, a finger and a mouse, on a server with the plugin. Sign in as three people on one device, of whom one has a PIN and one a limit of 55 minutes. Press the sofa, tick the others and play a film: the next time they are ticked, but for the one with the PIN. Look at "Others" until the first ones are back, at series, and at each length. Tick the one with the limit: everything is shorter than 55 minutes, and the page says why. Play something and go to its end: each of them has seen it, in the official app too. Do that with another film and stop it in the middle: nobody else has. Start one from its own page. Open the page of another, wait for three quarters of an hour, and start it there: it still counts for all of them. Tick somebody while the line is away, untick them, and try again: what comes is for those who are ticked. In a hand, turn the line off and pull past the last film: the card behind it tries again. Start the server again while the page is open and press "Others". Then sign out all but one, and take the plugin away: the sofa is gone.

## Getting around

### NAV-1: every library can be reached

- The top bar scrolls when there are more libraries than fit. The chosen one is always fully visible, and so is the picture of the person, which leads to the others.
- Down from it goes to whatever stands right below: the row of tabs in a library that has one. OK goes straight to the content.

**Check:** with 14 libraries, move to the last one and back. From the last one, press back and then up: "Home" is highlighted and in view. From the middle of the guide, get to the recordings without going back up the list.

### NAV-2: the home screen someone chose

- Shows the rows they chose, in their order. The choice is kept on the server, so it is the same in every client and in the official apps. Libraries they left out of the rows stay out, and hidden ones are gone from everywhere but the settings and the search.
- Someone can have "Continue watching" and "Next up" in one row, which then stands where the first of the two was. It has films, videos and episodes, never whole seasons. A series is in it once, with the episode that was started before the one that is next. What was watched last comes first, by the last episode watched of each series. How long ago a series may have been watched counts here too. The official apps cannot do this and keep their two rows, so the choice is off at first and belongs to the clients that know it.
- With the plugin, "Remove from Continue watching" keeps the place and the watched marks. A film, an episode or a whole series stays out of both rows in every app for this person alone. The menu says when it is the whole series. Playing any version of a film brings it back. Playing an episode brings it and its series back. The series page still says which comes next. On a phone, tablet or computer a short message offers Undo only for a change just made.
- The title goes at once, also from the top of the page and the rows kept for the next start. The rows fill up again without taking the highlight away. In the combined row another episode of the same series can take its place.
- Without this feature a title left halfway can still be taken out by forgetting the place. The menu says so. The app waits to hear from the server before it can forget anything. If the question fails the place stays.
- A collection, playlist or genre gets a row of its own from the menu on its card, also on the card that shows all of a genre. The row starts at the bottom, and the settings move it anywhere between the others. A song in a playlist starts the playlist there, also when others have come before it in another client since. One that has left the playlist plays alone. These rows are kept beside those of the official apps, which do not show them. They take a new name by themselves. Once what they show is deleted, or no longer allowed, they go without a word.
- Someone can have suggestions below all other rows: films and series in turns, like those they watched last, with the reason in the title. Nothing they have seen or started is among them, no title is there twice, and a row with fewer than three is left out. They come after everything else on the page has loaded, and stay the same for the day, also when the client starts again. Libraries that are hidden or left out of the rows have no part in them. They are off at first, because this is another choice the official apps do not know. The suggestions of a library with series have such rows too.
- The official apps can have the libraries themselves as a row, as pictures or as buttons. Where all of them stand in the line at the top (PHN-14), such a row would say the same again, so it is left out there and the settings say so. The choice stays as it is, for the official apps and for a phone, where the bar has no room for all. A home with nothing else in it keeps the row.
- Rows with nothing in them are not shown. A row that could not load leaves the others alone.
- When something changes, only the rows it belongs in load again. Every row and the page stay where they were, with the highlight on the same title.
- Nothing on a page reloads while a video plays over it. It catches up afterwards.

**Check:** change the rows in the web client and open the app. Put the libraries first there: they are not in the rows on a TV and in a large window, and are on a phone. Stand on the tenth title of the third row, mark a film as watched in the web client, and see that the highlight does not move. Finish an episode, and see the next one in "Next up". Put both rows in one, stop in the middle of a film, then finish an episode of a series: the next episode comes first, then the film. Hold OK on a collection and put it on the home screen, move it to the top, and find it there on another device. Rename it in the web client, then delete it, and go back to the home screen each time. Do the same with a playlist of songs, close the client, move its last song to the top in the web client, open the client and press the second card at once: the song on that card plays. Turn on the suggestions, close the client and open it again: they are the same, and the rows above did not wait for them.

**Check:** open the menu before the first page has finished loading and take a film out from the middle of the row. The next card keeps the highlight. Close the app straight away and open it with a slow server. Check the top of the page and the rows. Look in the official app at home and in the library as the same person, then as another. Take the film out again from its own page and check that there is no Undo. Play a different version and stop it. Take one of two started episodes out, then the whole series. Undo it, take it out again and play another episode. Try with the rows together and apart.

### NAV-3: the highlight is always somewhere

- There is always something highlighted, also while a page loads, when it is empty, and when loading failed. Coming back to a page puts it on what was opened from there. After an episode that was played, that is the one to go on with (PLY-3).
- A row starts at the title it is about, such as the episode to watch, with the highlight in sight, however far along that is. It comes back at the title the remote was on last, also when it had scrolled away and has to load again. The episodes of each season have a place of their own.
- What loads or changes behind another page, a menu or a question never takes the highlight from it.
- Whatever failed to load says why, and OK tries again. Rows, lists and pictures try again by themselves while the server cannot be reached, each on its own, also when the others are there.
- OK pressed twice in a row opens a page once. The second press does not count for the page it has opened, such as for its button to play. That goes for the person chosen in "Who's watching?" as well. Whoever goes on pressing means it, and typing with the keys on the screen is never taken for a double press.
- On a TV from Samsung or LG, Back never closes the client by itself. Where there is nothing left to go back to, it asks first. On Android TV it leaves there without asking, as every other app does (ATV-1), and on a computer it does nothing there (DSK-1).

**Check:** open an empty library, one with filters that match nothing, and one while the server is off. Turn the server on again. In each case go down, up and back. Unplug the server while a long list and its pictures load, plug it in again, and wait. On a Samsung TV, press back on every screen until it asks, also on "Who's watching?". Open a series whose next episode is the eleventh: the row of episodes starts there. Go on to the fourteenth, down until the row is gone, and back up. Look at another season and come back. Press OK twice quickly on a film: its page opens and nothing plays.

### NAV-4: the search

- Looks for everything at once, in a row for each kind. Of a programme on TV only the next showing is listed.
- From a library it first looks in that library, and "Everywhere" is one step away with the same words.
- Before anything is typed it offers earlier searches, which stay on the device and belong to the person, and some titles.

**Check:** search for part of a title from a library that does not have it, then everywhere. Switch to someone else and see that the earlier searches are theirs.

### NAV-5: names that are too long

- A name that does not fit under its card ends in dots. Under the card with the highlight it runs past once someone has rested there for a second: slowly to its end, where it waits a moment, and back to its start. After that it is still again. The line below it, such as the name of an episode, does the same, and so does the highlighted choice of a menu: the name of a file or a track says what it is at its end.
- Above the rows of the first page a long name takes the room beside it, as far as the picture behind it is dark, which is seven tenths of the page. It gets smaller before it is cut off, and a very long one has two lines. Nothing below the name moves because of it when the highlight goes on. With a finger, and in a narrow window, it goes on in more lines: three on a phone and on a tablet held upright, and two on one that lies on its side. On the page of a title it stays within the dark part of the picture as well, and has up to three lines there. A phone has room for every line of it.
- On a phone a name begins the higher up in the picture, the more lines it has. It brings a shade of its own there, so that each line can be read over a white picture too.
- Only what does not fit moves, and only where the highlight is. A name starts where it is read from: one in Arabic at the right, also in an app in English.
- Nothing moves with a screen reader, or when the device asks for less movement.

**Check:** rest on a film with a long name in a row and in a library, and read it to its end. Go to the next card halfway: the first one shows its start again. Stay on a card for a minute and see that nothing moves any more. Search for subtitles and rest on a result with a long name. Do the same with the screen reader on. Highlight a film with a short name on the first page, then one with a long name and one whose name is a whole sentence: each is there whole, and the line below it stays where it is. On a phone and on a tablet, both upright and on its side, have a film with a long name and a bright picture first under "Continue watching": every line of its name can be read, there and on its own page.

## The simple home page

### SIM-1: six places

- Where the server offers it, Settings has a switch for the simple home page. It belongs to one person. The first time, place 1 is Carry on and the other five are empty. Above the six are a greeting, the date and the time. With several people on the device the greeting opens the choice between them. Everything fits without scrolling, in two columns on an upright phone and three elsewhere.
- OK, a tap, a click or the number of a place starts what is there, where the person left it. An empty place opens Everything else, as does 0. A place can say who put something there, with their picture and a few words, until the player accepts the choice. An intro counts. On another device or in a group, the message goes when the request is accepted, even if the film later fails to load. A watched film stays. Something gone or no longer allowed leaves its place empty.
- The six places from last time stand at once. Kept titles appear only after Jellyfin has confirmed that the person may still see them. A title on the device still needs that answer. A late answer cannot undo a change, even when only the words have gone. After a server is restored the places follow its copy. A change comes when the page is in front again or within about a minute there. Only the place that changed fades, and only when the person has finished pressing. The highlight stays. With less motion there is no fade. Away from the server, what is on the device comes first. With nothing to show, the person can try again, find the server or switch person.
- When a helper turns the page on or off, the person gets the new first page wherever they were. It waits until they have finished pressing and nothing is playing, even on pause.

**Check:** turn it on, fill the places and open the app again with a slow server. At each zoom read all six and 0. Listen for "1, Spring, 24 minutes left". Change a place from another device during a press and while a film plays. Open a new arrival with an intro while an old page is on its way. Decline to replace a film on another screen, then tune in to a new channel there. Check which message remains. Restore an earlier copy on the server and open the same greeting again without restarting the app. Try a moved server with and without downloads. Switch the page from elsewhere while in Settings, while holding a button and with a film paused. Turn it off and start again. With it off or no plugin the usual first page asks nothing more.

### SIM-2: everything else

- The buttons at the top show the kinds of library this person has. Search and Settings stay in place while the list arrives, even if it is empty. While music plays, they leave the corner to its sign. Libraries of the same kind come together, from A to Z, in rows of four large pictures or two on an upright phone. More come as they are reached. Channels start live. Search has the usual choices and large pictures. Settings is last.

**Check:** give someone two film libraries and a library of books. Check that Channels is absent. Find a film from each library, scroll past the first answer and search for a book. Give them live TV and open a channel. With a slow server, highlight Search and let the list arrive. With no libraries, turn the page off in Settings. Play music and go from the first button to Settings, on a TV and in a window at 80, 100 and 125 percent. Try the numbers away from the six places.

### SIM-3: one title

- A film has its name, length, year, story, Watch and Keep on my home page. Keeping it waits for the server to confirm what is there, then shows the six places and says what would make room. Keeping a title in its own place needs no warning. A series also has Episodes, with a button for each season and a picture for each episode. Back goes one step towards home.

**Check:** keep a film in an empty place. Keep it there again. Try a different full one while the titles are still on their way. Cancel, then change it from elsewhere before agreeing. See the newer choice. Pick a season and play an episode with OK.

### SIM-4: while it plays

- OK or pause shows the time left and buttons for Carry on, Subtitles, Start again and Home. Subtitles start in the person's language, off, on or large as set for the page. A change here is for this video. Left and right move between the buttons and stop at the ends. With the buttons hidden they jump in the film. On live TV there are just Subtitles and Home, and up and down change channels. A channel that is paused, as it is after a visit to the TV's start page, has Carry on as well. Back goes home, including when a helper started the video.

**Check:** start a film halfway through, jump, pause, change the subtitles and start again. With the screen reader on in a browser, pause and go from Carry on to Home with three presses of Right. Go home and start a series. Check the skip offer, the next episode and the question after long watching. Change channels, visit the TV's start page, carry on and go home with Back.

## Titles and lists

### TTL-1: choose before playing

- A film or episode with several versions, audio tracks or subtitles offers them on its page. What nobody chose is left to the server, which knows the languages of the person, but for the two points below. The page of an episode shows what was chosen for its series (PLY-4).
- In a list of tracks, here and during the video, those in the languages of this person and in the language that is on come first. None is hidden. Audio that the server has to convert says so, and so do subtitles that it draws into the picture.
- A track is called by its language and by what makes a difference to people: "English, 5.1", "German, forced", "English, for the hard of hearing", or a title given in the file, such as "English, Commentary, stereo". The second one that would be called the same is "English (2)". How a track is made (SRT, PGS, a file of its own) stands small beside it only then, and otherwise in "Playback information" and "About the file". It is the same name and the same order on the page of a title, during the video, on another device, on a Chromecast and in what is downloaded.
- Each version has tracks and a resume point of its own. Choosing another one forgets the tracks that were chosen, and "Resume" goes on where that version was left.
- The page starts with the version that was watched last.
- When nobody chose the audio, and the server's own choice is surround sound that it has to convert, a track in the same language with as much surround sound that this device plays by itself comes first. The page shows it from the start. A commentary or a description is never taken, and neither is a track without a language. What someone picked for this video before stays.
- When nobody chose a version and none was left halfway, and this device cannot show the picture of the main one, the largest version it can show comes first. It has to be the same film: another cut, or one in 3D, is never taken.

**Check:** take a film in two versions with several tracks each. Choose a track, then the other version, and play. Leave it halfway, open the page again, and see that both the version and the place are right. Take a film with 30 subtitles and one with DTS or TrueHD, and look at the lists. Take one that has TrueHD first and Dolby in the same language, and see that Dolby is shown and heard. On a TV without 4K, open a film in 4K and 1080p, and see that it starts with 1080p. Take a film with two English subtitles, forced ones and a commentary, and compare the names on its page, during the video and on another device.

### TTL-2: the menu of a title

- Holding OK on a title opens its menu, wherever that title is shown. It opens at once and fills up when the server has said what is allowed.
- It only offers what this person may do with this kind of title. When the server refuses all the same, the client says so and nothing on the screen changes.
- After a change every page and row shows it, also those further back, and the highlight stays where it was. When the title itself is gone, the highlight goes to the one after it.

**Check:** hold OK on a film, a series, an episode, a person and a playlist, as an administrator and as someone who may only watch. Mark something as watched from a row and go back to the home screen.

### TTL-3: deleting

- Asks first, with the name of what goes and how many files that is. The highlight starts on "Keep".
- The server deletes every version of a film together, so the question says so.
- The page of what was deleted closes by itself.

**Check:** delete a film with two versions from its own page. Press OK twice without looking and see that it is still there.

### TTL-4: episodes that are not there

- Missing episodes are marked, with the day they come out when that is still to come. They cannot be played, and are skipped when a series plays on.
- A series whose first episodes are missing starts at the first one that is there. One that was watched to its end starts there again, and at a special only when it has nothing else.
- A series in a collection starts there as well when the whole collection is played. In a library or a genre that is played, the specials of each series come after its last season. Asked for all episodes by name, the server puts them first.

**Check:** open a series with a gap in a season and an episode that has not aired yet. Play the episode before the gap to its end. Mark a whole series with specials as watched, and press play. Play a collection and a library that begin with such a series.

### TTL-5: playlists

- Playing starts at the chosen entry and goes on in the order of the list.
- The same title can be in a list more than once. Moving or removing one of them leaves the others alone. The server cannot tell them apart, so the client takes all of them out and puts each one that stays in its place again.
- A list can hold titles that the person changing it may not see. They stay in it, for everyone who can see them. So the client never writes a whole list: the server would delete what is hidden from the person who writes it.
- Entries are moved with the arrow keys. Back puts the entry where it came from.
- Someone who can see a list but not change it is not offered any changes. Only its maker can share it with people one by one.

**Check:** put a song in a list twice, move the second one to the top and remove the first. Share a private list with one person, let them change it, then take that back. Do the first again as someone with an age limit, in a list with a film above it between the two, and see as its maker that the film is still there.

### TTL-6: collections

- What is in a collection is shown and played in the order of the collection. When there are several kinds of titles, each has a row of its own.

**Check:** give a collection an order of its own in the web client, with films and a series. Look at it and play it.

### TTL-7: long lists

- A list of 10,000 titles opens as fast as one of a hundred, and holding a key moves through it without waiting for pictures.
- The letters beside a list are reached with right from its last column. They follow the name without "The", as the server sorts it. In the order of names, a letter goes to its first title, also from Z to A, and the whole list stays there to go on in both directions. In any other order, and where folders come first, it shows only the titles with that letter, and choosing it again shows everything.
- A random order stays the same while scrolling and while going to a title and back. "Play all" plays the order on the screen.
- Lists of films and series can pick for someone who cannot decide. "Surprise me", beside "Shuffle", opens the page of one title at random, within the filters that are on. What this person has not seen comes first, and it is never the same title twice in a row.
- The order and the filters of each library are remembered. The order is shared with the official apps. A filter that is on is always visible, and an empty list offers to clear it.
- Choices such as genres and years come from what is in the list. The server only knows the years and age ratings of one library at a time, so a list across libraries asks each of them.

**Check:** choose M beside a large library, press left, and go up into the titles with L. Turn the order around and do it again. Sort by rating, choose M, and choose it again. Sort a large library at random, go down fifty rows, open a title and go back. Sort by rating, leave the app and open it again. On the page of a studio, filter by year. Filter films by a genre and have yourself surprised five times.

### TTL-8: trailers

- The page of a title has a button for its trailer. It plays the one on the server, if there is one.
- Otherwise it opens the first one on YouTube, in the YouTube app of the device or else in its browser. Android TV has the app only, and opens no other page either. Nothing goes there before someone presses the button. When nothing opens, the client shows a short address to type on a phone.
- On a device where the client cannot open other apps there is no button, only the address in what the page has to say about the title.
- Whoever comes back from such a trailer within 15 minutes is not asked for a PIN, or who is watching. When nothing opened, going away counts as usual (PPL-1).

**Check:** press the button of a film with a trailer on the server, and of one with a link only. Watch the second for two minutes as someone with a PIN, go back, and press a key. Then go home and play something else: nothing of the page with the trailer is on the screen any more. Press the button without the internet.

### TTL-9: what the file is

- The page of everything that has a file says what that is, in small labels between the facts and the buttons: films, episodes, videos, music videos, recordings, trailers and audiobooks. A series, a season, a collection and an episode that is not there have none. Neither have cards and the heading of the first page.
- In this order, each only when the server says so: the size of the picture ("4K"), its codec ("HEVC"), its kind of HDR, the sound ("Dolby Atmos 7.1", "AAC Stereo"), how many subtitles there are or the language of the only ones, the kind of file with its bitrate ("MKV · 25.9 Mbps"), and "3D".
- It is about the chosen version, and not about what this device makes of it. The sound is the one that would play. Whoever chooses another version or another sound sees that there at once.
- The kinds of HDR are HDR10, HDR10+, HLG and Dolby Vision. With several in one file it is Dolby Vision, whatever else is inside. "HDR" alone is for files that are HDR and break the rules of their kind, and for servers that do not tell the kinds apart. A film in 3D is called that, and never HDR for it.
- Atmos and DTS:X are only named when the server has found them in the sound. A title that says so is not enough.
- An album says what all its songs share: "FLAC", "24-bit / 96 kHz", and the bitrate if it is the same for all to the kilobit. An audiobook says the same of itself.
- HDR has a colour of its own, and so has sound from Dolby and DTS. They stay the same whatever colours the icon has. The words can be read on every picture.
- It is one row. On a page as narrow as a phone upright a video has two: what is seen, and what is heard. What does not fit is left out, first the kind of file, then the subtitles.
- Their place is there from the start, so nothing below moves for them when the server has answered. Only where it knows nothing at all of a file, that place goes again on a phone. They take no question of their own.
- They are no buttons, so the highlight never stops on them. A screen reader says them as one sentence, with what did not fit.
- "Picture and sound quality", in the settings under Display, turns them off for this person on all devices. Then the line of facts has one word for the size of the picture and one for its colours, as "4K" and "Dolby Vision".
- About says which kinds of HDR the screen of this device shows.

**Check:** open a film in each kind of HDR, one with Dolby Vision and HDR10+ in one file, and one in ordinary colours. Choose another version of a film that has two, then another sound. Open a film with Atmos, and one that has the word only in the title of its sound. Open an album in FLAC, and one with songs of two kinds. Do it on a TV, on a phone upright and with the largest texts, on a slow line, and see that nothing below the labels moves. Turn them off and open the first film again. Compare the line in About with the specifications of the device.

### TTL-10: the page of a person

- It has everything they are in or made, in a row for each kind: films, series, episodes, videos, songs and books. The songs are there for composers and others from the notes of music, who have nothing else. Whoever the search finds has more than a name.
- Play and Shuffle take what there is to watch, and for someone who only made music their songs. There is no Shuffle for someone who only wrote or read books.
- When nothing of theirs is on the server, or not where this person may look, one quiet line says so. It comes once that is known, and not while the page still looks.

**Check:** search for the composer of an album and open them: their songs are there. Shuffle them, and choose one. Take the music library away from this person and open the composer again: the page says that there is nothing. Do it on a phone and on a TV, where the highlight stays on the buttons.

### TTL-11: more of the same kind

- The page of a film, a series, a music video or a book ends with "Find more": a row of its genres, then its studios, then its tags, 24 at most. Each is a card with its name on the picture of another title that has it, and below that what it is and how many titles have it. Select opens all of those.
- What only this title has leads nowhere, so it is left out. Two cards share a picture only when there is no other.
- It is asked for once someone goes down the page, or at once where the page shows all it has without that, and a few at a time. Without an answer the row is not there.

**Check:** go to the end of a film with several genres and many tags, on a TV and on a phone, and open a genre and a tag. Look at a title with a tag that nothing else has. Open a page on a high window where everything fits.

## Finding a title quickly

### FND-1: the number keys as letters in the search

On every TV whose remote has number keys.

- In the search each number key stands for the letters that a telephone has on it, from 2 for a, b and c to 9 for w, x, y and z. One press for each letter is enough, so 3 2 7 5 finds "Dark". A digit counts as itself as well: 1 9 1 7 finds "1917", and 8 6 4 5 3 "8 Mile".
- What fits is there with every press, before the server is asked. First comes what is called just that, then what begins with it, then what has it in a later word. Where titles fit equally well, those that this person is in the middle of come first, and then the most played. Articles, spaces, accents and other signs need not be typed. 0 is a space too, but before the first word only a zero.
- The line says in letters what the keys most likely mean, and the words that they can mean as well are beside each other below it, to be chosen.
- Back takes the last one away while somebody types like that. OK goes to what was found. Letters from the keys on the screen and digits can be mixed, and digits go on typing while the highlight is on what was found.
- A moment later the server adds below what this device does not know by name, such as episodes, songs and what descriptions say. What is there already stays where it is. What fits to no name, or is in another alphabet, is left to the server.
- **Which of the two digits are:** in the search the keys on the screen turn into nine with the letters on each at the first press, and letters appear in the line above. In live TV it is a box with a number, a channel and its logo (LTV-1). A digit in the search never leads to a channel, and one in live TV never types a letter.
- The names come by themselves, half a minute after the start, and wait for as long as a video plays or the app is out of sight. Whoever opens the search earlier has them earlier, and a video that they begin then makes the rest wait as well. The start, the pages and a video are as quick as without them.
- A title that arrives can be found a minute later, and one that is gone from the server goes from here too.
- The names are those of one person on one server, in a file of their own, which goes when they sign out. When what they may see changes, all names go until the server has sent new ones, and so does everything that the search has found, also while somebody chooses from it. It is searched for again at once. Somebody with an age limit, with blocked or allowed tags, or with libraries that they may not see, gets no name on the screen that the server has not just confirmed for them.

**Check:** on a TV with number keys, open the search right after the start and type 3 2 7 5, or the digits of a title that is there. Take one away with Back. Choose another word above the keys, and go on with letters. Type the number of a channel in the search, then the same in the guide: titles here, the channel there. Add a film on the server and find it. Give somebody an age limit while the app is open and type the digits of a film that they may no longer see: nothing has its name, not for a moment. Do it again while such a film is highlighted among what was found: it goes. Press 0 first, and then the digits of "007". Sign them out and look for their file. Do it in a library of 20,000 titles, and start a video while the names still come: the server is asked for no more of them until it is over.

### FND-2: the same with nine keys on the screen

For remotes without number keys, such as those of Apple TV and LG, and for whoever likes that better.

- A key below the letters turns them into nine large ones with their letters on them, and back. It opens as whoever used the search last had it. Two steps lead from the middle to any key.
- On an Apple TV the nine keys are there from the beginning, below the line. The line opens the keyboard of tvOS, where one can also speak (APT-3).
- Keys that lead to no title are faint, with letters as well as with nine keys. They still type, because the server may know more. For somebody from whom the server keeps titles none is faint: that would tell them that there is something.
- The rest is as with the keys of a remote (FND-1).

**Check:** with the arrows and OK alone, find a film with a long name with the letters and then with the nine keys, and count the presses. Leave the search and come back: the keys are the ones that were used last. Type two letters that begin nothing: the ones after them are faint.

### FND-3: the search by voice

On phones, tablets and TVs with Android, on an iPhone, an iPad and a Mac.

- A microphone stands beside the line across the room, and in the field on a phone or at a desk. It is only there where the system lets an app listen and has somebody who turns speech into text. So there is none on Fire TV, whose own microphone button Amazon keeps for itself, on Samsung and LG TVs, on Linux and on Windows. On an Apple TV the keyboard of tvOS listens.
- The device listens only after a press on it, and shows that for as long as it does. It stops by itself after the last word, on "Done", on Back, and when the app goes out of sight.
- The page says who turns it into text, and whether it stays on the device or goes to somebody. That is there before the first word, and nobody but the one named there listens, also when somebody has chosen another in the settings of the device since the search was opened.
- The system is asked for the microphone at the first press and never before. After a no everything is as it was. When the system no longer asks, the page says so and leads to its settings, and it listens as soon as somebody comes back with a yes.
- What plays pauses for that and goes on afterwards. Another device that plays does not.
- What was said stands in the line, and the highlight goes to what it found. A name that was heard a little wrong finds its title: "paper satelites" finds "Paper Satellites".
- When nobody said anything or it could not be turned into text, the page says which of the two it was and listens again on OK.

**Check:** press the microphone for the first time and say no: the search works as before. Press it again, say yes and then the name of a film. Say one that is easily written in another way. Say nothing. Do it without internet. Press Home while it listens: the sign of the system for the microphone goes out. Do it while a song plays: the song waits and goes on. Look at a device without anybody who understands speech: there is no microphone. On an Android device with two such apps, open the search, choose the other one in the settings and come back: the page names that one.

## Finding what is not there

With Seerr, which whoever runs the server sets up beside it, people ask for films and series that the library does not have. Clients call it "Discover" and "Requests"; the name Seerr appears only where it is connected. A client reaches it in one of two ways: through the server (REQ-15), or by itself (REQ-1 to REQ-3).

### REQ-1: nothing without it

- Without Seerr there is one row in the settings, and nothing else: no page, no row, no button, and no question to any address before someone opens that row.
- It needs no plugin on the Jellyfin server and never a key of the administrator. With the plugin, one administrator can connect it for everybody (SRV-5, REQ-15).
- Someone can leave it for themselves or for everyone on the device. What was requested stays requested. Who left it for themselves only comes back by connecting themselves, also after somebody else has left for everyone and connected again.

**Check:** sign in on a server without Seerr and watch what the device asks for: nothing goes to port 5055. Connect, then disconnect for everyone, and start again.

### REQ-2: connecting without typing

- The client looks at port 5055 of the host of the Jellyfin server and of the address that server gives for itself, over http and https, and offers what it finds. Only otherwise does someone type an address.
- It signs in through Quick Connect and approves the code itself, with the sign-in of the person who is active. Nobody sees a code. When Quick Connect is off, or Seerr is older than 3.4, it asks for the Jellyfin password once and does not keep it.
- Afterwards it checks that the account there belongs to this person on this server. A service that is not Seerr, one for another kind of server, and one for another Jellyfin server each get their own message.
- The address belongs to the Jellyfin server on this device. When it no longer answers, the client looks once more on the host of the server, and an address can be entered without disconnecting first. One that someone typed is kept then: what is found on the host of the server only stands in for it, until it stops answering or the app starts again.
- An address copied from the browser is good enough, whichever page of Seerr it is of.

**Check:** connect on a server with Seerr without typing anything. Turn Quick Connect off and connect as someone else. Enter the address of a Jellyfin server, and that of a Seerr that belongs to another one. Copy the address of Seerr's page to sign in at. Connect at an https address, start the app once while only the one at home answers, and once more with only the https address.

### REQ-3: everyone is themselves

- Session, rights, limits, requests and everything loaded belong to the person. After switching, nothing of the one before is on the screen. An older answer about who is signed in cannot switch them back.
- When a session has ended, the client signs in again by itself, once, however many questions were waiting. Seerr says the same for an ended session and for a missing right, so the client asks who it is before it says anything. When Seerr is reached over http, it does so only while the server is reached on the same host and over http too. Otherwise it asks the person to sign in again, because on another network a stranger may have the address that Seerr has at home.
- Others on the device are signed in by themselves only when Seerr is on the host of the Jellyfin server, and not over http when that server is reached over https. Everywhere else each person agrees once, because whoever answers there could take over their account.
- Signing out or removing a person ends their session there and deletes it here. A session is never sent to another address and never stands in a report. Over http it is only sent where the server itself is reached, or once a question without it has shown that Seerr answers there.
- What one person asked for is never reported to the next one, also when the answer comes after switching. A message that is on the screen while switching goes with them.

**Check:** request something as one person, switch to another, and look at the page of that title and at "Your requests". Let the answer about the first person come last. End the session in Seerr and open Discover. End it again, with Seerr at an address at home and the server only reachable from outside: Discover asks to sign in again, and the server is asked to approve nothing. Remove a person and look at what is stored.

### REQ-4: people with an age limit do not get it

- Seerr knows nothing of the limits of Jellyfin. Whoever has a highest rating, or for whom titles without a rating are blocked, gets no page, no row and no button. The settings say why, and no other place does.
- Blocked and allowed tags are no age limit. Many servers use them to keep apart what each person asked for, so whoever has them can request like everyone else. What the server has but keeps from them is in REQ-14.
- Until the limits of a person are known, nothing from outside the library is shown.
- A limit that is set later counts at once: the page goes, and what is open from outside the library closes, with every menu and question about it. What was still being looked up for one of them does not open any more.

**Check:** sign in as someone with a limit, search for a film the library does not have, and open the settings. Give someone who is connected a limit while they choose the seasons of a series, and see the choice and the page go. Give them a blocked and an allowed tag instead, and see it come back.

### REQ-5: the library first

- There is one search. What the library has comes first and no later than without Seerr, and one last row, "Not in your library", has the rest: films, series and people, each with a page of their own.
- That row leaves out what the rows above show, what is there or partly there, and what is blocked. What is there but kept from this person stays in it and says so (REQ-14). Titles are the same by kind and number, never by name.
- From a library of films it has only films, from one of series only series, from others there is no such row.
- When Seerr does not answer, one line says so, and OK tries again. When the server itself does not answer, that is what the page says, and nothing is called "not in your library".

**Check:** search for a name of which the library has one film and the world has ten. Stop Seerr and search again: the library's rows come as fast as before. Search from the library of series.

### REQ-6: how it stands, in plain words

- Cards everywhere use the same words: Requested, On its way, Partly there, Arrived, Declined, Not passed on. "On its way" is only said of something that is being downloaded, not of what was approved. The list of requests has more room: there it is "Waiting for approval" or "Approved" instead of "Requested". What of a download is said is in REQ-16.
- An approved title says when it comes out, or that it has not turned up anywhere (REQ-16). Where neither is known, it says that whoever runs the server takes care of it, because the client itself neither looks for titles nor fetches them.
- A small sign on the card says the same. What a request changed shows on every card of that title, also on pages further back.
- In a row of requests both are about what was requested, and not about the rest of that title: a film that is there and requested in 4K still waits.
- How it stands with a request for seasons is about those seasons. A series can be complete, and its specials or a season that was requested since still wait.
- The page of a title says in one sentence what happens next, always in the same place, and never cut off. For a series it names the seasons that it is about. Where some of them stand otherwise than the others, it has a second sentence, and what this person requested comes first: whoever waits for a yes to one season hears that before how far another one is. From the moment someone asks it keeps up by itself, even if several answers are missing, still say the title is free, show an earlier refusal or mention only other seasons. Asking for another title does not start it looking (REQ-16).
- A title that is in the library after all opens the ordinary page. It is found by its number at TMDB, and where the library lacks that, by the item Seerr names. That item is asked for by itself, because in a list the server also has what is in libraries this person does not see. When the server refuses it, it is kept from this person (REQ-14), or gone when nothing is ever kept from them. What is in the library also opens from its card while Seerr is away. When it arrives while its page is open, the page keeps looking until the library can open it. It then offers "Open" in the same place. The highlight stays on a button that is there. While a finger is down, the button under it stays put. Nothing opens by itself. While Seerr is away everything else on that page stays as it was, and it asks no more often than before.

**Check:** on a TV, request a film and a season, with and without approval, directly and through the plugin with a Seerr for Plex. Put down the remote. See approval, 0 %, 23 %, 60 %, getting ready and "Open" without leaving. Check the buttons and the highlight. On a phone hold a finger on a button while the film arrives. Let the first answer fail or come late. Give the same old answer three times after asking for a free film and after asking again for one that was declined. Decline the new request and see that the page stops asking. Request season three of a series kept from this person. Let Seerr report only season one twice before it mentions the request. Leave a free film open while asking for a season elsewhere. Let Seerr say a title is there before the library has it. Request two seasons of a series of which someone else already gets another. Look at one title each that is free, waiting, approved, loading, declined, failed, blocked, and kept from this person. Request the new season of a series the library has all of, and look at the list of requests before and after approving it.

### REQ-7: requesting

- At most one question, and only when there is something to choose or the request cannot be taken back because nobody has to approve it. 4K is only offered where both the server and the person can.
- The two versions have nothing to do with each other. Once the ordinary one is requested, or for someone who may not request it, the button is "Request in 4K".
- For a film or series that is in the library, the menu of its page offers it in 4K under the same rules, and there it can be taken back as well.
- For a series that Seerr cannot match by itself, the first question is which one it is, from those that Sonarr finds by its name. Whoever asks for more of it later is not asked again.
- Limits are shown before someone presses. Using the last request or taking it back changes the offer on pages further back as well. With none left there is no button, but the day the next one is possible.
- Every refusal has its reason. When it is a missing right, the button goes, and whoever is given the right finds it on the next title they open. Without an answer the client looks how it stands before it says that anything failed. Pressing twice asks once.
- The highlight stays. One's own request can be taken back as long as it waits.
- On a phone, what one probably wants is the white button over the whole line: requesting it, or a yes to it for whoever decides. Taking a request back never is.

**Check:** request a film as someone who needs approval, take it back, and request it again. On a server with 4K, request the ordinary version and then the other one, and do it as someone who may only have 4K. Do it as someone who does not. From a film open a related one and use up the limit on it. Go back and check the first film has no request button. Take the request back and check again. Pull the plug of Seerr just after pressing.

### REQ-8: seasons

- Nothing is ticked beforehand. Seasons that are there, partly there or requested are marked and cannot be ticked. Specials come last and only where the server takes them. A season with a name of its own has its number before that, because everything else that is said about it has only the number. Beside its sign the name always stays, also where the row is longer than the window.
- The limit is kept while ticking, because Seerr refuses a request that is too large as a whole.
- More seasons for a request that still waits are added to it. Seerr leaves out without a word what somebody else has just requested, so its answer is compared with what was wanted, and what is missing is said.
- On the page of a series in the library, the row of seasons ends with how many more can be requested, or else with how it stands with those that were. OK opens the same choice. What the library has counts as there, whatever Seerr knows.
- On a phone they are chosen on a sheet. How many seasons and episodes that is stands above its button, which is always in sight.

**Check:** request two seasons of a series that has five, with three left. Add another before it is approved, and see one request. Open a series of which the library has two seasons.

### REQ-9: deciding

- Whoever may decide sees on Discover how many requests wait, in the top line or the bar. A screen reader says how many. Below each card stands who asked, and for a series how many episodes that is. OK on one that waits opens a page about the request: who would like which seasons, since when, how many episodes those have together and each, whether it is in 4K, with which account they asked, and what the title is about. Approving has the highlight from the start, so that it takes two presses. Afterwards that page is gone, the card is too, and the next one has the highlight, also while the list is still asked for.
- The page about a request leads on to that of the title, which takes its place, so that Back leads out of both. When somebody has decided meanwhile it says so in place of the two answers, and the lists know it as well.
- The page of a title and the menu of its card offer the same. Where a request is only about some seasons, or about 4K, the button says so. That is no different for what the library has some of already: a new season, or the film in 4K, is decided from the menu of its page and of its card, and OK on the last of its seasons, which says that more of them were requested, asks as well.
- What someone else decided meanwhile is said, and it is asked for again. When the answer never came, the request still waits.
- Everyone else sees on the page of a title only that somebody requested it, and not who. That a request of somebody else was declined is between them and whoever may see the requests of others: for everyone else the title is as free as before. Where the client asks for the rights again beside a title, the new ones count for that title already.

**Check:** let three people request something, one of them two seasons, and decide on all three from the couch. Their names have to be there with a Seerr of Jellyfin and with one of Plex. Decide one in the browser first, then the same one on the TV. Look at the page of a title that waits as someone who does not decide. Have someone request the next season of a series the library has, and decide on it from the page of that series.

### REQ-10: from what is there to what is not

- The pages of films, series, people and collections have a row "Not in your library" after their own. For a film it has the rest of its collection and then what is similar, for a series what is similar, for a person what else they are in, for a collection the films it lacks. It has 20 titles at most, and none that are there, partly there or blocked, also when they are kept from this person: a page of what nobody can request helps nobody. Seerr knows nothing about a library that is not switched on there, or about what came since it last looked, so our own server is asked for each of them as well.
- It is asked for when someone goes down to the rows of the page, once everything else is there, because our own server has to look for each of its titles by name. Whoever only presses "Play" costs it nothing. Where there is nothing else to go down to, it does not wait for that. When it cannot be had or is empty, it is left out without a word, and it goes when this person is no longer connected.

**Check:** open a film and leave the highlight on "Play": the server is not asked to look for anything. Go down: the row comes at the end, and nothing above it moves. Open a film of a collection that is not complete, and an actor. Switch the library of films off in Seerr and take away what it knows about one of them: that one is still not called missing. Stop Seerr and open them again: everything else is as it was.

### REQ-11: pictures

- Where the server asks Seerr for this person (REQ-15), pictures come through the server as well, on every device. Their address has no token in it.
- Otherwise they come through Seerr whenever it hands them on, so that a TV without internet has them and nobody outside learns what is looked at. Only otherwise do they come from the picture service on the internet, and the settings tell whoever runs the server what the proxy in front of Seerr has to let through. It hands them on only when what comes is a picture: a proxy may let the API through and answer everything else with its page to sign in at.

**Check:** with image caching on and off in Seerr, look at what the device asks for. Put a proxy in front of it that sends everything outside `/api/` to another page: there are pictures all the same. Take the internet away from the device.

### REQ-12: looking around

- Whoever is connected has a page "Discover" immediately after Home, before the libraries. In a bar it takes the place of the chosen library, which stays under Libraries. It has no other link in Libraries. The settings keep theirs. It stays while Seerr is away and while someone is signed out, and then says so and leads to signing in, because a page that comes and goes would move the others.
- First comes what waits for approval, for those who may decide and only while there is something. Then what this person requested: what arrived in the last 14 days, what is on its way, approved or waiting, what was declined in the last 14 days, and what could not be passed on. Then "Suggestions for you" (REQ-18), then the rows that whoever runs Seerr set up, in their order and under their names.
- Everything the page needs that does not depend on another answer is asked for together, and what waits as well once it is known that something does. A row of titles loads when someone gets near it. The rows of requests are there as soon as the requests are, and the names of their titles follow.
- Every row is in the language that the app has for texts about titles. Seerr has some of them only in the one that was chosen there. Where that is another, their titles are asked for one by one, a few at a time, and the row comes once they are here. Those that cannot be had stay as they are.
- A row that is slow or fails holds up no other, apart from the names of genres: what stands below those waits for them, so that nothing on the screen moves. What waits for approval can take 20 seconds, because Seerr first asks everything that downloads for it.
- Titles that the library has keep their place and open the ordinary page. The sign is on what is missing (REQ-19). Those kept from this person have another sign (REQ-14). When Seerr is set to hide them, or what is requested, they are left out.
- Whoever comes back finds the page as it was, with the highlight where it was. After ten minutes it is renewed, while the old rows can still be used. What Seerr can do and hides is asked for again then as well.
- Under a finger and in a small window the page begins with its rows. The title above them on a TV would say what nobody is at.

**Check:** connect and disconnect with another page open, on a TV, on a phone and with an address in a browser. The same page stays open. Check the bar has at most five places and that every library opens. Decide the last request on a phone and check that the number goes. Switch a row off in Seerr, add one, and change the order. Come back to Discover after ten minutes, then sign out or remove the account while it is open. Open Discover as someone who decides and as someone who does not. Go to the end of a row, open a title there, and come back. Stop Radarr and see the other rows come at once. Delay every answer of Seerr by 200 ms: the first cards come after three of them, not after one for each row.

### REQ-13: the list of requests

- The rows of requests on Discover always end with "Show all". Those rows come and go with what is new, so the page itself always ends with a way to the lists, also when it has no rows at all, and the page of requests in the settings has one as well. There is a list of what waits, one of everything, and one's own. Only whoever decides has the first, and only whoever may see the requests of others in Seerr has the second. Someone who has just their own finds no tabs. Losing access removes the other lists at once, even while open. A change of rights that leaves access in place keeps the list on screen.
- A line has the picture and name of the title, the year or the seasons that were requested with how many episodes those are, whether it is about 4K, how it stands, and since when. Except among one's own it also has who requested it. What is being downloaded has a line that fills up, and about when it is here (REQ-16).
- What the row has is there at once. The list shares a recent answer with the row (REQ-20). Opening it asks again if the answer is old, even if it was empty. The answers of Seerr have only numbers for titles, so their names follow a few at a time, from the highlight outwards. Someone who goes far does not wait for the names of the lines in between, and a slow one holds up no other. A bar holds the place of each, and one that could not be had is asked for again when someone gets there. Once the list is closed, nothing more is asked for it.
- For whoever decides, OK on one that waits opens the page about it (REQ-9). On everything else it opens the page of the title. What was decided leaves the list of what waits at once, and the next one has the highlight, until it says that nothing waits. The list and the number on its tab keep up with decisions made elsewhere, even for a film that is already there. In the other lists it stays where it is and says what became of it.
- An accepted request shows at once, even while missing from the next answer. What was taken back leaves every list at once, even if the next question fails. The highlight stays on its request when others come or go around it.
- On a narrow page, how it stands is below the name, with who asked and since when below that. A date says its year only where someone could mistake it.

**Check:** with nothing that waits and nothing requested lately, open it from the end of Discover and from the settings. Switch off every row in Seerr, and open it from Discover again. Open it from both rows as someone who decides, as someone who may only see requests, and as someone who may do neither. Grant another right while the list is loading. Take away access to the requests of others with the list open and again while the next row of Discover is loading. Decide on everything that waits without leaving the list. Leave one request for a film already in the library and approve it elsewhere. Check that the list empties and the number on the tab goes away at the same time. Delay the list after requesting a film, then let it fail after taking the request back. Request something in the browser and reopen an old empty list. Add another while looking at the second page. Check the highlight and the last line. With fifty requests or more, hold down as far as it goes: the lines around the highlight have their names first.

### REQ-14: what the server has, but not for this person

- The server keeps titles from people by blocked or allowed tags, or by libraries they do not see. Seerr knows nothing of that and calls such a title "available".
- Its page says "It's on your server, but not shared with you." It never opens the ordinary page, which is not there for them, and never says who requested it. Its card says "Not shared with you" and has a lock, in the search, in lists and among one's own requests. There it is about the version that was requested: the one in 4K can be another item on the server, in a library of its own.
- In the search it stands in the row "Not in your library", because it is in none of the rows above.
- What can be requested is what Seerr takes and passes on: of a series the seasons that are missing, and a film that is there in 4K only. A film that is there cannot be requested. Seerr would take that, but never passes it on.
- As long as nobody knows whether this person sees a title, its card claims neither. No row waits for that but the one in the search, where the answer decides what is in it. What Seerr calls there without knowing the item on the server has just arrived, and whether it is shared shows once it is in the library.
- Someone from whom nothing is kept causes no question about any of this.

**Check:** give one person a blocked tag, one an allowed tag, one both, and take a library from another. For each of them search for a film they do not see, open it, press play on its card and hold OK. Open a series of which a season is missing, and request that. Look at Discover and at "Your requests". Do the same as someone who sees everything, and compare what their device asks the server with the version before.

### REQ-15: set up by the server

- Where an administrator has connected Seerr for everybody (SRV-5), that way comes first. Whoever signs in has Discover and the row in the search at once, with nothing to connect and no password. So does the web app, and so does a device away from home that only reaches the server. Everything else is as in REQ-4 to REQ-14 and REQ-16 to REQ-20, whichever way it comes.
- If Seerr uses Plex or Emby, the account an administrator chose is theirs for requests. Without a match, or when that account has gone, they hear that they have no account yet. People who share one see each other's requests and share its limits.
- Only what this Jellyfin has is shown as here. A film or series here opens in the library even under a different name, by its number at TMDB or TVDB. A title only in Plex or Emby has no play sign and no request marked as arrived here.
- With Plex or Emby, ordinary and 4K copies open separately if Seerr handles them separately for that kind of title. Otherwise either counts as ordinary. Even a single episode in 4K can open a series while the card shows an ordinary request on its way. What Seerr blocks stays blocked in both qualities. A disc placeholder, a missing episode and an empty series do not count.
- Each season says whether all, some or none of its episodes are here in that quality. Without an episode count it takes a season marked available in Seerr and at least one episode here to say all. A series follows its seasons apart from specials. A finished request stays finished if the film or some of every requested season has arrived in that quality. Otherwise it says approved.
- For Plex or Emby the server looks through the library when a matched person first asks about requests. After a change it looks again when asked, at least a minute after the last look ended. In the meantime everyone sees the last complete answer. If the library cannot be read at all, nothing is shown as here and a request that Seerr accepted still succeeds.
- Settings, Requests says "Set up by your server", and has a switch for people who do not want it. It is theirs on this device, and also stays off when the server turns requests off and on again. Whoever had disconnected by themselves before keeps it off.
- Whoever is connected by themselves already goes over without a word. It is mostly the same account in Seerr, so what they requested and what they may do stays, and what is on the screen as well. The client ends its own session there and deletes it. If they were just about to connect, what they were asked for closes, and the settings say that the server does it.
- The server may also ask another Seerr than the one they were connected to, where the same number stands for another request. So the client asks for every list on the screen again. A request from before is only decided on, taken back or changed when it is the same one there. If not, the client says that it is no longer there.
- Every state has its words, and nothing is offered that cannot work:
  - Kept from this person: no page, no row and no button, and nobody can connect by themselves instead. What is open of it closes, on a small screen as well. The settings say that whoever runs the server decides that, or that it is the age limit (REQ-4).
  - Unknown to Seerr, which lets nobody new in: Discover and the settings say that they have no account for requests yet and who can add them, and OK tries again. The search does not have the row.
  - Seerr is away: as in REQ-5 and REQ-12.
  - Turned off on the server: everybody may connect by themselves, as without the plugin. An administrator also reads there that they can connect it for everybody.
- When the plugin goes, the client is as it is for a new person. The address it knew from before is offered again. In a browser there is no other way than through the server, so there the row in the settings goes as well, and its page closes if it is open.

**Check:** connect by yourself on a TV. Then connect Seerr on the page of the plugin, leave the app and come back: Discover stays, the settings say "Set up by your server", and Seerr's log says that you were signed out. Request a film, take it back, and decide on one. Open the web app at another computer and do it there, and look at what the browser asks: nothing but the server. Leave somebody out on the page, turn off "Enable New Jellyfin Sign-In" in Seerr and come as somebody new, stop Seerr, and turn requests off on the page. Each time look at Discover, at the end of a search and at the settings. Turn the switch off, and see that it stays off after a new start. Then try a Seerr for Plex or Emby with an earlier app. Look for a film on both servers, one on each alone and a series named differently here. Check the cards, pages and list of requests. Open both copies of a film in the same folder, then try a film in two parts, one with only a 4K copy and one with only a disc placeholder. Block a film and a partly available series. Decline a request for a film only in Plex and one only in Jellyfin. Check the first stays available in Plex and the second shows the refusal. Add a series, one episode, the rest of the season and a special, and remove them again. Check a finished request for two seasons after each change, allowing a minute for the next look. Remove a whole season folder and leave the second season in place. Try with and without separate 4K servers. With the current app open a differently named series with just one 4K episode while an ordinary request waits for approval. Give its ordinary copy both numbers and its 4K copy only the TVDB number. Check both copies and try a conflicting TMDB number.

### REQ-16: about when it can be watched

- What is on its way says how far it is and about when it can be watched. Under an hour it says "in about 25 minutes", rounded up in steps of five minutes, and below ten to the next minute. The last is "in about a minute". The minutes count down even between answers. Cards and lists do this on the minute and can be less than a minute behind. When the time passes, the estimate goes away. The title page gives the local time as well, the way the device writes it. Cards and lists have just the short form.
- From an hour on it says "about 9:45 pm", "about 1:00 am tomorrow" or "on Thursday". The further away, the rougher it is. In the night when the clocks go back, of the hour that comes a second time only its end is said.
- A time is only said when it is worth something, never in the first moments, beyond a week or for what is paused or stuck. Below ten minutes a correction of a minute counts. Before moving back the other way it waits for a second change of speed that bears that out. Further away it takes a change of more than five minutes and more than a fifth of the time left.
- Without a time it says what happens instead, in our own words and never in those of another program: waits its turn, getting ready, starts later, paused, not moving, held up, can't start yet, download failed. The page of the title adds what that means, and who can do something about it.
- Allow two minutes after downloading for the library to have it. Once the download ends it says "Getting ready" and counts down those two minutes once, then leaves out the time. After half an hour it is "Held up". "Arrived" is only said once Seerr says so, and the page offers to open it only once the library has it. Both the two minutes and the half hour start when the file is first seen complete. Neither starts over when it disappears. The same goes for 4K. A download that nobody hears of any more has only ended when it was moving and near its end, and that is said for half an hour at most. One that was waiting its turn, paused, stuck or failed was taken away.
- A thin line that fills up shows how far it is, on the page of the title, in the list of requests, and on every card of a title that is on its way. It looks like the one for what was watched. Below a card there is only room for the time. A screen reader hears what the sign and the line show. On the title page it hears at once when a request is sent, approved, on its way or here, and the numbers of a download at most once a minute.
- Of several files it says when the first one is here, because then somebody can begin to watch, and on the page also when the last one is. A season in one file counts as one. When there may be more than Seerr knows of, it says "at least", and nothing about the last one.
- The page of a series has the episodes that are on their way in a row for each season, each with what happens to it, how far it is, and about when. OK on one says the same in sentences. An episode that comes in both versions is there once, as the ordinary one, and one that comes only in 4K is there as well. What nobody wants any more is on no page, though it can still be loading.
- In the library, on the page of a series and on that of a season, those episodes stand where they belong by their number: "3. Waldorf Salad", "On its way · about 7:35 am". They cannot be played, are not counted, and are not there for whoever is not connected to Seerr. A season of which the library has nothing yet has a row of its own. An episode that is there already, and only comes in a better version, says nothing.
- What was approved and is not being downloaded says what is known: the day on which it comes out for watching at home, that it is only in cinemas so far, or the day of the next episode. An hour after a yes to something that is out it says that it has not turned up anywhere yet. Where nobody knows a day, none is said.
- The page, Discover, lists of requests and rows of coming episodes ask every 15 seconds during a download and while getting ready. While waiting for approval or for something approved to be found they ask every 30 seconds, once a minute after an hour of looking. Each refresh waits for the previous one to finish. A slow answer still counts. A page asks nothing for itself behind another page, a question or the screensaver, or while the app is out of sight. What came due is asked once on return. While nobody is looking at Discover or their list, their requests follow the slower pace of REQ-20. A page of the library holds nothing up for it: it asks once everything else is there, and again only while something of that series is on its way.
- Nobody hears more about the requests of others than before (REQ-9), and it is the same whichever way Seerr is reached.

**Check:** request a film and a season, and look at both on a TV and on a phone while they come: on Discover, in the list, and on their pages. Count the questions before and after an hour of looking, while downloading, behind a question and after waking the TV. Let the library take 25 seconds to look under each of two names and find the film under the second. Check it looks once under each. Leave a grid with no new answers on screen until the minutes run out. Scroll away and back. Check only the words change and a screen reader speaks at most once a minute. Try just under and over a minute, ten minutes and an hour, across midnight and with both sorts of clock. Let the speed jump about and then settle. Check that the import time runs out even if the file stays in the queue or leaves it after a minute, also in 4K. Remove a complete file after five minutes and after 31 minutes. Check that getting ready never lasts past the original half hour. Remove a file that still waits its turn but has a time and check there is no countdown. Pause it, remove it while it is paused, take the line away from what downloads it, and let it finish without letting it into the library. Open a series of which the library has some episodes while others come, and its season, and go back and forth over them. Do the same with one that comes only in 4K, and take a request back while its episodes are loading. Leave the app for five minutes and come back: nothing was asked meanwhile, and once at the return. Request a film that is only in cinemas, one that comes out next month, and a series that goes on next week. Turn Seerr off, and see that the pages of the library are as before. With a screen reader on, request a film and have it approved within the same minute.

### REQ-17: your requests on Home

- After Continue watching and Next up comes "Your requests". It has what this person asked for that waits, was approved or is on its way, and what arrived less than three days ago and they have yet to start. The cards, order and last card "Show all" are those of Discover. Refusals and what could not be passed on stay there.
- It comes once the first rows are there, without moving what is under a finger or the highlight. It goes when empty, once the highlight leaves it. Everyone can move it and turn it off for themselves. It starts on. The simple home page has no such row.

**Check:** delay every answer of Seerr by ten seconds. Go down Home and along a row before it answers. Check the highlight and try again with a finger. Compare both rows with a request of each kind, play one arrival and take back the last request under the highlight. Move the row, switch it off and change person.

### REQ-18: suggestions for you

- In Discover after "Your requests", and in Search before typing, there are up to twenty suggestions. Search begins with the same "Your requests" as Discover. The usual suggestions in Search make way for "Suggestions for you" only for someone who can request something. Home keeps its suggestions from the library alone.
- The library's suggestions alternate with titles it lacks while there are both, never more than two of one kind together. Those come from recommendations for up to three recent films or series this person watched or likes with a number at TMDB. With nothing to go by they come from what is popular.
- Leave out what they watched, requested or hid, what is blocked and what the library keeps from them. The heading says why a title is there when known. The choice stays for the day for this person, unless they refresh it. A request from the row stays in place and shows how it stands. Watching or disliking a suggestion removes it without changing the order of the others. One unanswered recommendation leaves the others in place. A failed library check leaves the choice alone, even on a pull to refresh. A change in what the person may see clears the row and closes its open list. When a title joins the library it keeps its place and its reason as a library title.

**Check:** try a new person and one with films and episodes watched and a favourite series. Count the questions for recommendations, compare the rows after a restart and pull to refresh. Request a suggestion and go back. Watch one, dislike another and restrict a library. Let one recommendation fail, then all of them. Let a library check fail on a pull to refresh and restart. Restrict a library with "Show all" open. Watch a suggestion that has just joined the library. Change language while the names of popular titles are on their way. Delay Seerr by ten seconds and search at once. Try again without Seerr, without permission to request, and with an age limit.

### REQ-19: what can be requested

- In every row, result and list a white round plus marks a missing title this person can request. A screen reader says "Not in your library" once per card. Under a suggestion that takes the place of the year. A title in the library has no such sign. "Arrived" in "Your requests" keeps its sign, as does what is kept from someone.

**Check:** compare a library film, a missing one and one that is on its way in Discover, Search, "Not in your library" and their lists. Listen to a missing suggestion in the row and under "Show all". Try a person allowed films alone and one allowed nothing.

### REQ-20: when a request arrives

- Once the library has it for whoever asked, that person sees its poster, "Charge has arrived", when they requested it and where to find it. It stays about eight seconds, takes no highlight and opens the title on a tap or click. It waits for a video to pause, end or close. Music can play on. Several together say how many and open the list.
- It is said once per person and device, also after a restart. What arrived while away for up to three days is said after the first page appears. Nothing already here before this version is announced. When an unfinished request arrives with its old date of approval, the day the app first sees it finished counts. In Settings, Requests, the message can be turned off. It starts on. There is none with the simple home page.
- Home, Discover and Search share the list. Until the first answer, the app tries again every 30 seconds while in sight. Opening "Your requests" asks at once if there has been no answer. An empty list counts as an answer. While the app is in sight and neither Discover nor the list is in front, it asks once a minute if something is on its way, every five minutes if something only waits or is approved and never by itself otherwise. It asks once on coming back into sight. With Discover or the list in front, REQ-16 sets the pace instead. A fresh answer counts wherever it came from. What the title page learns shows in the list at once. An answer already on its way cannot undo that. When the server changes the account for requests the old list goes at once.

**Check:** let the first two questions fail, then open "Your requests" and answer with an empty list. Watch the questions with one and several requests, hide the app and come back. Change the language during a download and change account while an answer is on its way. Let Seerr finish before the library, also with a month-old approval date. Let the name of the film fail once. Hide the app after a failed check and let the first check on return fail too. Play a film while three requests arrive, pause, then try music. Open the message, let a late list say the film is still downloading and check that there is no second message when it catches up. Restart twice and change person. Try an arrival while closed, one four days old, the switch and the simple home page, both directly and through the server.

## Photos and books

### PHO-1: looking at photos

- Opens at the chosen photo and goes through everything in that folder or list, videos included. On the way back the highlight is on the photo shown last.
- An album of 5,000 photos opens as fast as one of ten. Only the photo on screen and the ones beside it are in memory, at the size of the screen.
- While a key is held only the numbers run. Photos load again when it is let go.
- Holding select comes closer. The arrows then look around, and Back shows all of the photo before it leaves.
- The time a photo was taken is the time on the camera. It is not converted.
- When the server is away the screen says so, and the photo comes by itself once it is back. Only a photo that really is broken is called that.

**Check:** open the last photo of an album with thousands, hold left for ten seconds, let go, and go back. Come closer to a photo taken with the camera on its side. Turn the server off, go three photos on, and turn it on again.

### PHO-2: the slideshow

- The time for each photo is a choice. When the next one is slow to load, the one before it stays until it is there.
- Videos play to their end, and the slideshow goes on after them. Leaving a video in the middle ends the slideshow.
- A photo that is broken or a video that cannot be played is passed over after a second. Someone who may not play videos sees their picture instead.
- Shuffled, every photo comes once before any comes again.
- It waits while a menu is open, while the client is out of sight and while the server is away. The photo on screen stays until then.

**Check:** start a slideshow in an album with a video. Pause it, go back one photo, and carry on. Change the time while it runs. Turn the server off and on again.

### BKS-1: reading on where someone stopped

- The place goes to the server at every page, in the units of the official app, so that a book can be carried on there: for a text the share read so far times 10,000,000, for a comic the number of the page, counted from 0, times 10,000.
- The share read is counted as the official app does, in steps of 1,024 characters that start anew in every file of the book.
- Going on past the last page offers the next one of the series. A book is finished when someone reads up to its end, not when they only look at the last page. The server never marks it by itself.
- While music plays, the place is saved without telling the server that something else is playing. Otherwise the music would disappear from the other devices.

**Check:** read a few pages in this client, open the book in the web client, and the other way round. Pull the plug in the middle of a book. Finish a comic that has a next issue. Read while music plays, and look at the dashboard.

### BKS-2: pages of text

- Turn with left and right, and with the channel keys. In a book read from right to left, left goes on. Holding a key runs through the pages.
- Which way the pages go comes from the book, and which way the lines run from its language. In a Japanese novel left goes on, but its lines run from left to right.
- The size of the text, its colours and one or two columns are choices of the person. After a change the same words are still on the page.
- No line is ever cut in half, and a heading is never the last thing on a page.
- The contents open at the chapter on screen. A line above the buttons goes anywhere in the book, and says which chapter that is before it goes there.
- A file inside the book that is broken is passed over.
- A drawing that is nothing but its lines is seen in all colours, on a page of text and in a comic. Where the page would swallow it, it lies on the colour of the text: black lines on light grey in a dark book, white ones on dark in a light book. It never reaches over the page beside it. A photo looks as it always does.

**Check:** change the size of the text in the middle of a long chapter, five times in each direction. Read a book in Arabic or Hebrew, and one in Japanese. Go through the drawings of "Alice's Adventures in Wonderland" by Standard Ebooks in all three colours.

### BKS-3: comics

- One page, two pages, or as wide as the screen and gone down bit by bit. With two pages, the cover and pages that are already double stand alone.
- The direction comes from the comic if it says so. A choice counts for the whole series, because few comics say so.
- Long strips made for phones are shown narrower than the screen, and gone down bit by bit in every view.
- Pages are sorted the way people number them, so that page 2 comes before page 10.
- A page that is broken says so and can be turned past. When the server is away the page comes by itself once it is back.

**Check:** read a comic with double pages in all three views. Set a series to right to left and open another issue. Open a strip.

### BKS-4: books that cannot be opened

- A book that is damaged, locked by a shop, too large or of a kind the client has no reader for says which of these it is. It never leaves an empty screen. The same goes for a comic whose pictures are of a kind that cannot be shown.

**Check:** open a book from a shop with copy protection, a PDF, and an EPUB that was cut short.

### BKS-5: audiobooks

- The files of one audiobook follow each other by themselves, each with its own place to carry on from.
- An M4B file is an M4A file by another name. A client that plays the one tells the server that it plays the other, so that nothing has to be converted.
- The page of an audiobook lists its other files and its chapters. Choosing a chapter plays from there.
- The screen of what is playing has the chapters too, when there are several, and the speed. An audiobook hands its speed on to the audiobooks after it, a video to the videos after it, and songs always play at the normal one.

**Check:** play the second file of an audiobook to its end. Stop in the middle of a chapter, and carry on from the home screen. Go to another chapter while it plays, and make it faster. Play a film and a song after it.

## Around the titles

### ENV-1: the screensaver

- Starts after a few minutes without a key press, with pictures from the library or a clock. It can be turned off.
- For dark rooms it can be dimmed to 60 or 30 %, and that goes for everything it shows, also for what music is playing. Or it is a black screen: nothing at all until a key is pressed, not even what is playing or a message.
- Nothing stays in the same place for long, so that no part of the screen burns in.
- Stays away while a video or a slideshow is running, and comes when the video is paused. A slideshow that stands still, because it has one photo only or the server is away, does not count as running.
- Comes later over something that is read, however short a time was chosen: ten minutes after the last key in a book, a comic, a page of long text or the page with the number for signing in, five in lyrics. Not never, because people leave a book lying open.
- Any key ends it and does nothing else. The keys for playing and pausing also do their work when something is playing.
- Shows only pictures suitable for all ages unless someone chooses otherwise, because anyone may be in the room.
- Does not keep the screensaver of the device itself away. Only a running video does, and on Android TV and an Apple TV music and a running slideshow as well (ATV-4).
- On a computer it only comes in full screen (DSK-9).

**Check:** set it to one minute. Wait on the home screen, on a paused film, during a film, during music, in lyrics and in a book. End it with an arrow, and see that the highlight has not moved. Dim it to 30 % and look at a picture and at music in the dark. Choose the black screen and start music: nothing shows, and the first key only brings the page back. Leave it on until the device's own takes over.

### ENV-2: theme songs and videos

- Off until someone turns them on. Songs and videos are separate choices.
- A theme starts softly a moment after someone stays on the page of a title. It plays once, and goes on while they move between pages of the same title.
- It never plays over what someone chose to play, and makes way for it at once.

**Check:** open a series with a theme, one of its seasons, and go back. Open another title. Start an episode while the theme plays, and a page with a theme while music plays.

### ENV-3: language, dates and times

- Follows the language and country of the device until someone chooses for themselves. The choice belongs to the person.
- A text that has not been translated is shown in English, never as a key.
- Texts call the device what it is: a TV, a computer, or else a device. Where they say what to press, they name what people have in front of them there: OK on a remote, Enter and the mouse on a computer. No text on a computer speaks of a TV or a remote, except where television is meant.
- Numbers of things use the plural forms of the language. Dates, times and numbers are written its way.
- In a language read from right to left the whole layout mirrors, and left and right on the remote follow what is on screen. A video and its time line stay as they are.

**Check:** set the device to a language there are no texts for, and one that is only half translated. Set it to one read from right to left, and move through the home screen, a page of a title, the search and a video. On a computer, open Favourites with nothing in it, the settings, About and "Manage people", and look for a TV or a remote in the texts.

### ENV-4: the right time

- The clock of a TV can be off by hours, and starts in 1970 on one that is kept off the internet. So the time comes from the server, out of the `Date` header of every answer, and counts for everything: the clock in the corner, "ends at", the guide, and when a book was last read. Until the first answer it is that of the device.
- How long something took is measured with a clock that goes on evenly, also while the device sleeps, because the device can put its time of day right at any moment. Nobody is asked for a PIN or "Still watching?" only because of that, and no video starts over.
- The server does not tell in which time zone anyone is, so that comes from the device. Only when the device says UTC, or its own clock is off by five minutes or more, there is a row for the time zone in the settings for the display. It offers places, and knows when summer time begins and ends there. On Windows there is never one, because no program can have a time zone of its own there.
- A certificate is not valid yet in 1970. When the device is in an earlier year than the client itself, the client says that the clock is wrong instead of blaming the server.

**Check:** set the device to yesterday, or keep one without a clock of its own off the internet and pull its plug. Start the client: the time is right as soon as there is something from the server, and right for another place once that is chosen. With the right time on the device, there is no such row. Put the clock right during a film, on a page with someone who has a PIN, and see that nothing happens.

### ENV-5: pictures that have been here before

- Posters, logos, backdrops and faces are kept on the device, where no other app gets at them. The next start shows them at once, however slow the way to the server is. A picture that has changed has another address (its `tag`), so nothing old is ever shown.
- They take 200 MB at most. Those that nobody has looked at for longest go first.
- Photos in full size and the pictures of the screensaver are not kept, because they would push out all others.
- The pictures of a server go when the last person on it is removed from the device.
- A file that is damaged is fetched again, and a full disk only means that pictures come from the server each time.

**Check:** open the first screen, slow the way to the server down to 1 Mbps, and start the client again: the posters are there as soon as the titles. Change a poster on the server, and see the new one. Remove the only person on a server, and see that the folder is gone.

### ENV-6: zoom levels

- Everything on the screen can be drawn smaller or larger in levels, as in a browser: texts, pictures and buttons alike. The levels are 60, 70, 80, 90, 100, 110, 125, 150, 175, 200, 250 and 300 %. A choice works at once.
- On a TV, 100 % is a page 1280 units wide, however many pixels the TV has. The level belongs to the person and follows them (PPL-5). The levels of a TV begin at 80 %, because texts have to be readable from the sofa. Until someone chooses, it is 100 %.
- At a desk, where people sit right in front of the screen, 100 % is one unit for each point of the screen, so that a larger window shows more. The level belongs to the computer, whoever uses it.
- Until someone chooses a level at a desk, it is "Automatic": 100 % up to a window of 1280 by 800 points, and more in a larger one, but less than the window grows. That is 125 % in one of 1920 by 1080, 150 % in 2560 by 1440 and 200 % in 3840 by 2160. Where the device is set to draw all texts larger, it is as much larger (PHN-3). A level that someone chose stays the same in every window.
- A phone or a tablet begins at "Automatic" too, and that is 100 % there.
- The settings show the level and offer only those that make a difference on this screen. On a TV a page has at least 1000 by 563 units, because with fewer, summaries and rows make way for each other. That makes 125 % the highest level there. Everywhere else a page gets by with 320 by 320 and takes another form (PHN-1), so the highest level depends on the size of the window or the screen.
- With a keyboard, Ctrl or Cmd with plus and minus goes a level up or down, and with 0 back to what it was at the beginning, on any device and on every screen, also over a video and in a menu. The level then shows in the corner for a moment. Without Ctrl these keys do what they did, such as typing the number of a channel.
- What someone chose stays chosen when the window gets too small for it. Everything is then as large as fits, and as chosen once there is room again.
- Nothing is cut off at any level. With less room fewer cards stand beside each other, and large pictures make way for the words beside them. Buttons that do not fit beside the name of a list go below it. With more room, rows and descriptions get no wider than can be read across.
- The last line of the settings, and of each page of them, keeps clear of the lower edge of the screen, because some TVs cut a little off there. On a TV at 100 % all subjects are in sight at once.
- The highlight stays on what it was on when the level changes. A book and lyrics without times stay at the same words, also when the level changes while they load.
- Subtitles belong to the picture. A lower level never makes them smaller than on a TV at 100 %, and in a window they are as large as the picture asks for, at any level that leaves a page as large as on a TV. A higher level than that makes them grow with everything else. They break at the same words at every level, and have a size of their own on top of that.

**Check:** on a TV, choose the lowest and the highest level. Go through the home screen, a library, all films of a genre, a page of a title, a season, the search, the guide, the page of a series recording, a song with lyrics, the controls over a video and all settings, and look for texts that are cut off or too small to read from the sofa. Change to another person and back. On a computer, do the same in a small window and on a full wide screen. Press Ctrl with plus, minus and 0 on the guide, over a video and in a menu: the highlight stays and the video goes on. In the guide, point first at something at the bottom right. Type a channel number with a 0 and a dash in it. Choose 150 %, make the window as small as it goes and large again, and sign in as someone else: it is still 150 %. Choose "Automatic", and let the window fill the screen, at each resolution and scale that the screen has: texts can be read from the chair. Set the texts of the desktop to be larger: those of the app are too.

### ENV-7: a typeface that is easier to read

- Everything on the screen is written in the ordinary typeface or in one that is easier to read, which keeps letters such as I, l and 1 or O and 0 well apart. The choice belongs to the person, follows them to their other TVs and works at once.
- It holds for the guide, lyrics, books and subtitles as well. Subtitles that are pictures stay as they are.
- Nothing is cut off in it, at any level of ENV-6.

**Check:** choose Settings > Display > Typeface > "Easier to read": the settings change at once and the highlight stays. Go through the home screen, a page of a title, the guide, a song with lyrics, a book and a video with subtitles, also at the highest level. Change to another person and back.

### ENV-8: the icon of the app

- The icon is three fins in the water, one inside the other, at sunset. No launcher cuts off a fin, whether it makes the icon round, square or something between. Where a system paints all icons in one colour, the fins and the waves stay apart.
- Settings > Display > App icon has it in six sets of colours: Sunset, Sea green, Moonlight, Coral reef, Jellyfin blue and Bright. They are large there, all in sight at once, each with its name, and the present one is marked. Where a page is too small for all, it opens with the present one in sight. One press or touch is all it takes, and the page stays as it is. A screen reader says the name, and which one it is.
- The choice belongs to the device and not to a person. It is still there after a new start and after a new version. An icon that the device refuses is not marked, and the app says so.
- What has the icon that was chosen:

| Device | Where |
| --- | --- |
| Android phones and tablets | On the home screen, among all apps and, except on Android 7, in the list of open ones, within a few seconds. An icon that somebody has put on the home screen stays where it is. The app stays open, and music goes on. Where Android speaks of the app itself, as in its settings, it is the one that the app came with |
| Android TV, Google TV, Fire TV | On the start page, as the icon and as the wide picture, both with the name. Some start pages show it only after the TV was off, and the page says so |
| iPhone, iPad | Everywhere that iOS shows the app. iOS says so itself, and wants an "OK" for that |
| Mac | In the Dock and with Cmd+Tab, while the app is open. Everywhere else it stays the one that it came with, and so does the app itself for as long as it is closed |
| Windows, from the installer or zip | On the window, on the taskbar and in the Start menu, for good. An app that was pinned to the taskbar keeps the icon it had then, until somebody pins it again. The page says so. The program itself keeps the one that it came with |
| Windows, from the Microsoft Store | On the window. Start and the taskbar keep the icon that came with the app |
| Linux, on X11 | On the window and wherever the desktop shows that, while the app is open. A desktop that has the app in its menu may go on showing the first one, on the taskbar or everywhere, and the page says so |
| Linux, in GNOME and on Wayland | Nowhere. The desktop takes the icon from what is installed, so the settings have no such page |
| TVs from Samsung and LG | Nowhere, for the same reason |

**Check:** put the app on the home screen, choose Settings > Display > App icon and another one: the app stays open on that page, and the home screen has the new one. Start it from there. Do it again while music plays: nothing is heard of it. Install the same version once more: the icon is still the chosen one, and "opens again after an update" (VER-2) still holds. On a phone switch on icons in one colour: three fins can be told apart. On Windows look at the window, the taskbar and the Start menu, start the app anew and look again. On a Mac quit the app: the Dock has the first one again, and `codesign --verify` finds nothing wrong. Go through the six with a remote, a mouse, a finger and a screen reader. Choose Bright, make the window as low as it goes and open the page again: Bright and its name are in sight.

### ENV-9: black is black

- The background of every page is black (#000000), on every device and without a setting, because the pixels of many screens are off there. Any other colour is a grey that can be seen in a dark room.
- What fades into the page ends in the same black: pictures behind words, the shade under a dialog, and what is around a video.
- From the press on the icon of the app until the first page there is no step in the colour, wherever the app itself says what is shown until then.
- Cards, panels, dialogs and menus stand out from it without a line around them.

**Check:** in a dark room, on a TV with OLED, start the app and look at the page for choosing a server: the screen is as dark around the words as when it is off. Go through the home screen, the page of a film, the guide, the settings and a dialog: no edge shows where a picture ends, and every panel can be told from the page. In a picture taken of the app itself, an empty corner is #000000 on each kind of device. Start it once more and watch for a flash or a change of the dark.

## Several devices

### DEV-1: being controlled from a phone

- The client tells the server what it can do, and tells it again after every new connection. Without that, phones do not list it.
- It does everything it says it can: play, add to the queue, pause, seek, next and previous, tracks, quality, volume, repeat, shuffle, the arrow keys, text into the field that is open, opening a page, going home, and messages.
- The state it reports is right within a second of a change, so that the buttons on the phone are.
- It opens its guide when a phone asks for that, where there is live TV.
- What someone else changes is shown to whoever is watching, such as the volume. What cannot be done is explained on the screen.
- A page sent from a phone never opens in front of a video, and never plays anything, not even the page of a channel. The next one takes its place, so that Back leads to where someone was before.
- A message without a time stays until someone presses OK or Back, also when the video behind it ends meanwhile. No page sent from a phone covers it. One with a time goes by itself.

**Check:** control the client from the official app on a phone. Use every button there. Send a film that the person signed in here may not watch. Browse on the phone while a film plays here, and again on the first screen: open a channel, a programme that is on and a few films there, then press Back here. Turn the client off and on, and see that the phone finds it again.

### DEV-2: playing on another device

- Can be chosen from the menu of the person, from the menu of a title, and while something plays. Where there is a button for casting (CST-12), that has the place of the first and the last. Then everything someone plays goes to that device, until they choose this one again.
- What plays here moves there with its queue, at the same place and with the same tracks. The menu of the song or book that plays does the same. "Continue here" brings it back.
- When something plays there already and what plays here would take its place, a phone, a tablet and a computer ask first and say what is on and who watches it. They ask the same for whatever is played there later, when somebody else watches something there that was not sent from here. A TV takes over without a question.
- While a device is chosen there is a button at the top of the first screen, which leads to its controls. On phones, tablets with a touchscreen and small windows it stands at the lower edge instead, and the controls have the form of a remote (PHN-28).
- The controls show what plays there, also when someone starts it on the device itself. They offer only what the device says it can do. What is on Everyfin's page on a Chromecast has controls only in an app with Google's code for casting (CST-10).
- A button shows its effect at once, before the device has confirmed it, and turns back if it did not happen.
- On the line the keys, the mouse and a finger do what they do for a video that plays here (PLY-1, DSK-10), and the device gets one jump. Back forgets the place first, and leaves the controls after that.
- When the device goes away, the controls close, playing happens here again, and the client says so.
- Something sent to this client from elsewhere always plays here.
- The keys for playing (pause, stop, next, back and ahead, and those of a keyboard in DSK-8) are for what that device plays, on every page and on a TV too, as they are for music that plays here. The play key then starts nothing that is highlighted, except that it goes from one channel to another (LTV-5). With nothing on there, it sends what is highlighted.

**Check:** play a series on another device. Pause there and here, move along the time line with a press and with a held key, change the subtitles, and let the next episode start. Turn the other device off halfway.

### DEV-3: watching together

- People can start a group, join one and leave it, as far as the server lets them. A group and who is in it are always visible while it plays, and so is the reason when it waits.
- Pausing, seeking, the queue, repeat and shuffle go for everyone. The volume, the tracks and the quality are each person's own.
- Everyone sees the same moment, never more than a second apart. The time comes from the clock of the server, not from the device.
- In some videos a picture can only begin every few seconds. A device that ends up further on than the group waits there for the others, instead of jumping again.
- A device that falls behind skips to the others. It does not play faster where the sound suffers from that.
- When one device has to load, the others wait. Each device can choose not to be waited for.
- Where a device takes the sound away from someone (PLY-14), the others go on and do not wait for it. Once it gives the sound back, or someone there presses Play or chooses something, that device joins in where the others are by then, also when that is another title. Pause is for everyone there too.
- A channel plays from the moment each device tuned in, so a group only stops and goes on together there. Rewinding it is not offered. "Go to live" has everyone tune in again.
- Someone who joins a channel that has been on for a while holds nobody up, and neither does one that gets stuck. The server would wait for them for ever, because it takes every place in a channel but its beginning for wrong.
- Leaving the video does not end it for the others, and does not leave the group. There is a way back in. While waiting for the group to play a new choice, Stop cancels that return.
- After a lost connection the client joins again by itself, unless that takes too long. It keeps trying as long as the server has not said no. The time in standby counts too.

**Check:** watch with three devices, one of them on a slow connection. Pause and seek from each, also two at the same moment. Leave the video on one and come back. Leave it again, choose a film for the group and press Stop before the new queue arrives. The others watch it without that device. Take the network away from one for ten seconds, and twice in a row for a moment. Take a call on a phone in the group: nobody else notices, and after it the phone is back with the others. Do it again with songs, and talk until the next one has begun. Once more, and stop the group during the call: what it plays later is heard on the phone too. Let one with an age limit into the group, and choose something they may not watch. Watch a channel, let another device join after a minute, pause for a minute, carry on, and go to live.

### DEV-4: what the server has to say

- The client says when the server stops, restarts and is back. After that everything goes on without signing in again.
- What changes on the server, such as a new film or a mark set on another device, shows up without going back to the first screen.
- When an administrator signs the device out, it says so and asks who is watching.

**Check:** restart the server while the client is on the first screen, and again during a film. Mark a film as watched on another device. Remove the device in the dashboard.

### DEV-5: the media controls of the device

- Many devices show what plays outside of the app that plays it, and have buttons for it: on the lock screen, in the panel of a desktop, on a keyboard or on headphones. There everything that plays here is shown too: its title, the series and number of an episode or the artist and album of a song, its picture, its length, where it is, how fast it plays and whether it is paused. Theme songs are not.
- Play, pause, stop, next, previous, a jump by some seconds or to a place, and the speed do there what the keys of the remote do here. In a group they are for everyone (DEV-3). How loud the app plays can be changed there too where a device asks for that, as Linux does. Phones with Android have the heart of a song and Shuffle there as well.
- What cannot be done is not offered. A channel and a recording that is running have no length. Songs, channels and groups have no other speed.
- It is right within a second of any change, whoever made it. While something just plays on, the device counts by itself and is told nothing.
- The picture is handed over as a file. Other programs learn neither the address of the server nor anything to sign in with, and what is written down about the controls in the log of the device names neither.
- Nothing stays there once playing ends, someone signs out, someone else takes over or the PIN is asked for. The same goes while the app is out of sight on a device that takes the player away then. Nothing can be started from there after that. Only a phone or tablet with Android still offers what was heard last (PHN-30), and there PHN-4 says when a PIN ends anything.
- Of someone who watches without a note (PPL-8), it only shows that something plays.
- Several copies of the app at once, such as the real one and one for development, are shown each by itself.
- A device without any of this, such as a Samsung TV, does nothing for it.
- What is said to a device that listens, such as Alexa's "pause", "play" and "rewind 30 seconds" on a Fire TV, does the same.

**Check:** play a film, an episode, a song and a channel, and look at the controls of the device each time: the title, the second line, the picture and the length are right, and the channel has none. Use every button there, move the mark, and choose another speed for the film. Pause, jump and go to the next song here, and see it change there. Leave a song alone for three minutes: the place there is still right. Open the page of a film with a theme song: nothing appears. Sign out while something plays, then do it again with a PIN by leaving the app out of sight for more than a minute: nothing is left there, and the play key of the keyboard starts nothing. Where playing goes on out of sight, play something, hide the window and remove the device in the dashboard of the server: within a minute it is silent and nothing is left there. Turn on "Don't note what I watch": the title goes. Look through what the device tells other programs, such as with `playerctl metadata` on Linux or `adb shell dumpsys media_session` on Android: the address of the server is not in it. On Linux, close the window in the middle of a film, and do it again by ending the process: `$XDG_RUNTIME_DIR/<ID of the app>` has no picture of it, the second time once the app was opened again. On a Fire TV, say "Alexa, pause", "play" and "rewind 30 seconds" during a film and during a channel: each is done within a second, and a pause stays one after she has spoken.

## Chromecasts and speakers

Chromecasts are for phones, tablets and computers. FCast receivers can be chosen on TVs as well (CST-13).

### CST-1: one list

- "Cast to" (CST-12) has the Chromecasts, TVs with Google Cast and speakers at home, along with the apps of DEV-2. This device comes first, then the apps that are signed in to the server, then those in the order they are found. Whatever comes later goes to the end, so nothing moves under a finger. On a phone the list is as high from the first moment on as it stays, and scrolls where there are more.
- Below its name stands what it is, "Chromecast" or "Speaker", and what is on there: the title that was sent from here, or else what the device says, such as "YouTube". Of two with one name the model stands there as well.
- A TV on which this person's own Jellyfin app is open is there once, as that app, because it can do more. Where somebody else is signed in on the TV, it is there twice: one plays for this person with Google Cast, and the app of the other one says "plays as Mum", because what goes there is noted for her.
- They are looked for exactly while the list is open and somebody sees it. Where the app has Google's code (CST-2), that looks along with it, may do so again now and then once it has been used, and what both find is there once. When none has been found after eight seconds, the list says that they have to be in the same network. Where the system does not let the app look, it says that, with the way to the settings.
- Choosing one ends nothing there. With nothing on here it is only remembered, and whatever is played next goes to it. Its page then comes with that title. A Chromecast that says itself that it shows its own idle screen gets the page at once, so that the first film does not wait for it. A TV that does not say so gets nothing, as somebody may be watching something else on it.
- The one that was chosen says in its line how far it is, and the list closes once it is there. Whoever closes it earlier hears at the edge of the page how it went, also after others that did not answer, and what plays here plays on until then. Choosing it again on its way for another film sends that one, and nothing begins here meanwhile.
- Before anything of one's own ends what is on there, the app asks, with what it knows of it: the name of the app, the title, and who watches it where the server lists that at the address of the device. That goes for the film that moves there on choosing, and for the first one after that. After a no everything stays as it was. A yes is for the one title that is about to begin, and for what was on when it was asked: when somebody else has begun something there before the answer, the app asks once more. Whatever somebody has begun there themselves is replaced without a question.
- A device that cannot show that it is a real one is asked about once each time it is chosen. It gets nothing before a yes.

**Check:** with a Chromecast and a speaker at home, open the list over a film: both appear within a few seconds. Choose the Chromecast: the film goes on there from the same second, and its remote is open here. Open the Jellyfin app on a TV with Google Cast: it is in the list once. Sign in as somebody else there: it is in the list twice, and the app says whom it plays for. Switch the Wi-Fi of the phone off, open the list, and wait for the sentence. Pull the plug of the Chromecast and choose it before it goes from the list. With six or more devices at home, hold a thumb over the first one while the others turn up: it stays there. While a film plays on one of them, send another to a speaker from its menu: the list says why not.

### CST-2: nothing of Google's before somebody casts, and a switch

- Google's code for casting is in the app for Android and nowhere else, and in that only once Google has published our page (CST-9). Until then nothing that we publish has any of it.
- It runs on phones and tablets that have Google Play services. There it leads to our own page and to nothing else.
- Everything else casts over a line of the app's own, which tells Google nothing and always leads to Jellyfin's page, or the one that the server names in its place, and never to ours: computers, iPhones, iPads, tablets with Fire OS, and phones and tablets without Google Play services. Google wants that of whoever publishes a page.
- It is asleep until somebody opens "Cast to" for the first time since the app was started, or comes back to what they have cast (CST-4). Until then nothing of it is loaded or looks for anything, and Android can start nothing of it. The app opens as quickly as without it.
- Its own notice, its questions and its small player never show. Those of the app do.
- When it does not get to a device, the app goes there by itself, as it does without that code, and nobody hears of it (CST-9). On a tablet with Fire OS, also when somebody has added Google Play services to it, and wherever those are missing or switched off, nothing of it is ever loaded, nothing asks for them, and casting works all the same. Once they are switched off, Google also hears nothing more of the last cast. Up to Android 8.1 that takes until the app is opened again.
- "Chromecasts and speakers" is a setting of the device under Playback, on at first. When it is off, the app looks for none, connects to none and takes no lock for it, also not for coming back to one and not for signing out. Switching it off lets go of the one in use at once, and what plays there plays on. Nothing of Google's code is loaded from the next start on, and at once Android can start nothing of it any more, also when nobody has cast since the app was started. A device that Google is just getting to is let go of as well, and so is one that it gets to only after that.
- Where Google's code is used, the setting says that it is Google's, and what Google hears from it: what kind of device this is and when it casts. The page about privacy (PRV-1) says the same at more length, with how to switch it off.
- What is inside that code belongs to the licences in "About Everyfin", in a copy that has it.
- What a Chromecast tells Google by itself is not up to the app: it gets its player from there.

**Check:** `tool/check.sh` fails when one of Google's packages for it is among the parts of the app outside of its own module, and `tool/build_android.sh` when it is in a file without having been asked for, or when Android could start something of it. Build one with it, and open that on an emulator with Google Play services: `tool/device/android.sh <address> google <mapping>` counts none of Google's classes. Open "Cast to": now there are some. Switch it off and start the app again: there are none. `adb shell dumpsys package <app>` names `datatransport` under `enabledComponents` once the list was open. End the app, start it and switch casting off without opening the list: it names none. Where `adb shell dumpsys jobscheduler <package>` has a job of `datatransport` left after a cast, end the app, switch Google Play services off, and have that job begin with `adb shell cmd jobscheduler run -f <package> <its number>`: none of Google's classes is loaded. Do the same on an emulator without Google Play services: there never are any, and a film plays on the Chromecast on Jellyfin's page. Then switch it off while a film plays on a Chromecast: the film goes on, the strip here is gone. Open the list, leave the app and come back, and sign out, all while the network is watched: nobody asks for `_googlecast._tcp`, and nothing goes to port 8009.

### CST-3: the same as on any other device

- What plays here goes there with its queue, its place and its tracks, "Continue here" brings it back the same way, and the next episode follows by itself. The remote (PHN-28) has only the buttons that work: no arrows, no typing, no repeat.
- A button shows what it does at once. Another track, or a place far away in the queue, begins the title there anew at the same second.
- On a speaker there is only what is heard. Channels and recordings that still run stay here, and the list says why.

**Check:** send the fourth of ten episodes in the middle, choose other subtitles and another sound, go to the next episode, and to one far down in the queue. Bring it back: the same second, the same tracks. Do it with an album on a speaker. Choose a Chromecast while a channel is on: the channel stays here.

### CST-4: it goes on without this device

- Whoever sent something there may leave the app, close it or switch the phone off. It plays on there, and the server learns the place. A phone with Android goes on showing it (PHN-36).
- Coming back finds it as it is by then, also after the app was closed: the strip is there within a second or two. Somebody who has chosen to play here again, or to leave the device, is not brought back.
- It comes back for nobody but the person who has sent it. When somebody else takes over the app (PPL-1), it plays on there, and nothing of it is here until the first one is back.
- Nothing is started or ended there by coming back, also between two episodes and while a film is still on its way there. Then its title is there at once, with "Starting" or "Your server is still getting it ready", and can be stopped.
- A film that is stopped there costs the server nothing any more twenty seconds later, also when it was still on its way.
- What the same person plays on another Chromecast stays as it is, also when it is the same title.
- When Google's code is gone from a phone meanwhile, as with its Play services switched off, nothing leads back to a film on our page. It plays on, and the remote of the TV ends it.

**Check:** send a film, close the app for good, and wait for ten minutes. The film plays on, and the server has its place. Open the app: the film is at the lower edge at the right second. Choose this phone in the list, leave the app and come back: nothing of it is there. Send a film that the server needs more than ten seconds for, close the app at once and open it again: the film comes. Send it once more and stop it before it is there: twenty seconds later the server converts nothing. Send two episodes, close the app during the first, and open it for a second or two just when that ends: the next one comes.

### CST-5: when it does not work, it says so

- Within half a minute somebody knows what is wrong, in words: the device does not answer, it cannot reach the server at this address, it stopped by itself, somebody else has taken it. While the server is still converting, that is said instead, for as long as it takes.
- What did not work there can be gone on with here from the same place. When the device did not even begin, "Try again" sends the same there once more.

**Check:** choose a Chromecast that has no power any more. Use a server that only this computer can reach. Block the Chromecast in the dashboard of the server while a film plays. Start something else on it with another app.

### CST-6: a sign-in of its own

- Each cast has a sign-in of its own at the server, where the server makes one. An administrator can take it away alone.
- When Quick Connect is off or the server allows no more devices for this person, a verified Chromecast gets the person's sign-in without a question. The app can rejoin and stop that cast after it reopens. FCast asks first (CST-13).
- A lost answer or a missing device sign-in never gives the device the person's sign-in. A late sign-in for a cast that was given up goes straight back to the server.
- If the server cannot confirm that a cast sign-in has ended, the app remembers it and tries again when the person returns, before the next cast and at sign-out.
- Either ends when somebody signs out here while the server can be reached, and with it what plays there. What somebody else has cast plays on, also on the device that is chosen.

**Check:** in the dashboard of the server there is one more device while something plays there. Sign out on the phone: the film stops, its place is kept, and the device is gone from the dashboard. Switch Quick Connect off. A film plays on a Chromecast without a question or another device in the dashboard. Close and reopen the app. The remote returns. Sign out and check that the film stops. Try both Chromecast pages.

### CST-7: our own page on the TV

It is at `https://everyfin.org/cast/`, and used by devices that know it (CST-9). Channels, recordings that still run, speakers and displays such as the Nest Hub come later.

- It looks like the rest of Everyfin, also on the first Chromecasts: what is ready, what is coming with its picture, the title and the line with the time for five seconds, songs with their cover and their words. A picture that stands for more than three minutes is dimmed.
- Films, episodes and songs play from a place, with the sound and the subtitles that were chosen, and one follows the other. The next episode is announced when the app would do that too, and has been fetched by the time it is due. What somebody puts next comes next, also in the last moments. A film in HDR stays one where the TV can show it.
- A film that the server has to convert begins from its middle as soon as from its start, and waits for a slow server. One in 4K that the server cannot make in time comes in 1080p instead.
- Subtitles stand where the film shows their lines, in our letters. Signs keep their place, their colours, their size and their fading. What sings along, moves, turns or is a drawing or a picture is drawn into the film by the server. The film never waits for them: they follow when the server has got them out of a large file.
- While somebody looks for a place on the phone, the TV shows it with its picture. The three first generations show the time without a picture, because they lack the memory. An intro can be passed over from the phone.
- What does not work is said on the TV in words, with what to do: the server does not answer, the sign-in has ended, somebody may not see this, it cannot be played. When the server is back, the film goes on by itself where it was.
- It goes on without the phone. It ends after 20 minutes of pause. The remote of the TV can pause it, go on to the next one and stop it. When somebody else in the network sends another film in a way that the page does not know, ours goes on. Only the person whose film is on puts titles in line with it, and the app of nobody else goes from one to another.

**Check:** `tool/test_cast_page.sh` with a server of 12.4 and one of 10.11, in Chromium 70, 90 and today's. The same with `--google`, which takes Google's own player. On a TV: `tool/test_cast_page.sh` can say nothing about HDR on a screen, so play one film in HDR there and look at what the TV says about it.

### CST-8: the page keeps the sign-in to itself

- The page gets a sign-in of its own (CST-6). It is only ever in the memory of the device and gone with the page. It goes to the server in a header and is in no address, in no message to the phones in the network, also not when one of them asks for all that the player was given, in nothing that the device keeps, and in no log. That goes for the player of Google in it as well.
- The page asks nobody for anything but its own folder, Google for its player, and the server that the phone has named. Browsers enforce that for the folder, and the rest of the site keeps its stricter rules. Nothing is measured and nobody is told anything.
- Phones in the same network hear from Google's player what is on and how far, as from every Chromecast, but not where it comes from. Nobody but the page can put a film into that player.

**Check:** `tool/test_cast_page.sh` looks for the token after each of its checks, in every address that was asked for, in every message and in what is kept, and for any address that is not one of those. `tool/test_site.sh` holds the rules in `site/_headers` against this.

### CST-9: our own page where the device knows it

- Our page (CST-7) is the one that plays on Chromecasts and TVs with Google Cast that know it, for whoever casts with Google's code (CST-2). Until Google has published it, only the devices know it that were named there, and on all others nothing is different.
- A device that does not know our page, does not begin with it, that Google's code does not get to (CST-2), or on which our page says nothing for ten seconds gets Jellyfin's page, and nobody hears of that, also when that is found out with the first film. Speakers and displays such as the Nest Hub have that one anyway.
- While somebody looks for a place on the line here, the TV shows it, with its picture as in CST-7. Letting go goes there, and leaving the page here ends it.
- An intro and the like can be skipped here while the TV offers it, with one button at the lower right of the picture. When it goes, nothing comes under the thumb in its place.
- What is asked for shows here at once, and what somebody does with another remote within a second. What is asked while a film still opens is done once it is there. Next and Previous lead to the same title then as later, and leave the film alone when they take each other back before the TV has heard of it. Stop ends it at once also then.
- When the server of the TV is away, that is said here, and is over by itself when the film goes on.
- The switch of CST-2 is for this page as well.

**Check:** the tests in `packages/core/test/everyfin_cast_link_test.dart` and `apps/client/test/cast_own_page_test.dart`, with a pretended device that has both pages. On a TV that was named to Google: choose it, and see our page there. Hold the mark on the line of the phone and move it: the picture on the TV follows. Skip an intro from the phone. Pause with the remote of the TV: the phone shows it. Choose a device that was not named to Google: Jellyfin's page comes as quickly as before, and nothing is said.

### CST-10: what somebody else has on

- When Everyfin's page already plays there for another person or another phone, choosing the device leaves it alone and opens its remote here.
- An app without Google's code, as on a computer, an iPhone or an iPad, has no remote for our page. It leaves that alone, and asks before something of one's own takes its place, as with any other app that is on there.
- When that page is newer than the app here, or says nothing, it is left alone as well. It has no remote here then, and something of one's own takes its place after the question.
- What another person has cast can be paused, moved, turned down, given other tracks and stopped. There is no way to another title in their queue, nothing goes in line with it, and it cannot be taken along to this device.
- Playing something of one's own there asks first (CST-1).

**Check:** cast a film as one person, and choose the same TV on the phone of another: the film plays on, and its remote is there. Pause it from there. There is no "Next", no queue and no "Continue on this phone". Play another film: the question names the first one. Say no, and it plays on.

### CST-11: letting go

- "Stop casting" ends what this person has cast and lets go of the device. It does the same wherever it stands: at the foot of the list, on the remote, as the X of the strip and as the X of Android's notice (PHN-36).
- An app on a TV, and what somebody else has cast, plays on. There it is called "Disconnect".
- Whoever chooses the device in their hand in the list plays here again, and what they had cast plays on there.
- With one in use, the foot of the list also has how loud it is.
- While more than one phone is connected to Everyfin's page there, the list says "Disconnect" as well, and does that for this phone alone. The remote, the strip and the notice stop it all the same.

**Check:** cast a film, open the list, make it louder there, and press "Stop casting": the TV is free, and the film is where it stopped. Cast it again and choose "This phone": it plays on. Choose an app on a TV that plays, and press "Disconnect": it plays on.

### CST-12: the button

- The button for casting is the last one at the top right of every page with something to play, also of a video and of the music that plays. On the inner pages of a phone the face of the person moves to its left.
- It stands still and empty with nothing chosen, moves while a device is on its way, and is filled once it is there. A screen reader hears "Cast to", "Connecting to Living room" and "Casting to Living room".
- It opens the list (CST-1), also while something is in use: there it is louder or quieter, and let go of.
- It is not in the settings, while somebody signs in or enters a PIN, over a book and over photos.
- When the switch of CST-2 is off, the button on phones, tablets and computers goes away. "Play on another device" then stands where it stands without it: in the menu of the person and under "More" over a video. In the menu of a title it always is, and sends that title at once.
- Whoever goes by the keys of a computer reaches the button from the top of a page. Over a video "Play on another device" is under "More" for them, as the button comes and goes with the mouse there.
- On a TV the button is for FCast receivers and the apps of DEV-2.

**Check:** go through the first page, a library, a film, a season, the search, live TV and the music on a phone, upright and on its side, on a tablet and on a computer: it is in the same place on each. Do it with the largest texts and the largest zoom: no title runs into it. Open the settings and a book: it is not there. Choose a device and watch it move, and then be filled. Switch "Chromecasts and speakers" off: it is gone at once, and the menu of the person has "Play on another device". Reach it with the arrows of a keyboard.

### CST-13: play on an FCast receiver

- On a phone, tablet, computer or TV, FCast receivers at home stand in the same list, with "FCast" below the name. The app looks for them only while the list is in sight, also with "Chromecasts and speakers" off.
- The app first asks the server for a separate sign-in (CST-6). Declining a switch leaves the previous cast as it was. An unused sign-in ends straight away. When casting ends, the person leaves or somebody else takes over, the sign-in ends after the last report and the return of any channel.
- If the server gives none, the app asks before sharing the person's own sign-in with this receiver. Other devices on the network could use it until the person signs out here. The same question warns about older receivers and connections without encryption. With a separate sign-in, version 4 and a server reached over HTTPS there is no question about the sign-in.
- Films, episodes and songs go on where they were. A channel plays live. The same remote and strip show what plays. The server learns the place. The next title follows at the end while the app stays connected. Stopping near the end starts nothing. A late report for one title cannot mark the next one watched. If the server refuses a title, "Try again" asks for that entry at the same place with the same tracks. Additions to the queue stay there. What was playing goes on meanwhile, and its end leaves the choice to try again.

**Check:** open the list over a film, choose an FCast receiver and go on there. Pause, go to another place, change the sound and subtitles and turn it down. Check the place on the server. Play two episodes across the end of the first and stop the second from the strip. Try a song and a channel. Switch off "Chromecasts and speakers" and choose the receiver again. Try it from a TV too. Check that the separate sign-in is gone when somebody else takes over. Turn off Quick Connect, decline the question and check that the film goes on here. Try declining while a Chromecast plays. Press Next just after a song starts. Add a title after a refusal, let the previous title finish and try again. Check the title, place, tracks and queue. Leave while a channel is opening and choose another device at once. Close the app during a cast and check the dashboard after opening the same person again.

## On older Samsung TVs

### LTVS-1: the light app

- On a 2020 Samsung TV the light app opens from its own icon. "Choose your server" lists the servers of those who are here already, and "Enter an address" below them. This app cannot look for servers at home, so it says nothing of any. An address, a name, a password and whatever else people type has the page of the other TVs: a line of text with the keys below it, which the number keys and a real keyboard type on as well. Holding Delete takes away one letter after the other.
- The page for signing in has the digits and the QR code of Quick Connect at the left, which let in several people at once (PPL-6), and the people of the server at the right, with "Someone else" and "Forgot your password?" below them (PPL-2). What the server has to say stands at its foot. Without Quick Connect there are only the people. Why somebody was not let in stands above them, and the remote stays where it was. Somebody the server has signed out comes first there, and gets in without their PIN, which stays. Whoever is at a server that has moved or does not answer is asked what to do, as on the other TVs (PPL-3).
- The page for choosing a server has a QR code beside the list (PPL-12). A phone with Everyfin brings the server and signs in whoever is chosen there. On one without it, a page takes the address and then opens the server's own page for letting the TV in. Nothing at home can come to this app by itself, so both always go by way of our meeting point. Both show the same number first, as on every TV. Without the internet there is only the list. Check: scan the code with a phone that has Everyfin and choose two people. Both are on the TV, and the first is watching. Scan it with one that hasn't, and type a wrong address first. The phone says so and shows the form again.
- The bar shows the person, Search, Home, the libraries in server order, a heart for Favourites, Settings and a clock. Up from the first row reaches the bar. Stop on a place to see it or press Down to go straight in. Where there is no room for all places, the one with the highlight, or else the open one, stands in the middle. The person before them and the clock after them stay where they are. The clock changes when the minute does, and is right as soon as somebody comes back. Back from anywhere in a place leads to the bar, from there to Home, and from the bar on Home it asks about leaving. Down returns to where the highlight was. A menu, a page of the settings and digits in the search end first. On the bar Play, the digits and the channel keys do nothing. On the tabs and the tools of a place, and in a panel at the side, neither Play nor the channel keys do.
- Favourites groups the person's choices by kind. Open Collections, Playlists and Recordings where the server offers them. Start a playlist at any song or video. Hold OK on an entry to move it or remove it when the person may edit the list.
- Home shows the same rows as on the other TVs, including On now where available. It begins with the places of last time, and after a second also with the first rows of last time, as on the other TVs (SPD-1): none of the places opens and no title shows before the server has said what this person may see. The first row can open while the others are loading. Later rows appear below it without moving the highlight, and the rows of suggestions (NAV-2) last of all. A row that holds only the start of something ends with Show all. What changes in one row changes there, also under a menu and while the highlight is on the bar. The line on a programme grows with the minutes. What somebody watches on another device and what the server gains shows here and in the lists of a library after a few seconds, or once a video is over. Without anything else to show there are the libraries. Above them are the picture, name, facts and a few words about the highlighted title. Hold OK on a card for its choices. Open a film, a series, a season or an episode. Back returns to the same card. After watching an episode, the series offers the next one.
- The page of a film, a series, an episode or a video is the one of the other TVs, with the same things in the same order, words, sizes and places. At the top are the logo, the line that goes with it, the facts, what the file is made of, who made it and the start of the description. Up from the buttons reaches the description, and OK opens all of it with everything else the server knows. Below the buttons stand the version, the sound and the subtitles where there is something to choose, and Play goes by them. Then come the other parts, the seasons and their episodes, the cast and crew, the guest stars, the chapters, the extras, the showings on live TV, the collections it is in, titles like it and what else the library has of its kind. OK on a chapter plays from there. Stop on a season to see its episodes, and the highlight is where it was in each. Empty cards hold their place until they come. Back leads to where the highlight was, and what was still on its way comes then. What there is nothing of stays out. The page opens with what the card knows: the logo or the name, the facts, the description and the picture behind them are there at once and stay where they are, and the buttons and the rest come to them. So do the pages of a season, a collection, a person, an album and a playlist. An artist has their photo at once and their name a moment later, because where it stands depends on what there is to say of them.
- All episodes of a season, a playlist and an album each are a list with its cover, its facts and its buttons at the left. Left and Right lead from one to the other, and the highlight comes back to where it was. A season says of each episode what it is about, how long it is and how far it was watched, and begins at the one to watch. An album has its discs under headings, the sign on the song that plays, and below it more from the artist, their music videos and albums like it. A collection has its picture, its description and its titles in their order, as a grid where all are of one kind and otherwise in rows. One with nothing in it says so, and tells whoever may fill it how.
- Hold OK on a card, or press More on a page, for everything that can be done with it. The choices, their order, their words and their signs are those of the other TVs, and nobody sees one that they may not use. Play it from the start, shuffle it or go to what it is part of. Mark it, put it in a playlist or a collection, also a new one, show a list on Home or take a title out of Continue watching. Read about its file, and where allowed search for subtitles, refresh its information or delete it, which asks first. More on a page leaves out what leads there again and what has a button on it. A card is right at once after a change from its menu. A page is right at once after any change, also for whoever pressed Back before the server had answered and when it was made on another device. It does not blink, and the remote stays where it is. It waits for whoever carries an entry to another place, and the screensaver stays on. Check: open a film, an album and a season, and mark each on a phone. The heart or the tick is there within a few seconds. Then press the heart and straight away Up to the face: the highlight stays on the face. In a playlist, move the last entry while another device takes out the first: the one that is carried stays in sight, and after OK it stands where it was put.
- A playlist can be renamed, and whoever owns it says who sees it and who may change it. Whoever may fill an empty collection or playlist reads there how to do so. While a song plays, its menu keeps the queue as a playlist, clears it and has the sleep timer. Hold OK on a song in the queue to play it next, move it with the arrows or take it out. The highlight stays on that song. What the menu asks for or shows lies over the song, and the page below both stays as it was.
- Choose Play on another device in the menu of a title, over a film or a channel, or under the person in the bar. What is on here goes there with all that follows, from where it is. Everything chosen after that goes there as well. A channel that is being recorded asks first whether it is to be live or from the start, as it does here. A page shows what the device has on, with its line, its buttons, tracks, queue and volume, and More lends it the arrows of this remote, types there or leaves a message. Back leaves the page and not the device. As long as something is on there, the keys for playing are for that on every page, and only Play on another channel goes from one channel to the next. Photos keep these keys for themselves. Continue on this TV brings it back. Disconnect lets the device play on. Chromecasts and FCast receivers are not in the list, because a page on such a TV cannot look for them.
- The person at the left of the bar opens the menu of the other TVs: everyone else who is signed in here, Watch together where that is allowed, Play on another device, Don't note what I watch where that is allowed, Add someone and Manage people. A page without the bar has the face in its corner. Up from the top of it leads there, unless somebody holds the key, and Down, Left or Back lead to the page again. While music plays Up leads to the song first, Right from there to the face and Left back to the song. While nothing is noted, an eye with a line through it stands beside the clock or beside that face. The menu has every key while it is open, also a held arrow, the digits and the keys for channels and for playing. What was still on its way to the page behind it arrives there and leaves the menu open. Back returns to the person, also from Manage people and the other pages that the menu leads to. From the bar the place that was open is there again below it, from its beginning. From the face in a corner the page is there as it was left. Whoever is on the face or on the song when a page arrives stays there. When the server ends a sign-in, a message says so. Manage people shows everyone on this TV. A PIN shows as four circles that fill, and the code of another device has a place for each digit. What was wrong is said below them, and the digits go. Whoever looks after the server can let in that device as somebody else, with the button below the keys. Down from a face reaches Set a PIN and Remove. Enter a new PIN twice. A protected person must enter theirs to open the profile, change or clear the PIN or remove a signed-in profile. After a minute away on the TV’s start page they must enter it again.
- Somebody who may only watch for so long each day (PPL-4, PPL-9) reads what is left beside the clock, on the page of a title that does not end today and near the end over a film. A line says when ten minutes and when one are left, and that an episode is the last one for today. When the time is over, the film or the channel gives way to the page of the other TVs, which says when there is more and goes on from there. It comes again for whoever presses Play after that, also with the simple home page. An administrator with a PIN on this TV can give 15 more minutes there. Music goes on. Nobody without a limit costs the server a question about it.
- An administrator finds Screen time for children (PPL-10, SRV-7) in the menu under their face while it is on, and always on the page of the server in the settings. It lists everybody whose time can be set and what is left of it. The page of one of them gives 15 minutes more or less for today, sets every day and single days, and names the one device on which they may download films. It goes on by itself while they watch.
- People who sit together get something that suits all of them with "Pick for us" (PPL-11, SRV-9). The sofa stands between the face and the search in the line at the top. It is also in the menu of the face, and below the faces on "Who's watching?" once the server of that person is known to offer it. Who is there is ticked at the top of its page, with a PIN once each time. Below are five films next to each other, others with one press, series, and how long it may be. A film plays for all who are ticked, also from its own page, and the page is where it was after that. Back leads to where it was opened from, such as the sofa, the page of a film or that of a channel, also after a film. The channel goes on below until a film takes its place. On "Who's watching?" home comes first for a moment.
- Settings has the names Profile, Home, Display, Screensaver, Playback, Subtitles, Music, Requests where the server offers them, Server and About at the left. The page of the one that the highlight stays on stands beside it, in groups on cards, with switches and with what is chosen at the end of each row. Right or OK goes over to the page, Left or Back returns to the names, Up from the first row leads to the bar, and what a page leads to stands by itself (PPL-13). The choices that follow someone between devices in Everyfin do so here too, even if they change person straight away. "Arrange libraries" shows each with its picture and where it opens, also those of music, photos and live TV. One that is moved goes along with the arrows, and Back puts it where it was. The order changes in the bar once the server has kept it. The screensaver and the quality of a connection belong to this TV. The first key wakes the screen. Every setting of the other TVs is there, except for what this one cannot do: it has no picture to choose for a profile, no volume of its own for songs of the same loudness, no theme songs or videos, and no subtitles in the look that a file gives them. Whoever runs the server reads there what our plugin does, and sets how long children may watch. Signing out, and removing a password, a picture or an address, asks first. The light app has the English words it carries with it, and both typefaces: Typeface under Display changes to the one that is easier to read, at once and on every page. About sends a report to the server, and has the privacy page as a code for a phone and the licences of what others made.
- Under Display, everything can be drawn at 80, 90, 100, 110 or 125 percent, and the page has the new size at once. It goes with the person to their other TVs. Larger, big pictures give way to the words beside them, a title over the rows has fewer lines about it, and lists, menus and the guide show as many rows as there is room for. Subtitles are never smaller than usual. Check: at 125 and at 80 percent, look at Home, a film, the guide, the channels, a long menu, a song with its words and every page of the settings. Nothing is cut off, and the highlight never leaves the screen.
- Only the highlighted card has its name in bright letters. On Home the white outline moves at once. The cover grows and the words change when the highlight settles. Rows move in one step. Drawing each step of a slide or enlarging every passing cover takes too long on this TV. The large picture waits for a pause and replaces the last one without a fade to spare the TV a second layer. Leaving the page releases both the picture and any unfinished request.
- On Films or Series, Down from the bar reaches the tabs and OK goes straight to the titles. Stop on a tab to see its rows. Favourites, Collections and Playlists here belong to this library. Open a genre or studio to see all its titles. Series also has Upcoming, Episodes and Networks.
- Up from the first row reaches Sort, Filter and View. Choose the same order again to turn it around. Filter by several things together. The server keeps the order and shape of the pictures for this person. The TV remembers the filters and whether to show titles. Play all, Shuffle, Surprise me and Search appear where they apply.
- A long list opens a few rows at a time. Hold an arrow to move through it. The channel keys move two rows, also in the lists of what the library lacks. In a list of at least 40 titles, press Right at the edge for the letters (TTL-7). In name order a letter finds its place. In other orders it narrows the list until chosen again. Episodes have no letters.
- Search has its own keys on the screen, and a line with a cursor above them. Before the first letter there are earlier searches and something to pick. What this TV knows comes with every letter, and the rest in rows by kind once somebody pauses. A letter that leads to none of it is faint. Hold OK on Delete to take away one letter after the other. From a library, choose Everywhere below the keys to look outside it. The number keys of a remote can stand for letters once the names are here (FND-1), with the words that they can mean above the keys. Back takes away a digit. OK after a number goes to the matches, even if they are still on their way. A channel that is found starts at once.
- Rows in the search, Favourites and the tabs of a library come one after the other, each where it belongs. One that is on its way holds its place open. The highlight stays on its title when rows change, also on the next episode once one is over.
- Music has the tabs of the other apps: Suggestions, Albums, Album artists, Artists, Playlists, Songs and Genres, and begins with the one chosen in the settings. Lists of albums and songs have an order, and those and the artists a filter, which both come back the next time. A genre has its name for a picture and leads to its albums. Choose a song and the rest follow. Show the queue or the words beside the cover. Shuffle, go back a song, pause, skip, repeat or mark a favourite. More has the sleep timer and Stop. The last minute of that asks on the page of the song, and is only said on any other (PLY-12). Up reaches the time line, then the queue or the words. OK on a timed line plays from there. The Samsung player has no volume of its own, so there is no setting to even out loudness. Back leaves the music playing. A small sign of it then stands in the corner at the top of every page, left of the person, with its cover and whether it is on. Up from the top of a page or from the bar reaches it, and so does Right from the end of the bar. OK opens the song again. Nothing else lies there, at any size, and further down a page it goes away with the person. A film ends the music. After five minutes without a press the song moves on black (MUS-5).
- An artist has a page with their picture, their genres and a few lines about them. Play, Shuffle, Instant mix, All songs and the heart stand below. Then come the songs heard most, the albums, those of others they appear on, the music videos and similar artists. OK on a song plays it and the rest follow. All songs has them one below the other with the album and the length, and they can be sorted and filtered. The one that plays has a sign. Hold down in either list and the highlight stops at the last song. In All songs it stays in the middle, and Channel down and up move a page. Play in the choices of an artist or an album plays all of it, and the play key does too.
- A library of music videos has wide cards with the artist under each name, and the tabs Suggestions, Folders and Playlists. Play all goes from one to the next, and Shuffle mixes them. The search finds them, and the artist's page has a row of them.
- A library of photos has the tabs Folders, Photos, Albums and Videos, and a grid of six across. Sort by name, the day they were taken or the day they were added, the same for every photo library, or show only the favourites. Hold OK on one for its details and the heart. The grid is not split into days, as on every TV. Home, Search and Favourites have photos too, and one opened there has the others of its folder beside it. Show all at the end of a row leads to cards of the same shape. Where there is nothing to play, the app says so.
- OK shows a photo on the whole screen. Left and Right go to the one before and the next. While a key is held only the numbers run (PHO-1). The name, the day and the number go away after a few seconds. Down brings them back with Slideshow, Zoom, the heart, Shuffle, the time for each photo and Details. Hold OK to come closer, look around with the arrows and press Back to see all of it. A film taken with a phone shows its picture until OK plays it. On the way back the highlight is on the photo shown last. A photo that has not come after half a minute is asked for again, and so are its details when the server was away.
- The slideshow runs from the photo on the screen or from the top of a list, and plays the videos on its way (PHO-2). After the last photo it begins again with the first, and each one stays until the next can be drawn. Any photo can be left for the next one with the arrows, and the play key stops it and lets it go on. One photo replaces another without a slide or a fade. The TV gets them at the size of its screen and draws one at a time. The one before and the one after wait as the server sent them. Coming closer enlarges the same picture, because there is no room for a finer one.
- Play and Resume use the TV's own player, and the server converts what it cannot play. If the film barely moves at the start, the app asks once for a simpler version from the same place. If that fails it says why and offers Try again. In the browser of a computer only files that it can play by itself work.
- A film opens with its title, the place, its length and when it ends, as on the other TVs. Any key brings them up again. They go away after a few seconds of watching or with Back, and the next Back leaves the film. While something that was opened from More lies over them they stay, and Back leads to More again. The line is cut where a chapter begins. OK pauses and plays. Left, right and the winding buttons take the steps this person chose. Hold an arrow or press several times to move the mark, with a preview where the server has small enough pictures. One jump follows when the hand rests or on OK. Back cancels the move (PLY-1).
- Once the film has opened, Down reaches the tracks, chapters, previous and next title where available, the heart and More. More includes quality, picture size where available, subtitle timing and style, repeat, the sleep timer and playback information. The lists of tracks are in the order of TTL-1. Left moves the subtitles earlier and Right later. The TV has no mouse controls for volume, a small window or full screen. The next episode keeps the choices of tracks (PLY-4). The page shows words in the person's size and colour, including styled subtitles as text. The server draws in pictures, also those of Blu-ray discs.
- An intro and the like can be passed over (PLY-2), and during the credits a card with the picture of the next episode offers Play now and Hide (PLY-3). Between two episodes a page says what comes next and counts down, or asks whether somebody is still there. The last minute of the sleep timer has a card as well (PLY-12). All of these have the remote as soon as the bar is away. With the bar there, Up from the line leads to them and Down back. Hide puts one away for good, and a button to skip goes by itself after eight seconds and comes back with the bar. What cannot be played says so in the same place, with Try again, Play it another way and Send a report. The large buttons of the simple home page have the same cards. After a long pause it goes back a little (PLY-17). Coming back from the TV's start page shows the film paused, even when it was still opening. When the app closes it tells the server where the film or song stopped.
- Live TV has a place among the libraries when the person may watch it and there are channels. It opens on Guide unless the person chose another section. Channels shows what is on, how far it has got and what follows. OK watches it. Right opens the guide.
- The guide shows five half hours on the TV. A line marks the time and a shade marks what is on now. Move across by programme and up or down at the same time. Now above it goes back to what is on. Whoever comes back to the guide hours later finds it at now as well. OK watches a programme that is on and shows the details of one still to come. Hold OK on a programme or a channel for its choices. More on this channel opens a page with what comes up on it. Over a channel that is on, this page and the one about a programme leave the picture running. Back leads to it, and Watch goes over to the other channel there.
- Up from the first row reaches the day, channel filter, number keys and guide settings. Up again reaches the sections. Choose the channel order, colours and marks such as Live and New. The server keeps these choices for this person. A number on the remote finds a channel in either list or plays it over the picture.
- While watching, Up or Down opens the channel list beside the picture. OK chooses a channel. The channel keys change the name at once and tune in when the presses stop. OK on the picture brings back what is on and what comes next. OK again pauses. Down reaches the buttons in the order of the other apps: Go to live once the picture is twenty seconds late, Channels, the number keys, the last channel, From the start while it is being recorded, Record where allowed, Guide, the sounds where there are several, the subtitles, the heart and More. Where there is no room for all of them they move along with the remote, each with its whole name. Left and Right on the line wind where the stream allows it. While the picture runs Back puts all of this away first, and the next Back ends the channel. In the last minute of the sleep timer its card has the remote while the bar is away. More has what it has over a film and a channel can do, with the sleep timer, the other people here and watching without a note.
- A channel goes on under everything that is opened over it: a programme's page with its description and the options of its series, somebody else's home page, and a film or a person that is opened from a programme, with the people over that. Only what plays itself ends it. "Pick for us" and the details of what it suggests lie over it as well. Play/Pause and Stop are for the channel there too, except on the page of something that can be played.
- Programmes shows what is on now and what is coming, by kind, and moves on by itself when something is over. Recordings shows what is being recorded, what is finished and the folders. Schedule shows what will be recorded in time order. Series shows the rules and the episodes they will record. Someone who cannot record sees only parts they can use (LTV-6).
- Choose Details to open a programme's page. It has the channel, the times, the episode, who is in it and others like it, and OK on its description opens all of that. One that is no longer in the guide says so, with Try again. Back from a person or another title leads to the same card again. Record one showing or the series, change how early to start and how late to stop, or call it off. A red sign marks a recording. Stopping one already under way asks first.
- A recording still being made starts at the beginning. The line shows how much has come in. Wind through it or choose Go to live. From the programme or channel, choose Live or From the start (LTV-2).
- People watch together (DEV-3). Watch together is in the menu of the person and under More over a film and a channel. It lists the groups with what they do and who is in them, looks again every few seconds, and starts a new one with what plays here. In a group the bar has a button for it beside the face, which leads to who is in it, the way out and the settings. What one of them plays comes over whatever the others are doing, a film, a channel or an album, in any order, and Back leads to where they were: a page, the guide that a channel was chosen from, or a menu that was open. Whoever goes out of the film is told that the group goes on, and finds the way back in the same panel. A sign at the top left of the picture says why it stands still, and who watches as long as the bar is there. What somebody may not watch does not come, and says so. A TV that was away for less than ten minutes joins again by itself. That goes for a channel too, which is there again while the group still has it. With the six places a channel of the group has the large buttons, as any other. One that jumps slowly does so once, to the next place where the picture can start, and waits there for the others. Nobody is asked about groups before somebody opens the panel.
- A channel that stops says what went wrong and offers Try again. Leaving a channel gives the tuner back, even when the answer comes later. The app also gives it back when it goes out of sight.
- With the simple home page on, its six places are the first page here too. OK or a digit opens them, and 0 leads to everything else in large pictures. A title, a series and what plays have the few large buttons of the other TVs (SIM-1 to SIM-4). What a helper changes or starts from afar arrives here, and somebody else's page can be looked after from Settings, from More on a title and from the menu of a channel (SRV-12, SRV-13). A few words for a title are typed with the keys on the screen. A place with pictures shows them one after the other, and one with a book opens it where somebody stopped. A book or an album that a helper starts over a film takes its place, an album with the page of what plays. Stop also calls off what a helper has only just asked for. While music plays, its sign has the corner to itself on these pages. Everything else has the requests too, but the six places ask for none of it: the search has no suggestions and no message says what has arrived.
- Where the server asks Seerr for this person (REQ-15), Discover stands beside Home, with a number for whoever has requests to decide. It has what waits, what this person requested, suggestions and the rows that Seerr has (REQ-12). A plus sign is on what can be requested. The page of such a title has its facts, its seasons and the people in it, and one sentence that says how it stands and keeps up by itself. Up from the buttons and OK open all of the description. Request asks once more, for a series with the seasons to tick and what is left of the allowance. "Your requests" and, for whoever decides, "Waiting" and "All" are lists behind the last row. OK on one that waits opens it with Approve and Decline.
- What was requested is a row on Home as well, in the place that the settings give it, and a message at the top says when something has arrived (REQ-17). The search ends with what the library lacks, and has suggestions before the first letter. A film, a series, a collection and somebody in the cast end with what is missing around them. A series also says which episodes are on their way, and offers the seasons that it does not have (REQ-10). A person opens with their picture, their life and what they are in, also from the search and from Favourites. Without the plugin or without Seerr there is nothing of it, and one with an age limit does not get it. This app cannot sign in at Seerr by itself, because a page has nowhere to keep that (REQ-2). It has no trailers of titles that are not there, and the message of what has arrived is only to read. Whoever loses their account at Seerr while the page of such a title is open comes back to what it was opened from. Discover then says what is wrong.
- Live TV opens with its tabs and tools, and the channels follow. Whatever takes longer than a moment shows the fins of the app's icon, which light up one after the other: in the middle of a page, a list, a panel or a picture, never as words.
- What could not be loaded has a sign, a few words and Try again in the middle, below the bar where there is one. That goes for a page, a list, the guide, the values of a filter and the list of other devices. Once the server is there again it goes on by itself. When even Home fails, Find the server and Switch person stand beside Try again, and Send a report does where nobody expected the error. Pictures that failed come by themselves once the server is there again: covers, the large picture, faces, the signs of the channels and what comes from outside. What the server refuses has the words of the other TVs: one thing for a page that it does not give out, another for something that this account may not do, and a third when even Home is refused, which is what happens outside the hours of an account. A heart or a tick that the server does not take leaves the page as it is, with a message at the top.
- What lies over a page has the remote to itself until it is closed, and the highlight is where it was before. What changes on the page meanwhile waits for that.
- Books and comics are where the other TVs have them: in their library, in Continue reading, in the search, among the favourites and in the menu of a card. They open at the same words or the same page as on any other device, and the server hears of every page (BKS-1). A page of text breaks at the same lines as on the other TVs, and has their sizes, colours and columns (BKS-2). A comic has their three views, both directions, the zoom and a page that is broken (BKS-3). A book that cannot be opened says why (BKS-4). A comic keeps the page on screen and the ones beside it, and no more.
- An audiobook plays on with its next file. Its page has its other files and its chapters, and so does the page of what plays (BKS-5), which opens at once. After Stop its own page offers to go on from there, also where the server has no line to say so. The speed is not offered on such a TV, because its player knows no other one. Where a player does, it is there.
- There are no theme songs and no theme videos, because the player of this TV cannot play more softly than the TV is.

**Check:** enter an address that does not answer, then one that does. Type with capitals and signs, and hold Delete. Try a wrong password, sign in, add someone by code and start again. Add somebody on the server that is listed first. Let in three people with one scan, once while the page for a password is open. Forget a password: type a wrong PIN from the file on the server, then the right one. Turn off Quick Connect and write something into the login disclaimer, and look at the page again at 125 percent. Choose a person, move across a row, go down and come back. Finish an episode and go back through the season and series to Home. Check the highlight and which episode Play offers. Leave the app from a title for ten minutes and come back to the choice of people. Try Home again after a failure. Delay the server's answers for the rows of Home by three seconds and start the app again: the places are there at once, the titles of last time after about a second and a half, and the highlight stays on its title when the new ones come. Start the app with the server off, look at Find the server and Switch person, and turn it on: Home comes by itself. Turn the server off, open Films and All songs and choose a filter: each has the sign, and Try again works once the server is back. Give somebody hours on the server that are over and choose them: the app says that the account can't be used right now. End a sign-in on the server and sign in again. Sign out and check that the other person is still there.

Choose a PIN, give a different number the second time and try again. As an administrator, sign in another device as somebody else, and give a wrong code first. Change person and come back. Try the wrong PIN to enter, change or remove the person. Leave part way through a PIN, return a minute later and try Back. Check that no old page opens. Check the clock and Next up choices on two devices in both directions. Choose a screensaver, start it and press Back once. Hold Down on the names of the settings: the page beside them changes once the highlight stays. Open "Rows" from Home, change one and go back twice: the highlight is where it was each time. Turn the last switch on a long page on and off, and see that the page does not move. Remove your picture, and give yourself another name and picture in a browser: the bar follows both times. Add the address that leads to the server from outside, and remove it again. Choose 720p as the largest picture that the server makes, and play a film that this TV can't. With German as your language and French as the second one, play a film in English and French. Restart the server: a message at the top says so, and another that it is back.

Give somebody a limit, and watch a film as that person until ten minutes, one minute and nothing are left. Lay each of these moments beside another TV. Go back, press Play again, and do the same with a channel, with the last minutes of an episode, and with the simple home page. Have an administrator with a PIN on this TV give more: give a wrong PIN first, go back once, and then go on from the same place. Without a limit, see in the log of the server that nobody asks about one. As an administrator, compare Screen time for children with another TV. Give more and take it back, set a day, set the same again, choose another device for downloads, and set something that somebody else has changed a moment before. Turn the server off and open it: Try again is in the middle below its title.

Do the check of PPL-11 with the remote as well, and lay the page beside another TV, also at 80 and 125 percent. Begin it from the sofa, from the menu of the face on the page of a film, and from "Who's watching?", and go back each time. Hold OK on a film: Details and Play on another device lead back to the same five. Watch a channel, open its page and go to "Pick for us" from the face there: the first press plays a film, and after that Back leads to the page of the channel. Open it once more from the face on its own page, tick somebody else there and go back: the first one is as it was. Play a song and look at it at 125 percent with four people on the TV: nobody is behind the sign of the song.

Shuffle a playlist and turn Shuffle off. Check the original order. Pause a song, go from the controls to a timed line and play from there. Switch to the queue, try a different song, change repeat and open the sleep timer. On a film, try the heart, change the subtitle timing, then go to the next episode while a menu is open. Check that the old menu disappears.

Hold OK on a film, a series, a season, an album, a song, a person, a playlist and a channel beside another TV, as an administrator and as somebody who may do less. Compare the choices. Put a film in a new playlist, give that another name, let somebody else change it and empty it. Show it on Home and take it away again. Take a film out of Continue watching and check its place on another device. Delete a film, and choose Keep first. Move a song in the queue, press Back while it moves and check that it is where it was.

Play something in another app and choose that device here: for a film from its card, for one that is on and for a playlist in the middle of a song. Pause, wind along the line, change the volume and go to another title in the queue. Press Back, go to a second film and press Play/Pause: the first one pauses there. Play the second from its page and check that it goes there too. Open the list of devices on Home just before the full hour and wait: it stays, and so does the highlight. With the six places, press the number of a channel. Choose a channel that is being recorded: it asks first, and Back leaves the other device as it was. Continue on this TV. Switch the other device off and check that the message comes and the page goes.

Compare Home at 1920 by 1080 with the same library on another TV. Hold back On now. Hold OK on the first cover in Continue watching. Check that the menu stays open when On now arrives and Back returns to the same cover. Watch a film of Continue watching to its end on another device: it goes, and the highlight stays. Do so again with Films open: the cover gets its tick. Take back a request from its menu on Home while an episode is finished on another device: the question stays until it is answered. Move quickly past several covers and wait. Check the words, the last picture and the number of picture requests. Go up to the bar. Pass one library and pause on the next. Check that only the second opens. From well along a row on Home press Back twice and cancel: Down returns to the same card. Change the order of the libraries, go straight to Favourites and check the bar. Open the menu of the person while rows are changing. Check that it stays open. Stop noting what you watch there and open a film: the sign is beside the clock and then beside the face. Press Up on the page of the film until the face has the highlight, open the menu and go back to the page with Down. Do so again while a song plays: Right leads from the song to the face. From Films open Manage people and press Back: Films is there with the face lit. Open it over the guide, hold Down in it and press a channel key, a digit and Play. Nothing behind it moves. Go to Favourites and open the menu before they are there: they are on the page once it is closed. With twelve libraries, at the usual size and at 125 percent, go along the bar to Settings and back. Each place can be read while the highlight is on it. Watch the clock until the minute changes, then come back from the TV's start page an hour later.

Resume a film. Check when it ends and let the bar disappear. Wind with each button, hold an arrow and cancel, then press several times and wait for one jump. Leave during a jump and open another film at once. Check the position on the server. Try a film that stands still at the start and press Try again. In an episode skip the intro, let the button for that go by itself and bring up the bar: it is there again above the line. Shortly before the end press Hide on the card, then do it again with the next episode and press Play now. Let three episodes play without touching anything and answer the question. Put the cards and the page between two episodes beside another TV at 80, 100 and 125 percent. Change the sound and turn on subtitles. Jump, pause for a minute and go on. Check the words against the sound. Move two lines of large subtitles to the top and check both lines are visible. Try picture subtitles, stretch the picture and open the playback information. Go on to the next episode and check the tracks. Leave the second episode halfway. Start it again from the first one's page and check how far it goes back. While another film loads, press Down and check that the last film's sound choices are gone. Put the TV on its start page and come back to the paused film.

In a library of 5,000 films hold down and across, jump to M, press Left and go up into L. Choose the newest first and combine Unwatched with a year. Clear the filters, try wide pictures with no titles and open the library again. Open a favourite, a collection and a playlist from Films. Try a genre, a studio, Play all, Shuffle and Surprise me. Search from there, then everywhere, with four letters and with the number keys. Hold OK on Delete, then find a channel and press OK on it. Press OK immediately after a number and check the search and the highlight. Open an artist, a playlist and an album. Play the second song, shuffle and turn it off, pause and go on from Home. Open the strip, check the words and leave it for six minutes. Wake it with one press. Open the strip while a song loads and go back. Check that the page stays away when the song starts. Close the app during a song and during a film and check the last reports.

Go along the tabs of a library of music. Sort its albums by the newest, filter them, go to the songs and come back: both are still there. Press Play on the tab of the songs and in the panel with the orders: nothing starts, and Back closes only the panel. Mark an album as a favourite on another device with Suggestions open: it joins the row. Open a genre and shuffle it. Open an artist from the search. Play the third song and check which one follows. Hold down through the songs, then go on to the albums. Open All songs, sort them by album, filter them and go to an album from the choices of a song. Come back and check that the highlight is on the same song. Press Channel down and up in a list of several hundred. Mark a song, go back at once and play another. Check that its page stays. Hold OK on an album and choose Play. Play all in a library of music videos and skip to the next one. Open the last photo of an album with thousands, hold left for ten seconds, let go and go back. Check that the highlight is on that photo. Press Right thirty times as fast as you can and check that the last one comes at once. Come closer to one and look at each corner. Start the slideshow in an album with a video, change the time while it runs and pause it. Turn the server off and on again. Let the slideshow of an album with three photos go round: the screen is never black in between. Leave half an hour of slideshow running and check that the app is still there. Choose another order in a folder and check it in the library too.

Put each of these pages beside the same one on another TV, at 80, 100 and 125 percent: a film with everything, one that the server knows nothing about, a series, an episode, a season, an album with two discs, a collection of films, a mixed one, a playlist and a programme. Open the whole description and go back. Choose another version, sound and subtitles and press Play. Play from a chapter. Go along the seasons and press Down before the episodes are there: the highlight is on the one to watch as soon as they are. Open the description before they are there and go back: they still come. Watch a minute of an episode, go back and mark it as watched in its row: the button names the next one. With "Go back when you reopen a video" on, a chapter still begins where it does. Hold back what belongs to a film: its page opens and plays all the same. Take the server away while a series opens, and press Try again once it is back. Hold Down in a long season: its pictures come once the key is let go. Open a programme, have the guide lose it and open it again. Open an empty collection and an empty playlist. Mark a playlist as a favourite from its menu: the highlight is still on More.

Open a favourite, return to the same card and try the next row. Open a collection and return from its second film. Start the second song and the second video of two playlists. Move an entry and check its new place. Try someone without these libraries.

Turn on the simple home page. Open each place with its digit, go back and start the app again. Watch a film to its end, wind with the buttons hidden, choose large subtitles, then change channel from a place and with digits. Have a helper change a place, start a film while another one plays and turn the page off during a film. Have them start an album and then pictures over a film, and press Stop right after they have asked for something. Hold OK on an episode, and use the keys for the next and the last one. With music on, look at the clock and at Everything else. Take a title away, the network, then the plugin. Put the network back: the pictures of the places come by themselves. Go to Discover from the settings and press Back: the six places are there. Open a film among the pictures of a place: it has the large buttons. Let the screensaver come over the six places and press a digit. Come back from the TV's start page after a minute with a PIN. Look after somebody else's page from Settings and from More. Compare the pages with another TV at 80, 100 and 125 percent.

Start a group on one TV and join it from another as somebody else, with a film on and with none. Pause, go on and wind on both, and check that the pictures are at the same place a few seconds later, also in a film whose picture can only start every ten seconds. Start a channel and then an album on one of them, then a film, and another album. Each time the other shows only that, and Back leads to where it was: try it from the page of a film, from the guide, with a menu open and with the page of the song open. Leave the film on the other, go back into it from the panel, then leave the group: the film goes on alone. Open Watch together from More over a film and over a channel, wait ten seconds and press Back: More has the remote. Play something that the other person may not see. Put one TV on its start page for a minute and come back. Change the settings of the group and start the app again. Do it as somebody who may only join, and as somebody who may not join: nothing leads there.

Record a future programme. Check its mark in the guide, the time in Schedule and the options on its page. Change a series rule and check which episodes remain. Open a running recording from the library and from the guide, check that it starts at zero, wind ahead, then go to live. Try again as someone who can watch but cannot record.

Over a running channel open the page of a programme, its description, a film that is like it, somebody from that film, the options of its series and somebody's home page. Press Play/Pause on each of them, and Back until the picture is there: the channel has not been opened again. Press Stop on one of them: the channel ends and its tuner is free. At 125 percent, go through all the buttons of a channel that is being recorded. Set the sleep timer from More and wait for the question. Press OK once to stay awake, press Hide the next time and let it end the channel. Do the same with an album, once on the page of the song and once on another page. Open the sounds and the subtitles of a film with two tracks of one name and compare them with another TV.

Choose tomorrow in the guide, go back to now and show only favourites. Try that with none. Change the order and the colours. Check them on another device signed in as the same person. Hold OK on a channel and add it to favourites. With 300 channels and two days of programmes, hold Right into tomorrow and Down to the last channel. Press Back and Down: the guide is still at tomorrow. On the bar press Play and a digit, and nothing tunes. On the tab and on Today press Play and Channel down: nothing tunes and the guide stays. Watch a film to its end on another device while a channel is on, then go to Home: it has gone from Continue watching. Turn the server off, open Recordings and turn it on again: the rows come by themselves. Plan a recording on another device while the highlight is on the bar above Recordings: it stays there. Go back to now from above the guide. From tomorrow open Channels, move down several pages and check what is on now. Open a future programme, watch one that is on, try a number with a point and one that does not exist, then use only the arrows and OK. Open the list beside the picture. Move the highlight and close it without switching. Try the heart, start a recording and stop it. Pass five channels quickly with the channel keys and check that only the last opens. Pause, wind back and go to live. Try a channel that never starts and one that breaks. Check on the server that no tuner stays taken after Back, also while opening, and after the TV leaves the app. Try a person without permission and a server without channels.

Request a film from Discover, take it back, and request two seasons of a series that already has one on its way. As somebody who decides, approve one and decline one, from the list and from the menu of a card. Decide on another device while the page of that request is open. Leave Home open until a request arrives: the message comes, and the row says so. Go through every row of Discover at 1920 by 1080 beside another TV, then the page of a title, the seasons, the lists and a person. Open a collection, a film, a series and an actor of the library and go to their last row. Search for a film that is missing. Stop Seerr, then come as somebody it does not know: Discover and the settings say so, Try again works, and Discover comes by itself once that is over. Turn it off in the settings, then come with an age limit. Discover, the rows and the buttons are gone. Take it from somebody while they look at a series that lacks seasons: its rows and its button go too. Remove somebody at Seerr while they have a title from Discover open, then again with one that a collection lacks. The first time Discover says so, the second time the collection is there. While Seerr takes some seconds, approve a request: the fins light up, no key but Back does anything, and Back leaves at once. Open a film, press OK on somebody in the cast before the last row is there, and come back: it is there now.

Read a few pages of a novel, open it on a phone, read on there and come back: each time the same words are on the page. Do it once with the largest text and once with one column. Hold Right for ten seconds in a long novel and let go: the page is there within a second. Choose a chapter from the contents, go along the line, and change the colours: no line is cut in half. Read a comic with double pages in all three views, go through a page with the zoom, and open a strip. Turn the server off in the middle of a comic and on again. Open a book that is locked, one that is cut short and a PDF. Read a book to its end and go on with the next one. Pull the plug in the middle of a page. Start the second file of an audiobook from one of its chapters, choose another one while it plays, and let it run into the third file. Stop it there and press OK on its page: it goes on from that place. Have a helper start a book over a film. With the simple home page on, open a place with a book.

## On Android TV

### ATV-1: starting and leaving

- The app is in the start menu of the TV with its name and a picture of its own. Fire TV and Google TV show only the icon, so there the name stands in it. A device without such a menu, such as a tablet, has it among its other apps.
- A box at a TV has the same pages as a TV, also when it says that it has a touchscreen, as long as none is there.
- Until the first page is there, the screen has the colour of the app. It is never white.
- Back on the first screen leaves without asking, also on "Who's watching?". Everywhere else it goes back, or closes what is open.
- Whoever comes back finds the app as they left it, at once. That goes for Back, the Home key, and a screen that was off. Starting it while it runs shows the one that runs.
- A film that was on when they left waits for them, paused, with its picture. Leaving stops it at once: within two seconds the sound and the decoders of the device are free for others, and the server knows the place. After that nothing of the app runs until they come back.
- When Android has ended the app in the meantime, it starts from the beginning, with everybody still signed in. What the same person had on is there again, paused at the same place, with the same tracks and what was lined up. So is every version of a film (TTL-1), every file of one in several files, and what was only waiting for the server. When the server cannot be reached yet, it comes once it can, unless somebody has begun something else by then or more than a minute has passed. A channel is not, nor what a group watched (DEV-3), nor anything that was not to be noted (PPL-8). Nothing is there after somebody closed the app in the list of apps, or once someone else has used it.
- The screen never stays empty for whoever comes back. When nothing has come on it after three seconds, the app begins anew by itself, and what was on is there again as above. A title from the start page of the TV, or an address that somebody came with, opens then. Nobody has to close the app, and it never comes up over what somebody has left it for. The journal (ERR-1) then says what it had been waiting for.
- Nothing about the device or the screen starts it anew: another resolution or size of text, turning it, a keyboard that is plugged in, another language.

**Check:** start the app from the menu of the TV. Go back on the first screen, and start it again. Open a film, press Home, and start it again: the film is there. Do the same with the screen switched off and on. Press Home on a page, end it with `adb shell am kill org.everyfin`, and start it: it opens on the home page. Do the same during a film, once more with the network of the TV switched off until half a minute after the start, during the second file of one in several files, during an album, during a channel, and once more as someone else. On a page of a library, change the resolution of the TV, or `adb shell wm size` and `adb shell wm density`: the highlight stays where it is. With a build for development, run `tool/test_android_sight.sh`: it comes back to a screen on which nothing is drawn, and is there again within ten seconds. It does so with a title from the start page as well, and for somebody who has left again at once only when they are back.

### ATV-2: the remote

- Everything can be done with the arrows, OK and Back. Where a remote has more keys they work too: play, pause, stop, forward, rewind or their skips, the next and the previous title, the next and the previous channel, and digits (LTV-1).
- The menu key does what holding OK does. Keyboards have one as well.
- With a key held down, the highlight goes as fast as on a Samsung TV. Android repeats a key twice as often.

**Check:** sign in on a new device with the arrows, OK and Back alone. Hold Right in a long row: it goes on after half a second, by ten titles in a second. Hold OK on a title, and press the menu key on another one.

### ATV-3: what belongs to the device

- Sign-ins and settings are never copied: not to the cloud, and not when somebody moves to a new device. No other app can read them.
- The app may use the network, see what kind it is, and install its own new versions (VER-2), the last not in a version from a shop. It asks for nothing else. On a Fire TV it may also hear from Alexa (DEV-5), which nobody is asked about.
- What people watch stays between them, their server and this TV, on whose start page it stands as well (HOM-1). The present way to be in there ends in 2027. The next one tells Google what somebody watches, so the client does not use that.
- Pictures (ENV-5) go when Android needs the room, and come again.

**Check:** `adb shell bmgr backupnow org.everyfin` says that a backup is not allowed. In the settings of the TV the app has no permissions, until somebody searches by voice (FND-3).

### ATV-4: the screen

- While a video, music or a slideshow runs, the screen stays on and the screensaver of the TV stays away, because it would end them. When they are paused, the TV does as it is set.
- While music plays, what is on becomes small on black and moves after five minutes on every page (MUS-5), also for someone who has turned the screensaver of the app off.

**Check:** `adb shell settings put system screen_off_timeout 60000`. Play a film for two minutes, and then an album with the screensaver of the app turned off, on the home page: both go on. So does a slideshow of photos. Pause: the screensaver of the TV comes after a minute.

### ATV-5: playing

- Films, channels, recordings and music play as on a Samsung TV: from where someone stopped, with jumps, other sound, other speeds, and back to live.
- A film never plays without its picture or without its sound because the device cannot decode it. Then the server converts it.
- When the device still holds on to the last film, what plays next waits for it, and is tried twice more within about 15 seconds. Only then the server helps.
- When the decoder of the device fails in any other way before the first picture of a film that was opened right after another video, it is tried once more, with everything let go of before. Only then something else takes over. When it refused the film, that takes 1 to 4 seconds longer. When it showed nothing, it takes up to 10 seconds longer, at most 17 in all, unless the decoder already needs seconds to open. A channel is not tried again, and neither is what the device does not claim to play.
- The playback information says "picture on try 2" when it took more than one, and the log says why.
- When the chip does not do it, a decoder without a chip takes over only for a video that Android says it keeps up with, never for a film in 4K on a TV. Otherwise the server helps at once. When that was right after another film, this one is tried as it is again the next time.
- When the decoder of the device gives up on a film, it goes on at the same place. When that happens a second time, the server converts the rest of it, if it can, and the app says so. Only for this time, and never for a channel.
- What plays next begins without the menus of the app ever standing still, also when the server does not answer.

**Check:** `tool/test_android_player.sh <device>` passes. Play a film from the start and from the middle, and jump in both directions. Go from one channel to the next ten times, wind one back and return to live. Play a running recording from its beginning. Go from one 4K episode to the next with "Next" five times: each plays as it is. That matters most on a TV with a chip from Realtek, and none has shown it yet. Open a film in 4K and HDR10 five seconds after leaving it: it plays, as it is or from the server, and the playback information never names a decoder without a chip. In an emulator with Android 11 and `adb root`, end `media.codec` while a film opens right after another one: it plays with the same decoder, on try 2. Do that to the first film after a start: another decoder or the server takes over at once. On a Fire TV with a chip from MediaTek, play `trailing-pps.mp4` of [androidx/media#3648](https://github.com/androidx/media/issues/3648) to its end.

### ATV-6: what the device can play

- The app asks the device what it can play, and so do its settings ("What this TV can play"). There is no list of devices, apart from those with a fault that no app can notice: so far one stick, which is silent when it passes DTS-HD on.
- Sound goes to a soundbar or receiver as it is, for everything that this one takes. When it is switched on or off, that counts for the next film, and the one that plays goes on.
- A receiver that is away for a moment, as when the screen changes its rate, changes nothing: the film begins with its own sound once it is back.
- What the device decodes too slowly, and every kind of HDR that its screen does not show, is converted by the server.
- Dolby Vision with a second layer, as copies of UHD discs have it, is shown in Dolby Vision where the screen has that. A decoder for both layers gets the film as it is. A decoder for one layer gets the first, and the app rewrites what Dolby says about each picture for it. Everywhere else the film plays as HDR10 out of the same file, HDR10+ included. Phones and tablets do the same.
- Many files only say that they have two layers. Those play as HDR10, and no decoder for Dolby Vision is opened for them. Finding that out makes no start later.
- When a decoder for Dolby Vision shows nothing of such a film or fails, HDR10 takes over at the same place, still without the server. One that showed nothing is not used for films like that again, and stays in use for every other film in Dolby Vision. When what Dolby says is damaged somewhere or stops in the middle, the picture goes on.
- The rest of such a file is as ever: only sound that the device does not take is converted. The film is HDR10 then, because the server packs it anew.
- The playback information says that the film has two layers as on a disc, or that the second one is missing, and when the app has rewritten it. "What this TV can play" has a line for UHD Blu-ray with what becomes of one here.
- A broadcast in halves (1080i, 576i) is shown in whole pictures, without combs at edges that move.
- When a decoder shows no picture, another one or the server takes over within ten seconds, or 17 right after another video (ATV-5). It does not happen again with the next film.

**Check:** compare "What this TV can play" with what its maker says. Play the test cards of HDR10, HDR10+, HLG and Dolby Vision 5, 7, 8.1, 8.4 and 10.1. The one of 7 plays as the original file. On a TV with Dolby Vision "On screen" says Dolby Vision, and that the app has rewritten it unless the TV decodes both layers, and it looks like the card of 8.1. On any other TV it says HDR10, in the colours of the card in HDR10. The one of 7 with HDR10+ looks no different, and with TrueHD only the sound is converted. A card whose second layer was taken out while the file still speaks of it (PLY-8) is HDR10 everywhere. Go on in the middle of a film from a disc, jump ten times, change the sound, and play the next one right after it: no picture comes late, and it starts as quickly as a film in HDR10. Watch a channel in 1080i with something in it that moves sideways. With a receiver, play a film with Dolby and one with DTS, and see on the receiver what arrives. Switch it off in the middle, and on again.

### ATV-7: evenly moving pictures

- The screen goes along with a film: 24 pictures a second are shown as 24, and not as 60 of which some stay longer. The app never changes the size of the picture for it.
- "Match the screen to the film" in the playback settings switches that off, for everyone on this device, from the next video on. It is on at first, and a line beside it says what it does. Only devices whose screen can change its rate have it.
- From Android 12 on the TV has a setting for this too, and nothing changes where that one says no.
- The film begins once the screen is there again, never while it is black. Between two episodes it does not change, also while the next one is announced, nor between two channels. It goes back about two seconds after the last one.
- The video behind a page and a trailer in there change nothing.

**Check:** on a TV that says what it receives, play a film with 24 pictures a second and a broadcast with 25: the TV shows 24 (or 23.976) and 50. See the very beginning of both. Let one episode run into the next: the TV stays at 24. Leave the film: after two seconds the TV is back at 60. Switch "Match the screen to the film" off: the same film leaves the TV at 60 and begins without a black moment. From Android 12 on, switch it on again and turn it off in the settings of the TV: nothing changes either. On a device with one rate, such as the emulator, the setting is not there.

### ATV-8: the size of things

- Everything is as large as on a Samsung TV, whatever the device has set for its resolution, the size of its display and that of its text. Whoever wants it larger or smaller has the zoom levels (ENV-6).
- Where a TV cuts off the edges of its picture, up to a fortieth of it on each side, everything can still be read, apart from the letters beside a long library. How much a TV cuts off no app can find out, so more than that is set at the TV or at the box.

**Check:** with a page open, `adb shell wm size 1280x720`, `adb shell wm density 480` and `adb shell settings put system font_scale 1.3`, each undone after a look: the page is the same, only less sharp with the first. On a real TV, hold Down in a long library: all letters at the right are there.

## On Roku

Everyfin on Roku looks and behaves like the other clients. The TV uses the same 1280 by 720 page, with everything one and a half times as large at 1080p.

### ROK-1: people and Home

- "Choose your server" lists the servers that this TV knows and those that answer at home, and has "Enter an address" below them. An address, a name and a password are typed on the keyboard of the other TVs. Roku's app on a phone types there too, and the key for going back a few seconds takes away the last letter. It asks the network as the other clients do, again and again while none has answered, and stops when the page closes. A server that answers later does not move the highlight off a row that somebody has gone to. A server that no longer answers where this TV knows it, but was heard at another address, is offered there, and everybody on it moves along. Beside them is the QR code of PPL-12: a phone brings the server and everybody who was chosen on it, once both have shown the same number. The phone goes straight to the TV at home. The meeting point works too from version 16 of Roku's system on. Without that, the words beside the code do not promise anything to a phone without Everyfin. The TV keeps the address at which the server answered first. Confirm the six digits of Quick Connect in Jellyfin on another device or choose a name and enter a password. Someone else lets you type the name too. The page stays while the server looks at the password, with the fins beside the heading, and says in the words of the other TVs why somebody was not let in. What whoever runs the server has to say stands at its foot. "Forgot your password?" does what it does on the other clients. The QR code beside the digits lets in several people at once, as in PPL-6: their faces take the place of the digits, and whoever is let in within ten minutes after that is added without a word from anybody. When Quick Connect is off the names stand on their own. The TV remembers each person. With several it asks who is watching, unless the settings say not to: then it goes on as whoever watched last, and still asks for their PIN. Choose a face to switch, or add someone. Down offers to set, change or clear a four-digit PIN and to remove the person from this TV. Enter a new PIN twice. Watching as that person, changing the PIN and removal all need the old PIN. The server forgets this TV for somebody who was removed, when it can be reached. A sign-in without a password keeps that protection even at a second address of the same server. Before adding another address or saving a PIN, the TV checks older sign-ins for that person against their own servers. Two addresses for the same person on one server leave one face. A lock on either face still applies. Keep the newest change to each shared setting, including a return to its default. A saved sign-in can be removed even after it expires. Ask for that face’s PIN and confirmation without needing its server. After sending a password the app releases its copies, including when sign-in fails or is cancelled. If the TV cannot save a change, keep the old list and offer to try again.
- Up from the first row leads to the bar. The face, on Home and in the search, and the star on Home open the menu of the person: the others here, watching without a note (PPL-8), somebody new, and everybody on a page of their own. Back leads to where it was opened from, also from the page with everybody, from somebody's PIN, and when nobody new came after all. On an empty or unreachable Home, OK tries again and Back or the star leads to the choice of people. When the server cannot be reached, "Find the server" stands beside that and does what it does on the other clients (PPL-3): the TV asks before it uses another address, and nobody is signed out because something else has the old one. If the last row goes away while the libraries are still loading, the old cards disappear. A library list that arrives while a title is open belongs to the same person on return.
- The plugin sends the person's rows in one answer. Continue watching, On now, Next up and new titles in each library follow the person's order. Empty rows stay out. Leave out the libraries the person has excluded. Grouped libraries have one row together. A programme with missing times still has a card, without the time range or progress line. The heading follows the highlighted card. Its facts end with the size of the picture and its kind of HDR, with the plugin and without. The large picture waits for the highlight to rest. Each row remembers its place. A name that is too long under a card or in a menu runs past once while it is lit (NAV-5).
- With Suggestions on, up to four rows come below all others once those are there: films like the ones watched or liked last, and series like the last three. They leave out what somebody has seen or started, stay the same until four in the morning, also after a restart, and are found anew when a library is hidden or left out.

**Check:** with a server at home, start without anybody: it is listed within a few seconds. Switch it off and open the page again: the page says that there is none, and lists it soon after it is back. Give the server another address: choosing it offers the new one, and everybody can still watch. Give it another one with the app closed, start the app and choose "Find the server". Put another Jellyfin server at the old address: everybody is still there. Do the check of PPL-12, with the network off at the start too. At both sizes, sign in twice as different people, close the app, switch people and remove one. Set a PIN, try a wrong one, sign in again without a password, then change and clear the PIN. Forget a password: type a wrong PIN from the file on the server, then the right one. Try a wrong password and cancel another attempt with Quick Connect off. Write something into the login disclaimer of the server: it is below the names. Set a PIN on a sign-in saved before PINs were available and add the same person at a second address. Leave one old sign-in expired beside a locked one, remove the expired one offline and check the other PIN still works. Try a server that has moved and an account without libraries. Try a full registry and a failed save. Change the row order in Jellyfin, group two libraries and leave another out. Compare the first four rows and the bar to the other TV app. Move quickly and back again, checking the heading, picture, highlight and progress. Turn on Suggestions: the rows appear below the others, are the same after a restart, and go with a library that is hidden.

### ROK-2: watching

- OK opens a film or an episode. A film shows its name as a picture when available, its tagline, when it will end, the file badges, credits and story. Up and OK opens the full story. More opens the menu of the title.
- Holding OK on a card opens its menu, wherever the card is: play it, from the start or mixed, open its page, mark it, put it on Home, take it out of Continue watching, add it to a playlist or a collection, go to what it is part of, and what is in the file. The menu is there at once with what the card knows, and the rest comes in below without moving the highlight. The star does the same on every page but Home, where it opens the menu of the person. A card that stands for several new episodes has the menu of their series. A new playlist belongs to this person alone. Only those that they may change are offered. A change counts everywhere, also when somebody has gone to another page before the server answers. An administrator can have the server look at a title again. Whoever may delete it is asked first, with the light on Keep, and told how many files go.
- Resume and the Play key use the position of the last version watched. Play from the start begins again. Watched and Favourite change the marks on the server. The TV tells Jellyfin what picture and sound it can play.
- Down from the buttons visits Cast and crew, More like this and Find more, skipping empty rows. The highlighted row moves near the top. Each row remembers its card. A genre, studio or tag opens the matching titles. A person has a page with their photo, their life, their story and a row of each kind of what they are in, the newest first. A long row ends with the way to all of it. Shuffle plays everything of theirs, or their songs when there is nothing to watch. A text that is cut ends with a sign for that.
- While the server cannot be reached, a page, a list, a row or Home that did not come is asked for again every five seconds, for as long as somebody looks at it. What the page says stays in place, and so do the highlight and a menu that is open. Try again asks at once. A film or a channel that somebody wants to play begins by itself for ten minutes at the most, as in PLY-7, and then waits for a key.
- A server that says nothing at all counts as away after eight seconds. One that is only slow gets thirty for an answer, as on the other clients.
- An episode or a series is there, and can be played, before its seasons are known. They take their place once they come.
- Try again repeats the failed title or play request. Back returns to the title and then to the same card where possible. Home updates progress at once and checks the rows again when Jellyfin has heard the last position. If the last report fails temporarily, try twice more. Back from the rows goes to the bar. Down on Home opens the first row. Back from the bar leaves the app.

**Check:** hold OK on a film in Continue watching and compare the menu with another TV. Mark it as watched: it goes, and what comes next is there. Hold OK on an episode and take its whole series out. Do it without the plugin too: only the place is forgotten. Switch the server off, then open a library, a title, the guide and the search, each with the server back after a while: they come by themselves within a few seconds, and the highlight is where it was. Press Play on a film with the server off, and switch it on a quarter of an hour later: nothing begins before a key is pressed. Put a film in a playlist, in a new one, and in a collection as somebody who may change those. Switch the server off and mark something: the TV says so and the card stays as it was. Hold OK on an entry of a playlist, a song and a card of several new episodes. As an administrator, delete a film from Home, an episode from the page of its series, and a film from its own page. Compare a film with and without a logo at both sizes. Read the story, check when it ends, change both marks and check them in Jellyfin. Move down three rows, open another film, go back and check the highlight. Open somebody with a photo and a story, somebody with neither, and somebody who is in more than twenty films. Repeat with a title with no related rows. With and without the plugin, open a film and an episode. Try a file that plays as it is and one the server has to convert. Turn on subtitles, jump, pause for two minutes, go on and leave halfway. Check the position on another device. Repeat with a position only on the second cut of a film. Interrupt a title request, a play request and the final report in turn. Finish an episode and check Next up. Leave straight after stopping while the server is slow.

### ROK-3: series, seasons and episodes

- OK on grouped episodes in a library row opens the series. Next up opens the episode itself. Play on the series starts at the episode and position Jellyfin gives, or the first regular episode if there is no next one. Shuffle asks Jellyfin for a random order.
- Down leads to the seasons. The episodes follow the highlighted season after a short rest. Down goes straight there. The row shows watched ticks, episode numbers and lengths. Soon on TV follows when Jellyfin has listings. OK on a future programme shows its details. On one that is on now it opens the channel.
- OK on a season opens its list with the first unwatched episode highlighted. Left leads to the actions and Right returns to the list. OK on an episode opens its page. Moving from one episode to another replaces that page, so Back still leads out in one step.

**Check:** open a series with a watched episode, another partly watched and one to follow. Check the Play button, the season, the highlight and the tick. Move across several seasons quickly, then down before the pictures change. Open an episode, play part of it and go back. Check the position and try Shuffle. Repeat with a series with no listings or no poster.

### ROK-4: the player

- OK on the line pauses or goes on. Left and Right move the mark as in PLY-1. The server supplies the small pictures when it has them for that version. OK goes there now. Back cancels the move, hides the bar and leaves the video in that order.
- Down leads to the buttons. Choose subtitles or another sound track where available, change Favourite or open More: about the title, the queue, the version, the quality, how the subtitles look, repeating, the sleep timer (PLY-12), another person, watching without a note (PPL-8), how the video is played and the playback information. An entry of the queue can come next, be moved and be taken out. The video goes on until another person is chosen, and then it ends. A list opens with what is on, and what is chosen counts at once. Sound tracks show their names, with numbers when two would read the same. The buttons stand in the order of the other apps: sound, subtitles, chapters, previous, next, favourite and More.
- Another version goes on with the sound and the subtitles that are on, found by language and title. That is no wish for the other episodes. On the page of a title it forgets what was picked there (TTL-1). What is picked on a page counts for the series and for what follows once it plays (PLY-4).
- The lists of sounds and subtitles, here, on the page of a title and on a channel, stand in the order of TTL-1 and say what the server converts for this TV.
- "About this title" tells what plays, with everybody in it, their pictures and what they did, as in PLY-11. OK on one of them opens their page. The video stops for that and goes on from the same place on the way back, with the panel as it was. A film that is played from there has a queue of its own. From a recording that still runs, Back leads to live TV instead.
- An intro, a recap, the credits, a preview or a commercial can be passed over as in PLY-2, also when only the names of the chapters say where it is. During the credits a card offers the next episode (PLY-3). Between two episodes a page says what comes next and counts down, or asks whether somebody is still there. With the bar away these have the remote. With the bar there, Up leads to them.
- Trailers that the server has for a film come first and can be passed over (PLY-6). After a pause of some length the film goes a little back (PLY-17). How far a press goes is what was chosen in the official apps.
- A film whose picture the TV can show keeps it, also when its sound has to be converted or its packaging changed: 4K in HDR with DTS stays 4K in HDR. A receiver gets Dolby with all channels. A file that the player refuses comes repackaged next, and then converted, from the same place on, and says so for a moment. Once it has played for twenty seconds, the next time begins the way that worked, as long as the app runs, and Try again always begins with the file.
- The quality is chosen for home and for elsewhere (PLY-7). Elsewhere it follows the line, which is timed for up to two and a half seconds before the first video of an hour. When the picture stands still for 15 seconds, or for a few seconds for the third time, the video goes on with less from the same place, or from where the last jump led. Where there is nothing less, or the server converts nothing for this person, it is opened again as it is after 30 seconds. A paused video stays paused through all of this.
- Subtitles look as in the other apps and stand above the bar, the card and beside a menu, never under them. A line comes at its time. Whoever chooses some that the server first has to get out of the file is told so above the bar after two seconds. A second one can stand above the first, and all of it can be moved in time while the video plays (PLY-5). How far is kept for the last twenty files. The second one is remembered for the series like the first.
- Whoever may add subtitles has the server search for some, below the ones there are or in the menu of a film or an episode (PLY-5). What was chosen comes on by itself once the server has it. An administrator can delete the files beside a video. The sound and the subtitles that were chosen stay so, although the server numbers them anew each time.
- A panel that waits for the server shows the fins. When nothing comes it says why, with Try again.
- What cannot be played at all says so on a page with Try again, Play it another way and Send a report (ERR-2). Both of the first go on from the same place. Pages that did not come look the same. Where nothing is wrong with the app, because the server is away or does not allow it, there is no report to send, and where the first page did not come, somebody else can be chosen.
- The playback information (PLY-15) stands at the top left over every video, channel and running recording until somebody turns it off in the same place. Everything else can be done meanwhile. It asks the server only while that converts, once in three seconds.

**Check:** compare a film and an episode at both sizes. Tap, hold, reverse direction, release and cancel with Back. Try with and without preview pictures. Check the server sees a single jump. Start an episode with Play from the series and again from the season, then choose the next episode. Try the star with the bar shown, hidden and with a track list open. Choose between two sound tracks in the same language. Play a film in 4K with HDR and DTS, and check on the server that only the sound is converted. Choose the second sound track, add subtitles while the film plays, and check that the sound stays and the new ones are on. Delete them again in the menu of the film. Play a file that the TV wrongly says it can play, and one that is broken: try it another way, send a report and find it in the log folder of the server. Pause, choose a track, change Favourite and return to the title. Watch an episode with an intro to its end and into the next one, once with the remote in hand and once without. Turn subtitles on with the TV's own captions on and off: they are there once. Choose large ones on a dark ground, in Cyrillic, with slanted words and with two colours, and compare with another TV. Open the menu and the bar over them. Check the star and volume still belong to the TV. Away from home, or with the server told that this TV is elsewhere, start a film on a slow line and check on the server how much it sends. Slow the line down while it plays. Pause and choose another quality. Press Back while the video is being opened again, and check the page of the film knows the place. Set the sleep timer and let it end over an open menu, between two episodes and on a channel.

### ROK-5: libraries

- The top bar shows the libraries this TV can open in the person's order. The face stays in sight as the bar moves. Down leads to the sections and then to the tools. OK on the library goes straight to its posters. Back returns to the bar and then to Home.
- Every library has the tabs of the other apps, from its titles over suggestions, favourites and genres to playlists. A list has their orders and filters, wide pictures, names or none below them, Play, Shuffle, a surprise and the search. The same order once more turns it around. Several filters count together, and one button clears them. Each tab is found as it was left, also when the app starts again. The order and the shape of the pictures come from the server, as on the other clients. Filters and whether there are names stay on this TV, for the sixteen lists of a person that were changed last.
- The rows of suggestions and genres come together, and a genre asks for its titles once it is near. A row that could not be loaded is left out. "Show all" opens the whole genre.
- At forty titles, Right at the end of a row leads to the letters. OK jumps to a letter in name order and filters by it in other orders. Left returns to the posters.
- A genre, a studio, a tag, a person and a folder open as a list of their own, with their name above it. Back leads to where it was opened, also after a title from it.
- A library opens with the tab that was chosen for it. The order of a list and the shape of its pictures are kept on the server under the names of the official apps, so a choice made there counts here too, and the other way round. Lists of music start as usual.
- A collection in a film or series library shows its titles separately. A broken page with missing names, kinds or IDs offers another try from the grid. Search, filters, letters and the bar still work. After a change to favourites or watched status, the filtered list loads again at the same position or the nearest one left.

**Check:** order the films by when they were released, the oldest first, with wide pictures. Close the app and open it again, and look at another TV and at Jellyfin's own page: all have it. Choose Unwatched and hide the names, and close and open the app: this TV has both. Change it there and start again. Choose another first tab for a library in another app. With fourteen libraries, reach the last one and return. With five thousand films jump to a late letter in both directions of name order. Open a title and go back. Try a short last row, a page with a missing name, no favourites and a library with one series. Remove a favourite at a page boundary, finish a film in Unwatched and check the next title in each list. Check only nearby pages and pictures are kept. Go through every tab of a library of each kind beside another TV with the app. Take a random order, go down four rows and up again. Choose two genres and a year with nothing in common, and clear them from the empty list. Open a film, a genre of it, another film from there and a person of that, and go back to the start.

### ROK-6: search

- Left from Home in the bar opens Search. Down leads to the letters. Before the first letter there are suggestions and up to ten earlier searches for this person on this Roku. Suggestions arriving later leave the chosen search in place. Forget these clears the list.
- Choose the nine keys below the letters or press a number on the remote. The line shows what the digits can mean. Up from the first row of numbers reaches other words when there is a choice. The Roku remembers which keys each person uses. Numbers find films inside collections too. Matches without a title, kind or ID stay out. If one part fails, choosing another word still works while the other answers come in.
- After a pause of 400 ms the results come in rows by kind. Right from the last key enters the results. Left from the first card returns to the keys. In a library, Search starts in that library. Everywhere keeps what was typed.
- Where the remote supports it, Roku takes dictation in its own field. Everyfin receives the words. A song opens Play or Pause and Stop. It can play while someone looks around. Starting a film or opening the choice of people stops it. The server hears when a song starts, how far it gets, when it pauses or carries on and when it stops.

**Check:** search for a title with letters and then with numbers. Choose another word. Change the search while the server is still answering and check only the new results appear. Open a title and go back to the same card. Search in Films for a series and switch to Everywhere. Change people, come back and clear the earlier searches. Try a remote with voice and one without. Hold back suggestions while choosing an earlier search. Fail one row and choose another word twice. Send a match without a kind. Find a film in a collection by number. Pause a song, carry on and start a video. Check the playing person and the final position on the server.

### ROK-7: live TV

- Live TV follows the person's library order. Guide shows two and a half hours by the server clock. Up and Down keep the same time across rows. Left from now reaches the day, favourite channels, numbers and guide settings. Programmes has rows by kind: what is on now, series, films, sport, children's and news. Channels shows what comes next as well.
- Schedule lists what will be recorded in time order. Series lists the rules. Open one to choose which episodes, which channel, at any time or not, how many to keep and how much to add before and after, beside the showings it will record. Someone who may not record sees Recordings, Schedule and Series only when there is something in them. What is planned elsewhere shows when a page is opened again.
- The page of a programme records one showing or the series, changes the options of either and takes them back. It leads to the page of the channel, with everything that is coming there. Up from the buttons leads to its story, which opens with its facts. Below them are cast and crew and what is like it. A film or somebody from there opens as everywhere, and Back leads to the same card. The guide below still shows the same time, channels and settings, a row still has the same card lit, the page of a channel or a series the same programme, and a channel that was on comes back below it all. A choice goes to the server at once and changes only that one field of the timer (LTV-6).
- While a panel with choices is open, nothing on the page behind it is lit, and the choice in force has a tick. The settings of the guide are switches. Their panel stays after a choice, and the guide beside it shows it at once.
- The bar works even while the channels load or if there are none. The day picker uses local dates, including short and long days when the clocks change. Gaps in the guide have their own boxes. Where shows overlap, the later one wins.
- OK on a future programme opens its page. When Jellyfin permits it, Record sets a timer and Don't record cancels it. Leaving the page still sends a recording or a change of favourite. Stopping a recording asks first. OK on a channel or a programme on air watches it, even without listings. Play opens the highlighted channel.
- Holding OK on a programme, a channel or something being recorded opens its menu: in the guide and the lists of Live TV, on Home, in the search and on the page of a title. It has the entries of the other apps in their order: watch it, from the start or live, what can be recorded or called off, its page, the channel and what is coming there, and the heart for a channel. The star does the same, except on Home and over a channel that plays. Recording from there leaves somebody where they are, and what became of it is told wherever they have gone meanwhile (LTV-6).
- While watching, Up and Down show the new name at once and tune after a pause of 400 ms. OK opens the controls. A second OK on the line pauses or carries on. Down from the line reaches the buttons, including Channels, the number pad, Guide and the previous channel. Browsing the guide leaves the picture playing underneath.
- A channel that does not come says so in the middle of the picture, with trying again, another way to play it and a report. The strip below only says which channel it is and what is on. Up and Down lead to the other channels from there, a number to its own, and Back to where it was opened. What the server refuses is said at once and has no report, and neither has a server that is away. One that has opened the channel is not away, also when nothing comes.
- A channel or a recording in several languages has a button for them, and one for subtitles that the server can draw into the picture. More has the quality, the sleep timer (PLY-12), another person, watching without a note (PPL-8), whether the picture is made anew, and the playback information with how far it is behind live. A recording also says what it is about. Another language, quality or picture opens the channel again, and a recording goes on where it was. The last minute of the sleep timer shows on a card over the channel. Up from the line leads to it, and with the controls away it has the remote.
- Use number keys or the pad in the guide, the list or over the picture. A number moves the highlight in a list, including the one beside the picture, and changes the channel over video. Typing 10 never chooses 101. A point opens the subchannels. Type 10.2 or 102 for 10-2. Back cancels. Left and Right wind within what the server has sent since opening. Go to live returns to the newest playable part.
- Leaving or a picture that stops by itself gives back the tuner, even when the answer comes later. Use the same stream for playback and return. If the server omits information needed to play that stream, give it back. A new channel waits for the last one to go back. If the server may have taken it back after silence, let it finish before asking again. An hour on pause gives it back too. Carrying on then opens the channel again.

**Check:** load 300 channels and two days. Go past a one-minute item into tomorrow, jump by number, open a future programme, read its story, open a film that is like it and go back, plan a recording and cancel it. Change channels three times quickly. Check that only the last one opens. Pause, wind back and go live. Leave once while opening and once while playing. Check the consumer count on Jellyfin both times. Give the first stream no source ID and follow it with a playable one. Check the first goes back once and the second never starts. Share a channel with another viewer and check that leaving keeps their picture. Press Back as soon as you choose Record. Check the timer on the server. Record a series, keep three episodes and start five minutes early. Change its priority on Jellyfin meanwhile and check both stay. Call it off from its page and check that Schedule is empty again. On a channel in two languages choose the other one, then a lower quality, and check on the server that each time one stream goes and one comes. Let the sleep timer run out over a channel. Hold OK on a programme in the guide, on a channel, on what is on now on Home and on something being recorded, compare each menu with another TV, and record from Home. Cross an empty Live TV place on the bar and check both clock changes in the day picker.

### ROK-8: settings

- At the right of the bar, open Settings. The names of the pages stand at the left and the one that is highlighted beside them, in groups with switches, as PPL-13 says. OK or Right goes over to it, Back or Left returns. Profile has what is somebody's own account, as on the other clients: change or remove the password, remove the picture, sign in another device with the six digits it shows, whether the start asks who is watching, sign out on other devices, and sign out. An administrator can let somebody else in on that device. Manage people leads to the people on this TV. Whoever may not change their account is not offered to. Display has the typeface, with one that is easier to read, how the time and dates are written, the clock, pictures behind pages, file badges, episodes that are missing, and whether an episode under Continue watching and Next up shows a picture of its own. Without that it shows one of its series, which gives nothing away. Playback has the choices of the other apps for the quality, what the server makes when it converts, the next episode, what is passed over, trailers, languages, how far a press goes and going back after a pause. The newest change to each choice follows the person between Everyfin clients. A server that cannot keep these choices leaves them on the TV.
- Home can put Continue watching and Next up together, leave out watched titles from what is new, and says how long ago somebody has to have watched a series for Next up, and whether one comes back after its last episode. Libraries has all of them with their pictures. Each has a page of its own: move it, hide it, leave it out of the rows on Home, and choose where it opens. A library in the hand goes up and down, OK puts it down and Back puts it back. Several can be combined into one. With the plugin, the rows can be moved. Moving a row to an occupied place swaps the two. Choose Nothing to clear a row, even one the TV cannot show.
- Read the current server settings just before saving, one change at a time, even after Back. Keep changes made on other devices. If a reply goes missing, read again to see what stuck. If the read fails or is incomplete, offer Try again, with the highlight on it, and keep the affected choices closed. What the server has not taken goes back to what it was, and the page says so.
- Under Display, everything can be drawn at 80, 90, 100, 110 or 125 percent. That goes with the person to their other TVs, as on the other clients, and somebody else at the same TV has their own. The next page has the new size, Home and the settings at once. Larger, less fits beside each other: a list ends at the edge of the screen, large pictures give way to the words beside them, the names in the settings move along, and the first row of Home still fits.
- Subtitles changes the person's Jellyfin preference, the further languages, how the words look beside an example (PLY-5), and what the server draws. Music chooses how many bits the next song may have, and whether songs that have lyrics show them. Screensaver has the choices of the other apps: pictures of the library, a clock that moves, a black screen or nothing, after how long, how bright, how long each picture stays, only titles for all ages, and showing it at once. The quality and what the server draws or makes go for everybody at this TV. Playback also says what this TV can play. Server shows the address in use and About shows the app version.

**Check:** at 125 and at 80 percent, look at Home, a film, an episode list, the guide, a song with its words, the search and every page of the settings: nothing is cut off, runs into something else or has dots in place of a sign. Then change a password with a wrong one first, then two new ones that differ, then properly, and sign in with it elsewhere. Remove it again. Sign in another TV with its six digits, once with a wrong code, and as an administrator for somebody else. Turn off the question at the start, restart as somebody with a PIN and as somebody without. Open Profile as somebody who may not change their account. Sign out on other devices and look at them. Change the clock on one TV and the background pictures on another. Sign in again and check both changes. Switch people. Move a Home row, leave out a library, change the subtitle choice and check other preferences survive. Change another setting elsewhere between opening the page and saving. Leave straight after saving and make a second change. Lose the first reply. Try a partial answer, retry Libraries and clear an unfamiliar row. Set a ten-second step back, resume five seconds into a film and check it starts at zero. Try all three choices for intros. Choose the typeface that is easier to read, go through Home, a title, the guide and subtitles, then switch to somebody else, who keeps the ordinary one. Choose each order of dates and look at a film and at a day in the guide. On a TV set to English in the United States the month comes first until somebody chooses.

### ROK-9: music

- Look through suggestions, albums, album artists, artists, playlists, songs and genres. Albums and songs have orders and filters, and can be mixed. This TV remembers both. OK on a song in the list plays from there, and the rest comes while it plays. OK on a song in a row of cards starts an instant mix, as in the other apps. A song can keep playing while you browse. A video or a change of person ends the queue.
- An album opens like in the other apps: its cover, its facts and Play, Shuffle, Instant mix, the heart and More at the left, its songs by number at the right, and related music below. An artist has five songs and the way to all of them, then the albums, the newest first. OK on a song plays from there, and the rest follows. What plays has a sign in place of its number. Hold OK, or press the star key while no song plays, for the menu of a song: an instant mix, the heart, its album and its artists, and while something plays also Play next and Add to the queue. Back leads to the same card.
- Open the queue or the words, move to another song or a timed line, wind back and forth, pause, shuffle, repeat, change a favourite or stop. The queue shows its songs with cover, artist and length. Hold OK on one, or press the star, to play it, let it come next, move it or take it out, like in the other apps. The next song leaves the remote, the open queue and what is being moved where they are. Back leaves the song playing with a small picture. Options or Replay opens the controls again, except while somebody types, where the keys are for the letters.
- Up from the top of a title, a season, a playlist, or the page of a programme, a channel or a series that is recorded leads to the song that plays, which stands beside the face there, and Right to the face. OK opens the page of the song or the menu of the person. Down, Back, or Left from the first of the two leads back to where the remote was. While a panel is open or the page has moved up, the song is out of sight. Where a list has moved up on its own, such as the songs of an album, so is the face, until the remote goes there. From everybody, a PIN or signing in, Back leads to the page again. What comes for a page meanwhile leaves the remote and an open menu where they are.
- On the page of a song, Up leads from the buttons to the line, the last minute of the sleep timer, and the queue or the words. Down leads to the line again and then to the buttons, and from the last of the words straight to those. OK on one of them plays from there, and the words follow the song at once, or else again after a while. The remote stays on them.
- More, or the star, has an instant mix, saving the queue as a playlist, clearing it, the sleep timer (PLY-12), listening without a note (PPL-8), the settings of sound and lyrics, stopping, and then what any song has. What it opens leads back to the song, with the page behind it. The keys for playing keep working over it. The last minute of the timer is a question on this page and a message on every other.

**Check:** open an album with two discs, play a song, leave to browse films and return to the same song. Add another album to the queue, then a song that plays next. Start an instant mix and leave the page before it plays. Go from a song to its artist, to an album of theirs, and back three times. Move along the line twice, pause, carry on and check the time on Jellyfin. Skip a song before its words arrive. Check the next song keeps its own words. Change people and check playback stops. Open More on a song: save a queue of a long list and see all of it in the playlist, clear it with Shuffle on, move a song past the one that plays while that ends, go to the album and back, and open the settings of sound over the guide and over other settings. Set the sleep timer, look at the last minute on the page of the song and on Home, and take ten more minutes.

### ROK-10: favourites, collections, playlists and recordings

- The heart before Settings shows favourite titles, collections, playlists, people, studios, music and channels in rows by kind. Return from a title to the same card if it is still there.
- A playlist opens like in the other apps: its picture and Play, Shuffle and More at the left, the entries in their order at the right. OK plays from an entry on. The next film or song follows by itself. Hold OK, or press the star key while no song plays, to move an entry, take it out or see its details. Someone who may not change the list is not offered that. Of two alike, the chosen one moves (TTL-5).
- A queue of songs is not bounded by what is loaded: the rest of a long list comes while it plays. Shuffle takes up to three hundred songs or films.
- A collection opens with the page of the other apps: its name, how much is in it and its story, then Play, Shuffle, Watched, Favourite and More. Below stands what it holds in the order of its maker, with a row for each kind, or all of it in rows below each other when it is of one kind (TTL-6). A collection inside another opens as well. Play goes through all that can be watched, a series from its first episode, and through the songs when there is nothing to watch. Back returns to the same card. After something in it was watched, the marks are right again. Whoever may change collections finds "Remove from this collection" in the menu of each title, the highlight then goes to the next one, and an empty collection says how to add something. Mixed libraries keep their own name and show their films, series, episodes, videos and recordings.
- Live TV's Recordings has rows for what is being recorded, what is finished and the folders. Open a finished one like a film.
- OK on a programme that is being recorded asks for Live or From the start, on Home too. A recording still being made starts at the beginning, also from its card (LTV-2), which can be on Home, in a search or on the page of a title as well. The line shows how much of it has come in. Wind through all of that or choose Go to live. It can take ten seconds until a recording that has only just begun can be watched. If it does not come, the channel plays and says so. Watching one takes no tuner. The mark of a title that someone had not finished stays as it was.

**Check:** remove a favourite and go back straight away. Open a collection of one kind with more than three rows, one with films, a series, an album and another collection, and an empty one. Take a title out of each, also the last film beside a series, and do it as somebody who may not: the entry is not there. Play the mixed one to its second title, stop, and look at the marks. Mark a whole collection as watched and take that back. Switch the server off while a collection or a playlist opens, switch it on and try again. Try both an audio and a video playlist. Move the last entry of a playlist to the top, take one out while the server is slow, and put a song in twice and move the second. Play the second film of a list to its end and see the third begin. Start song 45 of a playlist with 200 and skip on to song 60. Open the last item, go back twice and check the selected group. Check the recording folder with a different name. Open a completed recording from Live TV, return to Channels and check the bar still reaches later libraries. Start a recording of what is on, open it from the start straight away, wind to the middle and go to live. Leave it halfway and check on Jellyfin that it goes on recording and is not marked watched.

### Differences in the first trial

- A quality of one's own (PLY-16) is not there yet. On a slow line the video starts again with less, because one stream has one quality here.
- Songs come as MP3, so the choices for music end at 320 kbit/s.
- What somebody chose for a series is kept for the last sixteen series of each person, and how a list was left for the last sixteen lists, because Roku has little room for an app.
- Where the remote has a microphone, the line above the keyboard is Roku's own, because only that one takes what somebody says. The keys below it are ours. A PIN is local to this Roku. Returning from the background and switching people over a playing video are still to be tried on a device.
- Debug information (ERR-3) and "Send a report" (ERR-2) say which pages opened, which answers did not come and how a video opened and went on. Roku has no line to the server, so it asks about a collection when somebody signs in and when the app starts. It says how much came in and what is buffered only for a video in pieces.
- The bar shows only places that open. The heart keeps up to twenty items of each kind. A collection with both films and music plays only what can be watched, because songs have a player of their own. A playlist that holds titles this person may not see and the same title twice can only be changed in another app, as the change would otherwise be made in several steps that a TV switched off in between would leave half done. A new name and sharing need another app too. On now opens the channel. Requests and extra rows the person has pinned are outside this trial.
- Music uses a converted MP3 stream for broad device support. To bound memory a queue forgets songs from long ago once it has more than three hundred. Words follow whole lines. Volume stays on the remote.
- To keep a large list of names out of memory and avoid showing names a person can no longer see, Roku asks Jellyfin each time. Numbers match films and series in pages of 150 names, stopping after forty matches. A rare name can take longer and the order can differ. Letters can also find people, studios, episodes, songs, albums, artists, channels, programmes, playlists and collections. Books, photos and separate home video libraries have no pages here yet. Roku draws the voice field and handles the microphone itself.
- To limit the first wait, rows stop at twenty cards and the plugin looks at up to twenty recently watched series for Next up. Older series can be missing. Without the plugin the TV asks Jellyfin for unfinished titles, Next up, films and episodes in a fixed order. The other rows can appear while Next up is still loading. It can only resume versions Jellyfin lets it see.
- On players with little or unknown memory or graphics support the picture changes without a fade, rows move in steps and idle cards have square corners to save memory and drawing time. On these players the white frame grows at once, and a name that is too long keeps its dots. On faster players the frame grows over 130 ms. Roku lays out the letters itself. The taglines use a slanted copy of the same letters. Where the player lacks OpenGL the picture of a person on a title can be square because Roku cannot mask it. Long headings are cut short and line breaks can differ.
- The combined watching row keeps unfinished titles before the next episodes. The small Home answer lacks the last watching date of each series. Settings has only choices that do something here. Roku's own screensaver comes over that of the app once nobody has pressed anything for as long as its own settings say. Subtitle selection depends on the text tracks Jellyfin and the player can use.
- There are no theme songs and theme videos, because Roku lets no app play more softly than the TV is.
- More over a video has no playing on another device, no watching together, no speed and no picture size, because a Roku either cannot do that or is not told how yet. The menu of an entry in the queue opens by holding OK, because the star belongs to the Roku during a video. The menu of the person has no playing on another device either. While somebody signs in, enters a PIN or looks at everybody, a video does not wait but ends, and music stops once the page with everybody or for signing in opens, because the app talks to one server at a time. The graphs begin when somebody turns the playback information on, and only a video that comes in pieces has them.
- The film page shows file badges when it has file details. To bound memory the TV remembers up to eight previous titles.
- There are no requests. Automatic time follows the Roku clock. Dates and words are in English until there are more languages.
- On Roku the arrows change channels because many remotes have no channel keys. OK then Down reaches the list. The guide keeps only nearby blocks in memory and moves in steps. Its two badge settings last until leaving Live TV. Changes made on another device while a page is open show the next time it opens.
- Rewinding depends on the growing list and the Roku player accepting a seek. The app retries a refused jump for eight seconds. It cannot yet reopen the same stream at a particular segment on players that refuse. If the system kills the app while a channel opens, it can miss the stream number needed to give it back. There is no recovery on restart yet.
- Roku offers the sound tracks it can switch to in the stream. The app draws subtitles itself, so the TV's own caption settings do not count for them and stay as they are. Those with a look of their own (ASS) are written plainly here, unless the server is to draw them. Letters that the app's font lacks are Roku's own. The star and volume keys stay with Roku. To limit memory, a nearby preview on a different sheet shows just its time. Exact landing after a jump and repeats from a held remote key still need a device test. Leaving through the TV's Home key can stop the app before the server hears the last position.

**Check:** try a 512 MB stick and a 4K player. Compare both with the same person on another TV, with and without the plugin. Record any other difference.

## On LG TVs

### LGT-1: starting and leaving

- The app is among the apps of the TV with its name and its icon. It runs on TVs with webOS 5 or later. On those from before webOS 26 nobody has tried yet whether it plays (LGT-5).
- From the press on that icon until the first page, the icon stands on the black background of the app (ENV-9). Nothing flashes in between.
- Back goes back or closes what is open. On the first page the app asks whether to close it. The TV never asks that by itself.
- Started again while it runs, the app comes back to the front and is as it was left. It never begins anew because of that.
- Who is signed in, and everything that was set, is still there after the TV was off, after its plug was pulled, after a newer version was put over the older one, and while the TV has no room left. That holds however the app came onto the TV.

**Check:** open a film's page, and press Back until the app asks. Choose to stay, press Home, and start it again: the same page is there. Press Back and close it: the TV shows its own home page, and the next start begins anew. Put a newer version over it: whoever was signed in still is.

### LGT-2: the remote

- Everything can be done with the arrows, OK and Back, and also by pointing, pressing OK there and with the wheel. No remote of LG needs any other button.
- The highlight goes along with the pointer, and nothing scrolls or opens because of it. OK does there what it does with the arrows: it opens the page of a title, wherever on its card the pointer is, and held down it opens its menu.
- An arrow hides the pointer and goes on from what it was on. Moving the remote brings it back, however often that happens.
- The wheel moves the page, the channels of the guide, and the pages of a book. A row that goes on has an arrow at its end while the pointer is on it, and the guide has arrows for earlier and later while somebody points. With the arrows alone every page looks as on other TVs.
- Over a film the pointer brings the controls, and goes with them. OK on the picture pauses and goes on, however long it is held, and on the line it goes there. Held down on the line it takes the mark along, finer farther from the line as with a mouse (DSK-10), only that a hand in the air has more room near the line. Back in between leaves everything as it was.
- Play, pause, stop, forward, rewind, the channel buttons and the digits do what they do on other TVs, where the remote has them, whichever remote of LG it is. The coloured buttons do nothing, as on other TVs.
- A button that the app does not know does nothing, and a development build writes its number into its log.

**Check:** sign in with the arrows, OK and Back alone, and once more by pointing. Turn the wheel over a long page. Point at a film in the second row, and hold OK: its menu opens. Play it, wait until the controls are gone, and move the remote: they are back, with the pointer.

### LGT-3: away and off

- With another app in front, or while the TV is off, nothing plays, nothing goes on, and the client has no line to the server. That counts as well while a TV only looks as if it was off, so that it is there at once the next time.
- Whoever comes back is where they were, and what they see is loaded again by itself.
- When the network goes away and comes back, each page goes on by itself within half a minute. Nobody has to press "Try again".

**Check:** open a library, switch the TV off for a minute and on again: the library is there. In the dashboard of the server the TV was gone meanwhile. Do it during a film: it stands where it was, or a little before. Do it with another app in front: the server hears nothing of this one until somebody goes back to it. Pull the network cable, open another library, and put the cable back: the titles come.

### LGT-4: what belongs to the TV

- The language, the clock and the time are those of the TV. Another language there counts at once. In the lists of the server it is called "LG TV" and its model.
- A running video keeps the screensaver of the TV away. Paused, it comes as set there.
- What the TV can play is found out from the TV and from what LG says for its size of screen, never by its model: 4K, 8K, HDR, Dolby Vision and DTS only where it has them. A TV that answers nothing gets what every one of them plays, and nothing fails because of that.
- A TV with little memory keeps fewer pictures, and loads them again more often.

**Check:** set the TV to another language and time zone, and start the app: both are right. Play a film in Dolby Vision, on a TV that has it and on one that only has HDR10: each shows its own sign for it. Pause a film, and wait for the screensaver. Scroll through a library of thousands for minutes: the app stays open.

### LGT-5: what plays

- Films, channels, recordings and music play as on the other TVs: from where someone stopped, with jumps, other sound, subtitles and another speed. A recording that is still being made plays from its beginning, and can be jumped through up to now.
- The picture is shown whole, in its own shape. The app never freezes, whatever the TV or the server does with a video: going back works at once.
- When the app is closed or left in the middle of a film, neither picture nor sound stays behind, and the TV never freezes. That holds also when the TV ends the app by itself.
- The same holds on TVs with webOS 5 to 25, whose own player has another way in. Where the TV refuses the app that one too, whoever wants to play something is told so, with what the TV needs. What such a TV may show wrongly, such as Dolby Vision without other colours in an MKV, the server converts.

**Check:** `tool/test_webos_player.sh` makes an app that passes on a TV. Play a film from its middle, jump ten times, change the sound, and pick 1.5 as the speed. Change the channel five times in a row, and as fast as the remote goes. Play a running recording from the beginning and jump up to now. Open and close a film twenty times, with someone at the TV who can pull its plug. Close the app in the middle of a film, and press Home in the middle of another one: the TV shows its own pages, without sound. **Untried:** all of it on a real TV from before webOS 26. The pretended one with `OLD_TV=yes` keeps the promises of the player.

### LGT-6: getting it, and newer versions

- One file is for all LG TVs, and every release has it. Somebody who has never done that before gets it onto their TV by what the README says, with a computer or an Android phone.
- An address that never changes is for the Homebrew Channel. Whoever adds it there once finds the app in the list, and every later version of it.
- Either way a newer version goes over the older one, and the settings say when one is out (VER-1). The README says how long the app stays on a TV in Developer Mode, and how to make that longer.
- There is nothing of LG's kit in the file, and the app may ask the TV for nothing that is not on our list.

**Check:** `tool/webos_package.py` looks into the file and `tool/describe_webos_test.py` at what the Homebrew Channel reads, for every change. On a TV: do what the README says, with a computer and with a phone. Add the address in the Homebrew Channel, install the app from there, and do so again after the next release: "Update" is there, and everybody is still signed in.

## On an Apple TV

### APT-1: starting and leaving

- The app is among the apps of the TV with its name and its icon, whose parts move against each other while it is highlighted. In the first row of apps its picture fills the top of the screen. It is for tvOS 15 or later.
- From the press on that icon until the first page the screen has the background of the app. Nothing flashes in between.
- Back goes back or closes what is open. On the first page it leads to the home page of the TV, without a question, as Apple asks of every app. So it does where the app asks who is watching or for a server. The app stays as it was left, for as long as the TV has the room.
- Each press of Back does one of these, however quickly it follows: right after OK it closes what that has opened, and never leaves the app instead. With the screensaver on, it only ends that.
- Nothing in the app closes it, as in every app for Apple TV.
- Who is signed in, and everything that was set, is still there after the TV was off, after it needed the room of the app, and after a newer version was put over the older one.
- Where several people are signed in, the app asks at its start who is watching, as on every TV.

**Check:** open a film's page, press Back until the home page of the TV is there, and open the app again: it is as it was. Do that with a film that plays, with the menu behind your picture, with the search and the keyboard over it, and where the app asks who is watching. Press OK on a title and Back at once: the first page is there again. Leave the app alone until its screensaver comes, and press Back twice: the first one ends it, the second one leaves. Close it in the list of open apps and start it: nobody has to sign in again. Highlight its icon in the first row and look at the top of the screen.

### APT-2: the remote

- Everything can be done with the ring or by swiping, OK and Back. No other button is needed, because the remote has no digits and no colours: a channel by its number is a button in the guide and in what plays.
- One press on the ring moves the highlight by one. Held down it goes on until it is let go of.
- OK held down opens the menu of a title, as on other TVs.
- Play/Pause pauses and goes on, once for each press, also with the controls out of sight. On the home page of the TV it pauses a song of ours.
- With nothing over a video, a swipe brings its line and does no more, so nobody gets anywhere by accident. A thumb that only lies there or brushes the surface does nothing at all.
- On the line a swipe to the side takes the mark along. Slowly, half a minute goes by over the width of the surface, and fast up to a quarter of the video. One that is lifted while it is fast glides on a little, and a touch stops it. A mark that waits under a resting thumb stands still.
- The video goes there on OK and at no other time, and plays on from there also after a pause, unless somebody pauses it again on the way. What the thumb does in the tenth of a second before OK does not count, because no thumb presses without slipping. Back forgets the mark. So do the way to the buttons, and ten seconds without a touch while the video plays, which begin anew after a pause.
- After a swipe a press on the ring is for coming closer, as after a held key (PLY-1). The first is 10 seconds, and each turn makes them shorter.
- Up and down on the line, and everywhere else in the app, a swipe is an arrow. While VoiceOver reads, swipes belong to that.

**Check:** sign in, find a film, play it and open a channel with the ring, OK and Back alone. Hold the ring over a long row. Hold OK on a card. Press Play/Pause in a film, during a song, and during a song on the home page of the TV. In a film, swipe once: the line is there, and the film goes on. Swipe slowly, then fast, both ways, and lift the thumb in the middle of a fast one. Rest it on the surface: the mark stands still. Come closer with the ring, and press OK. Swipe again and press Back, and once more and wait. Pause, swipe, and press OK: it plays from there. Swipe up to the title and down to the buttons. The rest is in `packages/core/test/line_thumb_test.dart`, `apps/client/test/remote_surface_test.dart` and `tvos_surface_test.dart`, with touches that were written down.

### APT-3: typing

- An address, a name, a password and what is searched for are typed on the keyboard of tvOS. So somebody can also say it to the remote, type it on their iPhone, or take a password from there. The search has nine keys below that line as well (FND-2).
- Back closes that keyboard and nothing else, and what was there stays as it was.
- When there is more than one thing to type, the keyboard comes again for the next one.
- The page to sign in has the QR code and the number beside the people, for whoever would rather not type.

**Check:** sign in by typing the address and a password, and once with "Someone else": after the name it asks for the password. Search for a film, open the keyboard again and press Back: the word and what was found are still there. Search by speaking, and with an iPhone nearby.

### APT-4: out of sight

- A video pauses when the app goes out of sight, and is there again when somebody comes back, at most half a second earlier. So is one that was left yesterday and is resumed.
- When tvOS has ended the app in the meantime, the film is the first one under "Continue watching" and goes on from its place.
- Music goes on. The TV shows what plays, and its remote and the control centre reach it.

**Check:** pause a film with a clock in its picture, press Home, wait a minute and come back: the clock says the same, or one second less. Leave the film and resume it: it goes on from there. Press Home during a film, open other apps until ours is no longer among those that are open, and come back: the film is the first one, and resumes at its place. Press Home during a song, and pause it from the home page of the TV.

### APT-5: what plays

- What the TV can play is found out from the Apple TV and the screen behind it, never by its model.
- Where the owner of the TV lets apps do so (Settings > Video and Audio > Match Content), a film is shown in the colours and at the rate that it was made in, and begins once the screen shows a picture again. Nothing else changes the screen: not the videos behind a page, and not the pages. When nothing plays any more, the TV is as before. So it is for music and for a video whose rate the server does not know, also when they come right after a film.
- "Match the screen to the film" in our settings is only there where the TV allows it. Turned off, only the colours change, and before tvOS 17 nothing.

**Check:** allow both under Match Content, and play a film in HDR with 24 pictures a second: the TV says so, nothing of the beginning is lost, and it goes back when the film is closed. Do the next episode: the screen does not go black in between. Start a song from another device while a film in HDR plays: the TV goes back, and nothing of the beginning of the song is lost. Forbid both: nothing changes, and films in HDR still play.

## From outside of the app

### HOM-1: on the start page of a TV

- On a TV with Android TV or Google TV, what somebody is in the middle of stands on the start page of the TV as well, in the row that Google calls "Watch Next", "Play Next" or "Continue watching": films, and the episode a series goes on with, at most ten, with picture, name, place and length. Fire TVs have no such row.
- A press on one opens the client and plays it from there.
- Everybody in the room can read that page, and so can other apps. So it only ever has titles of whoever used the client last, and nothing at all when they have a PIN, while the client asks who is watching at its start, and once they are signed out. What stood there goes at that very moment, not with the next look.
- "Show on the TV's start page" in the profile switches it off, for each person of a TV by themselves.
- It is right whenever somebody comes from the client to the start page. Taking a title out of Continue watching updates the start page even if the person has already left the app. What was watched on another device gets there within a few hours, although nobody opens the client. Without the server, what stood there stays.
- What somebody takes away on the start page stays away until they have watched it again. Nothing that is as it was is written again.
- None of it makes the client start later, and nothing runs in between.

**Check:** begin two films and an episode, and finish an episode of another series. Go to the start page: all four are there in the order they were watched, the last one as the next episode. Newer versions of Google's page have the row switched off at first, under "Customize your Home screen". Press one: it plays from where it was. Take a film out in the client and press Home before the server answers. The film goes from the start page too. Watch on elsewhere, and look again a few hours later. Take a film away there, leave the client again: it stays away. Watch some of it: it is back. Then look at the start page right after each of these: a PIN, a second person with "Ask who is watching at the start", signing out, and the switch in the profile. It has nothing of the client each time, and everything again once that is undone. Do it with a second app that shows the row, such as Free My TV.

### HOM-2: a title by its address

- Another app can have the client open any title, or go on playing it, by an address with the ID of the server and that of the title. [addresses.md](addresses.md) has it for each system.
- Nobody gets past a PIN or the question who is watching by that. The title waits up to five minutes for whoever answers, and is then forgotten. Asking for one counts as a press on the remote: when that would ask for the PIN after a while in which nobody touched it, so does this.
- Without playing, its page also takes the place of a video, even when that is the same title. Of several addresses in a row only the last one counts, whichever the server answers first.
- When nobody on the device is signed in to that server, the page says so. When only somebody else is, it asks whether they want to go on. When the title is gone, or whoever is there may not see it, both look alike.
- An address that is not one of ours, or only half of one, is nothing.
- The app that asked hears nothing of all this.
- With the simple page on, a film opens with the large buttons. Back from the film or the player leads home.

**Check:** open a film by its address with the client closed, behind another app, and in front, with and without playing at once. Do it with a PIN, with two people who are asked, signed out, with the ID of a server that nobody here knows, and with a title that this person may not see. Do it with a PIN once more after the client stood there in sight for ten minutes with nobody touching it. Try both ways from Everything else and from Settings. Go back to the six places.

## On a computer

### DSK-1: the window

- The first time, it is as wide as two thirds of the largest screen, but at least 1280 points where the screen has them, in the shape of a film. After that it is as large as someone left it, and fills the screen if it did then. In full screen it starts again if it was closed like that, but not when only a video had begun it (DSK-7). It is also in the same place, on desktops that tell an app where its window is. That goes for the window that full screen goes back to, too. Some have the app start put away, such as with the computer: then it is like that once someone gets it back.
- It never opens larger than the screen, nor where there is no screen any more. It can be made as small as 640 by 360 points.
- It appears with its first picture in it, never empty.
- The app runs once. Starting it again brings the window that is there to the front, as far as the desktop lets it.
- Closing the window ends the app, except on a Mac (DSK-12). So does Ctrl+Q, from anywhere. It asks nothing. The window is gone at once and stays away, also out of full screen. The server hears where someone stopped, just as when leaving on a TV. A book or comic that is open is ended first, as if someone had gone back out of it (BKS-1). What was changed a moment before is kept. For that the app may stay a moment longer, but never more than 5 seconds. Starting it again in that moment opens it again. With a Mac copy from the shop, wait until it has ended before opening it again.
- Going back never closes the app. Where there is nothing left to go back to, Escape and the button of the mouse for it do nothing, and nothing is asked. A computer has a window to close: with its own button, the key of the desktop for that, such as Alt+F4, and Ctrl+Q (Cmd+Q on a Mac).
- On a Mac two clicks at the top of a page, where nothing else is, do what they do in the bar of the window above: they fill the screen, or whatever is chosen for that in the settings of the Mac. A click on something there is for that alone.

**Check:** open the app for the first time. Make the window larger, move it, close it and open it: it is as it was. Do the same with one that fills the screen, and then make that small again. Do it with full screen on the second screen, once with both screens and once with that one gone, and press F11 after it: the window is as large as before, and in sight. Close a film that was put in full screen, and open the app: it is a window. Start the app from the menu while it runs behind another window. Play a film, close the window, and look at the place on another device. Do it again with the server switched off and the film in full screen: the window stays away, and in the list of processes the app is gone within 5 seconds. Read a short book up to its last page and close the window there: on another device it is marked as read. Close the window ten times right after it opened: the system reports no crash. On the first screen, and on "Who's watching?", press Escape and the button of the mouse for going back a few times: the app stays, and asks nothing. Press Ctrl+Q there, in the search, and over a film: the window is gone at once each time. On Windows, close the app in full screen, and start it from a shortcut that opens it minimised. Close it from the taskbar, and start it like that once more: brought up, it fills the screen. Do the same with a window that was maximised. On a Mac click twice beside the places of the first page, at the top of a page of a film, on a place and on the way back, with each choice in the settings of the Mac, and fill the screen a dozen times in a row.

### DSK-2: other people on the computer

- What the app keeps can only be read by the person whose account on the computer it is: settings, sign-ins and pictures. That goes for files that were there before, too.
- When the settings cannot be read, the app starts with new ones. The old ones stay beside them (`settings.json.unreadable`), and a report says so.
- Two people with accounts of their own on a computer have an app of their own.
- On a Mac the shop copy keeps its own settings and pictures. It asks for a server and a sign-in of its own the first time.

**Check:** on Linux, `ls -la ~/.local/share/org.everyfin ~/.cache/org.everyfin`: the folders say `drwx------`, and `settings.json` says `-rw-------`. Allow everyone to read them, start the app, and look again. On a Mac the download uses `~/Library/Application Support` and `~/Library/Caches`. The shop copy has both under `~/Library/Containers/org.everyfin/Data`. Sign in with each in turn, close and open each again. Each remembers its own person. On Windows, `icacls %LOCALAPPDATA%\org.everyfin` names nobody but this person and `SYSTEM`, and `settings.json` in there is not text that anyone could read. Add `/grant *S-1-1-0:(OI)(CI)R /T` to let everyone in, start the app, and look again with `/T`, which goes through all that is in there. Close the app, write anything into `settings.json`, and start it: it asks for a server, and the old file is still there under its new name.

### DSK-3: what the computer does meanwhile

- The screen stays on and is not locked while a video plays. When it is paused or over, and with music, the computer does as it is set. When the window is closed, nothing of this stays.
- What plays goes on while the window is behind others or put away. A film can also start there, from a phone or in a group, and has its picture once the window is back.
- When the computer is about to sleep, the server first hears where someone stopped. After waking up, the video waits there with its picture, as soon as the server can be reached, and does not start by itself. This works on Windows, on a Mac and on Linux where the system tells the app about sleep.
- Pages outside of the app, such as trailers (TTL-8), open in the browser. Only addresses of the web are opened.

**Check:** set the screen to go dark after a minute, and play a film for three. Pause it and wait. Put the window away while a song plays. Start the app, put its window away and have a phone play a film on it: there is sound, and the picture as soon as the window comes back. Open the page of a trailer that is on the web. On Windows, `powercfg /requests` as an administrator names the app while a film plays, and not when it is paused. On a Mac, `pmset -g assertions` does. Send the computer to sleep in the middle of a film, and look at the place on another device. Wake it up: the film is in sight, paused.

### DSK-4: the mouse

- Everything that can be pressed can be clicked, and the pointer is a hand over it. The highlight goes along with the mouse, and nothing scrolls or opens because of it. The other button of the mouse does what holding OK does.
- Once the mouse has left the window, a name at the top that it pointed at last is dark again, as is everything else without a ground of its own. The keys still go on from it, and light it. A title keeps its frame, and what is said above the rows stays.
- After the wheel, an arrow goes on from what is on the screen, and not from where the highlight was before. A long text goes on from there as well.
- The wheel moves the page also from its margin, or from what is said above the rows. Over the bar at the top it moves the bar.
- Two fingers on a trackpad move either the page or the row under the pointer. The first few pixels count together, all of them. In doubt the page moves. A little sideways drift changes nothing. Turn clearly and the other takes over, if it can go on that way. Only the last one goes on when the fingers lift, and only if they were still moving. A pinch scrolls neither.
- Where the rows of home and of Discover scroll under what is said above them, they go out softly, so that the wheel never leaves half a line of words there. A row that the keys went to is there whole.
- A row that is longer than the screen has an arrow at each end where it goes on, while the mouse is over it. Names at the top and buttons that do not all fit have it all the time. A list has a bar at its side at a desk, while it moves and while the mouse is there.
- A key hides the pointer, and moving the mouse brings it back. A page that opens under a mouse at rest starts where it always does, and one that is left with it shows what was opened there, also right after the wheel.
- A double click on a title opens one page.
- A picture with a play sign (PHN-10) plays at once when it is clicked, and the name beside or below it opens the page. OK and Enter open the page, as on a TV.
- Moving the mouse over a page builds the two things that it goes between, and never a row or the page.
- The lines of music and audiobooks, of a book, and of another device that is being controlled take the mouse as the one over a video does (DSK-10): pointing says what is there, a click goes there, a drag goes there once it ends, and Escape or Back in between leaves everything as it was, and the page open. A drag gets finer away from the line as well, except in a book of pages.
- In a book and among photos, a click at a side turns there, the wheel turns too, and a click in the middle shows the buttons. The pointer goes when it rests.
- A TV that has a pointer or a mouse takes clicks and the wheel, and the rest stays as it is with a remote. One whose own remote points does more (LGT-2).

**Check:** go over the home page, a library, a list of songs, the settings and the menu of a title with the mouse, and look at the highlight. Click with the other button on a title. Turn the wheel a few screens down in each, and press Down. Go to the end of a row with its arrow, and to the end of a library with the bar at its side. Leave the mouse in the middle of the screen, and open a library with the keys. Read a few pages of a book with the mouse alone, and drag along its line to another chapter. Do the same with a song, an audiobook and a film on another device. Turn the wheel over the page about a title, and over the words of a song, and press Down. On the home page turn it notch by notch, and look at where the rows go out. Point at a name at the top and leave the window over its upper edge: the name is dark, and the right arrow lights the next one. Do that in a browser too.

**Check:** over a long row, start a little sideways and go slowly down. Slant a little more, then turn along the row and back down without lifting. Try to turn past the start of a row. Throw a row and rest two fingers on the trackpad. The page stays put. Turn back quickly, then try it again and pause before lifting. Leave the window while scrolling. Scroll along a long server address without moving the cursor.

### DSK-19: a game controller

- On Linux, Windows and a Mac, and in a browser that knows the controller, the cross and the left stick move the highlight as the arrows do. Holding either goes on after a short pause. The pointer goes away.
- The lower button is OK. Hold it for the menu. The button on the right goes back, the one on the left pauses and plays, and the top one opens Search outside a video. On Android and Android TV a controller with a stick uses the same buttons, cross and left stick. A TV remote keeps its usual keys.
- The shoulders jump back and ahead, change channels on live TV and turn pages where Page Up and Page Down do. The triggers go to the previous and next title. Start reaches the controls of a video or opens the menu of a title. View goes on as Tab does.
- On a computer, including in a browser, opening a field with the controller brings up the keyboard of a TV. The field stays in sight as the window changes size. The lower button types, and the right one puts the keyboard away. A real key puts it away too and works at once in the same field. A mouse or a finger opens the field as usual. Phones and tablets keep their own keyboard.
- Several controllers can be used together. Only the window in front listens. When a controller goes away or the window loses focus, nothing stays pressed. On returning to the window or changing pages, let go before pressing again.

**Check:** open a film from home, play it, pause it and go back, all with a controller. Hold the lower button on another film. Try the shoulders there, in a film and on a channel. Plug in another controller, hold the stick and unplug it. Change windows while holding OK. Nothing opens and the first controller still works on coming back. Hold a shoulder as you close the channel list. The channel stays the same until the next press. Hold Right on the names at the top of Home: it goes along all of them. Hold Down on Home and open Search. The highlight stays still until the next press.

**Check:** use a controller to sign in. Make a narrow window wider while typing the password. Check that the field stays above the keys and both bottom corners have a background. On a phone or tablet open Search and a PIN with the controller. The usual keys appear only once.

### DSK-20: the Linux app on a Steam Deck

- In Game Mode the app fills the screen from the first picture. There is no button or key to leave full screen. The desktop window keeps its own size, place and choice of full screen.
- The controller works as in DSK-19. Hints name its buttons. The keyboard that Steam opens with Steam and X works like a keyboard on a desk.
- With Automatic, small words are at least 12 pixels high at 1280 by 800. On a docked screen of 1920 by 1080 or more, the app has the sizes and margins of a TV.
- With an AppImage that Everyfin can replace, one press on Install brings the new version back in Game Mode, without a browser (VER-3).
- The power button can put the Deck to sleep in a film. The server hears where it stopped and the film comes back paused there (DSK-3).

**Check:** leave a small window on the desktop and close it. Add the Linux app to Steam and start it in Game Mode with a Gamepad layout. Check all four edges and the buttons over a film. With the controller alone, enter a server address, sign in, enter a PIN, search and name a playlist. In Search type a letter with A, then another with Steam and X. Both are there. Put the Deck to sleep during a film and check the place on another device. Wake the Deck, check that it waits there, then play on and repeat. Install a new version with A. The new one fills the screen, still in the same Steam session. Dock it to a TV and take it off again on Automatic. Open the app on the desktop again and check the window.

### DSK-5: typing

- Wherever something is typed there is a text field. Only a controller brings up the keyboard of the app (DSK-19). It has a cursor, marking with Shift or the mouse, copy, paste and undo with the usual keys, and a menu for those under the other button of the mouse. Letters of every language come in the way the computer types them, and while someone chooses words all keys belong to that.
- A page with a field can be typed in as soon as it is there, also when it comes right after another one, as after a wrong password.
- Enter goes on, and never types anything. Esc goes back. Up, down, and left or right from the end of the text lead to what is around the field. Tab goes to the next one (DSK-15).
- Passwords are hidden. The eye at the end of the field shows one, and hides it again. Input methods for other scripts stay out of passwords, PINs and codes: they would show them in a window of their own, and make other letters of them.
- A new password is chosen on one page, with the old one above it and the new one once more below. What is wrong stands beside the line it is about, with the cursor in that line, and the rest stays. The page only goes once the password is changed. An empty new one is never taken, because Enter alone would lead there: "Remove password" is for that.
- Whoever is not in the list types name and password on one page. Until the password is right, the question comes back at once with the reason, and the name is still there.
- The search has its field above what was found. Down leads there, and so does Enter, which does not wait for more letters: it goes there with the first answer to what is typed, and never to what was found before. Up leads back to the field, and what is typed next takes the place of the old words.
- PINs, codes and channel numbers are typed on the keyboard too, without a field. The place for the next digit is marked, and a code can be pasted. For those with only the mouse in their hand, a page that asks for a PIN or a code has ten digits to click and one to take the last away. A digit is only lit while the pointer is on its way to it: not once it was clicked, also not on the page that comes next, and not for what is typed.
- Letters that do something elsewhere do nothing but type here. The mouse on its way over a button does not end the typing, and a click does.
- A phone that is used as the remote fills in the field that someone is in.

**Check:** sign in with "Someone else", once with the keyboard alone and once with only the mouse for everything but the letters. Type a wrong password first, and look at it with the eye. Change the password: once with two new ones that differ, once with the wrong old one, and once with the server switched off. Then change it back. Mark a word with a double click, and copy and paste it with the mouse. With an input method such as Fcitx, type a Japanese title into the name of a playlist: the arrows and Enter choose the words, and the next Enter goes on. Leave it switched on, and type a password and a PIN. Hold Enter when opening a page with a field. Give a person a PIN, and get in with it, once with the keyboard and once with only the mouse. When the PIN is asked for once more, no digit is lit until the mouse goes to another. Search for a film and press Enter right after the last letter, also with a slow way to the server: the highlight goes to it once it is there. Open it with Enter, go back, and do the same with another without touching the mouse.

### DSK-6: going back

- Escape, Alt with the left arrow (Cmd with [ on a Mac), the button for it on a mouse or a keyboard, and an arrow at the top left of every page but the first all do what Back does. One press goes back once, however long it lasts.
- A click beside a menu or a question closes it, and does nothing else.
- With the pointer on the screen, Back leaves the page at once. With the keys, it first leaves what only they went to, such as the buttons of a book. On the first page it leads the keys to the bar and to the start, and then does nothing (DSK-1).
- On what fills the screen, the arrow comes and goes with the pointer.
- A TV answers its own key for Back, as in every other app. The client does nothing of its own with it.

**Check:** open a film, one like it, and its menu. Go back with each of these, once in between with the key held down. Click beside the menu, and on its title. Press Escape three times on the first page: the app is still there. Double-click "More" on the page of a film: its menu stays open.

### DSK-7: full screen

- F, F11 or Alt+Enter has the app fill the screen its window is on, and brings the window back. So do the button over a video and a double click on its picture. Escape brings the window back first, and only then goes back. So no text on the screen promises what else it does, such as over a photo that is close.
- What began during a video ends with it, and goes on from one episode to the next. What began before stays.
- It follows when the desktop does the same by itself. The window comes back as large as it was and where it was, also to a half of the screen. If it was put away or behind others when the video ended, it stays there.

**Check:** with two screens, move the window to the second one and press F. Play an episode, press F, and let it go on to the next one. Go back: the window is as it was. Do that with a window on a half of the screen, too. Put a film in full screen away with the desktop's own key, and end it from another device: nothing comes up, and the window is as before once it is asked for. With screens of different scale, take a film in full screen from one to the other, and leave full screen there. Press F on the first page, play something and go back: it still fills the screen. Press Escape twice in a film in full screen. Fill the screen with the keys of the desktop, and leave with F.

### DSK-8: keys for playing

- Space and K pause and go on, and J and L jump back and ahead, over a video and wherever music plays. M turns the sound off and on, and says so. F is full screen (DSK-7). Ctrl+F (Cmd+F on a Mac) opens the search from everywhere but a video.
- At a desk, up and down make a video louder and quieter, also a channel. + and - do the same wherever something plays. A sign says how loud it is, and holding the key goes on.
- Up and down are for the buttons over a video as soon as those have the highlight. At a desk it only goes there with Tab, or with Enter, which also pauses a film. Tab goes on from the timeline along the buttons and to an offer such as "Skip intro", and Shift+Tab goes back. The mouse, Space and jumping bring the controls without it. Where the mouse went over a button or clicked it, the arrows are still for the video, while Enter and Tab go on from that button for as long as the mouse is there.
- They work on every keyboard, also on one at a TV, but there how loud it is belongs to the TV. Digits stay channel numbers, and so does a dash after one of them.
- They never start or open what is highlighted, and do nothing while someone types.
- While something plays on another device that was chosen, they are for that device on every page (DEV-2), and on its own page so are those for how loud it is. Among photos they are for the slideshow.

**Check:** play a film and press each. Open the menu for subtitles, and press Space. Put on some music, go to a page with films, and press Space on a film: the music pauses. Press L, then M twice, and hold -. In a film press down five times, once after moving the mouse, once after a click on the picture, and once after turning the sound off and on with the mouse. Press Tab twice and down, and go to the subtitles with the arrows alone. Press Ctrl+F there, and type a word that has all of these letters. Type the number of a channel over another one.

### DSK-9: what only a TV needs

- In a window there is no screensaver, and nothing gets small and moves to keep the screen from burning in. The desktop has a screensaver of its own, and the window is only a part of the screen. In full screen both are as on a TV (ENV-1, MUS-5), and the settings say so. A key, a click, the wheel or moving the mouse ends it. A mouse that is only nudged does not. Leaving full screen ends it too.
- The brightness of the screensaver is not among the settings, because the screen itself has one within reach.
- Nothing gets darker over a video in HDR, and there is no setting for it. White in a window is as bright as in every other window.
- The rest stays, because it is as useful at a desk: the clock of the app, which is the only one in full screen; the question whether someone is still watching; "Who's watching?" and PINs; theme songs; the number keys for channels.

**Check:** choose one minute, play music and leave its page open in a window for three minutes: it stays as it is. Fill the screen, and wait for the screensaver. Tap the desk, then move the mouse. Choose "Show it now" with a click: it stays until the mouse is moved.

### DSK-10: the mouse over a video

- Moving the mouse brings the controls, and they go together with the pointer once it rests. While the video is paused, or a menu is open, both stay.
- A click on the picture pauses or goes on, but not the click that brings the window to the front. A double click is full screen (DSK-7), and pauses nothing.
- Holding the button on the picture plays at double speed until it is let go, and takes the controls away meanwhile, as a finger does (PHN-19). After that they are as they were before the press, wherever the mouse has gone in between. When the video was paused meanwhile, such as with a key, letting go is no click. Where double speed is not possible, such as on a channel or while the video is paused, it is a slow click.
- At a desk the sign before the timeline is a button, which shows what it does: pause while it plays. On a TV it shows what the video is doing.
- The wheel makes it louder and quieter, and a sign says for a moment how loud it is. At a desk there are also a button and a line for that among the controls, and with the music that plays. How loud it is stays for the next time, on this computer.
- Pointing at the timeline says what is there: the time, the name of the chapter or the part, and the picture that the TV shows while jumping. Nothing else happens. A click goes there. Dragging shows the way, and the video jumps once, when the mouse lets go. Escape in between leaves everything as it was.
- A drag gets finer the farther the mouse is from the line, above or below it. On the line and near it the mark stays under the mouse. Beyond that a step to the side takes it less and less far, down to half a second of the video at a bit more than half of the way to the top of the window. Up and down alone moves nothing. ½, ¼, ⅛, 1/16 and so on beside the time say how much less that is. Back at the line the mark glides under the mouse again. What is too short for that, such as a song, has only the steps of its line.
- A press near the beginning of a chapter goes to its beginning. The same goes for both ends of the parts that can be skipped, which are lighter on the line at a desk.
- On a channel and in a running recording only what there is can be reached. At a desk "Live" stands at the end of the line: lit while that is on the screen, and otherwise the way there. While someone drags along it, the line stays that of the programme they began in, also past its end.
- Where nobody knows how long a video is, its line takes no clicks, because no place on it means a time.
- With the pointer on the screen, Back leaves the video at once.
- The people in "About this title" can be clicked. The box for the timing of subtitles has arrows at a desk, for small steps and for large ones, and a click beside it closes it.
- "Are you still watching?" is not asked of someone who moved the mouse.

**Check:** play a film and leave the mouse alone: controls and pointer are gone after four seconds. Move it, and click the picture twice slowly, then twice quickly. Hold the button on it for a while, once while it plays and once while it is paused. Wait until the controls are gone, and hold it without moving: they do not stay after that. Press Space while holding it: the film is paused, and stays so. Pause and wait. Put another window in front of a part of the film, and click on the film: it comes to the front and plays on. Turn the wheel, look at the line, and drag it to the other end. Turn the sound off there. Shift the subtitles with the mouse alone. Start the app again and play something: it is as loud as it was. In an episode with chapters and an intro, go along the timeline, click just beside where the intro ends, and drag through the whole episode: the picture stands still until the mouse lets go. Press Escape while dragging, in full screen: it stays full, and the video plays on where it was. Click twice in a row while the first jump is still loading. On a channel, click some minutes back, and then on "Live". Go back to the programme before with the arrows, drag its line to the end and a little back again: the times above it follow the mouse. Take the mark of a film of two hours, pull the mouse up to the middle of the picture and then to the side: the mark goes a few seconds at a time, and the sign beside the time says why. Pull it back down to the line, and let go.

### DSK-11: films, channels and music on a computer

- Everything plays that plays on a TV, and more: the original file goes out untouched for nearly all kinds of video and sound. The graphics chip decodes where it can, and otherwise the processor does. The playback information says which. On Linux a film in 1920 × 1080 also runs smoothly where no driver knows the graphics chip, on four processors of a current PC.
- Nothing else has to be installed, no player and no codecs. The licences of what comes with the app are in About, each with where its source is and what was changed in it.
- On a Mac and on Windows, a video in HDR is brighter than the white of the app where the screen can do that: HDR10, HLG, and Dolby Vision that has one of them inside. When the window goes to another screen, the picture follows what that one can do. About names the kinds that the screen shows which the window is on. On Windows someone has to have switched on HDR for that screen, in the settings of Windows. The app never does that by itself.
- Elsewhere HDR is shown in normal brightness, in the right colours. The playback information says so for a video in HDR, and only then. About says it in the same words.
- Nothing pauses by itself, whatever other programs do.
- Whoever can sign in to a server can play from it, also over https with a certificate that someone made at home and added to the computer. On Windows, the server has to speak TLS 1.2 for that, and not only 1.3. The app has to be started again there after the certificate was added.
- What breaks off shortly before its end is not taken for watched, and the next one does not start. It goes on from there as soon as the server answers.
- A computer without speakers or headphones plays everything all the same, and the server has nothing to convert because of that. The app says so once when something starts to play, then in the playback information, and to whoever makes it louder. As soon as there is something to hear it with, the sound comes by itself, also in the middle of a film.

**Check:** on a computer without mpv or VLC, play a film with DTS, one in 4K and HDR, a channel and a song. Compare the colours of the film in HDR with a TV. On a Mac with a screen for HDR, open a page with white on it beside the film: the lights in the film are brighter. Move the window to an ordinary screen and back while it plays. Do the same on Windows, and switch HDR off and on in its settings meanwhile. Open the playback information, and see what decodes. On a computer without an output for sound, play a film with several sound tracks and a song: the film is the original file, and a message says why it is silent. Play another one: no message. Plug in headphones meanwhile: there is sound within three seconds. On Linux, do the same by stopping and starting the sound service (`systemctl --user stop pipewire-pulse.socket pipewire-pulse.service`), with a film and with a channel. Resize the window, fill the screen, put the window away and bring it back while a film plays: the sound never stops. Play a film over https with a certificate of your own (`tls internal` in Caddy) that this computer was told to trust. Pull out the network cable in the middle, and put it back. Do the same half a minute before the end of an episode and of a song, before the rest has come in.

### DSK-12: the habits of a Mac

- The app needs a Mac with Apple silicon and macOS 12. It is one file that goes into the folder with the programs, and nothing else is installed.
- Closing the window, with its button or Cmd+W, leaves the app in the Dock. A film stops then, and the server hears where. Music goes on. A click in the Dock, or opening the app again, brings the window back with the page that was there. It fills the screen again if it did, unless a film had begun that. While the window is closed, and without music, the app has no line to the server, so nobody finds it as a device to play on. That stays so when the Mac sleeps and wakes up. For the PIN of a person that counts as leaving the app. Behind other windows, in the Dock and on another desktop everything goes on, as on every computer (DSK-3).
- Cmd+Q ends the app, from anywhere and without a question. The window is gone at once, and the rest is as in DSK-1. It never holds up logging out or shutting down.
- The menus at the top of the screen have what people expect there, with the usual keys: about the app, the settings (Cmd+,), hiding and ending; closing the window; undo, redo, cut, copy, paste and select all; the search (Cmd+F); the zoom levels (Cmd with 0, plus and minus) and full screen (Ctrl+Cmd+F); the Dock (Cmd+M), and what macOS itself adds. They are in the language of the app. Cmd with 0 is called "Automatic Size" there, because it chooses what the settings call "Automatic" (ENV-6), and not the size of 100 %.
- What would do nothing right now is grey: the settings and the search over a video and while nobody is signed in, copying where nothing is marked, the zoom levels without a window. The settings and the search bring the window back first.
- The green button fills the screen in a space of its own, and so do F and the menu (DSK-7).
- While nothing moves, nothing is drawn, so the battery does not notice an app that is open.
- The server lists the Mac by the name that its owner gave it.
- From macOS 15 on, the first time the app looks for devices at home, the Mac asks whether it may. The question says what for: to find Jellyfin servers and to play from them, also on TVs and speakers. Whoever takes a while to allow it still sees the servers a few seconds later (PPL-3). Only voice search asks for the microphone and speech recognition.
- The download opens without a warning, in the releases after 0.2.0. macOS only wants to know once whether somebody is sure, because the file comes from the Internet, and says that Apple has checked it. That goes for a Mac without internet as well, as long as the image is still open when the app starts for the first time.
- A new version from the same place goes over the old one in the folder with the programs. Everybody stays signed in, and the settings, the place of the window and the icon in the Dock stay as they are. What was allowed once is not asked again. Only whoever comes from 0.2.0 or older is asked once more about the network at home and the microphone, because nobody had signed those.

**Check:** open the app and close the window with Cmd+W. Click it in the Dock: the same page is there. Do the same while a film plays, and look at its place on another device. Do it once more with the window about the app open beside it. Play a film, press F, and close the window with Cmd+W: from the Dock it comes back as large as before the film, also after ending the app and opening it. Close the window while a song plays, and then end the app with Cmd+Q. Give a person a PIN, close the window for more than a minute and bring it back. Go through all menus on the first page, in the search with a marked word, over a film, and with the window closed, and see what is grey. Press Cmd+, on the page of a film. Press the green button, then F. Leave the first page open for a minute, and look at the processor time in the Activity Monitor: it stands still. Log out of the Mac while a film plays: nothing holds it up. Download the image of a release with a browser, drag the app out of it and open that: nothing warns. Do the same without internet, and leave the image open. Then go through the [commands that show the signature](apple.md#seeing-that-it-worked). Sign in with 0.2.0, put the newer version over it, and say yes to its two questions: the person is there, a server at home is found, and the voice search hears you. Put one more version over that: nothing is asked. With the Mac shop build, find a server and both kinds of receiver, play a film with styled subtitles and a channel, try voice search, open a trailer, follow an `everyfin://` address and press the media keys. Open a second copy and check that only one window comes back.

### DSK-13: the habits of Windows

- The app needs Windows 11, or Windows 10 from version 1809 on, and a 64-bit processor from Intel or AMD. Nothing else has to be installed, no Visual C++ and no .NET.
- The installer takes one press, is for one person and asks for no administrator. The app is in the start menu then, and nowhere else. A folder out of a zip does the same wherever it is put, with the same settings.
- A new version goes over the old one, also while that runs: it closes as with its button, and everybody stays signed in. Files that the new version no longer has are gone.
- Removing the copy from the installer asks first, then closes it as well, and asks whether the settings and sign-ins should go. "No" is what Enter does. Apart from those, nothing of it is left.
- Alt+F4 closes the window, and Alt with the space bar opens its menu. Alt alone does nothing, and no key makes Windows beep. The window goes to a half of the screen, to its top and back as every other one does.
- A media key counts once, with the app in front and behind another window.
- The title bar is dark, whatever colours the rest of Windows has.
- Every screen can show things in a size of its own. The window follows when it goes to another one, and texts stay sharp.
- Signing out and shutting down end the app as its button does, and it never holds them up for more than 5 seconds.
- When the driver of the graphics chip is updated or crashes, the window is black for a moment. Then the app opens anew by itself: in the same place and size, put away if it was, and behind another window if it was. A film that was on is there, paused where it was. From a page or a channel it opens at the first page. If that happens again and again, it opens without the film after the third time, so that a film can never keep the computer from being used.
- While nothing moves, nothing is drawn, and the processor has nothing to do.
- The first page does not wait for the part that plays films. Nor does a film that is started right away begin any later because of that.
- To everything else a film and what the app shows above it are one window: a picture of the window, a recording and a stream of it have both.
- Sound goes where Windows sends it, together with that of other programs. When someone chooses another output, or pulls out the headphones, it is heard from the next one at once. Surround sound is decoded here and not passed on to a receiver.

**Check:** install it on a PC that has never seen it, as someone without the rights of an administrator. Sign in, play a film, and install a newer version meanwhile: the film's place is on the server, and the sign-in is still there. Press Uninstall while the app runs, and answer No: it goes on as if nothing had been. Remove the app and keep the settings, install it again, and then remove it with them: `%LOCALAPPDATA%` and `%LOCALAPPDATA%\Programs` have nothing of it. Press Alt+F4, Alt+Enter, Alt alone, and the Windows key with each arrow. Press Play/Pause on the keyboard ten times during a film, first with the app in front and then with another window there: each press pauses it or has it go on. Press Previous in the middle of it: it goes to its start. Move the window between a screen at 100 % and one at 150 %. Sign out of Windows while a film plays, and look at its place on another device. Leave the first page open for a minute, and look at the processor time in the Task Manager: it stands still. Play a film, open a menu over it, and take a picture of the window with Alt and the Print Screen key. Choose another output for the sound in the middle. Press Alt+F4 in the middle of a film, twenty times: Windows never reports a crash. As an administrator, start the graphics driver anew (`pnputil /restart-device` with the ID of the graphics chip) in the middle of a film, on a page, in full screen, and with another window in front: a moment later everything is as it was, and the film waits.

### DSK-14: the mouse in the guide

- Pointing at a programme or a channel moves the highlight there, and says above the guide what it is. Nothing else moves. A click does what OK does, and the other button what holding OK does.
- The wheel goes through the channels, one for each notch. With Shift, or turned sideways, it goes through time in half hours. It does so from everywhere on the page, and what comes under the mouse is highlighted.
- Dragging moves the guide both ways, together with the mouse. Let go on the way, it goes on a little. It comes to rest at a whole channel and a half hour.
- With a pointer near, "Trackpad in the guide" in the guide settings starts at "All directions". A slant of two fingers moves both ways at once. A nearly straight scroll stays straight.
- Choose "One direction" and two fingers move through channels or through time as in DSK-4. On a turn they leave the other way at a whole channel or half hour. The choice takes effect at once and stays on this device.
- In either case a throw goes on as in a list, slows down and rests at a whole channel and half hour. Resting two fingers on the trackpad stops it. What the mouse or a key picked while it kept going stays picked when it stops.
- An arrow at each end of the times goes on by what is on the screen, less half an hour. They stay where they are, and are faint where the guide ends. A click on a time puts that at the beginning.
- The arrows of the keyboard go on from the highlight that is on the screen then.
- On a TV a click on a programme, a channel or a time does the same, and the rest is left to the remote.

**Check:** go over the guide with the mouse, and read what it says. Click on something that is on, on something later, and on a channel. Click with the other button. Turn the wheel, also with Shift and from above the guide, and press Down after it. Go on in time until only the end of something that is on now is in view, and press Down. Drag the guide to tomorrow and thirty channels down, and throw it. Go to the end of the guide with its arrow, and back to now with the other one. With 300 channels, move the mouse quickly in circles over it: the highlight keeps up.

**Check:** in the same guide, try both choices. Start the wrong way by a hair, scroll slowly, then go slantwise and turn. Go through channels at the start of the guide and try turning back into yesterday. Throw the guide, catch it and throw it again. Point at another channel or press an arrow before it stops. Pinch. Open the app again and check the choice.

### DSK-15: Tab

- Tab goes to the next thing on the page that can be pressed, and Shift+Tab to the one before. After the last comes the first. Held down, it goes on. The highlight is always in sight.
- It stops at every button, and at every line of a menu and of the settings. A row of titles, a grid, a longer list, the guide and the timeline of a video are one stop each, where the arrows go on. In a row that leads to other pages, only the open one is a stop: going through a page never opens another.
- Over a photo, a book and a video, it brings the buttons first and then goes round them.
- In front of a page, such as in a menu or a question, it stays there.
- The arrow at the top left is only for the mouse, because Escape does the same (DSK-6). The slider for the sound is as well, because + and - do the same (DSK-8).
- On a TV with a keyboard, Tab does nothing.

**Check:** go to the tab of a library with an arrow. From there, with only Tab and Enter, get to a film, to its description, its cast and its menu, and to the person in the corner. Do the same backwards with Shift+Tab. Go through the settings, "Who's watching?", an album with its songs, the search, the guide, a photo, a book and a film that plays: each comes round to where it began.

### DSK-16: copying text

- What someone may want elsewhere can be marked with the mouse: a description and the facts below it, the name of a title and the lines under it, a biography, what is in a file, what went wrong, what a question says, and the version of the app. So can the addresses in all of that. A double click marks a word, and a third click the whole paragraph.
- Ctrl+C (Cmd+C on a Mac) copies what is marked, also while a field has the cursor. The menu under the other button of the mouse does too, and can mark all of a text first, also what is out of sight. Lines stay lines.
- The pointer shows where text can be marked. What opens or does something cannot: a click there stays a click. The first lines of a description open all of it, and it is marked there. An address in a list opens in a field, or in a question.
- The highlight stays where it is meanwhile, and the keys stay with the page. A click elsewhere lets go of what is marked, and so does going to another page.

**Check:** open the description of a film with a click, mark two paragraphs from the middle of one to the middle of the next, press Ctrl+C and paste them into another program. Press Down: the page moves. Copy the version from "About" with only the mouse. Copy all of a long licence from there too, and look at its end in the other program. Mark something, click on a button, and see that it did what it does. Ask for the wrong address of a server, and copy what the app says about it while the cursor is still in the field.

### DSK-17: one file for Linux

- Everyfin for Linux is one file, an AppImage, for PCs with a 64-bit processor from Intel or AMD. It opens from any folder. Nothing is installed unless someone asks, and nobody needs the password of an administrator.
- It runs on Ubuntu 22.04, Debian 12, Fedora 36, Arch, and what is newer or made from these. The system has to have GTK 3 and a graphics driver, as nearly every desktop does.
- Where it cannot run it says so in plain words, on the screen and in the terminal, and which package helps: the system is too old, or lacks GTK 3 or a graphics driver. Without FUSE, which opens such files, only the terminal says something. The README says what helps then.
- It starts as quickly as the same app in a folder, and the graphics chip decodes as it does there.
- Programs that put such files into the menu of the desktop find its name, icon and version in it. The window belongs to that entry.
- The next version takes the place of the file, and everybody stays signed in. The README says how to remove the app and where its settings and pictures are.
- About has the licences of everything in the file, also of what opens it.

**Check:** download it on Ubuntu 22.04, Debian 12, the newest Fedora and Arch, make it a program and open it. Play a film, and see in the playback information what decodes. Put it into the menu with Gear Lever, and start it from there twice: the second time the window that is there comes to the front, with the icon of the app. Open it in an Ubuntu 20.04, and where GTK 3 or the graphics driver was removed: a message says what is missing. Take `fusermount3` away and open it from a terminal, then in the other way that the README has for that. Remove it as the README says, and search the home folder for `everyfin` and `/tmp` for `appimage`.

### DSK-18: a small window

- Nothing is cut off, covers something else or is out of reach in a window as small as 640 by 360 points (DSK-1), whatever is open.
- A small window has the same form as a phone or a tablet of that size (PHN-1).
- What is only of use as a whole is drawn smaller where it does not fit: the pages for a PIN and for the code of another device, and those with a few lines to fill in, such as for a new password.
- Words and buttons come before pictures and titles. The picture of the next episode gets smaller. The one of the code for signing in goes where there is a button for the browser, which leads to the same page. The seasons to choose from have no title in a low window.
- Where there is no room for the names of all buttons over a video, those further to the right show only their sign. With more room the names are back.
- The playback information (PLY-15) stands clear of the arrow for going back. In a low window its graphs are beside the facts, so that it ends above the buttons. In the lowest ones there is no room for that, and it waits until the buttons are gone.
- Subtitles are above the button to skip an intro or the credits, where the window is too narrow for both side by side.

**Check:** make the window 850 by 480 points, and then as small as it gets. Go through the pages of the first line, open a film, a channel, "More" and the playback information, and all settings. Sign in with a code, enter a PIN, sign in another device, change a password, choose seasons to request, open the arrows for another device and the songs of an artist, and let an episode go on to the next one. Do that at the largest zoom level, too. Use only the mouse, and then only the keyboard. Make the window large again while a video plays.

### DSK-21: in the menu and in Steam on Linux

- After sign-in, an AppImage outside its place asks once whether to put Everyfin in the menu and, where possible, in Steam. "Not now" lasts for everyone on this computer. Game Mode and development copies never ask.
- Settings has "On this computer". "In the menu" copies the AppImage to `~/Applications/Everyfin.AppImage`. The download stays where it is, even if the copy fails. Nothing already there is replaced. A second press removes the entry and only the icons Everyfin put there that are still unchanged. Both copies of the app stay. A package or Gear Lever keeps its own entry.
- One press on "In Steam" puts the AppImage in the menu first. Steam gets the lasting entry and five pictures. Where Everyfin is there already, only missing pictures can be added. Removal is in Steam itself.
- Installing a new version from the copy in the menu keeps its name, both entries and all the pictures. The original download stays as it was.
- Without Steam the row says so and does nothing. Where Steam is a Flatpak it says why it cannot open Everyfin.

**Check:** on a Steam Deck in Desktop Mode, open a download, sign in and say yes. Check that the download is still there. Start the copy from the menu and then from the library in Game Mode. Look at the two covers, the wide picture, the name and the icon. Install a new version there. Close it and start it from both entries. Both open the new one and the download still opens the old one. Remove one picture and add it again from Settings. There is still just one entry. Change a menu icon, remove the menu entry and check that the changed icon and both copies stay. On another first run say "Not now", reopen the app and do it from Settings. Try with a file in the way and check that both files stay as they were. Try a copy from a package, Gear Lever, a computer without Steam and one with only the Flatpak.

### DSK-22: Everyfin from the Microsoft Store

- The Store installs Everyfin and brings new versions (VER-1). The Store copy has its own settings and device ID. Whoever moves from the installer or zip signs in once. Signing in or out in one copy leaves the other alone. Resetting the Store copy clears its sign-ins.
- Opening Everyfin again, including by an `everyfin://` address, brings the same window to the front. Finding servers, casting and the media buttons work as with the installer.

**Check:** sign in with the copy from the installer, change its icon and close it. Install the Store copy and open it from Start. It has the original icon and asks for a server. Sign in to the same account. The server lists two devices. About has no offer to look for updates. Pin it and open a title by its address twice. There is one window and one icon for the running app on the taskbar. Try Pause and Play in the media panel. Find a server at home and cast a film with the usual firewall on. Sign out and update through the Store. It stays signed out. Sign in again, then reset the Store copy in Windows. Open it again. It asks for a server. Close it and open the earlier copy. Its icon and sign-in are still there.

## On phones and tablets

What is here goes for every phone and tablet, and for a computer where it says a window.

### PHN-1: the room a page has

- A page takes its form from the room it has and never from what it is shown on. Below 600 units across it is narrow, below 1000 it is middle, and from there on it is wide. Below 480 from top to bottom it is low as well. Half of a tablet, a phone, a small window of a computer and a high zoom level (ENV-6) are all the same to it. A TV always has a wide page.
- One unit is one point of the screen, at a zoom level of 100 %.
- With less room, margins and cards are smaller and stand closer together, and large headings give way more than small texts do. The usual text never has less than 16 units, and nothing less than 13. In a library, three posters stand beside each other on a phone held upright, and four on a tablet.
- Where a page is neither wide nor low, the arrow for going back and what is in the corner have a line of their own above it (PHN-8).
- Facts with dots between them that need a second line end the first with a dot. No line begins with one, and a number stays with its unit.
- Beside the places of the first page there is no clock where that is narrow.
- Turning the device, folding it and pulling at a window keep the page, its place, what is highlighted and what was typed.

**Check:** on a phone, upright and on its side, on a tablet, and in a window made as narrow as it gets, go through the home page, a library, a film, a series, the guide, the search and the settings. Nothing is cut off at a side, and what belongs together stands together. Put the app beside another one in every size that the tablet offers. Turn the device in the middle of a long library: the same titles are in sight.

### PHN-37: a phone that folds

- On Android and iPhone Duo the page follows the bend even when the window stays the same size.
- A flat crease takes no room. Nothing to read or to press lies across a bend or a gap between screens. A menu, a question and the keys for a PIN each fit on one side.
- Open flat with room for two pages, or held like a book, the phone shows the settings beside a subject, channels beside what is on, albums beside the songs and a series, season or person beside what belongs to it. The open subject has a tick. The albums keep their order, place and filters on either page. Facing pages of a book or a comic meet at the fold where the reader has chosen two.
- On a table the film, live programme, cover or photo stands above the fold and the buttons below. On the remote the arrows stand below what plays.
- On the small outside screen the first page, a title, what plays and the remote still work at 350 by 350, with texts larger by a third as well.

**Check:** on Android and on iPhone Duo, open and shut the phone, bend it both ways and turn it during a film. The picture never goes black, stops or starts again. Do the same part way through a person's films, a search, a PIN when changing accounts and a book and with a menu open. Open an album from a genre, scroll the albums beside it and go back. Shuffle plays just that genre. Change the order and filters beside an album, undo both in the library and reopen it. Check the place, the words, the digits and the open menu after each change. Try a screen with a gap as well. From `apps/client`, `SHOTS=build/folds flutter test test/folds_test.dart` draws the pages with a line over the fold.

### PHN-39: bars beside the camera

- An iPhone Duo keeps a strip free at the side where the camera is, with the time and the signal in it. What the phone usually has above and below a page stands there: the way back first, then the own profile and Cast, and the places of the app at its foot. The page itself begins right at the top and goes on to the lower edge.
- Closed that is at the right. On its side it is where the camera is then, and open at the right. Open and upright there is none, and the page is as on a tablet. The phone says where it begins and ends. A timer or a call beside the clock makes it shorter, and everything moves down.
- The same goes for the controls of music and photos, for the remote, and for what is below a video. A video in full screen keeps its buttons in the corners.
- Rows run through behind it. Each sign has a ground of its own, as the phone gives one to the time.
- Folding, turning and a language from right to left leave the page and its place as they are. The strip goes with the camera, not with the language.
- Held like a book, a page that takes one side of the fold has all of it on that side, as on any other phone.
- Large texts and high zoom levels grow no further than the strip has room for a button. From there on the texts of the page grow alone (PHN-3). The places leave out their words before they leave the strip.
- With a keyboard, up from the first of the places leads to what stands above them, and sideways back to the page.

**Check:** on an iPhone Duo, closed upright, closed on either side, and open, go through the first page, a library, a film, a series, the settings, music, a photo and the remote. Each time the way back stands where Apple's own apps have theirs, nothing lies over the time, and nothing at the top or at the foot of a page is left empty. Start a timer and look again. Open and shut the phone in the middle of a library. Set the largest texts, and the highest zoom level. Open Libraries on the open phone and turn it upright and back: it is still there. Play a film, below the picture and in full screen.

### PHN-38: the phone as a stand

- Stand the half open phone on a desk with the fold across it. The upper half is for what plays, even from full screen. Only subtitles lie on the picture. A tap there pauses the film and another starts it again. For sound alone the cover or station logo stands there. While the next episode counts down or waits for an answer, its picture stands there dimmed.
- The lower half has large buttons for one finger, the line and the title. Back, small window, full screen, menus and messages all stay down there too. While moving along the line, the time stands alone if the little picture would cross the fold. Even when a channel fails, the arrows and the list still lead to other channels.
- Beside the buttons there is room for the season with the next episode in sight, the story, cast and chapters of a film, channels and the current programme, words or the queue of songs, or the details of a photo. On a narrow phone a named button goes from one to the other. Close the list for the buttons alone. The season marks the episode that plays and leaves out any that cannot play.
- Hold the phone like a book during a video and the same lists, including the queue, stand on the right. A menu on the right leaves the subtitles on the left in place. Close the lists for a picture across both sides. Taps and holds then work across the whole picture. The lock covers both sides and a hold on either unlocks them. The app remembers the choice for each kind of thing, on a stand and in a book alike. After a fold, full screen stays on until the viewer leaves it, even on a nearly square screen.
- On a stand and in a book a screen reader reads the controls first, then the names of the lists and the open list. With a menu open it reads only the menu. With the lock on it offers only Unlock.

**Check:** on a real phone, start a film in full screen with subtitles. Stand it on a desk, even after asking it to lie on its side. Open sound, subtitles, speed and More. Nothing covers or darkens the film. Pause and go on with one finger. Open chapters, shut them, lift the phone and open it flat. Full screen comes back without a black frame, a break in the sound or a jump in time. Stand it up again and check the choice. Try an episode, live TV, music with and without words, radio and a photo. Try a narrow stand with Android's three buttons and the largest text. Drag the line, answer the question about watching on and change away from a channel that fails. Let an episode end and check the dim picture above the question. Turn the fold upright, open Audio and check the subtitles. Close Audio, open the queue and shut it. Tap twice on the right to skip. Choose Episodes again, open flat in landscape and lock the player. Bend it like a book, tap another episode and check that the first still plays. Hold on the right to unlock. Open flat and check full screen again. With VoiceOver or TalkBack on, turn a playing episode from book to stand and back. Listen for Pause before Episodes and the names of the episodes. Repeat with the list closed, from full screen, with Speed open and with the lock on.

### PHN-2: what the system has on the screen

- Nothing to read or to touch lies under the camera, the round corners, or the bars of the system, whichever way the device is turned. The picture behind a page goes up to the edge.
- A list goes on below the lower bar, and its last line ends above it. What is highlighted is never under it. Behind the three buttons that Android can have there it goes out into the dark, so that no word runs through them.
- On its side, rows reach both ends of the screen and begin clear of the camera.
- A zoom level makes no difference to how much is kept free.

**Check:** on a phone with a hole for the camera, turn the home page, a library, a film, an album and the settings to the left and to the right, and scroll each to its end. Do it with the bar for gestures and with the three buttons, and at 150 %.

### PHN-3: large texts

- Where the device is set to larger texts, everything grows as with a zoom level for as long as 320 units are left across, which is another 10 to 25 % on a phone held upright. Beyond that the texts grow alone, up to what the device is set to, and lines, rows and cards get as much higher.
- Only the rows of the guide keep their height, or there would be too few of them. Its texts grow by no more than a tenth.
- A zoom level that someone chose counts instead of what the device is set to.
- Nothing is cut off that can be read at the usual size.

**Check:** set the device to its largest texts and go through the pages of PHN-1. Set it back while the app is open: the page follows, at the same place.

### PHN-4: who is watching, on a device in a pocket

- The app opens with whoever used it last, also when several people are signed in and when that person has a PIN. Being out of sight, or lying there untouched, changes nothing about who is there, however long it is.
- A change to another person takes their PIN, as everywhere (PPL-1). Ending the app and opening it again is no way around that: someone who signed in without a password, or is the only one left after another was removed, still enters it. Until then nothing of theirs is heard either, in a car or by the key of headphones.
- Two settings are for those who want to be asked, and off until someone turns them on:
  - "Always ask for my PIN" belongs to a person who has one. It is asked for whenever the app opens with them, and when the app was out of sight for a minute or longer. Looking at a message costs no PIN.
  - "Always show who's watching" belongs to the device. The page with everyone is the first thing when the app opens, and after ten minutes out of sight. Whoever is chosen there enters their PIN if they have one, whether or not they want it asked for each time. With one person signed in there is no such setting. Only the case in CAR-8 brings up that page then.
- Both are in the profile of the person, in the settings (PHN-35). Turning the first one off takes the PIN, so that nobody does so who only holds the phone for a moment.
- With both it is first who, and then the PIN. Nobody is ever asked for two.
- While that is asked, no page of the person before can be seen, but what they play goes on: music, a TV that this device controls, and the car. It only ends when somebody else is chosen. A video that another device asks for meanwhile waits for the answer, as it does while the app is out of sight.
- A trailer in another app, and pages of the system such as the one for choosing a picture, do not count as time away for the first 15 minutes.

**Check:** sign in two people, one with a PIN, and start the app after each of them was the last one there: it opens with them. Hide it for an hour: nothing is asked. Turn on the first setting, play an album, hide the app for half a minute and for two minutes: the PIN is asked for the second time only, and the music never stops. Set another PIN and do that again: the new one is asked for. Ask from a computer for a film while it is: that begins after the PIN. Turn on both, and hide it for a quarter of an hour: everyone is shown, and one PIN is asked for. Choose the other person instead: the music ends. Remove one of the two: the page with everyone does not come any more.

### PHN-5: at home, outside, and on mobile data

- Whether a network costs something is what the device says about it. Mobile data usually does, and so does a Wi-Fi that somebody marked that way, such as that of another phone. On an iPhone and an iPad, Low Data Mode is such a mark.
- There are three choices of quality for videos: at home, away from home, and on mobile data, which goes for every network that costs something, also at home. A device that can be on mobile data says "Wi-Fi" with the other two. Music has one for everywhere and one for mobile data, and there the lower of the two counts. Each of them can be the best there is, as fast as the connection allows, or up to a number. With those for mobile data stands what an hour takes.
- Until someone chooses, everything is the best at home, a video is as fast as the connection allows elsewhere, and so is all on mobile data. Whatever someone chose stays as it is.
- As fast as the connection allows means:
  - A video begins with what this network has carried within the last hour, or the last five minutes when it was too slow and trying it out costs nothing. If nobody knows, it is tried out away from home on a network that is free, and at home the best is taken. On mobile data nothing is ever tried out: a video begins with 3 Mbit/s there, which is 1.4 GB an hour, and the least with which the server still makes 1080 lines.
  - Trying it out takes about a second, and two and a half at most. Only what comes once the line is up to speed counts, so that a line with a long way to the server is not taken for a slow one. "Settings > Server" measures the same for two seconds and more, says all of it, and videos go by that from then on. They begin with 70 % of it.
  - It gets less before the picture stops, as soon as what waits to be shown would be used up within 25 seconds. If the first seconds show already that the line is too slow, that takes about five seconds.
  - It gets more once there was room for a while, but only as much as the line has shown to carry, and never more than 8 Mbit/s on mobile data, which is 3.6 GB an hour. For music that is 1.5 Mbit/s, so a CD comes as it is.
  - A file that needs no more than that comes as it is in the end, when it has at least a third more than what the server makes of it, and the line plenty of room.
  - What needs little, such as a song, says nothing about how much more the line carries, so the next film begins with 3 Mbit/s all the same.
  - A gap or a tunnel says nothing about the line, so the quality stays.
  - It does not go to and fro: a quality that was too much rests for 5 minutes, then for 10, 20 and 40. The first time that is over as soon as the line carries four times as much, as for someone who comes out of a cellar.
  - Nobody sees it change on Android: what has come in already plays on, and the rest comes with the other quality. Where the player has to be opened again for it, as on a TV, a computer, an iPhone or an iPad, and everywhere for the file as it is, the next seconds of it are on the device beforehand, so the picture is gone for as long as the player takes to close and open: about a second, and up to three when the line falls so far that there is not enough time for that. With a server that takes more than ten seconds to begin it can be five, and about ten when a film begins on a line that is too slow for it, because then nothing waits to be shown meanwhile. It goes on where it was, or repeats a few seconds. That has to be worth it: it gets less only when no more is left than what is watched while the other quality gets ready, and not at all when the line is good again by then or the server does not hand it out. It gets better every five minutes at most, on a line with plenty of room and with a server that is well ahead or done, and not when the line falls again while that gets ready. A better one that came to nothing is tried again after a minute at the earliest. Less that was not needed after all does not count as a quality that was too much.
  - A song gets less only when it would stop otherwise. The next one gets better again, because a gap in a song is heard.
- That does not concern someone who chose to have the original file, someone for whom the server converts nothing, channels, and what is still being recorded. They keep to the rules of PLY-7: less only once the picture has stood still, and the client says so. For films on a Chromecast it only says what they begin with.
- How fast a line is gets tried out only away from home, on a network that is free, and never while something plays.
- When the device goes over to another network, everything follows at once and nobody has to do a thing:
  - The server is looked for at all its known addresses. Whether that is at home is asked again, also when the address stays the same, as it does with one address for everywhere.
  - A video goes on at the same place, in the quality for the new network. It is opened again only when that makes a difference for this file, or when nothing more comes in. The original stays when someone chose it by hand, and for someone for whom the server converts nothing. From one mobile network to the next, and when mobile data comes back after a gap, a film goes on with the quality it had and follows the new line from there. A paused one stays paused.
  - A song plays to its end as it is, and the next one has the quality for the new network. If nothing more comes in, the song is opened again at the same place.
  - What was cut off goes on as soon as there is a network again and the server answers.
- Without any network, what has come in already plays on.

**Check:** with a phone and a server that has one address for everywhere, play a film of more than 8 Mbit/s at home and switch the Wi-Fi off: it goes on at the same place, and the playback information says 3 Mbit/s, and up to 8 after a while. Nothing of that change is seen or heard. Slow the line down to 2 Mbit/s in the middle of the film: it never stops, and says less than that a minute later. Take the line away for 20 seconds: the film plays on, in the same quality. Switch mobile data off and on and make the line fast again: the quality goes up as before. Play a film of 4.5 Mbit/s on a fast line: after five minutes the playback information says that it is the original. Do the first of these with an account for which the server converts nothing: the film plays on as it is. Watch a channel on a line of 0.5 Mbit/s: it gets less, and the client says so. On a TV at home, choose "As fast as the connection allows", play a film of 26 Mbit/s for a minute and slow the line down to 10: the picture is gone once, for no more than three seconds, and the playback information says 8 Mbit/s. Jump back and on after that. Do the same for ten seconds only: nothing changes. Listen to music for two minutes, then start a film: it begins with 3 Mbit/s. Choose "Up to 1.5 Mbps" for mobile data: it stays with that. Go back home: the film is as before. Do the same with a song: nothing is heard of it. Look at the server's log: on mobile data nobody asks for `BitrateTest`. Switch everything off for a minute during a film, and touch nothing. Away from home, measure the speed in "Settings > Server", and do the same with a page for that in a browser: the two agree to within a fifth or so, unless the server has a slower line than the page.

### PHN-6: starting, bars and leaving on Android

- From the touch on the icon until the first page is there, the screen has the colour of the app, from Android 12 on with its icon. It is never white. Launchers that paint all icons in one colour can do so with this one.
- The bars of the system stay where they are, and the page goes on below them. What is in them is light, by day and by night.
- Back on the first page leaves without asking. From Android 13 on, pulling at the edge there shows the home screen behind the app before the finger is lifted, where Android has that. Letting go in time changes nothing.
- Whoever comes back finds the app as they left it, at once, whatever had opened it, and also when Android has taken its page in the meantime. When it has ended the whole app, or nothing comes on the screen, that is as on a TV (ATV-1). After somebody has swiped it away it starts from the beginning.
- Nothing about the device starts it anew: turning, folding, half of the screen, a keyboard, another language, larger texts, day and night.
- A video never makes the screen flicker by changing its rate. Everything else moves as smoothly as the screen can.
- It asks for no permission until somebody wants what needs one: the camera (PHN-33), the microphone (FND-3), and the line that shows how far a download is (OFF-3).

**Check:** start the app from the home screen, with the phone set to light and to dark. Pull at the left edge on the first page, hold, and go back again; then let go further in. Install a new version, press "Open" there, go to a library and back, leave with Back on the first page, and come back: nothing starts anew. Open a film, leave with a swipe up, and come back. In the developer settings switch on "Don't keep activities" and do that again. Turn the phone during a film, and put the app beside another one. Swipe it away and start it.

### PHN-7: what plays, at the lower edge

- While music plays, a strip at the lower edge has its picture, its name, who plays it, and how far it is. It is there where a finger is in use and in every narrow window, on every page but a video, a photo, a book and the page of the music itself. Everywhere else the sign in the corner stays (MUS-1), and so it does when a mouse alone is used on a wide page.
- It has pause and the next song, and from a tablet on the song before as well. For a book those are its chapters and files (PHN-23). A tap beside the buttons opens the page of the music, and so does pulling the strip up.
- While songs are on their way it says so, and when one cannot be played it says why.
- Pages go on under it and end above it, so nothing at the end of a list stays covered. On a phone on its side it is short and stands at the end of the edge.
- A message of the app stands above it on a phone, and above the keyboard while one types. On a tablet messages stay in the corner at the top.
- With a keyboard, down leads there from the end of a page. Up and Back lead back.

**Check:** play an album on a phone, go back, and scroll the home page, a library and the album to their ends: the last line can be read and touched. Stop and go on in the strip, go to the next song until there is none, open the page of the music with a tap and by pulling. Turn the phone. Add a title to a playlist: the message does not cover the strip. Do it on a tablet, and in a window of a computer that is made narrower and wider while it plays.

### PHN-8: a way back on every page

- Every page but the first has an arrow at the top left, exactly one, which stays there while the page scrolls. It is 48 units across for a finger and 40 for a mouse. Where the page has no margin for it, what scrolls goes out under it instead of running into it, and a picture behind the page goes up with it.
- On a phone on its side it stands beside the page, in a column of its own, unless the phone is so small that the page needs that room.
- It is clear of the camera and of the buttons that a window has on an iPad.
- Holding a finger on it leaves everything and goes to the start of the first page. A page on which something was begun is asked first, as with Back.
- A tap beside a menu or a question closes it, on a phone as well.

**Check:** on a phone, open a series from a library, a season, an episode and someone from its cast. Scroll down on each: the arrow stays, and no word runs through it. Hold it: the home page is there, at its top. Begin to move a title of a playlist, and do it again. Turn the phone. On an iPad, make a window small: the arrow is below its buttons.

### PHN-9: menus from below

- On a narrow page every menu and every question comes from below and is as high as what is in it, with the page in sight above it. From nine tenths of the page on, it scrolls. What there is to press at its end, such as the answers to a question, stays in sight below what scrolls. With more room menus are at the side, as on a TV, and questions in the middle. On a phone that lies on its side, both are at the side.
- All answers to a question are in sight. Those that do not fit into one line go below each other, and two to a line where the page is low. Only where texts are so large that the answers would leave no room for the question, all of it scrolls as one.
- A finger pulls it down, from anywhere on it. Where it holds a list, that goes to its top first and the menu follows with the same movement, and back. Let go of after a third, or thrown, it closes, and otherwise it returns. A tap beside it and Back close it as well. A screen reader finds "Close" after everything that is in it, wherever it stands.
- A menu that opens from another takes its place, with an arrow at its top for the way back. Nothing ever lies over a second one. The menu of a title is gone once something in it was chosen.
- It stands above the keyboard, and takes another form when the device is turned, with everything in it as it was.
- What can be done with what a page shows is one white button over the whole line and up to four tiles below it, each with its sign and its word. The last tile is "More" where there is more than that. Texts too large for tiles make full buttons of them, below each other.
- Where a list would get less than 700 units beside what it belongs to, as with a season, a playlist or the programme of a channel, that stands above it: the picture left, the words right, what can be done below. All of it scrolls away with the list. The page begins at its top.
- No word is cut in two. What a menu offers goes on in more lines where it does not fit into one, also at the side of a larger page: under a finger nothing is highlighted, so nothing runs past.

**Check:** on a phone held upright, hold a film: its menu comes from below. Pull it down by its list and up again without letting go, then throw it down. Play a film, open "More" there and "Speed" from that, and go back with the arrow. Turn the phone while a menu is open. Sign out and cancel. Open a season and a playlist with some hundred songs, and scroll to the end. Do it again with the largest texts, and with a keyboard. With VoiceOver, open the menu of a film and leave it by "Close", held upright and on its side. On a TV nothing has changed.

### PHN-10: fingers

- After a touch nothing is highlighted: no frame, no name that is brighter than the others, and no arrows at the ends of rows. A page never waits for a highlight to say something.
- A tap opens a card or a line. What someone goes on with, the next episodes, all episodes of a season or series, and what is on TV now have a play sign on their picture. A tap on such a picture plays at once, and one on the name beside or below it opens the page. A screen reader finds two things there.
- Holding a card, a line or a button does what holding OK does on a TV. It can be felt where the device has something for that, and is never a tap as well. Whoever moves the finger away before that scrolls instead.
- The first tap on a page counts, however soon it comes. Only when it comes within 0.4 seconds, and in the very place of the tap that opened the page, it is the other half of that and does nothing.
- A tap that stops a list opens nothing.
- Whoever pulls a page down that is at its top loads all of it again, such as a series with its episodes. That goes for every list, also one with little in it, apart from the guide. A sign comes down with the finger and is bright once that is far enough. What was there stays until the new version is, and when none comes, a message says why. A menu or a panel does not load anything: pulling is for closing it.
- Everything to press takes fingers on 48 points each way. Where less than that is drawn, the gaps around it belong to it, and what is closer to the finger counts. Nothing looks different or stands elsewhere for that. The letters beside a long list are the only things smaller than this: they are one strip, 48 wide, to slide along (PHN-25).
- A row of buttons that is wider than the page stays where it was pulled when one of them is tapped.
- At its ends a list gives way as others do on the same device. There is no bar at its side for a finger, and on a phone or a tablet no loudness of our own and no screensaver.

**Check:** on a phone and on a tablet, tap through the home page, a library, a series and a season: nothing is ever framed. Tap the picture of an episode, go back, and tap its name. Throw a library, tap to stop it, and tap again. Hold a title until the menu comes, and lift the finger: the menu is still there. Hold another and slide away. Tap a title and, as soon as its page is there, something else on it. Tap twice quickly in one place: one page opens. Pull the home page, a library and a film down, once a little and once far, and again in flight mode. Tap just below the names at the top, and just beside each button of a film. With TalkBack or VoiceOver, go through a row with play signs.

### PHN-11: a keyboard or a mouse on a tablet

- What someone used last counts, and changes with every press. There is nothing to set. Keyboards, mice and fingers can come, go and take turns while a page is open, and it stays as it is.
- After a finger, the first key that would move the highlight or press what has it only shows where it is, and that is always something in sight. The next one moves it. Over a video, where nothing is highlighted, the first key does what it is for. Keys for the volume and those of a shortcut do too.
- A touch takes the highlight away again, and has as much room beside small things as every one after it (PHN-10).
- A mouse and a touchpad do what they do on a computer (DSK-4), with the pointer, the bars and the arrows that belong to that. The first touch takes them away. Only the wheel over a video does nothing: how loud it is belongs to the device.
- Text can be typed on a keyboard and on the screen in turns, in the same field.

**Check:** connect a keyboard and a mouse to a tablet. Open a library with a finger, scroll it a few screens down, and press Down twice: the first time a title in sight is framed, the second time the one below it. Touch the page: the frame is gone. Move the mouse: titles light up under it, and its other button opens the menu. Switch both off in the middle of a page, and go on with fingers. Play a film with a tap, and press the space bar: it pauses. Type half of a name in the search on the keyboard, take a letter back, type the rest on the screen, and press Down: the first title is framed.

### PHN-12: going back with a finger

- Under a finger a page comes from the side, over the one before it, and what plays comes from below. It takes a quarter of a second. Languages that are read from right to left have it the other way round.
- Pulling from the edge of the screen goes back. The page stays under the finger, with the one before it beside it, and goes when it is let go of past a third of the way, or quicker in that direction. Otherwise it comes back. The page of the music is pulled down, from anywhere on it. Where the device has no way back of its own, as on an iPhone, a page can also be pulled from its middle, unless something there moves sideways itself, such as a row. A finger that begins the other way, or up or down, scrolls what is there.
- A finger does one thing at a time. On a line, such as the one of a book, it moves the mark and nothing else, also where the line begins at the edge. While it pulls a page back, what is on that page stays as it was, the guide too.
- Where Android watches the edge itself, it does the same with its own gesture.
- No page ever stays half open: not with a second finger, a call that comes in, a device that is turned, or another page that opens meanwhile.
- What fills the screen (a video, a photo, a book) stays where it is while someone pulls, and so does a page on which something was begun. An arrow at the edge lights up as soon as letting go counts. Then they do what Back does, so a page may ask first. A menu or a question goes before the page behind it.
- On a phone with Android, Back at the top of the home page leaves without asking, and music goes on. From another place it leads home first, and further down the home page to its top. An iPhone has no Back there.
- With "Reduce Motion" of an iPhone, or "Remove animations" of Android, pages fade or are there at once, and the arrow at the edge takes the place of the movement.
- TVs and computers keep the short fade.

**Check:** on a phone with Android that uses gestures, on one with three buttons, and on an iPhone: open a series, a season and an episode, and go back from each with a slow pull, a quick one, and one that turns round. Let go halfway. Begin to move a title of a playlist and pull. Open a menu and pull. Play a film and pull: the picture does not move. On an iPhone or with three buttons, take the mark of a book at its first page and move it to the right: the book stays. Open the guide from its card, pull it a little from the edge and upwards at once, and let go: the page comes back, and the guide shows what it did before. On an iPhone, scroll a long page with a thumb that starts to the left. Play an album and pull its page down. On Android, scroll down the home page and go back twice: the first leads to the top, the second leaves, and the album is still to be heard. Do some of it with movement switched off in the settings of the device.

### PHN-13: home on a phone or a tablet

- Where a finger is at hand, and in every narrow window, home begins with what someone was watching last: its picture, its name, one line of facts, and buttons to resume it, to play it from the start, and for everything else. One press after opening the app it plays. A press on its name opens its page.
- Without anything begun that is the next episode, and without one the newest film. Someone who has none of them has only the rows.
- The row that it comes from begins with the second. Its picture goes up with the page.
- It says the same however far someone scrolls and whatever is highlighted. All of the page is one list, which can be pulled down from anywhere to load it again. While it is still on its way, its place is kept free, so that nothing moves when it comes.
- On a phone on its side there are only the rows. Whoever turns it stays at the row they were on.
- With a remote, or a keyboard and a mouse in a large window, the title that had the highlight last is described above the rows. It stays while the highlight is on buttons, such as the genres in Discover, or in the line at the top, and while the mouse is on nothing. Before any title had it, and once that one has gone from the rows, the first title of the first row stands there, so the room for it is never empty. Discover does the same.

**Check:** on a phone, watch part of a film, close the app and open it: one press on "Resume" goes on with it. Scroll down and up: the head is the same. Turn the phone: the rows alone, and the same one in sight, also after turning it back. Watch all that was begun to its end: the next episode stands there. Do it on a tablet, held both ways, and in a small window of a computer with the keys: the first press on OK plays. On a TV, and in a large window with a mouse, open the app: the first title is described. Highlight another, go up to the line at the top, and take the mouse off everything: it is still that one.

### PHN-14: the places of the app

- A narrow page has the places in a bar at its foot, and one that is low down its side: Home, Libraries, one that everybody chooses for themselves, Search, and the face of who is watching with their name. With Discover it is Home, Discover, Libraries, Search and the face (REQ-12). Everywhere else they are in the line at the top, all of them, as on a TV. Whoever has Libraries open while a turn or a fold brings that line keeps it, and none of them is lit. Until they go elsewhere from there, every place is as they left it once the bar is back.
- The one to choose is any library. It is what is on TV until then, without that the music, and without both the first library. It is changed by holding it, or in the settings of home, and is the same on every device of a person. Once that library is gone it is as if nobody had chosen.
- Libraries has all of them in the order that a person gave them, with their pictures and how much is in each, and below them the favourites. A library opens as a page of its own with an arrow. Libraries is lit for everything that is in there.
- Each place of the bar stays as it was left: how far it was scrolled, which part of it was open, what was searched for. One that nobody sees asks the server for nothing, however long, and loads once what has changed when it is opened again. Only home hears at once of what was watched or added, so that it is right when someone comes back.
- Pressing the place one is in leads to its top, which is now and the first channel in the guide. From there it loads what is new, and Search begins with an empty field.
- With the keys, up from the top of a page leads to the places in every form. In a bar, down from its end does too.
- The strip with what plays stands above the bar, or beside the places at the side.
- On a tablet home goes out under the line at the top while it scrolls, so that the places can be read, and with the keys the row that is lit stands below it.
- A small sign at the face says that nothing is noted (PPL-8), or that this person watches together with others (DEV-3).

**Check:** on a phone, scroll home, go to Libraries, to Live TV and back: home is where it was. Press Home: it goes to its top. Press it again: the sign for loading comes. Do the same with the guide pulled to the evening and some channels down. Search for something, look at home, and come back: it is still there. Hold the third place and choose another library. Open Libraries, one of them, and go back. Turn the phone in each place, scrolled a little and scrolled far, and turn it back: what was in sight still is. Leave live TV open at each of its parts, go home for some minutes and look at what the server is asked for: nothing. Do it with music on. In a window of a computer, make it narrower and wider in one of the places: it stays open.

### PHN-15: another person in two taps

- The face in the bar, in the line at the top and in the corner of a page opens what is about that person: play on another device where there is no button for casting (CST-12), watch together, sign in a TV with the digits it shows, note nothing of what is watched, and the settings. Below it, nearest to the thumb and always in sight, is everyone who is signed in here. Who is there has a ring, and whoever has a PIN a lock. With one person alone there is only the way to add another. Where a page is low, or texts are so large that there would be no room above them, everyone comes first instead, and all of it scrolls as one.
- A tap on somebody changes to them at once, from every page. The face in the bar says so. Whoever has a PIN is asked for it in the same place, and a wrong one or going back leaves everything as it was, also the music. When it is right, what the person before them played ends, and none of their pages is left to go back to.
- Whoever is there already is not asked again. Whoever the server has signed out signs in again first.
- What is said about being asked after a while (PHN-4) goes before all of it: then neither the faces nor the PIN of somebody else are there, only the question.
- With the keys it begins at the next person, so two presses are enough there as well.

**Check:** with three people of whom one has a PIN: from home, from a library and with music on, change to the one without in two taps. Change to the one with, type a wrong PIN, go back with the arrow, by pulling and with a tap beside it: the same person is there, and the music goes on. Then the right one: home of that person, no music, and Back leaves the app. With seven people, all of them can be reached. On a phone on its side, with the largest texts too, everything in the sheet can be scrolled to. With the server switched off, start the app and open the sheet before the message comes: the settings open from it all the same. Put the phone away for a while in the middle of typing, with "Always show who's watching" switched on: the question is there and nothing else. On a TV the menu under the face is as it was.

### PHN-18: a video, upright and lying

- Held upright, a video stands at the top of the page. Below it are its name, its line, the buttons, and then what else there is: the rest of the queue, or what is on the other channels now. A tap on one of those plays it. All of that stays, and turns dim after 5 seconds without a touch. A touch still does what it is for at once.
- Where a picture leaves less than 300 points below it, the same things lie over it, and go after 4 seconds. That is what decides, not the kind of device: a phone that is turned, a half-open one and an app beside another one change from one to the other while the video plays on without a jump. What was open stays open.
- "Full screen" turns a phone, also when its own turning is switched off, and takes the bars of the system away. Whoever then holds the phone that way and turns it upright again is back below, unless turning is off: then the button beside it leads back. Back does so too, before it leaves the video. Leaving the video gives back everything: how the phone turns, its bars and its brightness. A tablet fills its window and is not turned.
- There is never more than one white button: Skip intro, Next episode or Go to live. It stands at the lower right of the picture, also while the controls are away. It never covers another button, on small phones and with large texts too.
- A menu begins below the picture, so that it stays in sight while someone chooses. On a page that is low it comes from the side.
- Subtitles are smaller on a small picture, but not by as much as it is, and they grow with the texts of the device. They are never under the controls or a button. Held upright they stand on the film and never across its lower edge, also where a wide one has its black bars in the file, which nobody tells the client.
- A channel that fails says so on its picture, with one arrow back above that and what else can be done below. With large texts the rest of the page makes room for it.
- TVs, and windows that are used with a mouse, keep the bar they have.

**Check:** play an episode upright, let it be until the lower part turns dim, and press −10: it goes back at once. Turn the phone ten times: the video never stops, and the controls are right each time. Do it with a menu open. Press the button for the whole screen, turn the phone along and back. Press it again and go back twice: first the rest is there, then the page from before. Do it once more with turning switched off on the phone, and go back with the button. Do the same with a phone that opens, half open too, and with the app beside another one. Wait for "Skip intro" with the controls hidden and tap it. Take the largest texts of the device, and subtitles on. Open a channel, tap another one in the list, go back a minute and tap "Go to live". Hold it upright in a film in 2.39:1 with subtitles, once as it was cut and once with black bars in the file: both of two lines are on the film.

### PHN-19: fingers on a video

- A tap shows the controls or hides them. It never pauses.
- Two taps on the left or the right third go back or on by as much as is set for it. Every further tap adds to that, and a sign says how much it is. Two taps in the middle pause. The controls stay as they were before.
- Pulling the line takes everything away but the picture of the place and its time. The farther the finger is from the line, the finer it gets, as with a mouse and with the same signs (DSK-10). Pulling sideways on the picture does the same, only finer: all across it is 90 seconds. Back to where it began, nothing happens, and it can be felt. A pull right after some taps goes on from where they lead. One that is still held when the next video begins is over.
- While the picture fills the screen, a pull up or down makes it brighter on the left and the sound louder on the right. "Playback" in the settings switches that off. Where only the keys may change how loud it is, as on an iPhone, there is just the left one.
- Holding a finger on the picture plays at double speed until it is lifted. With two fingers down it never begins, however long they rest before they pinch. Meanwhile the controls on the picture are away, and so is what is offered there, such as skipping the intro. A small sign at its top says how fast it is, clear of a notch. After that the controls are as they were before, and what is offered has all of its time. When the video pauses, ends or fails under the finger, when the next one does not open, or when the time to watch is over, that is over at once. A key that asks for the controls gets them. Where they are read aloud, they stay.
- Pulling two fingers apart fills the screen, and pushing them together shows all of the picture again.
- The lock takes all of this away, for a phone in small hands. Any touch then says how it ends: "Hold to unlock". Going back says so as well, and so does any key but those for the volume. What needs an answer, such as a video that fails, unlocks it.
- What begins at the edge of the screen is for the system: going back, going home, the notices. One finger does one thing, and a second one ends it without a jump.
- Everything here has a button too, or a key of the device.
- With a keyboard, a held arrow runs along the line as on a TV (PLY-1), and the picture, the time and the arrows stand above the mark. While the phone is upright there is no room for where the next press leads.

**Check:** on a film, tap once and once more. Tap twice on the right, four times on the left, and twice in the middle. Pull the line far and back to where it was. Pull it once more, go up to the top of the screen and then to the side: it goes on by seconds. Come back down, and the mark is under the finger again. Pull across the picture. Lying, make it dark and quiet, leave the film: the phone is as bright as before. Hold for a while, once with the controls and once without, also in the intro of an episode: only the sign is there. Hold once more and put a second finger down: that ends it. Pull two fingers apart. Do that once more, and let both rest for a second first: it fills the screen, and is never faster. Lock it, press Space on a keyboard, and give it to someone else for a minute. Hold the right arrow of the keyboard for two seconds, lying and upright. Pull from each edge, and pull down the notices. Do it with an iPhone too.

### PHN-20: a video in the small window

- Whoever goes to another app or to the home screen while a video plays takes it along in a small window, where the device has one. In it is nothing but the picture and its subtitles. "Playback" in the settings switches that off, and the button for it in the video is there all the same.
- Coming back, the page is as it was. Only menus are closed, for which the window has no room.
- A video that is paused is not taken along. Closing the window pauses. With the screen off, and in the window behind a locked screen, the sound goes on (PHN-40).
- Nobody is asked who they are because of the time a video was in there (PHN-4).
- Where the device does not let the app do it, the button says so. Where there is no such window, there is no button.
- On an iPhone or iPad the window has the picture alone. The app draws the subtitles, so they are not in there, and "Playback" in the settings says so. The page of the video stays where it was, says where its picture is, also that it has no subtitles there, and brings it back with "Watch it here". The window has the buttons of iOS for pausing and jumping, and the next episode comes into the same window.

**Check:** play a film with subtitles, go to the home screen and open another app: it plays on in the corner. Come back by the window. Pause and leave: nothing stays. Close the window: the film is paused where it was, and nothing of it is heard. Switch it off in the settings and use the button. Forbid it in the settings of Android and press the button. On an iPad, press the button and stay in the app: its page says where the picture is, and has its controls. Pause and jump in the window. Let an episode end in there, and close the window: the next one is paused in the app.

### PHN-21: channels and the guide under a finger

- On a page with less room than a TV, live TV opens with the list of channels, and the guide comes second. Someone who chose in the settings where it opens gets that everywhere, except for the guide on a device with very large texts: its own grow by a tenth at most, or hardly anything would fit, so the list of channels opens there. The guide is still one tap away.
- Each channel has two halves there: number, logo and name with how long it goes on, and what is on with a line for how much of it is over and what comes next. A red sign says that it is recorded. A tap watches the channel, and holding it opens its menu. What is over gives way to the next by itself, and the list stays where it is.
- Which channels are listed, such as the favourites, holds for the list and the guide. A phone or a tablet keeps that for the person, because it ends an app out of sight without a word. A TV and a computer list all channels when the app starts.
- None of the parts of live TV asks the server for anything by the clock while a video or another place of the app is in front of it. What came due meanwhile is asked for once when someone is back. This holds on a TV too.
- The guide of a small page has the number of a channel below its logo, and half an hour is as wide as a name needs. It is pulled with a finger. A pull keeps to the way it began: through the channels or through time. It can be thrown, slows down as a list does, and ends at a whole channel and a whole half hour. A tap on it while it moves holds it and opens nothing.
- A programme that is too short for a finger can be pressed from the ones beside it too, as far as those have room to spare. A screen reader finds it there as well. A mouse points at what is under it.
- The button with the day has the hours of the evening too: now, 20:00, 22:00 and midnight, and the days after that. On another day the name of that day stands above the channels.
- A phone that is turned shows the guide from the same channel and the same time on, wherever a finger has been on it.
- A tap on a programme opens a sheet: what it is, when, and since when it is recorded. Its one white button watches it live, or records it when it comes later. From the start, Record, Record the series, Stop and everything else are above that. The sheet stays when its row leaves the list behind it, such as a recording that is over, and still leads to everything. A tap on the logo of a channel watches at once.
- On a phone on its side the parts of live TV and the tools share one line, so that the guide has five channels in sight.
- What is being recorded now stands first among the recordings, with a button for its beginning and one for live. In a small window of a computer the keys go to its name first: OK opens its page, and holding it the menu with everything else, such as stopping it. It can be pulled along the line of the video, and the button "Go to live" leads back (LTV-2). When the server does not say what is being recorded, the page asks again by itself, and so does pulling it down.
- A series that is recorded has its settings above what is planned, in one list.
- The keys and a mouse do in all of this what they do on a TV and at a desk.
- A screen reader finds each channel and each programme of the guide by itself: its name, its channel, when it is, and whether it is recorded. A double tap does what a finger does there, and one that stays opens the menu. Its way to scroll goes on by what was in sight, through channels and through time. A TV says what its highlight is on, as before.

**Check:** on a phone, open live TV and tap a channel. Go back, choose the favourites, end the app from the list of open apps, and find them there again. Choose all channels, pull the guide askew to the side and up, throw it both ways and tap to stop it. Tap a programme of one minute between two longer ones, one of five minutes, one that is on and one of tomorrow: each opens its own sheet, and only the button watches it. Leave a sheet open until its programme is over. Open one from the recordings, stop that recording in the web app, and go on to its details. Turn the phone in the middle of tomorrow, once after a pull at the right edge of a phone on its side: the guide still begins at the same time and channel. Record something that is on, open the recordings, watch it from the start, pull the line to the middle and press "Go to live". Do it on a tablet held both ways, with the largest texts of the phone, and across midnight. Switch TalkBack or VoiceOver on, go from programme to programme in the guide, scroll it, and record one of tomorrow.

### PHN-22: a channel by its number, with a finger

- The key with the digits is beside the channels, above the guide and in the video. It opens a sheet with large digits, and above them what has the number so far, with what is on there.
- It goes by the rules of LTV-1: to the channel after two seconds, at once when no longer number can match or on "Watch". Where nobody has the number 10, that is the way to 10.1 and 10.2: both are there to tap, and the first one is watched by itself.
- While a screen reader is on, the sheet never goes by itself after a pause, because finding the next digit takes longer. It waits for that, for "Watch" or for a tap on a channel.
- A point can be typed, and the last digit taken back. A number that nobody has says so, and the sheet stays for another one. Pulling it down forgets the number.
- With fingers there is no highlight to move, so a number leads to the channel itself from everywhere. A keyboard types into the open sheet as well, and without the sheet as on a TV.
- In the video the sheet stays below the picture.
- A small window of a computer has the same keys for the mouse.

**Check:** with channels 1, 10.1, 10.2 and 11, tap 1 and wait; 1 and 1; 1, 0 and wait; 1, 0 and a tap on the second; 1, 0, point, and see both stay; 2. Type 99, and then a right one. Do it from the list, from the guide and over a channel, on a phone held both ways and on a tablet. Connect a keyboard and type a number without opening the sheet. With TalkBack or VoiceOver on, type 1, wait for ten seconds, and type another 1.

### PHN-23: the page of what plays, under a thumb

- Held upright, everything is in sight at once, on every phone and with the largest texts, because the cover takes what the rest leaves. Below it are the name, who plays it and the heart, then the line with its times, five buttons with pause in white, and as quick things the lyrics, the queue, the sleep timer and "More". Where the largest texts leave no room for their words, they are signs. The way to other devices is at the top right.
- On a phone on its side the cover has one half and all the rest the other. A tablet on its side has the page of a TV, with pause in white under a finger.
- It comes up from below, and pulling it down leaves it. The arrow at the top left points down for that.
- Lyrics take the place of the cover, which stands small above them. A tap on a line goes there in the song, and they wait while someone reads on (MUS-3). When a song has none, its button says "No lyrics" and stays where it is, so that no other button moves with the next song.
- An audiobook has buttons that go back and on by the seconds chosen in the settings, and, where it has chapters or several files, those to the one before and after. The name of the chapter stands above the cover. Chapters and speed are quick things. None of the large buttons goes to the start of the whole book by mistake, also on a tablet on its side and in the strip: there the one before and the one after are chapters and files too, and a book of one part has neither. With a remote or a mouse on a wide page they stay as they are for songs.
- The strip at the lower edge (PHN-7) says for a book which chapter it is and how much is left of it. It goes with the end of the queue, when the music goes on with another device, and when someone else takes over.
- When a song cannot be played, the reason stands where its album was.
- A screen reader hears where a video, a song or a book is, and goes along its line in steps. That is so over a video, on this page and on the one of another device (PHN-28).

**Check:** play an album on a phone with little room, such as 360 by 640, and use every button. Do it with the largest texts, with a song with lyrics and one without, and with the phone on its side. Go to a line of the lyrics, scroll ahead, and wait. Pull the page down, open it from the strip. Listen to a book with chapters: go back 30 seconds and one chapter, and look at the strip. On a tablet, go back one chapter in the strip and on the page of the book, held both ways. Send the music to another device and take it back.

### PHN-24: the queue under a finger

- It is a sheet that is no higher than its songs need, opens at the one that plays, and says how many there are and how long all of it takes. Beside the cover of a tablet on its side it stands as on a TV. The videos that are lined up are the sheet of PHN-18.
- A song that is pulled by its grip goes to another place, and the others make room. What plays next changes only once it is let go. When another song begins meanwhile, the one under the finger stays there.
- A song pulled to a side leaves the queue. For seven seconds a word brings it back to where it was, also in the order it has without Shuffle. Once it was shuffled anew meanwhile, it comes anywhere after the song that plays. The song that plays cannot be pulled out.
- A tap plays a song, and its three dots or holding open its menu.
- At the foot are Shuffle, Repeat, saving it as a playlist, and clearing it. The song that plays goes on through all of them. With keys they come below the last song.
- It goes away with the last song. Whatever was opened from it since, such as the page of an artist or the line for the name of a playlist, stays.
- In a group (watching together) the group decides. A song that was pulled out comes back until the group has let it go, and no word promises to undo that.
- With hundreds of songs it opens and scrolls as quickly as with ten.

**Check:** with an album playing, open the queue, pull the last song to the top and one from the middle out, and bring that back. Let a song end while another one is held by its grip. Shuffle, turn that off, repeat, save it as a playlist, and clear it. Do it with 300 songs, and in a group with somebody else.

### PHN-27: signing in on a phone or a tablet

- Nobody sees any of this at every start: the app opens with whoever used it last (PHN-4). It is there when nobody is signed in, when the server has signed somebody out, and for those who want to be asked who is watching.
- People come first, as large faces with their names, and nothing else but one button to add someone. That goes for those who are signed in here, and at the very first start for those the server shows to anyone. All of them fit across the screen, and the page scrolls. A server that needs more than three seconds to say who is there has the lines for a name and a password meanwhile, and the faces come above them when it has said so.
- A tap on a face goes in: at once, after the PIN, or after the password on a page with that face, one line and one button. At once is for somebody of whom the server says that they have no password. A server like 12.4 no longer says that of anyone, so there everybody gets the page, and its line says that it may stay empty. Somebody who has a password by now although the list says otherwise gets it too, with the refusal.
- The lines for a name and a password open with "Add someone", or where the server shows nobody. People it shows who are not signed in here yet are above them as small faces, and a tap on one fills in the name.
- Nothing asks for a second device by itself. The number of Quick Connect is behind "Use a device that is signed in", with its QR code for another phone. Before that no number is asked for. A button beside the number opens the page for it in the browser of the phone, for those who sign in there in another way than with a password.
- "Add someone" leads to the server that everyone here is on. The line with its address has the way to another one. With several servers it is the list of them.
- The address of a server is typed with the keys for addresses. The button goes over the whole line and shows that it is busy. What is wrong stands below the line, and what was typed stays there. Going back calls the try off, and nothing opens by itself afterwards.
- A refusal stands at the lines in light red and names the server and the person. When no password was typed, it says that. After a wrong password the line stays as it was, marked, so that what is typed next takes its place, and the eye shows it. Enter goes on to the next line, and signs in from the last one.
- While someone types, the line in use and the button are above the keyboard, also when the faces above them arrive later. On a phone on its side the two lines are beside each other for that. Turning the phone leaves what was typed.
- A password manager can fill in both lines. It is only asked to keep what has let someone in, and nothing when someone goes back during the try. On the page of one person it learns their name too, so it keeps the password under that.
- Someone the server has signed out finds their face and the line for the password. A server that does not answer says so over the page, which stays open below, with the way to try again and to another address. It says so only while someone looks at that page or at the number of Quick Connect, never over another page.
- A server with one address at home and one for outside is looked for behind the page. What was typed stays when it answers at the other one, and a password and the number go there. When another server has taken its place, that one never gets what was typed.
- Holding a face, or the other button of a mouse, opens what can be done with that person. In "Manage people" a tap does the same, and whoever is there stays signed in meanwhile.
- A small window of a computer has the same pages. With more room they are those of PPL-1 and PPL-6.

**Check:** remove the app from a phone, install it and start it. Choose the server, a person with a password and one without, with a wrong password first. Do it again with the address typed by hand, once wrong. With one person there, add another: once with a face above the lines, once with a name, and once with the number on a device that is signed in. Use the keyboard of the phone and look at the button while it is open, held both ways, and turn the phone in the middle of a password. Let a password manager fill in the lines, and look at what it wants to keep after a wrong password. End someone's sign-in in the dashboard and open the app. Switch the server off, choose somebody who is signed out, and switch it on again. With an address at home and one for outside, leave the home, press "Add someone" and type at once: the lines keep it, and it works. Do the same with the number. Connect to an address where nothing answers, go back before it says so, and wait. Do it all with the largest texts, on a tablet, and in the smallest window of a computer with the keys alone. On a TV and in a large window everything is as before.

### PHN-30: music out of sight, on Android

- Music and audiobooks play on when someone goes to another app, switches the screen off, or swipes the app away. Swiping it away while they are paused ends everything, also with a car connected, where one touch then goes on. A video goes on as its sound (PHN-40).
- Among the notices and on the lock screen Android shows the song with its picture, its line, the songs before and after, pause, the heart and Shuffle. Where there is room, Repeat is there as well. Half a second after another song begins it says so. A tap on it opens the app, on the page that was left. For that nobody is asked for a permission, because Android shows what plays without one.
- An audiobook has other buttons there: 30 seconds back and on in the place of the ones before and after, and the speed, which goes to the next one with each press.
- The phone is kept awake, and its Wi-Fi with it, only while music plays, or waits for a server that is away for a moment or for the end of a call, and from a press on play until it is known what comes of it.
- After ten minutes of pause out of sight all of it is let go of: the notice, the line to the server, and the place among the devices one can play on. The next look at the app shows the music where it was. A call is no pause, however long it takes.
- What was heard last can be started again from the player of the system, and with the play key of headphones: after that, after the phone was restarted, and when Android has ended the app. It goes on at its place without the app being opened. The system has its name and picture from this device, so that they are there without a server. A film never begins that way, also one that was heard with the screen off, and while one waits for somebody who looks, the key begins nothing. Once that film is over or closed, the key begins the music again.
- Pulling out the headphones pauses, and so does a call, after which it goes on by itself (PLY-14). While somebody else only says something, such as where to turn, it is quieter.
- Only what Android trusts can see what plays and steer it: the system itself, a car, a watch, and the apps that somebody lets read their notices. Any other app is turned away and learns nothing.
- Choosing another person ends the music of the one before. After signing out nothing is left to go on with.
- A TV has none of this: no notice, and nothing that runs out of sight.

**Check:** play a playlist, switch the screen off, and leave the phone alone for an hour: it plays from song to song, and the server has all of them as played. Look at the lock screen each time a song changes. Press the heart and Shuffle there, and see both in the app. Play a book, go back and on from there, and change its speed. Swipe the app away while it plays, and go on from the notice; pause, and swipe it away again: the notice goes. Do that with a car or a watch connected, and press play there: the song is on the lock screen again, and plays to its end with the screen off. Restart the phone and press play in the player of the system, then do it with the button of headphones only, once with the screen off for a while before, and once after a film was watched to its end and the app left. Pause and wait for a quarter of an hour: the dashboard of the server does not show the device any more. Pull out the headphones, take a call, and have a map say where to turn. Take a call of more than ten minutes with the app out of sight: the music goes on after it. Sign out: nothing is left. `adb shell dumpsys power` lists the app only while something plays, and on a TV `adb shell dumpsys activity services` never does.

### PHN-40: a video with the screen off

- When the screen goes off during a video, or another app covers it without a small window (PHN-20), its sound goes on. So does that of channels and recordings, and the next episode follows. "Keep playing with the screen off" under "Playback" in the settings is on from the start, for everyone on this device. Without it the video stops there and waits.
- The lock screen and the notices have it as they have music: its picture, its line and pause, with the buttons of an audiobook: on Android 30 seconds back and on, and the speed. It keeps the phone and its Wi-Fi awake only while it plays, and after ten minutes of pause it is let go of. Swiping the app away leaves it on, as it does with music, and ends it while it is paused (PHN-30).
- Whoever looks again finds the page of the video as they left it, with its picture where the sound is by now. No other page is seen on the way. Where a PIN is due, that comes first (PHN-4).
- A video that is paused stays where it is, and has nothing on the lock screen.
- Nobody sees a picture, so after ten seconds none is decoded. On mobile data the server then sends only the sound, where it can, which is missing for about a second on the way. On Wi-Fi all of it still comes in, and there is no gap. The next episode comes as sound from the start. The server hears the place all the same, and a child's time runs on (PPL-9).
- Whoever has fallen asleep does not get through the whole series: once nobody has pressed anything for as long as "Still watching" says, the episode is the last one (PLY-3).
- What was heard that way never takes the place of the music that headphones go on with. In a car, what is said about cars holds, also in one with Android built in.
- What another device or a group asks for meanwhile waits for somebody who looks, unless a video is heard already. Closing the small window of a video that is watched with others stops it only here.
- Where the line is too slow for the picture, only the sound is sent, also on Wi-Fi.
- A TV and a browser on a phone stop as before.

**Check:** play an episode on a phone and switch the screen off: it is heard without a gap. Pause and play on the lock screen and with headphones. Leave it for more than a minute on mobile data, and look at the server: it sends sound only. Unlock: the page is there at once, and the picture within a second or two, at the place that was heard. Let an episode end with the screen off: the next one is heard, and is there with its picture. Do it with a channel. Swipe the app away while an episode is heard, open it again at once, and see the picture. Go to the home screen with the small window switched off in the settings, then with it on, and close it. Switch "Keep playing with the screen off" off, and do the first step again. `adb shell dumpsys media.metrics` names no decoder for pictures while the screen is off.

### PHN-16: pages about one thing

- On a page with less room than a TV, what is above the rows is as high as what it says. The name goes on in more lines, and the facts take as many as they need. The name stands in its place from the first moment, whatever the server adds later.
- Of a story there are three lines, and two of a series or on a low page. A tap on it opens all of it.
- There, and on a TV, its paragraphs follow each other without a break. So more of it is in sight, such as whose film it is and under which licence, and dots at the end always say that there is more.
- With the largest texts of the device the button to play is still in sight when the page opens. The tagline, the ratings and who made it make way for that, and all but one line of the story. They come with the rest of the story.
- On a narrow page the white button takes the whole line under the story. It says what it plays and how much of that is left, such as "Resume S2 E3, 24 min left". Below it are up to four quick things with their names, the last of them "More" where there are others. Version, audio and subtitles have a line each, with what is in force, and a tap on one opens the choice.
- On such a page the seasons of a series are names in a line that scrolls, and the episodes of the open one stand below each other as part of the page. Each has its picture, its name, how long it is or how much of it is left, and the start of its story. A tick says that it was watched, and a bar how far. One that is not out yet says when it comes. The page opens with the season that goes on.
- Of a long season the page has the episode before the one that goes on and those after it, 24 at first. In place of the others stands "12 earlier episodes" or "38 more episodes", and a tap on that puts them there. What someone saw before is there at once when they come back to a season.
- The first tap on a season shows it, and a tap on the open one leads to its own page.
- When the episodes do not come, that is said in their place, with a button to try again. The rest of the page stays.
- Cast, similar titles and the rest come after the episodes. Nothing of it hides behind a tab.
- With 600 units or more, a series has its episodes beside each other, as on a TV. Turned to its side, a phone shows the seasons and the row with the episode that was in sight. Turned back, the page is where it was, or at the episode that someone went to meanwhile. A playlist and a season go on from the lines that were in sight as well when their picture moves from above the list to its side or back. A page that is low has its buttons in one line. Where icons are the same, as with genres, their names stay and the line scrolls.
- An album has its cover beside its name, its buttons below that, and then its songs with their numbers, and all of it scrolls as one. A tap on a song plays from there on (MUS-2), its three dots and holding open its menu, and a tap on the artist leads there. On a tablet on its side the cover and the buttons stay where they are, and the songs with everything after them go up beside those.
- An artist has their photo beside the name, below that the story and the buttons, and then the first five songs as lines, with a way to all of them.
- The titles of a collection are part of the page and scroll with it. Someone from the cast has their photo beside their name, and what there is to read below that.
- A screen reader says first what the page is about, with its facts, and then the story, which it can open. That and the title of each row are headings, so it can go from one to the next. Of a card it says the name once, and whether it was watched, and of a programme or a channel whether it is or will be recorded.
- In a playlist that someone may change, each line has a grip at its end. Pulled by it, the line lies under the finger, the others make room, and near the top or the foot the list goes on by itself. The line stays where it is let go, and goes back when the system takes the finger away. A grip that is only touched moves nothing, also near the top or the foot. Nothing else on the line moves it, and the grip does nothing else, also while the server is still busy with another line.
- Each line of a playlist has a button with three dots for its menu, which is what holding it opens: playing from there and the page of the title, and for someone who may change the list moving it and taking it out.

**Check:** on a phone held upright, open a film that was begun: its white button says how much is left, and plays from there. Open its story, its audio, and "More". Open a series whose next episode is far into a long season: the line right below the seasons offers the earlier ones, and the next one is there without scrolling far. Tap the picture of an episode, come back, and tap its name. Bring the earlier ones and the later ones. Go to another season and back. Scroll to the end. Do it in flight mode with a season that was not open before, and try again without. Pull a song of a playlist from the first page to one far below, and one back to its place, then take one out with its three dots. Do all of it on a phone on its side, on a tablet, and with the largest texts. With a screen reader, go through a series by its headings, and hear which of its episodes were watched. On a TV nothing has changed. Give a film a story of one sentence, and below an empty line one that says whose it is and under which licence: on a TV and in a window both are there whole, and on a phone dots say that there is more.

### PHN-17: the sheet of a title

- Holding a title on a narrow page opens a sheet about it, wherever it is: its picture and its name, its year and its length, and how much of it is left. Below that are up to four quick things, such as marking it as watched, and then all else that can be done with it, in lines. "Play" or "Resume" stays in sight at its foot.
- It is there at once, with what the card says. What only the server knows joins it below.
- "Details" opens the page of the title. Everything the sheet can do can also be done there.
- What is on marks itself, such as the heart of a favourite. After something is done the sheet goes away.
- "Home" is the last line, and leads to the first page from however deep. It is under "More" on the page of a title as well.
- "On the internet" has the sites that the server knows the title from, such as IMDb, and opens its page there in the browser. Whoever looks after the server finds "Edit in the browser" as well, which leads to the page of the server for the texts and pictures of that title. Computers have both in their menus, TVs have neither.
- With more room it is the menu at the side, as on a TV.

**Check:** on a phone, hold a film on the first page, in a library, in a search and in a row on the page of another film. Mark it as watched and hold it again: the tick is on. Hold an episode that was begun: it says how much is left, and "Resume" plays from there. Open a film on IMDb and come back. Open a series, a season and an episode, then "More" and "Home". Do it with the largest texts, and on a small phone: "Play" is in sight throughout.

### PHN-25: a library in the hand

- Above a library stand its name and how many titles there are. The name leads straight to the other libraries, on a sheet with all of them. With one library only it is just a name.
- What is done with the list stands in one line that goes up with it: the order, the filters, shuffling, and all else behind the last button. On a tablet it stays above the list, as on a TV. A library of music has the same line, with playing and shuffling what the list has.
- Three posters stand beside each other on a phone held upright, two with large texts, four on a tablet and six on one on its side.
- A finger slides along the letters at the side. The one it is on shows large beside it, and the list goes there as soon as the finger rests a moment, without loading what is in between. The letter of what is in sight is lit. One that nobody has leads to the next title. Where the letters have no room for all, every second one is a dot and can still be chosen.
- In an order other than that of names, a letter shows only its titles, once the finger is lifted.
- The filters are a sheet, with a button at its foot that says how many titles there will be with what is chosen so far. It leads there from any depth. Going back does the same as ever.
- Whoever turns the device in the middle of a list keeps the titles they were at in sight. Whoever comes back from a title finds the list where it was.
- When titles further down cannot be loaded, the foot of the list says why for as long as they are missing. The list goes on under a finger, or as it was thrown, when they fail and when they come.

**Check:** on a phone, open a library of thousands of titles, slide down the letters slowly and quickly, and lift the finger at N. Throw the list, stop it, turn the phone and turn it back. Open a title and go back. Tap the name and choose another library, there again, and go back. Open the filters, tick two genres and "Unwatched", and watch the number: it follows each tick, and an earlier one never comes back. Press it. Take the server away and throw the list on: it does not stop, its foot says that the server cannot be reached, and the titles come once it is back. Do it all on a small phone, on its side, and with the largest texts. The server is asked for the lists that were stayed at, and for none that were passed.

### PHN-26: the search in the hand

- The field stands at the top of the page, with the keyboard of the device from the first moment. The key at its corner is the one for searching.
- What is found appears while someone types, in rows by kind, what is on TV among them. The name of a row leads to everything of its kind where there is more, here and on every other page of rows.
- The keyboard goes as soon as somebody scrolls, and a tap into the field brings it back. A button in the field empties it, and so does a second press on Search.
- Where nothing is typed yet, there are the searches that led somewhere before, and something to pick.
- It looks everywhere. For whoever comes from a library it can also look in that one alone, and somebody who opens the search from the page of a library begins there. What was typed stays with either. A library that is being looked in is still offered beside one that was opened since.
- Whoever goes elsewhere and comes back finds what they typed and what was found, without the keyboard over it. With nothing typed the keyboard is there again.

**Check:** on a phone, open the search and type one letter without touching the field first. Type on quickly over a slow line: what is on the page always belongs to what is in the field. Scroll, tap the field, type something that nobody has, and empty it with its button. Open a film from there and go back. Go to Libraries, open one, go back and to the search: it offers that library. Choose it, and Everywhere again. Turn the phone while words are typed. Do it on a small phone and with the largest texts.

### PHN-28: the phone as remote control

- What the same person has on elsewhere, such as their TV, stands at the lower edge of every page a few seconds after it began: the name of the device, the title, how much is left, and a button for pause. It goes when it stops there. Nobody has to choose anything for that, and what is played on the phone still plays on the phone.
- What plays on the phone itself comes first there. Of two TVs it is the one that is there already, and then the one that moves. A device that was chosen (DEV-2) is always there, also with nothing on.
- A touch opens its remote: the line, seconds back and on, pause, the tracks, the loudness, and the arrows with OK, Back and Home. An arrow that is held goes on. Below them are Type, Number, Guide and More. All of it is in sight on every phone, upright and on its side, with larger texts too. Where there is little room, the loudness has two buttons at the arrows instead of its line. Only the largest texts make the page scroll.
- A device that knows fewer buttons has fewer there. Without arrows, the picture of what it plays has their place.
- **Type** opens the keyboard of the phone. Each letter is in the open field of the TV at once.
- **Number** asks for the number of a channel as on every page of live TV (PHN-22), and the TV goes there. **Guide** opens the guide on the TV.
- **Continue on this phone** goes on with it here, from the same second and with the same tracks, and ends it there. The queue comes along where it is known: Jellyfin 10.11 says what a device has in its queue, 12.4 does not, and then only what this phone sent there is known. Else a series goes on with its next episodes, a song with the rest of its album, and anything else ends. A channel goes on as it is now. The other way round, the button for casting (CST-12) over a video sends it to the TV.
- The keys at the side of the phone make the TV louder and quieter while this page is in front, and the phone on every other page. While something plays on a device that was chosen, they are for that device everywhere (PHN-36). Where a phone keeps its keys to itself, as an iPhone does, they are always for the phone.
- When nothing plays there any more, the page stays for whoever is using the arrows. When the device goes away, the page closes and says so.
- While nobody sees the app, it asks and hears nothing about other devices, also with the remote open. Only a device that was chosen goes on being heard while a phone shows what it plays (PHN-36). Whoever comes back finds the remote up to date after a moment.

**Check:** play a film on a TV and open the app of the same person on a phone: the TV is at the lower edge within a few seconds. Pause it from there. Open the remote and use every button, also a held arrow through a long list, and type into the search of the TV. Go to a channel by its number and open the guide. Turn the phone on its side with its texts at 130 %, and everything is still in sight. Press the keys for the loudness on that page and on another one. Continue on the phone, and send it back to the TV from the video. Stop the film with the remote of the TV: it goes from the phone. Do it with two TVs, with a channel, with a song of an album that was started on the TV (the next song follows on the phone), and pull the plug of the TV while the page is open.

### PHN-36: another device from the lock screen, on Android

- What plays on a device that was chosen (DEV-2), a Chromecast or a TV with this app, is on the lock screen and among the notices like music (PHN-30): its title and picture, the name of the device, its line, pause, and the titles before and after. It stays there while the phone is in a pocket, also when the app was swiped away, and says what is on when an episode follows by itself.
- An X there lets go of the device (CST-11). TalkBack reads what that does: "Stop casting" ends what this person has cast, and "Disconnect" leaves the rest as it is.
- The keys at the side of the phone make that device louder and quieter, whatever is on the screen, and with the screen off. Android shows a slider of its own for it.
- A phone that is put away while a Chromecast is still on its way shows at once what is to play there. It goes there all the same, and pause calls it off. When the device does not answer, the notice goes.
- An episode may take its time to begin, because the server converts it first. The one before it is shown until then, for three quarters of a minute at most.
- The phone keeps its line to the device for that. It lets go of it once nothing plays there any more, or after ten minutes of pause. What plays there goes on without it, and whoever opens the app finds it again.
- What somebody has on elsewhere without having chosen that device here is on no lock screen, and takes no keys.
- An iPhone or iPad shows nothing of it outside of the app, and neither does a computer.

**Check:** choose a Chromecast over a film, and switch the screen of the phone off at once: the film begins on the TV, and the lock screen has it. Send an episode to a TV and switch the screen of the phone off. Make it louder and quieter with the keys. Wait until the next episode begins: the lock screen has its name. Pause it there, and go on. Swipe the app away: the notice stays, and pause works. Do it with episodes that the server has to convert as well. Stop a film with the remote of the TV: the notice goes within a few seconds. Stop an episode the same way: it goes within a minute. Leave a film paused for a quarter of an hour: the notice is gone, and the app has it at its place when it is opened. Send music to a speaker and leave the phone alone for an hour.

### PHN-29: photos and books under a finger

- Photos stand three beside each other on a phone, from one edge to the other, under the day they were taken on. With more room there are more of them. They begin with the newest, and with days for as long as the list goes by time. Everything above them goes up with them.
- A photo fills the screen with nothing over it, also nothing of the phone. A touch brings its name, its buttons and the way back, and the next one takes them away.
- A pull takes the photo along, with the next one at its side. A short one lets it come back, a quick one is enough. At the first and the last it gives way only a little.
- Two fingers make a photo larger around the place they touch, as smoothly as they move, and one then moves it about. At its edge the next pull turns to the next photo. Two taps come close to that place, and two more show all of it. It is sharp there after a moment.
- Pulled down, the photo goes, and the list is where it was. When someone has gone far through the photos, it is at the one seen last. The list also stays where it is when something in the library changes, such as a photo that was just marked.
- A video among them has a mark in its middle, which plays it. In a slideshow it plays by itself, once, also when the phone is turned meanwhile.
- Turned with the phone, a photo stays the one it is, as large as it was, and is asked for in the size of that screen.
- A book turns with a pull, and with a touch at a side of the page. A touch in the middle brings the line through the book, Contents, Text size and Colours. In a book or a comic that is read from right to left, all of it goes the other way round.
- The text is as large as the phone wants its texts, until someone chooses another size. No line lies under the camera or under what the phone has at its lower edge, and none moves when the buttons come.
- A comic grows between two fingers like a photo, and with its button Zoom for whoever has only one to spare. On a tablet on its side it is an open book with two pages, until someone wants one. A strip is as wide as the phone and goes along with the finger, and on to the next page past its end. Pulled down to the end of the last one, the comic is read.

**Check:** open an album with thousands on a phone, throw it far, open a photo, pull through ten of them, mark one as a favourite, and pull it down: the list is at that photo. Pinch one, move to its edge, and go on. Turn the phone there. Play a video between two photos and come back. Start a slideshow with a video in it and turn the phone while that plays. Read a chapter with pulls and with touches, change the size of the text in the settings of the phone, and turn the phone. Read a comic from right to left, one on a tablet on its side, and a strip.

### PHN-31: choosing several titles

- In a library, a list and a library of music, the menu of a title has "Select several". From then on a tap chooses a title or takes it out again, and opens nothing. On a small page the last button of the tools has it too. On a computer, a click with Ctrl held down chooses at any time.
- What is chosen has a tick and a frame, in the list wherever it is scrolled to. The foot says how many there are, with "Select all", which goes for titles that nobody has scrolled to as well. All are 500 at most, and it says so where there are more.
- At the foot are Watched, Favourite and Playlist, each for all of them. When all are watched already, the button takes that back. Behind More are a collection, taking them along, and for whoever may do that joining films as versions of one, looking for their information again, and deleting. Nobody finds a word there for what they may not do. "Delete" comes only when the server lets this person delete each of them, and asks first.
- What was done is said at the foot, with "Undo" for seven seconds, and with a screen reader until something else is done. That brings back exactly what was: how far each film had been watched, and for a series which of its episodes had been. What was put into a playlist or a collection goes out of it again. Deleting cannot be undone.
- When it takes longer than a moment, the foot says how far it is and has "Stop". What is done by then stays done and can be undone.
- With another filter, or a letter that leaves others out, nothing is chosen any more: nobody does something to titles that are not in the list. Another order changes nothing about what is chosen.
- When some of them fail, those stay chosen, and a message says how many and why. The others can be undone all the same. Without the server none of the others has to wait for that one by one.
- Going back, the cross at the foot and taking out the last one end it. Going to another place of the app and coming back does not.
- With keys, OK chooses, holding it opens the menu of all that are chosen, and down from the end of the list leads to the foot. On TVs there is none of this.

**Check:** on a phone, hold a film, choose "Select several" and five more, scroll far and choose another. Mark them as watched, look at two of them, and undo it. Do the same with a series of which three episodes were watched and one was begun: after "Undo" these are as they were. Choose all of a library with 200 titles, make them favourites, and stop it half way. Put four songs into a playlist and undo it. Delete two films, as somebody who may and as somebody who may not. Turn off the Wi-Fi and mark three. Choose all, then only those that nobody has watched: none is chosen. Choose three films, delete one of them on another device, and mark them: the other two can be undone. Turn the phone while some are chosen, go to Search and back, and then back. Do it on a tablet, on a computer with the mouse and then with keys only, and with a screen reader, which says of each title whether it is chosen.

### PHN-32: a picture of one's own

- On a phone and a tablet the profile in the settings has "Add a picture of yourself", or "Change your picture" where there is one. It opens what the device itself has for choosing a picture. The app sees the one that was chosen and no other, so nobody is asked for a permission.
- The picture then stands behind a round hole, as everybody will see it. A finger moves it, two make it larger, and it always fills the hole. It begins with the middle of the picture. Turning the device changes nothing about what is in the hole.
- A photo stands as it was taken, however the phone was held for it. The largest photo of a phone opens without the app running out of memory. What cannot be read says so, and another one can be chosen there.
- "Use this picture" sends that part alone, no larger than anybody sees it. From then on it is their face everywhere: on this device, on all others and in the official apps. "Remove picture" takes it away again.
- When the server cannot be reached or refuses, a message says so, and the picture is still there as it was moved.
- Whoever may change nothing about their account is not offered any of it. A TV has no pictures to choose from, and computers do not have it yet.

**Check:** on a phone, add a picture out of the photos: one held upright, one with the phone on its side, a panorama and a screenshot. Move it, make it larger, turn the phone, use it, and look at the first page, at the page with everyone, at a TV with the same person and at the web page of the server. Change it for another one, go back from the choice of the phone without one, and remove it. Choose one with the Wi-Fi off. Do it on an Android phone from before 2021 and on an iPhone.

### PHN-33: signing in a TV with the camera

- The page of "Sign in a TV" has the picture of the camera above the six digits and their keys, all in sight at once at every size and either way up. Whoever scans need not type, and whoever types need not scan.
- Nobody is asked about the camera before they want it: a button "Read the code with the camera" stands in the place of the picture, and only that has the phone ask. After a no the button is still there. Where the phone no longer asks, a line says that its settings can change that, and a button opens them. Whoever comes back from there with the permission finds the picture.
- On a device without a camera the page is as before, with the digits only. The app installs there and on TVs all the same.
- It reads the code that the app shows on a TV, a computer or another phone, also from the side of the couch, in a dim room and with the phone held any way round. The code may be of a version that has one number only.
- A code says who is to be signed in where: the sheet of PHN-34 opens. The same code asks once and not again while it stays in sight.
- A code for a server that nobody on this phone is signed in to says so and names it. Any other code is passed over without a word. Nothing that was read is opened, and nothing is ever sent to the address in a code. The one of a TV without a server is no exception outside of the home (PPL-12).
- The camera is on only while someone looks at the page, never behind another one or out of sight. Its pictures stay on the phone and none is kept. When another app takes it, or it does not start, a line says so with "Try again".

**Check:** open the page on a phone and press the button. Say no, then yes. Scan a TV from the couch, from its side and in the dark, held upright, on either side and on its head. Scan the code of a menu and of a parcel: nothing happens. Scan a TV that asks another server. Turn the camera off in the settings of the phone and look at the page. Leave the app while the camera is on, and look at the sign for it at the top of the screen. Type the digits while the camera is on.

### PHN-34: letting in several people

- After a code was read, a sheet asks who is to be signed in on that device, by its name. It lists the people on this phone who are on its server. Whoever is watching is ticked already, or the only one there is. When an administrator has chosen somebody on the page before ("For Ben"), it is that person instead, or nobody while they have a PIN to enter here. A tap ticks somebody or takes that back, and one button at the foot says how many: "Sign in 3 people".
- Whoever has a PIN here enters it when they are ticked, except for the one who is watching. It stays on this phone, and the sheet says that nobody is asked for one on the other device. On a low page that scrolls with the people, so that there is always somebody to choose in sight.
- Below them are "Others on this server" when one of those people is an administrator: everybody the server knows. An administrator with a PIN has to have entered it for that, unless they are watching.
- Everybody gets a sign-in of their own. As many fit at once as the code has numbers, six, and the sheet says so when somebody ticks more. With a code that has one number, the next tick takes the place of the first.
- When somebody was not let in, a message says who and why. The others are in, and those who are not stay ticked for another try. Whoever goes back instead is told who is in. When all numbers were used or have run out, it says that and closes, because the other device shows a new code.
- What the other device does meanwhile is in PPL-6.
- The camera of an Android phone or tablet, an iPhone or an iPad can open the same sheet directly. The QR code leads to `https://everyfin.org/in` with the server and the numbers behind the `#`. On an iPhone or iPad only that page with something behind the `#` opens Everyfin. The rest of the site stays in the browser.
- The sheet opens when the app starts or over whatever is open there. It waits for the answer to "Who's watching?" and for any PIN. One that is still open for another code goes, whatever was opened from it. When nobody on the phone is on that server, a message says so and names it.
- Without the app, or where links open in the browser, the page goes straight on to the server with the number filled in. The browser sends our site neither the address of the server nor the numbers. The page keeps nothing. Without a code behind it, or with an address that is none, it says what it is for. A server may also be known by a number, old (IPv4) or new (IPv6).

**Check:** with three people on a phone, one of them with a PIN, sign all of them in on a TV and watch it. Do it with a wrong PIN first. As an administrator, sign in somebody who is not on the phone. As somebody else, see that nobody but those on the phone is listed. Tick seven. Wait ten minutes with the sheet open and then press the button. Have two phones let people in on one TV at the same time. Do it with a server of version 10.11 and with one of 12. Scan the TV with the camera on Android, an iPhone and an iPad, with the app closed, open and asking who is watching. Choose somebody with a PIN. Try it away from home. On the iPhone and iPad open links to `/in` without a code and to `/privacy` and see that both stay in the browser. Try the code without the app and with "Open supported links" turned off on Android.

### PHN-35: the settings in the hand

- On a phone a page of settings begins with its name, and all of it scrolls as one. No name and no word is cut, whatever size the texts have: they go on in further lines.
- Above the settings there is a field to search them, on phones, tablets and computers. Where a page stands beside the list, what was found takes its place. It finds a page by its name, and every setting on any of them by the beginning of its words: "wifi" finds "Wi-Fi". First come those whose own name has the words, then all others of a page that is called so. Each says which page it is from and what it is set to, and a tap does the same as there. What someone may not change, or what this device has not, is not found. Whatever takes a PIN on its page takes it here as well.
- What was found is above the keyboard, which goes as soon as a finger scrolls. Whoever comes back from a page that was found there finds the words and the list as they were. With every other letter the list begins at its field and its best match again.
- Under a finger the settings stay where they are when one of them is changed, also when that adds others or takes them away.
- The profile of someone on a phone or a tablet has their PIN: to set one, to change it and to remove it, and once there is one, "Always ask for my PIN". With several people there is "Always show who's watching". Each says in a line when that is (PHN-4).
- The subtitles are shown as they will be on the phone held on its side. That stays in sight above the settings that change it. On a phone on its side it is beside them, and with very large texts it goes up with them.
- The order of the libraries is changed by pulling a library by the grip at its end. "Move" is there as well, for whoever cannot pull.
- Nothing speaks of a remote, a screensaver or a clock where there is none.
- Whoever looks after the server finds "Look after this server" at the end of its page. It opens the pages of the server in the browser, at the address that the app has it at now. Nobody else is told of them. On a computer it is there as well, and on a TV it is not.

**Check:** on a phone, go through all pages of the settings with the usual texts and with the largest ones, held both ways. Search for "quality", "pin", "subtitle size" and for something that is not there, change something that was found, scroll through the list and type on, and open a page from there and go back. Choose a preferred language for the sound: "Other audio languages" comes, and the row that was tapped stays under the finger. Set a PIN in the profile, turn on "Always ask for my PIN", put the phone away for two minutes and come back. Turn it off again, with a wrong PIN first, and do the same through the search. Change the size and the position of the subtitles and watch the line above. Pull a library to another place, and look at the first page. On a TV there is no field, and a page is open beside the list from the start (PPL-13).

## On an iPhone or iPad

### IOS-1: starting and leaving

- From the touch on the icon until the first page is there, the screen has the colour of the app. It is never white.
- Whoever comes back finds the app as they left it, at once. That goes for another app, the Home Screen, and a screen that was locked.
- When iOS has ended the app in the meantime, it starts from the beginning, with everybody still signed in. What the same person had on is there again, paused at the same place, as on Android TV (ATV-1). Nothing is there after somebody closed the app with a finger in the list of apps, or once someone else has used it.
- Out of sight nothing of the app runs but what IOS-9 names.
- When iOS runs short of memory, or the app goes out of sight, it gives up the pictures it keeps in memory. The page on the screen stays whole.
- The app has no button to end it. No app on an iPhone or iPad has one.

**Check:** start the app while the device is set to light colours. Open a title, go to the Home Screen, lock and unlock the device, and come back: the title is there. Begin a film, leave, open large games until iOS has ended Everyfin, and start it: the film is there. Do it again, but close Everyfin in the list of apps before: it opens on the home page.

### IOS-2: notch, bars and windows

- Nothing to read or to touch lies under the notch, the bar at the bottom or the round corners, whichever way the device is turned. What only looks nice, such as the picture behind a title, may go up to the edge, and a list scrolls through below the bar.
- An iPhone turns to every side but upside down, and an iPad to all four. The button that turns a video (PHN-18) is there on an iPhone from iOS 16 on, and on an iPad there is none, because its windows do not turn. A video that was turned that way goes with the hand again once the phone was held like that.
- While a video fills the screen, the bar at the top is gone, and the line at the foot goes until somebody touches the screen.
- On an iPad the app can have a window of any size that iPadOS allows. Where this window has buttons of its own, the page begins below them, also when they grow under a finger. In full screen that room is there for the page again.
- Turning the device or pulling at the window keeps the page, its place and what was typed.
- There is one window of the app, never two.

**Check:** on an iPhone with a notch, turn the home page, a library, a title, the settings, the search and an open menu to the left and to the right: all of it can be read and touched. On an iPad, make the window as small as it gets, pull it larger, and put it beside another app: the arrow at the top left never lies under the buttons of the window. Type half a word in the search and turn the device: it is still there.

### IOS-3: fingers

- A tap is OK. A finger that stays on something opens what holding OK opens on a TV, and lifting it does not press anything as well.
- Lists follow the finger, and go on by themselves after a throw. A touch stops them, and presses nothing.
- The keyboard of the screen comes when someone touches a field. It never hides that field, and nothing changes or corrects a name, an address or a password.
- Holding a finger on text that is typed brings the menu of iOS itself, with cut, copy, paste and whatever else iOS has there. Pasting this way needs no permission.

**Check:** sign in on a new device with fingers alone, upright and on its side: address, name and password stay in sight while they are typed. Paste the address. Throw a long library and stop it with a finger. Hold a finger on a title, and on a programme in the guide: the menu opens and stays when the finger is lifted. Hold one on a photo and on a page of a comic: it comes closer, and nothing turns.

### IOS-4: a keyboard, a mouse, a trackpad

- With a keyboard connected, everything can be done with the arrows, Return and Escape, and it has the shortcuts of a Mac (DSK-12), such as Cmd+F for the search. The keyboard of the screen stays away then.
- With a mouse or trackpad, the highlight goes along with the pointer, a click is a tap, and the other click is a finger that stays. Two fingers on a trackpad scroll as in DSK-4 and DSK-14. A list gives way at its end. Pulling down this way neither loads a page again nor closes a sheet.
- Both can come and go at any time.

**Check:** connect a keyboard and go from the home page to a title, to its menu and back, and to the search, without touching the screen. Do the same with a trackpad. Turn from the page into a row and back. Pull down at the top of a page and in a sheet. Try both ways of scrolling the guide. Take both away: fingers do everything again.

### IOS-5: what stays on the device

- Sign-ins and settings are never copied: neither to iCloud, nor to a computer, nor when somebody moves to a new device. That one begins signed out.
- They stay when the app is signed again after its 7 days, and when a new version is installed over the old one.
- The server lists the device as "iPhone" or "iPad", because iOS does not tell apps what their owner calls it.
- The app asks for four permissions, each only once somebody wants what it is for: to reach devices on the local network (IOS-7), to use the camera (PHN-33), and to listen and turn speech into text (FND-3). iOS asks once. From then on only its settings change that, and it closes the app when somebody does so there.

**Check:** put the next version over this one, and let AltStore or SideStore sign it again: everybody is still signed in. Move to another device, or restore a backup there: Everyfin begins with its first page.

### IOS-6: the sound, and the lock screen

- Opening the app leaves music from another app alone. That stops when something plays here, and goes on when nothing follows here any more: at the end, after going back out of a video, after a theme song. It does not start in a pause or between two songs.
- The switch on the side of an iPhone does not silence a film or a song.
- A call, an alarm, Siri or another app pauses what plays. It goes on by itself only when iOS says so, and only if nobody paused it in between. When headphones are pulled out or go away it pauses, and waits for someone, also when there is a call after that.
- Music goes on with the screen off and behind other apps, from one song to the next. So does a video, in the small window (PHN-20) or as its sound (PHN-40).
- The lock screen, Control Centre, the keys of headphones and the Dynamic Island show and do what DEV-5 says. A film, also one that is only heard, and an audiobook have buttons for jumps there, as far as those of the app go. A song has buttons for the next and the last one. A channel has neither and no line to drag.
- Music that was paused can be started again from the lock screen.

**Check:** play a podcast in another app, open Everyfin and look around: it goes on. Play a film for a minute, pause it, go on, and go back to the page of the film: the podcast only goes on after the last of these. Do it with the switch on the side set to silent. Set an alarm and have someone call while a film and while an album plays, hang up, and then once pause before the call is over. Pull the headphones out, or put AirPods back into their case, and let the alarm go off after that: nothing plays by itself. Start an album, lock the device for ten minutes, and use every button of the lock screen. Pause there, wait for five minutes, and play again. Lock it during a film: the sound goes on, and the film is there with its picture when it is unlocked. Make a film brighter and go to the Home Screen: that is as bright as before, and the film is bright again when it is back.

### IOS-7: finding servers at home

- The page for choosing a server finds those at home by itself (PPL-3). iOS asks first whether the app may look for devices on the network, and that question says what for. Whoever takes a while to answer still sees the servers a few seconds later.
- Whoever said no is told so, and a button leads to the settings of the app, where it can be allowed. An address can be typed all the same, but iOS then keeps the app from every server at home, and the page says that as well.
- Each address of the network is asked by itself, 48 at a time, and all of them twice, because a question gets lost now and then. It stops when someone leaves the page. In a network of more than 254 addresses it only looks at those near its own.

**Check:** on a new device, wait 20 seconds before saying yes to the question: the server is listed soon after. Take the app off, put it on again, and say no: the page says that it may not look, its button opens the settings, and with the switch there turned on the server is found after coming back. Do it with the server switched off: it says that there is none, and says nothing about permission.

### IOS-8: what someone has set on the device

- Where all texts of iOS are set to be larger, those of the app are too, at once, up to the largest size. Everything grows as long as there is room for it, and after that only the texts do. That is the automatic zoom level (ENV-6), and whoever chooses another one gets that.
- With Reduce Motion, menus and the pages of books and photos fade in place of sliding, and long names do not run past.
- VoiceOver reads the name of everything that can be touched, in the order in which it is on the page, and says which tab is open and what is turned on. A double tap does what a tap does.
- Pages outside of the app, such as trailers (TTL-8), open in the app that belongs to them, or else in the browser. iOS shows a way back to Everyfin at the top.

**Check:** in the settings of iOS, set the largest text there is, and go through home, a title, the settings and signing in: no text is cut off in the middle of a line. Turn on Reduce Motion and open a menu. Turn on VoiceOver, sign in with a password, find a film and play it. Open the trailer of a film that only has one on the web, with and without the YouTube app.

### IOS-9: out of sight

- Within ten seconds after going out of sight with nothing to hear, the app does nothing at all any more. Until then the server hears where a film was left, also over a slow line, and the connection for messages is closed. Nobody finds the device as one to play on after that.
- With music, it asks for no more than the next song, its picture and what the server has to know. The same goes for a video that is only heard (PHN-40). With one in the small window it goes on as if it was in sight.
- While titles are on their way, or a server waits for what somebody did without it, the app has what iOS gives it: half a minute after it went out of sight, and half a minute whenever iOS wakes it (OFF-5).

**Check:** play a film, pause it, go to the Home Screen, and look at its place on another device at once. Leave the app out of sight for a night: in Settings > Battery it has no time in the background. Do the same after an album, which has the time of that album there.

### IOS-10: playing

- Films, channels, recordings and music play as on a Samsung TV: from where someone stopped, with jumps, other sound, other speeds, and back to live.
- A film goes on where it was left, at most half a second earlier, and a jump ends at the very place. That goes for resuming it later and for coming back to one that was paused when the app went out of sight.
- The picture turns together with the device, and keeps its shape.
- A film never plays without its picture or without its sound because the device cannot decode it. Then the server converts it.
- One song of an album goes over into the next without a gap, unless the server has to convert it or does not know how long the first one is.
- What someone does in the last seconds of a song counts for the next one as well, also when that has begun by then: a pause, another volume, or another order of the songs.
- What plays next begins without the pages of the app ever standing still, also when the server does not answer.
- A video whose length nobody knows, such as one that a browser recorded, plays from its beginning.

**Check:** `tool/test_ios_player.sh` passes. Play a film from the start and from the middle, turn the device, and jump in both directions. Leave a film with a clock in its picture and resume it: the clock goes on from there. Jump ten seconds back: it says ten or eleven seconds less. Pause it, go to the Home Screen, wait a minute and come back: it says the same, or one second less. Go from one channel to the next ten times, wind one back and return to live. Play a running recording from its beginning. Play a video that `ffmpeg -i <film> -live 1 -f webm pipe:1 > <file>` made. Play an album whose songs run into each other. Pause it just as one of them begins. Mute a song from another device for its last 20 seconds and unmute it 5 seconds before its end: the next one can be heard. Take the next song out of the queue 5 seconds before it begins: it is never heard.

### IOS-11: what the device can play

- The app asks the device what it can play, and so do its settings ("What this iPhone can play"). There is no list of devices.
- HDR and Dolby Vision reach a screen that shows them as they are. On any other screen their colours look right.
- Interlaced channels show no combs.
- What the device does not decode is converted by the server.

**Check:** compare "What this iPhone can play" with what Apple says about the device. Play the test cards of HDR10, HLG and Dolby Vision 5, 7, 8.1 and 8.4 on an iPhone with HDR and on one without. Play films with DTS, TrueHD and Dolby Digital Plus. Watch a news ticker on an interlaced channel.

## In a browser

What a computer, a phone and a tablet have to do counts here as well, each at its size, except for what follows. The app says nothing about downloads, Chromecasts and voice search, which a page of a server cannot do or not yet. Requests it has only where the server asks Seerr for it (REQ-15).

### WEB-1: the start

- The page shows the logo as soon as it is there, on the background of the app, and goes over into the app without an empty moment. That needs nothing but the page itself.
- When the app cannot start, the page says so in words and has a button to try again. Where nothing has come but the page itself, that takes 15 seconds.
- Everything comes from the place that the page itself comes from: the drawing engine, the typefaces, and the letters for all languages. Those for Chinese, Thai or Hebrew and the like are fetched once a text needs them.
- It runs as WebAssembly in Chrome, Edge and their relatives, and as JavaScript elsewhere, also when the first does not come. The measure is how evenly a library moves: at least 60 pictures a second on a laptop's own screen, in each of the browsers. With `?js` behind the address it is always JavaScript.
- The next visit fetches the page itself anew, and of the rest only what has changed.
- A tab that stays open while the server gets another version goes on with that by itself. It loads itself anew once the server is back, or once whatever is in the player has been closed, and is in the same place with the same person. When nobody says at that moment whether there is another page, it asks again by itself.

**Check:** `tool/test_web.sh` with a server of each kind, which also changes the page behind an open tab. Then once with a line of 20 Mbit/s and 40 ms, which the browser's tools for developers can pretend: something is on the screen within half a second. Open a film's page and play a song in another tab, update the plugin and restart the server: the first tab loads itself anew, and the other one when the song is closed.

### WEB-2: the server around the page

- A page that a Jellyfin server hands out belongs to that server, also behind a proxy and in a folder of its address. Nobody types an address, nothing offers another server, and no other one is asked for anything.
- Several servers can share an address, each in a folder of its own. Each has its own people there, and none knows of the others.
- A page from elsewhere asks for the address of a server, and says that a browser cannot look for one.
- It works with plain http in one's own network. What browsers allow only with https is left out there without a word, such as keeping the screen on.
- Settings, Server leads everybody to Jellyfin's own page, and whoever looks after the server to its dashboard as well (PHN-35). Both open in a new tab, because the app and what it plays go on meanwhile. That page has a sign-in of its own, and both lines say so before anybody goes. Whoever is signed in there already is not asked.

**Check:** `tool/test_web.sh` opens it at the root, in folders of a proxy, and from elsewhere, and presses both lines. Open `<server>/everyfin/` on another computer in the network, with http and the name of the server, sign in and play a film.

### WEB-3: signing in, and several people

- It goes with a password, with Quick Connect and with the QR code (PPL-6). A button opens Jellyfin's own page in a new tab, where somebody may be signed in already. A password manager hears whose password it is, and offers to keep a new one.
- Several people can be signed in, with PINs (PPL-1). Whoever opens the page in a new tab with more than one person says who is watching.
- Loading the page anew goes on with the same person. After ten minutes it asks who is watching, and for a PIN after one.
- Loading it anew is no way past that question: where the app asks it, or would with the next press, it asks afterwards too.
- Each tab keeps its own person. Whoever signs in or out in one is there or gone in the others at once. When somebody clears what the browser has kept, nobody is left in any of them.

**Check:** sign in as two people, one with a PIN. Load the page anew: the same person is there. Close the tab, wait for more than a minute and open it again: it asks. Load it anew while it asks: it still does. Open two tabs with one person each, let a third one sign in, and look at the other tab. `tool/test_web.sh` loads it anew while it asks, clears what the browser has kept, and fills the browser before somebody chooses a PIN.

### WEB-4: the address, back and forward

- Every place and the page of every title have an address of their own, which can be copied, kept as a bookmark and opened. It lets nobody in, and no server hears the part behind the `#`.
- The browser's back button leaves the page in front, and its forward button opens it again. One press leaves a film too, also while its controls are on the screen. A page that asks something first does so then as well.
- What was closed in the app, with Esc or its arrow, is not in the way of the browser's back button afterwards.
- Whoever closes the page while many titles are still being changed or deleted ends that there. The rest stays as it was.
- Loading the page anew comes back to the same place or title, and back leads through the same pages as before. A film that was playing waits on its page.
- From the first page, back leads to wherever somebody came from.

**Check:** `tool/test_web.sh`. Then with a mouse: open the films, a film and a person, go back and forward through all of them, load the page anew in between, and go back to the start. Open the address of a film in a new tab.

### WEB-5: keys and mouse

- What belongs to the browser stays with it: its zoom with keys and with the wheel, F5, F11 and F12, back and forward with keys and with the buttons at the side of a mouse, and its keys for tabs, windows, printing, saving, bookmarks and the address. So the app has no keys for its own zoom here (ENV-6), and the setting for it stays.
- All other keys do what they do on a computer, and so do the numbers of channels. Ctrl+F opens the search of the app, because the browser's own finds nothing on a page that is drawn.
- The other button of the mouse opens the menus of the app. In a field to type in it opens the browser's, which can paste.
- A trackpad moves a page, a row and the guide as at a desk (DSK-4, DSK-14). The browser carries a throw on. After a short pause the guide settles and the next movement can begin either way.
- A screen reader hears the pages, can press what is there, and can type.

**Check:** go through all keys of the browser that you know, on the first page and over a film. Turn the wheel with and without Ctrl. In Chromium and Firefox try the trackpad checks of DSK-4 and DSK-14. Throw a row and watch the page stay still. Pause, then scroll down. Turn the wheel in the guide with and without Shift. In Firefox, try several small turns a moment apart, in the guide and over a film. Paste a password with the mouse. Turn on a screen reader, sign in and play a film with it.

### WEB-6: full screen, and a screen that stays on

- F, a double click and the button in the player fill the screen, and Esc or the same again brings the window back. Where a page cannot do that, there is no such button.
- The screen stays on while a video plays, where the browser allows it, and may go off as soon as the video rests.

**Check:** play a film, and go in and out of full screen in each way. Set the screen to go off after a minute, watch for three, then pause and wait.

### WEB-7: what plays

- The page asks the browser what it can play, and never goes by its name. The server is asked for exactly that from the beginning, so that nothing has to fail first. [The table](design.md#the-player-in-a-browser) says what each browser plays in which way.
- What the browser takes plays as the file that it is. Of everything else the server changes only what it has to: the packaging, the sound, or the picture too.
- Picture, clock and subtitles belong together to within a tenth of a second, also after a jump, and in films that begin with sound alone.
- Words, styled subtitles and those that are pictures are drawn by the app, as on every other device.
- HDR is only sent where the screen shows it, or where the browser makes ordinary colours of it that look right.
- Another sound comes from the same place on. Where a browser lets no page choose, the server repackages the film for it.
- An album goes from one song into the next without a gap that anybody hears.
- A channel is there about three seconds after the server has tuned in. The keys and numbers for channels are those of LTV-1 and LTV-4.
- A channel can be paused, gone back in and brought to live as in LTV-3, back to the moment it was opened. A recording that still runs plays from its beginning, and on to its end, as in LTV-2. What the playback information says of either is LTV-7.
- A channel costs the line no more after hours than in its first minute.
- A channel goes on in a tab out of sight, and one that is paused there waits where it is. After the computer slept it goes on from where it was, or at live where the server has ended it meanwhile.
- When there is no way to the server, a channel plays what has come already. Once the picture has stood still for ten seconds after that, the app says that it cannot reach the server. It comes back by itself, at live. A shorter break takes nothing away of what somebody can go back to.
- Several tabs can have the same channel, also while somebody else watches it. The server has it back from each of them, also when two opened it at the same moment, and has the tuner back as soon as the last one is gone. A page that ends without a word gives its channel back within about two minutes, or within twelve when nothing but its requests reached the server: just after its line was gone, or behind a proxy that passes no WebSockets. Whoever opens the channel again before that changes nothing about it.
- Where a browser plays nothing before somebody has pressed something, the app says so and waits at the beginning, for as long as that takes.
- Closing or reloading the tab ends the playback on the server, and the place in the film is kept. A channel gives its tuner back, and whoever else watches it goes on.

**Check:** `tool/test_web_player.sh`, once more with `js`, and once with a Firefox in `BROWSER`. `tool/test_web.sh` plays a file, a film that the server converts, each kind of subtitles and two channels, and goes away in the middle. It goes back in a channel and to live, plays a recording that runs from its beginning to its end, takes the server away for a while, leaves a channel that two tabs have, and opens one in two windows at the same moment. Then play one film of each kind in each browser and compare the playback information with the table. Listen to an album that was recorded in one go. Watch a channel on another device as well, and in two tabs. Close one tab after the other, and see the channel go on there and one viewer less on the server each time. Pause a channel, go to another tab for ten minutes, come back and carry on. Let a laptop sleep for a minute and for an hour while a channel plays.

### WEB-8: sizes

- A window, a tablet and a phone have the same pages as the app there, upright and lying, with fingers and with a mouse. Whoever turns a phone or changes the window stays where they were, and a video stays in its place on the page.

**Check:** open every place, a title, the settings and a film at 1920 x 1080, 1366 x 768 and 390 x 844. Turn the last one over a film.

### WEB-9: the browser's own buttons

- The browser shows what plays, with its picture, where it does so for other pages. The keys of a keyboard and the buttons of headphones pause it, go on, jump, and go to the next title, also from another tab. One press counts once, although some browsers hand it on in two ways.
- The player has a button for the small window that a browser keeps in front of everything else. The page says meanwhile that the picture is there, and brings it back. Subtitles stay out of it, because it shows nothing but the picture. Where a browser has no such window, there is no button.
- Somebody who pauses or goes on with the browser's own buttons does the same to the film on the server. It stays paused for as long as they like.
- A pause for the film that just closed leaves the next one playing.

**Check:** `tool/test_web_player.sh` pauses the old film just after the new one starts, then pauses the new one. Play an album and a film, go to another tab, and use the keys for play, pause and next, and the browser's own list of what plays. Take the film to the small window, pause it there, and bring it back. Leave the film while it is there: the window goes too.

### WEB-10: trying it out without a server

- At `/try/` of the site stands the real web app, built like every other, for anybody to press everything in. It begins at Home, signed in as one of four people, with parts of free films, three albums and invented channels.
- Its server is only pretended, inside of the page. No server is asked for anything, and nobody else is either: the browser itself refuses every address but the site's own. What somebody does there, such as watching, choosing favourites, making lists or recording a programme, is there until they leave, and then it is gone. The browser keeps nothing of it.
- Lists, filters, searching, going on where one stopped, switching between people and the guide work as with a real server. The guide is about the present, by the clock of whoever looks.
- A recording that somebody stops, or whose series is no longer wanted, stays as far as it came. How early one begins and how late it ends is kept.
- What cannot work there is not offered, such as downloads and other devices, or says in a few words that this is only a try-out, such as the way to Jellyfin's own page.
- An iPhone with iOS 17.0 or older plays its films and music, and says of channels and recordings that it is too old for them.
- It says what it is as soon as it opens. Inside of another page of the site that page says it, and going back in the browser goes back in that page.
- A question of the app for which nothing was prepared is answered at once, as a server does with what it does not know.

**Check:** `tool/build_web.sh`, then `tool/test_try.sh`, which also looks for questions without an answer and for anybody else being asked. `tool/test_site.sh` knows every question that the app can ask. Once in Firefox and in Safari: play a film, a channel and an album.

### WEB-11: the app in the TV of the start page

- Whoever only reads the start page, or comes past the TV, fetches nothing of the app: no script, no data, no film. Once a mouse stays on the TV, the keys come to it or a finger taps it, the browser fetches in advance what the app begins with, but not with data saver, mobile data or a slow line. Without JavaScript nobody is invited.
- "Try it here" is the first thing one sees on the TV. A light around it breathes until somebody comes to it, and no more once the app was used. For whoever wants less motion it shines as much and stands still.
- A press on "Try it here", or a click on the picture, wakes the TV. For a finger the picture is there to swipe, so there only the button does it. Until the app is there the picture stays, and the fins of the logo light up in turn. Then the app is there in the same place, with the same page as the picture had: Home, a channel that plays, the guide, the films, one film, or the question who is watching.
- Before the press and all the time after it the page says that this is the real app, with parts of free films and an invented server. How much comes for it is said before the press.
- Arrows, Enter and Backspace are the remote. Escape gives the keys back to the page, and Tab leads on to what comes after the TV or before it. A light around the TV and a line below it say who has the keys. The hints for them go once somebody knows how.
- The wheel is for the app while somebody uses it, and otherwise for the page. Doing anything outside of the TV ends that. The browser keeps its own keys, such as Alt and Left for going back.
- "Full screen" fills the screen with the app in the layout for that size, and Escape or the button at the top goes back. The button comes with the mouse, and with Tab. Nothing is loaded anew, a film goes on, and the page of the app stays. The app's own button and its key F do the same. Escape is the browser's there, so the screen says for a moment that it leaves the full screen and that Backspace goes back in the app. Where a browser gives the screen to no page, the app fills the window.
- On a phone the app has the whole window at once, below a line with a button to close it. The phone's own way back goes back in the app, and from its first page back to the site.
- "Switch off" ends everything: no sound, nothing is fetched any more, and the picture is there again. So does leaving the page. What plays waits while nobody sees it, because the TV is scrolled out of sight or another tab is open, and goes on when somebody comes back to it. The same goes for a channel that would begin meanwhile. Only a film in the small window goes on. Whoever reads on while the app starts stays where they are, and keeps the keys.
- Where the app cannot run or does not come, the picture stays, with one sentence about it.
- By night the room has the light of what is on the screen. A cut in a film is in the room within 0.4 seconds, without a step, and no flicker shows there.

**Check:** `tool/test_try.sh`. Then with a phone of each kind: open it, play a film, turn the phone, go back until the site is there again. In Safari on a Mac: the whole screen and back while a film plays.

## Without the server

What someone has taken along to where the server cannot be reached.

## When something goes wrong

### ERR-1: never an empty screen

- When the client cannot start, it says so, with the reason, its version and what it knows about the device, so that a photo of the page tells enough. On a computer a button copies all that. "Try again" starts over, and Back leaves the client. The page needs nothing that may be what failed: no texts from a file, no settings, no answers of the device.
- A device that does not answer within 30 seconds counts as failed. A sign that it is still starting is there after half a second.
- A page that cannot be shown says so, and Back leaves it. Anything smaller that cannot be shown leaves a sign in its place, and the rest of the page works.
- Where the player itself does not start, as in an installation with parts missing, the client says that nothing can play, and not that something is wrong with the title or the server.

**Check:** make the device refuse to name its folder for settings in a test build, and see the page. Let it work again, and start with "Try again".

### ERR-2: a report to one's own server

- The client always keeps what it did lately, in memory only: errors, what was played and how, why the server converted it, and pictures on the screen that came late. About 300,000 characters, the oldest go first.
- "Send a report" in About hands it to the server of the person (`/ClientLog/Document`, as plain text), together with the version of the client, the device, what it can play, and the version of the server. Then the name of the file is on the screen, because whoever runs the server finds it by that. This button sends nothing before someone presses it. An administrator can also ask for debug information for a while (ERR-3).
- The same button is on pages that say something went wrong or cannot be played. Not where the reason is known, such as a server that is away or an account that may not do it.
- Tokens, passwords, PINs, keys in addresses, and what providers of channels put into the path are taken out before a line is kept. So are the addresses of the servers of everyone signed in here, also from what happened before they signed in, and every address that someone typed to find a server. What someone searched for never gets in, because others on the device may send the report.
- A server can be set to take no reports. The client says so.

**Check:** play a film, make another one fail, and send a report from the page that says so. Find the file in the dashboard under Logs: both are in it, and neither the token, the password nor the address of the server. Do the same right after the very first sign-in, with an address typed without its port. Search for something while the server restarts, and again while Seerr is stopped: a report does not have the word. Switch off `AllowClientLogUpload` in the server's `system.xml` and send another one.

### ERR-3: debug information for a while

- In "Debug information" on the plugin's page an administrator can start collecting for everybody or for people they choose. It ends after an hour, a day or a week. A day is chosen to begin with. "Stop now" ends it at once, even across a restart.
- The plugin tells only the open apps of those people when collection starts, stops or is deleted. They ask once what has changed. They also ask at startup, after a break in the connection and when they come back into view. Without a line to the server, startup and coming back are enough. There is no polling and nothing is sent when there is nothing new.
- The app gives one short message and About says until when. The server also gives the time left, so a wrong clock on the device makes no difference. "Turn off on this device" there stops it for the rest of this collection, even if someone signs out and back in without a connection. The administrator sees which devices took no part. Nothing appears over a film.
- With "Don't note what I watch" on, no title, position, playback figures or journal entry from that time goes into debug information. Only the current sign-in's journal goes with a report. Background downloads and other work shared between people stay out.
- The first part has the device and app details of ERR-2. Then the app sends what has happened every 15 seconds and at once after an error, up to 200,000 characters at a time. Every ten seconds while a film or channel plays it notes the position, buffer, incoming bitrate, pictures dropped since the last reading and how the video comes in. Nothing goes out while a video opens.
- A repeated batch counts once. While the server is away the journal keeps as much as usual and the next batch says how many entries were lost. A refusal from the server, sign-out, a change of viewer or the end of collection stops even batches waiting for a connection. With an earlier plugin or none the app asks nothing more.
- Only an administrator can see the list of people, devices, app versions, last times and sizes. "Download" makes one zip with a text file for each device and a list matching each file to its person and device. The file names stay the same when the list changes. "Delete" stops collection and removes the reports. They go by themselves a week after the end. Each request takes at most 256 KB, each device 5 MB and all together 100 MB. The oldest lines go first and the head stays.

**Check:** leave two people's apps open for a day and count the requests to `about`. Start and stop for one person and check that only their app hears, at once. Try again with the light app coming back into view. Check the message and About. Start a film and then a channel, cut the connection, let the journal fill and bring it back. Try "Don't note what I watch" before and during collection and change viewers while the player closes. Check that none of the private or other person's entries get through. Turn it off offline and sign out and back in. Set the clocks wrong. Restart the server, stop collection and download the zip. Check the devices, the missing lines, the playback figures and everything left out as in ERR-2. Try without the plugin. Advance the clock a week and check that the reports are gone.

## What leaves the device

### PRV-1: everybody can read where it goes

- "About Everyfin" has "Privacy". It leads to `https://everyfin.org/privacy`. Where there is no browser, as on a TV, a page of the client says the main thing in three sentences, and has a QR code for the rest.
- That page names every place that the client ever asks, with what it hands over, in which case and on which system: the person's server, Seerr, GitHub, TMDB, YouTube, Chromecasts, Google while somebody casts from Android, what turns speech into text, and our own site. It says what the device keeps, what is left when the client is taken off, and what each permission is for. One version of it is true for every copy, from a shop or not, and says from which version on something is so.
- Debug information (ERR-3) goes only to the signed-in person's own server. The privacy page says who can start it, what goes with it, who can read it, how long it stays and where to stop it on one device. The same things stay out as in ERR-2.
- A change to the client that asks another place, or hands over something else, changes that page as well, and the date on it. The shops ask the same questions in their forms, so what stands there has to agree.
- On an iPhone, an iPad and an Apple TV the client has a file for Apple that says why it looks at what could tell one device from another. That is how much room there is, for the downloads, and its own settings. Nobody is followed, and nothing is collected.
- "About Everyfin" names TMDB, with its logo and the sentence that it wants, because posters from there can be on the screen.
- `https://everyfin.org/support` says where to write to, what to say, what helps most often, and how to end a sign-in when signing out could not reach the server. The shops lead people there.

**Check:** press "Privacy" on a phone, on a computer and on a TV: the first two open the page in the browser, and the code on the TV leads a phone to it. Leave the client alone for a day in a network that writes down every name that is asked for, then search by voice, look at something in Seerr and open a trailer: every name is on the page. `tool/test_site.sh` holds it against the addresses in the code.

## On a Jellyfin server

### SRV-1: the web app from the server

- With the plugin, a Jellyfin server has Everyfin at its own address with `/everyfin` at the end, with or without a slash behind it. That also works behind a proxy, when the server is in a folder of its address, and over plain http at home.
- Everybody can open the page, as with Jellyfin's own. Whoever wants to see more than that signs in.
- The second visit fetches only the first page anew. After an update everybody gets the new version the next time they open it, without emptying anything.
- The page loads nothing from anywhere but the server, and no other site can show it inside its own.
- Whoever is not signed in can fetch nothing but the web app there: nothing else of the plugin or the server.
- A server starts as quickly as without it, and needs no more memory worth naming.

**Check:** `tool/test_plugin.sh` and `tool/test_plugin_in_jellyfin.py`. Open the page in a browser with its tools for developers open, and load it a second time: only the first page and what has no checksum in its name is asked for, and answered with 304. Everything comes from the server.

### SRV-2: installing the plugin

- An administrator adds one address to Jellyfin's repositories, installs Everyfin from the list and restarts the server. It is the same with Jellyfin 10.11 and 12.4.
- Jellyfin finds and installs newer versions by itself. They count from the next restart on, and nothing of the older one stays.
- The menu of the dashboard has Everyfin under Plugins. The page there has a button that opens it, says which version it is, and has the settings of each feature.
- Each feature has a card with its name, what it does for people in one or two sentences, and whether it is on: a switch where that is all there is, and otherwise a word such as "Off" or who it is for. What more there is to set comes when the card is opened or its switch turned on. The cards stand in three groups: for everybody, for some people, and for when something is wrong. It is the same on a phone, and in the light and the dark look of the dashboard.
- "Save changes" and "Undo" come up at the lower edge once something has changed, and go again when it is as it was. Only what was changed is saved.
- Once it is taken off, the page is gone at once, also when Jellyfin cannot delete its files yet, and after a restart so is everything of it on the disk. What it had kept is deleted at once.

**Check:** `tool/test_plugin_in_jellyfin.py` does all of it with new servers. Then once by hand after [plugin/README.md](../plugin/README.md), with the release: every name in there is on the screen.

### SRV-3: the features of the plugin

- An app asks the plugin what it can do for whoever is signed in. Somebody who is not signed in hears nothing. An app on a server without the plugin is as it always was.
- When something in the plugin fails, or a Jellyfin lacks a part that a feature needs, that feature is off. The page says so in place of its settings, and the log says why. The server, the web app and the other features go on.
- Settings count as soon as they are saved, and are there after a restart, after an update of the plugin, and in a backup that Jellyfin makes. Whoever goes back to an older version and saves there loses nothing that the newer one had set. Only the server can read their file. A setting that makes no sense is not saved, and the page says what is wrong. Settings that cannot be shown are not saved over.
- What the plugin has noted about somebody is gone within a day of their account.
- "Delete" beside "Delete what Everyfin keeps" on the page asks first. Then all settings and notes of the plugin are gone, and it keeps nothing more until Jellyfin starts again.

**Check:** `tool/test_plugin.sh`, and `tool/test_plugin_in_jellyfin.py`, which builds features into the plugin that miss a part of Jellyfin, and uses the page in a browser. What an app hears is in [plugin.md](plugin.md).

### SRV-4: the client and the plugin

- The client asks the server for the plugin by itself, once everything on the home screen is there, and holds nothing up for the answer. It asks again whenever its line to the server was cut, because a plugin comes and goes only with a restart.
- What a person was told last goes for them on this server from the next start on, until the server says something else. Nobody else on the device has it, and it goes with the person.
- A server without the plugin, with one from before it had features, or with something else at that address is as if there was no plugin. When nobody answers, or the server is in trouble, what is known stays.
- A feature that comes, goes or changes does so in the client without a new start. A feature, or a version of one, that the client does not know is left out.
- Settings, Server says to an administrator that Everyfin is on this server, in which version, and which of its features are on or off. A press opens the page in Jellyfin's dashboard where that is changed. Where nobody would use a browser, such as on a TV, it says where that page is. Everybody else sees nothing of it, and nobody does on a server without the plugin. The search in the settings finds it.

**Check:** open the client on a server without the plugin and on one with it: the home screen is there equally fast, and what it asks until then is the same. Open Settings, Server as an administrator and as somebody else. Leave that page open, install the plugin and restart the server: its lines come a few seconds after the server is back. Take it off and restart the server: they go.

### SRV-5: requests through the server

- An administrator connects Seerr once, with its address and its key, on the page in the dashboard. An address or key that does not work is not saved, and the page says in one sentence what is wrong. The key is never shown again, stays on the server, and goes to nobody but the Seerr at the address it was entered for.
- Until an address is saved the page says "Not connected." and "Off". Below the key, "Test the connection" tries what is in the fields without saving. A blank key uses the saved one only at the saved address. The button waits for the answer. Beside it stand Seerr's version and how many people it knows, with "Save changes to use it." for a change, or the same sentence as when saving fails. A change clears the answer.
- If any part cannot be saved, it is open, and an alert beside "Save changes" names it and says why, and says whether the other settings were saved. The next change or save clears it. A refused connection puts one warning in the log when saving, without the address or key.
- Everybody asks as themselves. Their rights, limits and requests are those they have in Seerr, however they were changed there a moment ago. Nobody can ask as somebody else, and when it is not certain who somebody is in Seerr, nothing is asked at all.
- When Seerr belongs to this Jellyfin it knows people by their Jellyfin accounts. Whoever is new to Seerr is added to it, once, if Seerr lets new people in by themselves.
- When Seerr uses Plex or Emby, Test and Save say so. Only the administrator's page lists its people by name and e-mail address. For each person here the first choice is "Nobody". A Plex or Seerr username or the part of the address before @ gives a suggestion if it matches just one account, ignoring case. A suggestion is marked. It counts once somebody has had the card open and saved; until then the closed card says how many there are "to check".
- The page says who has no match, whose account has gone and who shares an account. People sharing one share limits and see each other's requests. Nobody is added. Each match is checked before use, even if somebody else has the same number by now. A change of address or kind of server starts with no matches.
- A new key and another test of the same address and kind keep the choices on the page. Save stops changes still waiting for an old account and answers still on their way from it. Choices for a tested connection are kept if Seerr cannot be reached, takes too long or reports a server error. If it refuses the key, has changed kind since the test or belongs to another Jellyfin, the earlier settings stay and the page says why.
- Somebody with an age limit in Jellyfin does not get it, and neither does whoever an administrator leaves out. Tags are no limit. Seerr knows nothing of them: it says of a title that is kept from somebody that it is there, and they do not hear who asked for it (REQ-14).
- Seerr is asked for nothing but what a client needs. Its answers come without the names, addresses and other things of people and of other programs that Seerr hands out to everybody. Who asked for a title, and that somebody else was refused it, is only there for people who may see that in Seerr. Whoever decides sees the account as Seerr has it, with its name and e-mail address, also when it is one of Plex or Emby.
- While Seerr is away, whoever asks hears that at once and not after a wait each time, and it works again within 15 seconds of its return. Nothing else in Jellyfin becomes slower.
- Pictures of titles come through the server, so the service on the internet that has them does not learn who looks at them.
- Without Seerr on that page the plugin asks nobody for anything.
- What the client does with it is in REQ-15.

**Check:** `tool/test_plugin.sh` and `tool/test_plugin_in_jellyfin.py`. Try a change before saving, change a field while the answer is on its way, then save with a wrong key and read the alert and the log. The tests use the page in a browser, set up a new Seerr beside each Jellyfin and ask as an administrator, as somebody with tags, as two people with age limits and as somebody new to Seerr, also about a film that a tag keeps from one of them, and turn Seerr off in between. Change Seerr to Plex and then Emby. Try 200 people, two with the same name, a match on the last page, a shared account and Nobody. Change the key and test again. Save with Seerr away and a change still waiting for the old account. Revoke a tested key before saving and check that the previous connection still works. Choose Nobody while the list of requests waits for the library and check that the list never arrives. Fail the first library read after a request succeeds, and stop the server during a read. Replace an account before it gives its rights and before retrying a change, and change the kind of server. Check after a restart and at another address. Look at what an app gets and who made the request in Seerr. The addresses are in [plugin/Everyfin/Requests/README.md](../plugin/Everyfin/Requests/README.md).

### SRV-6: subtitles without waiting

- With the plugin, subtitles that are inside a film are there as soon as somebody turns them on, in every app for Jellyfin. Without it, the server reads the whole film first, while they wait.
- The server has them ready for what people are likely to watch soon, in this order: what somebody goes on with, the next three episodes of their series, and what came in the last 14 days. Whoever has watched nothing for 30 days does not count.
- It does that only while it has nothing else to do: nobody watches, whether their app says so or not, nothing is scanned or recorded, and there is room on its disks. Whoever presses play has the server for themselves within three seconds.
- One thing goes on while somebody watches: whoever watches an episode alone, with subtitles on, has those of the next one ready when it begins. It is what their player goes on with, or else the next one of the series, whether they have seen it or not, and never one that they may not see. That begins two minutes after they have pressed play and ends when somebody else begins to watch, when they turn the subtitles off, when they put another one next, and when they go on with the next one before it is done.
- **Nobody notices it.** The film never stops for it and jumps as quickly as without it, also from a slow disk that has hardly more to give than the film needs. There, and while the server converts the film, the next episode has to wait. If it is not done after 25 minutes, or before they get to it, it is as if there was no such thing. The same goes for a file of more than 10 GB, for a film that the player takes from the disk without Jellyfin, even if it has the subtitles from there, and for a server that is not on Linux or in a container.
- Nothing half done is ever handed out: not when somebody begins to watch in the middle of it, not after the server was killed, and not when a disk was full, went away or gave only part of a film.
- A film in which one track has no words does not make people wait for the others.
- Everybody gets the track they have chosen, also after a file with subtitles was laid beside the film, or the film was replaced by another one.
- It is on from the start. An administrator can turn it off, and reads how many titles are ready and how much room they take. That is 10 GB at most, or as much more as the last title needed. Then the oldest go that nobody is about to watch, and never what was there before the plugin. What was there does not count.
- It needs Jellyfin 12, or a Jellyfin 10.11 on Linux or in a container. Elsewhere the page says so.
- Jellyfin's own plugin "Subtitle Extract" can be there as well. What one has done the other does not do again.

**Check:** `tool/test_plugin.sh`, and `tool/test_plugin_in_jellyfin.py`, which does all of it with films of its own. Then once with a real library: let the server alone for half an hour, and turn on subtitles on a TV in the next episode of a series. They are there at once. Watch a large film from a slow disk while the server would have something to do: it never stops. Watch the first episode of a series that nobody has begun, with subtitles on, and go on with the second: its subtitles are there at once.

### SRV-7: screen time for children

- An administrator says on the page of the plugin or in the client (PPL-10) how many minutes somebody may watch in a day, and if they like, which days have others. It counts as soon as it is saved. Nobody else can set, change or see it, except that a person's own client can say how much they have left. Administrators have no limit.
- They can give 15 minutes more for today, as often as they like, and take them back, both in the client and on the page. The same press never counts twice. It works while a film runs and when the time is over, and is gone with the next day.
- When two administrators change the time of the same person, the second one is told and nothing of the first is lost.
- It holds in every app for Jellyfin, on every device together: films, series, recordings and live TV, as they are and converted, also in private and as a copy. Music, audiobooks and books do not count and go on.
- What counts is the time in which something plays. A pause costs nothing, two devices at once cost no more than one, and a TV that was switched off costs nothing more, also when the server starts again meanwhile. What no player tells of costs as much as the film in it lasts, however quickly it was loaded. It shares its time with other devices as well, except for what was loaded for later.
- They are told when ten minutes are left, when one is, and when it is over. Then the player stops within a second or two, and the film keeps its place. One that goes on gets nothing more: the next piece is refused, and what still goes out is cut after ten seconds. Nothing new begins that day, in any app.
- An episode with at most ten minutes left may finish on the device where it was already playing while there was time left. It is no way to begin something else, or to watch it again or in another app. One that somebody else plays for them as well is not theirs to finish.
- **Nobody is kept from a film because of somebody else's limit.** What could be for somebody without one goes out, also when both watch the same film or channel at home. When something of this fails, the film goes out and the counting goes on with the next one.
- Whoever has a limit cannot download films or episodes, in any app. On one device an administrator can allow it, in the client alone, which counts there by itself (OFF-9). The page of the plugin offers the same choice as the client. Another app that says it is that device gets nothing.
- A day begins at 4:00 in the morning where these people live, whatever the clock of the server says. What was watched stays after a restart, and at most a minute is lost when the server is killed. While the limit is gone, nothing new counts. The same minutes sent again when the limit returns still count once. Taking somebody's limit away and setting it again gives them no new day, and neither does a clock that is put back, by however much, as in a server without a battery after a power cut.
- Without a limit for anybody the server does nothing more than before, and with one it costs somebody else nothing that they could notice.

**Check:** `tool/test_plugin.sh`, and `tool/test_plugin_in_jellyfin.py`, where ten people watch at once on one address, as a file, in pieces and live TV, with apps that obey and apps that do not. Then once with real ones: set two minutes for somebody, and have them watch a film on a TV, live TV on a phone and something in Jellyfin's own page. Watch the same channel yourself meanwhile: yours goes on. Open the page of the plugin in two browsers, change the same child in both and save both: the second one says that somebody else was there.

### SRV-8: smaller films ready for the journey

- With the plugin, the server makes a smaller film before a phone or a tablet loads it. Then that is a file like any other: it comes as fast as the line is, and goes on where it was after a break. Without the plugin the server makes it while the phone waits.
- An app says what the film is to become: the version, the codec, how large the picture is, the bits a second and the sound, with a quality of one's own as well. What comes of that is what Jellyfin makes of it at once, with as many lines. An app never says how it is made.
- It is off until an administrator says how many GB there are for it, and in which hours the server may work. What the app makes of it is in OFF-7.
- It needs the rights that a smaller download needs today: to download, to have files repackaged, to have video converted, and that for sound when the sound changes. Whoever has a limit of time has that on their one device alone (SRV-7). The server looks at them, and at the film, when it is ordered, when it is made and when it is loaded. Whoever may not see a title hears that there is none.
- Two people share a film only when they want the same version with the same sound in the same quality, and neither hears of the other. Otherwise they take turns, with a film each.
- The server works only while nobody watches, nothing is scanned or recorded, and there is room. Whoever presses play has it for themselves within three seconds. What it had done by then it does not do again, also after it was killed: a minute of the film is lost at most.
- Nothing half done is ever handed out: not after a crash, not when a disk was full or gave only part of a film, not when the system ended ffmpeg together with the server, and not when the film was replaced in the middle. A film that was replaced before is not made either: its tracks may be other ones. At the places where it was broken off no picture is missing or there twice, and the sound does not click.
- It never takes more room than it was given, and leaves 5 GB free. A film goes when every device that ordered it has it, when nobody has fetched it for 14 days, and when the original is deleted or replaced, also one that is only half made. When it is turned off, no film is handed out any more and all of them go, also when the server ends in the middle of that.
- What hangs, such as an ffmpeg whose graphics do not answer, is ended after an hour or two, so that everything else has its turn.

**Check:** `tool/test_plugin.sh`, and `tool/test_plugin_in_jellyfin.py`, which orders, makes and loads films in real servers, kills them in the middle with ffmpeg or without, begins to watch, takes each right away at each of the three moments, fills a disk, and deletes and replaces a film whose order waits. Then once with a real library: order a film of two hours for the night with the graphics set in Jellyfin, watch something in between, and play the film to its end in the morning: picture and sound are together at the beginning and at the end.

### SRV-9: picking for several people

- People who sit in front of one device can have the server find a film or a series for them. Each of them comes in with their own sign-in, and nobody can bring in somebody else.
- What it proposes suits all of them: each may see it, by their libraries, age and tags, it is there with a poster, it is not longer than they want, and nobody has begun it. If only another version of a film is short enough, that one begins. Whoever has seen one version of a film has seen it, and whoever has seen any episode has begun the series. That is so at the moment in which a title is shown and again when they press play, whatever has changed until then.
- If one of them has a limit of time, nothing is longer than what they have left of the day, and what they watch together takes from it.
- For a series it says which episode begins: the first one that is there, specials aside. A series of which somebody may not see that one is not proposed.
- It says why, with a genre that all of them watch, and the rating. It never says who has seen something, who may not see it or whose limit counts, also when nothing is left.
- Not every evening begins with the same title. The next ten and the ten before come at once, also from 30,000 films.
- Once the title was seen to its end, it counts as watched for all of them, in every app. Whoever may not see it any more by then is left out, and so is whoever has left, at any time until then. Nothing else that is played there counts for the others: no other title, no version that is not for all of them, and nothing that was stopped before its end. Jellyfin shows only the one who plays it.
- It is over with another title, and nothing of it is kept but what counts as watched.
- What the client does with it is PPL-11.

**Check:** `tool/test_plugin.sh`, and `tool/test_plugin_in_jellyfin.py`, which has four people with other ages, tags and libraries choose together, with films in two versions, of which one is too long or lies where one of them may not look, a short film that is stopped halfway, and a series that one of them has begun. What an app asks is in [plugin/Everyfin/Picks/README.md](../plugin/Everyfin/Picks/README.md).

### SRV-10: Everyfin at the server's own address

- An administrator can have the server's own address lead to Everyfin, with one box on the page of the plugin. It is off from the start, and counts as soon as it is saved. The page says where Jellyfin's own page stays.
- Then whoever opens that address in a browser gets Everyfin: with and without a slash at its end, behind a proxy, and when the server is in a folder of its address.
- Everything else is as it was: `/web/` and all that is below it, so the dashboard, bookmarks, other plugins and signing in through others, and what Jellyfin leads somewhere by itself. Jellyfin's own apps for Android, iPhones, the Xbox and computers open the same address and get the page that they need.
- No browser keeps where the address led. Once the box is empty, everything is deleted or the plugin is taken off, it leads to Jellyfin's page again, without a restart. When the plugin does not run, the server does what it does without it. It also leads to Jellyfin's page as long as a part of the web app is missing, such as after an update that did not fit onto the disk.

**Check:** `tool/test_plugin.sh`, and `tool/test_plugin_in_jellyfin.py`, which does it with real servers and a browser. Then on a phone and a computer: turn it on, open the address of the server in a browser and in Jellyfin's own app, turn it off and open both again.

### SRV-11: who looks after whose home page

- An administrator can look after anyone's home page. On the plugin's page in the dashboard or through its API they can name any number of other people on this server to help one person. Nobody can be named for their own page.
- A helper gets only the names and account IDs of the people they look after. Each person can see the names of those chosen for them under "Who looks after my home page" in Settings. Only Settings asks for these names. The list follows changes the server reports while Settings is open. Someone else cannot tell whether the account they ask about exists.
- A change counts from the next question. Each person has their own revision, even after the last helper goes. An old copy cannot put anyone back. Disabling either account suspends the choice. A new account with the same name inherits nothing. Taking the plugin off or choosing "Delete what Everyfin keeps" removes all the choices.

**Check:** Run `tool/test_plugin.sh` and `tool/test_plugin_in_jellyfin.py`. Choose someone in the dashboard and through the API. Ask as the helper, the person and somebody else. As someone who only receives help, keep Settings open while a helper is added and removed. Let an old list of names arrive last. Take the helper off and try to put them back from an old tab. Try again with a disabled account and with a new one of the same name.

### SRV-12: the simple home page

- The plugin keeps six numbered places, a switch and the choice of subtitles (off, on or large) for each person. The person and those who look after their page can change one thing at a time. Somebody working from an old copy gets the newer page back. Taking the plugin off or choosing "Delete what Everyfin keeps" removes the pages.
- If one saved page is broken, the plugin keeps it under another name and logs a warning without the person's name. Only that person starts again with six empty places and the switch off. If the plugin cannot read the file or keep the broken copy, the page stays off. It refuses changes, asks the person to try again and reads the file again when next asked.
- A place can hold a title the person may see or Carry on. Each change of a place records who made it, when and up to 200 characters in plain text. The person knows what is new from whom until they open the place. Only they hear what they opened or watched. Anyone else without permission gets the same answer as for a missing page.
- Carry on follows the newest unfinished video outside the libraries, series and titles the person has left out. A film resumes and stays when watched. On Jellyfin 12 it resumes the last version played at its own position. A series starts with the next episode, a channel shows what is on now and goes live, music plays, pictures and books open. An empty place, a title gone or out of reach and the number zero all lead to Everything else.
- The app learns of the switch with its usual first question. It asks once for the page and once for all its titles. The server sends word of changes over the open line. Next time the six places stand at once. Kept titles appear only after the server has checked them together for the same person, even if their viewing restrictions have stayed the same.
- A helper can ask to start something now. The first of the person's own Everyfin apps in front to answer starts it just as a press on a place would, even over another film. An app asking for a PIN, a person or a sign-in does not answer. An app that loses the claim leaves a local choice alone. If the app goes out of sight, the person changes or the title disappears before the app can open it, nothing starts. Once opening begins, the usual rules for playing out of sight apply. A later choice wins, including Stop. The helper hears whether an app answered, nobody was there or the person cannot see or play the title. They can still open books and pictures when playback is off.

**Check:** Run `tool/test_plugin.sh`, `tool/test_plugin_in_jellyfin.py` and the core tests in `simple_home_test.dart`. Try the same page as the person, a helper, an administrator and somebody else. Make two changes at once and try a film the person cannot see. Open a place and compare the helper's answer before and after. Change a title's tag before opening the page again. Break one saved page, restart and check a second account. Lock a good file, try to change it, release it and check that all six places return without a restart. Try two tabs in front, both away and playback turned off. Let an earlier album load while both tabs answer. Change person or hide the app before it knows what to start. Hide it again while the film or its intro is loading and compare with a press on the same place. Ask twice for the same channel while it tunes in. Have two answers arrive in reverse order. Press Stop while an album loads. Start a series during a film. Leave a series and a library out, resume another version of a film and compare a channel with the guide.

### SRV-13: looking after a simple home page

- In Settings, "People I look after" comes just below "Simple home page" and opens the page straight away if there is just one person. An administrator can choose anyone else on the server and change who helps them. A person who looks after nobody has no such entry. Finding out takes no extra question at the start.
- On a phone, a tablet or a TV, a helper can choose any of the six places, put a title there, choose Carry on or empty it. They can turn the simple page on or off and choose subtitles. Search and the libraries are their own. They can also ask to start something now and hear if the TV is off, showing something else or the person cannot see the title. When an app answers, the helper hears that the title is on its way. Nothing shows what the person watches.
- On a TV the six places stand on the left, with the buttons and settings on the right. On an upright tablet the pictures fill the width above the buttons.
- More on a title offers "Put on somebody's home page" to helpers and people with their own simple page. They see which title would make room. A helper can send a few words with it. After saving they are back where they started. If somebody else got there first, the newer page appears and they can try again without typing anything again.
- When a helper is taken off, the next change or the next check while the page is in front tells them and takes them back.

**Check:** Run `apps/client/test/care_test.dart`. On a phone, a tablet and with a remote, try one person and several, a page of your own and an account without either. Change all six places from the page and from More. With a simple page of your own, hold OK on a film in Everything else. Change a place from another device before sending a note. Try starting a film with the TV on and off, then one the person may not see. Take the helper off with the page still open.

## New versions

### VER-1: hearing of one

- The client looks for new versions by itself, about once a day on every device. There is no switch for that, so the README says what is asked, how often, and what GitHub sees.
- It asks for one small file beside the newest release, without a sign-in, and in the same words from every device: nothing tells one device or person from another, not even the version that runs. Nothing is asked and nothing goes ahead over a way without encryption.
- That costs nothing at the start. The first question goes out once the home screen has been there for a while, and never while something plays. When nobody answers, nothing is said, and the next question is a day later.
- A new version is offered once, with what is new in it. "Later" holds until the next version, or for a week. The offer comes on the home screen alone, while nobody presses anything: never over a video, music, another page or the question who is watching. While nobody can see the client, such as behind another app or in standby, it neither asks nor offers, and whoever comes back to it has a few seconds to themselves first.
- On the screen of a car nothing is offered, because the client would close there and the questions of the system belong on the phone. The offer waits until the client is on the phone again. One that is open when the client goes over to the car closes there, and comes again on the phone. What is being fetched goes on arriving, and is installed only once somebody on the phone says so.
- Where the device takes the app only from a computer or a shop, as an iPhone and the TVs of Samsung and LG do, nothing comes up. A line beside the version in the settings says which one is out.
- "About Everyfin" says which version runs, when the client last looked and what it found, and has "Look for a new version now".
- A version for development never asks, and neither does one that a shop has installed.
- What goes to a shop is a version of its own (`FOR_SHOPS=yes`, the same for every system). The shop brings new versions, so nothing in it can look for them or install them, "About Everyfin" says nothing about them, and on Android it does not ask for the right to install. It does not know our own page for Chromecasts either, and takes Jellyfin's everywhere.
- On Android the copy from Google Play and the file from GitHub are the same app with the same signature, and with the same number when they were made of the same commit. So either goes over the other, as long as it is not older, and everybody stays signed in.

**Check:** put up a page with a newer version, and open the client five times within an hour: it asks for the file once. Press Later, and open it again: it is quiet. With Everyfin video, open the client on the car's screen while the offer is open on the phone, and once more while the new version is being fetched: nothing of it is on the car's screen and nothing is installed, and the phone asks again. Play a film for a day: nothing is asked and nothing comes up. Do the same without internet. Read what goes over the line: there is nothing of the device, the person or the server in it. Put a version for shops on an Android phone: under "Install unknown apps" in its settings the app is not there, and "About Everyfin" has no line about new versions. Sign in with an older file from GitHub, install the copy from Google Play over it, then the file of the same version: each time it opens, and the person is still there.

### VER-2: installing one on Android

- "Install" fetches the file in the background and says how far it is. Whoever goes on meanwhile is asked again once it is there, and so is everybody where a film or music has begun by then, also one that somebody sent from their phone.
- Right before that it asks once more which version is the newest. One that was withdrawn since the client last looked is not installed, because Android never goes back to an older one. One that has come since is fetched instead.
- Everyfin video (CAR-7) looks for new versions as well, for itself. Neither of the two apps ever takes the file of the other, and a copy of 0.5.0 with a car's screen in it gets the usual one (CAR-8).
- Nothing goes to the system before the free room was looked at, and the size, the checksum, the name of the app, its version and its signature are as they should be.
- The first time, Android wants the owner to allow it. The client says what to press there, opens that page, and goes on by itself when somebody comes back, also where Android ends the client for that. Android 7.1 knows only one switch for all apps, so there the client says as well to turn it off again afterwards.
- Whoever comes back from there within 15 minutes, or from the question of the system, is not asked for a PIN, or who is watching. When neither hid the client, going away counts as usual (PPL-1).
- From Android 12 on, the system does not ask a second time. Before that it does. In both cases nothing is installed without somebody having pressed "Install".
- Everybody is still signed in after that, and the file is gone. Where Android allows it, the client opens again by itself. Android 10 and newer do not, so it says beforehand that somebody may have to open it.
- When it does not work, one sentence says why and what helps: no internet, no room, a wrong file, a version that was withdrawn, a copy that somebody else has signed, a system that is too old, or a no to the question of the system. It is not tried again by itself. After a loss of power it is offered once more.

**Check:** with an older version, a newer one on a page, and somebody signed in, go all the way: allow it, come back, install, open it: the new version runs and the person is there. Then break the line halfway, fill up the disk, put up a file that was signed with another key and one that is not what the page says, take the new version off the page after it was offered, say no when the system asks, and take away the power in the middle: a sentence each time, and the old version goes on working.

### VER-3: on a computer

- On Windows with a copy from Setup, on a Mac with the download and on Linux with an AppImage, "Install" fetches the new version and shows how far it has come, as on Android. If you stay with it, Everyfin closes and opens again by itself. Everybody stays signed in. There is no other question and Windows never has to restart.
- On Windows the app closes as with its own button before Setup starts. If Setup cannot start or fails, the earlier copy opens again and offers another try. Starting Everyfin during the update still leaves just one copy open. If Windows shuts down while files are being replaced, the next sign-in puts the earlier copy back without opening it. If you run Setup yourself before then, the version you install stays.
- If you carry on meanwhile, or a film, music, live TV or a download is under way on this computer, it waits for another press on "Install" when that has finished. The same goes for an FCast receiver, from the moment you connect to it until you let it go. If a phone or a helper asks for a film during the update, even to play next or last, you have to press again. That holds from the moment it asks, while the titles are still on their way.
- Only a complete file of the right size and checksum, made for this processor, can take the place of the one that started. On Windows the installer must be for Everyfin and the version offered.
- An AppImage and the Mac app keep their name and place. All of it changes at once. If someone has replaced the file meanwhile, Everyfin says so and leaves it alone. The earlier copy stays beside it until the new one shows the home page, the choice of people or the page for signing in. Saved tabs or places alone do not count. If the rows or six places fail to load, the earlier copy stays until trying again works. If the server is out of reach, the page of downloaded films or the page for finding the server again counts. If the page fails to open, the earlier copy stays.
- On a Mac the app inside the image has to be the promised version of Everyfin, signed by the same team, unchanged and fit for this Mac. The window comes back in its place and the icon stays in the Dock. Other people on the Mac can still open a shared copy. Everyfin puts the image away even when the installation fails. If the image is busy, it tries again at the next press or start.
- The Windows zip and other Linux copies offer "Open the download page". So do an AppImage and the Mac app where the file or its folder is read-only, or where the disk cannot keep a folder private or exchange two names at once. On Linux that also goes for an unpacked AppImage and one that Gear Lever or AppImageLauncher looks after. On a Mac it goes for a copy still on the disk image, one that macOS opened in a temporary place and one without our release signature. A new Mac copy also offers the page while it still needs the earlier copy beside it.
- On a Mac the copy for TestFlight and the shop never looks for new versions or offers a download.
- The Linux packages, the Mac copy installed by Homebrew and the Windows copy from Scoop leave new versions to the package manager. They never look for one or offer a download.
- On Debian, Ubuntu, Fedora, openSUSE and Arch Everyfin comes from our own repository with the command of that system, and so do new versions. A package that was changed on its way is refused, and nothing of it stays behind when it is removed. `tool/test_packages.sh` tries all of that on each of them.

**Check:** install Everyfin with Setup on Windows. Rename the AppImage on Linux and the app on a Mac. On each, sign in, change a setting and install a newer version with one press. Check the version, setting and sign-in after it opens. On the Mac check the Dock, the place of the window, that only one copy runs and that the app has the same permissions as a fresh copy from the image. Start a channel from a phone during the fetch and try again with a download. Have the phone ask for a film now, next and last, each time holding back the titles until the update is ready. Try connecting to FCast and playing there. Nothing stops and Install comes back when you let go. A Chromecast and a film playing in another app carry on through the restart. Break the connection, fill the disk, change a byte, replace the running file and interrupt the fetch. The running version stays open and no part of the download stays after the next start. On Windows try a different installer, make Setup fail while unpacking and stop it from starting at all. Check that one copy of the old version is open each time, still signed in, and that you can try again. Stop the helper while Setup unpacks. Check that both parts of Setup stop too. Run the repair at sign-in twice. Nothing opens by itself and all the earlier files are back. Repeat, installing the new version by hand before the repair. Check that all its files stay and it opens, still signed in. Start it a second time during the update and check that only one copy of the new version is open. On the Mac try an image that cannot open and one each with another signature, app, version, processor and a need for a newer macOS. The old one stays and no image stays open. Interrupt the copy out of the image and check again at the next start. Keep the image busy through a second press, then let it go and check that the next start puts it away. On Linux and the Mac replace the file just after the switch and check that both the replacement and the earlier version stay. On the Mac check that the replacement can still fetch another update. Change a framework between the two signature checks and see the earlier copy put back. Replace the executable during the last check and see both copies stay. Open with saved libraries and delay the answer. Let the libraries arrive and make all rows fail. The earlier copy stays until Try again brings the rows back. Break the page and check that the earlier copy still runs. Go offline and check that it goes once the offline page opens. Try an unpacked AppImage, a read-only file and folder, a disk without private folders or file exchange, a folder that takes too long to check, Gear Lever, AppImageLauncher and a Windows zip both beside an installed copy and in the folder of a removed one. On a Mac try opening it on the image, in the temporary place, in a folder only an administrator may write and without a release signature. The page opens in the browser. In development builds, the Mac shop and TestFlight builds and the copies from Homebrew, Scoop and the Linux package managers, open About and leave the home screen open. There is no button or offer and no request for `newest.json`.
