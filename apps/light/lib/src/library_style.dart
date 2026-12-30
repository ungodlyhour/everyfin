part of 'pages.dart';

const libraryStyle = '''
.home .bar { max-width: 1400px; overflow: hidden; }
.bar .button { flex: none; max-width: 320px; }
.button.on { background: #20514c; color: #8ef6e4; }
.button.selected { background: white; color: #000; }
.tools { position: absolute; top: 42px; left: 84px; right: 84px; display: flex; align-items: center; }
.tools .name { margin-right: auto; }
.tools .button { margin-left: 15px; padding: 18px 24px; flex: none; }
.count { margin-left: 25px; color: #9ba6b8; white-space: nowrap; }
.grid { position: absolute; left: 65px; right: 130px; top: 140px; bottom: 70px; overflow: hidden; }
.grid .track { margin: 10px 0 0 19px; }
.alphabet { position: absolute; top: 142px; right: 67px; width: 56px; text-align: center; }
.letter { font: 600 24px/31px Figtree, sans-serif; color: #b2bfd2; }
.letter.selected { background: white; color: black; border-radius: 9px; }
.library .empty { background: #171c26; border-radius: 15px; }
.empty:not(:empty) { padding: 20px; }
.empty.selected { box-shadow: 0 0 0 5px white; }
.search .field { position: absolute; left: 84px; top: 40px; width: 1752px; white-space: nowrap; overflow: hidden; }
.keyboard { position: absolute; top: 150px; left: 84px; width: 635px; }
.key-row { display: flex; }
.key-row .button { flex: 1; text-align: center; margin: 0 12px 12px 0; padding: 18px 4px; }
.search .viewport { left: 760px; right: 60px; }
.search .empty { left: 68%; }
.album-info, .tracks, .listening .cover, .record, .controls { position: absolute; top: 90px; left: 112px; width: 520px; }
.album .cover, .listening .cover { width: 500px; height: 500px; margin-bottom: 30px; }
.tracks { left: 720px; width: 1080px; }
.song { position: absolute; width: 100%; padding: 18px 140px 18px 30px; }
.length { position: absolute; right: 30px; }
.music-strip { position: absolute; bottom: 18px; right: 84px; max-width: 900px; padding: 12px 30px; font-size: 25px; background: #253b4a; }
.listening, .black { position: absolute; top: 0; left: 0; right: 0; bottom: 0; background: black; }
.listening .cover { width: 625px; height: 625px; }
.record { left: 832px; width: 980px; }
.record .heading { font-size: 52px; margin-bottom: 20px; max-height: 116px; overflow: hidden; }
.time, .sung { color: #6fe0cf; }
.controls { top: 840px; display: flex; width: 1700px; justify-content: center; }
.controls .button { margin: 0 9px; }
.verses { margin-top: 52px; }
.verse { height: 56px; font-size: 34px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.reading { background: #263143; }
.moving { position: absolute; width: 650px; color: #9ba6b8; }
.place-0 { top: 16%; left: 9%; }
.place-1 { bottom: 25%; right: 10%; }
.place-2 { top: 30%; right: 15%; }
.place-3 { bottom: 18%; left: 14%; }
''';
