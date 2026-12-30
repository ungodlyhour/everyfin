part of 'pages.dart';

const _watchStyle = r'''
.watch [hidden], .watch .button:empty, .watch-message .name:empty, .captions div:empty { display: none; }
.transport {
  position: absolute; left: 0; right: 0; bottom: 0;
  background: linear-gradient(transparent, rgba(4,8,14,.84) 40%, #05080e);
  padding: 140px 84px 54px;
}
.watch-title, .readout, .options { display: flex; align-items: center; }
.watch-title { justify-content: space-between; }
.watch-title .name { font-size: 46px; font-weight: 700; }
.ending, .length { color: #d0d6df; white-space: pre; margin-left: 18px; }
.rail { position: relative; height: 10px; margin: 25px 0; border-radius: 5px; background: #636a75; }
.elapsed { height: 100%; border-radius: inherit; background: #6fe0cf; }
.marker { position: absolute; top: 50%; }
.marker::after { content: ""; position: absolute; top: -13px; left: -13px; width: 26px; height: 26px; background: white; border-radius: 50%; }
.bubble {
  position: absolute; bottom: 115px; transform: translateX(-50%);
  border-radius: 14px; background: #101620; padding: 6px; text-align: center;
}
.tile { margin: auto; width: 320px; border-radius: 10px; overflow: hidden; }
.aim { padding: 8px 20px; font-weight: 700; white-space: pre; }
.state { width: 24px; height: 32px; border-left: 9px solid; border-right: 9px solid; margin-right: 22px; }
.state.paused { border: 17px solid transparent; border-left: 26px solid; width: 0; height: 0; margin-right: 3px; }
.place { font-size: 34px; font-weight: 600; }
.watch-note { margin: 0 30px; color: #6fe0cf; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.options { margin-left: auto; flex: none; }
.options::before { content: ""; transform: rotate(45deg); width: 13px; height: 13px; border: solid #6fe0cf; border-width: 0 4px 4px 0; margin: -6px 15px 0 0; }
.options .button { padding: 16px 24px; margin-left: 12px; font-size: 27px; }
.drawer {
  position: absolute; top: 0; bottom: 0; right: 0; width: 680px;
  background: rgba(7,11,18,.97); padding: 86px 52px;
}
.drawer .name { margin: 0 20px 36px; font-size: 42px; }
.drawer .clip { overflow: hidden; height: 774px; }
.drawer .button { height: 78px; margin-bottom: 8px; padding: 20px 25px; }
.drawer .chosen::before { content: ""; display: inline-block; width: 14px; height: 14px; border-radius: 50%; margin: 0 16px 4px 0; background: #6fe0cf; }
.drawer .chosen.selected::before { background: #067465; }
.has-list .transport, .has-list .watch-info { display: none; }
.captions { position: absolute; left: 84px; right: 84px; top: 55px; bottom: 62px; text-align: center; white-space: pre-line; line-height: 1.18; }
.captions div { position: absolute; left: 50%; transform: translateX(-50%); width: max-content; max-width: 100%; padding: 0 12px; overflow-wrap: break-word; }
.has-bar .captions { bottom: 290px; }
.has-offer .captions { bottom: 155px; }
.has-bar.has-offer .captions { bottom: 390px; }
.winding .captions { bottom: 530px; }
.has-list .captions { right: 720px; bottom: 62px; }
.offer { position: absolute; right: 84px; bottom: 56px; max-width: 1150px; }
.has-bar .offer { bottom: 288px; }
.watch-message { position: absolute; top: 43%; left: 50%; transform: translate(-50%, -50%); text-align: center; }
.watch-message .name { white-space: normal; padding: 20px 32px; border-radius: 15px; background: #171c26; }
.watch-message .button { display: inline-block; margin-top: 24px; }
.watch-info { position: absolute; left: 72px; top: 56px; padding: 24px 30px; font-size: 24px; white-space: pre; background: rgba(5,8,14,.88); border-radius: 14px; }
.watch-info::first-line { color: #6fe0cf; font-weight: 700; line-height: 1.75; }
''';
