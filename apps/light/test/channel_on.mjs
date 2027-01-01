// A channel that is on, and everything that lies over it or over the pages of Live TV.
import assert from 'node:assert/strict';
import { walk } from './menus_walk.mjs';

let release;
const late = new Promise(resolve => { release = resolve; });
await walk('Live TV finds its place in the bar also while a menu is over Home', async app => {
  const { all, goToPlace, openMenu, press, rest, see } = app;
  assert.ok(!(await all('.navigation .button')).includes('Live TV'));
  await openMenu();
  release();
  await rest(500);
  await press('Escape');
  await goToPlace('Live TV');
  await see('.guide .live-cell.selected');
}, {
  reply({ path, search, headers, json, server }) {
    if (path !== '/LiveTv/Channels') return false;
    late.then(() => server.answer({ method: 'GET', path, search, headers: new Headers(headers) })).then(answer => json(answer.json));
    return true;
  },
});

const sound = (Index, Language, LocalizedLanguage, Codec) =>
  ({ Type: 'Audio', Index, Language, LocalizedLanguage, Codec, Channels: 2, ChannelLayout: 'stereo' });
const words = (Index, Language, LocalizedLanguage, Codec) =>
  ({ Type: 'Subtitle', Index, Language, LocalizedLanguage, Codec, IsTextSubtitleStream: true, IsExternal: true, SupportsExternalStream: true });

await walk('The tracks of what plays begin with the languages of this person, and two of one name say how they differ', async app => {
  const { all, find, goTo, it, press, see, wait } = app;
  const source = Object.assign(it.titles('Spring').Source, { DefaultAudioStreamIndex: 2 });
  source.MediaStreams = [
    ...source.MediaStreams.filter(({ Type }) => Type === 'Video'),
    sound(1, 'fre', 'French', 'aac'), sound(2, 'eng', 'English', 'aac'), sound(3, 'fre', 'French', 'ac3'),
    words(4, 'fre', 'French', 'srt'), words(5, 'eng', 'English', 'srt'), words(6, 'eng', 'English', 'ass'),
  ];
  // It begins with what has the number 1.
  await app.run(`tv.getTotalTrackInfo = () => [{ type: 'VIDEO', index: 0, extra_info: '{}' }, ...[['fr', 2], ['en', 1], ['fr', 3]].map(([language, index]) =>
    ({ type: 'AUDIO', index, extra_info: JSON.stringify({ language, fourCC: 'AACL', channels: '2' }) }))]`);
  const lines = async () => (await all('.drawer .button')).map(line => line.split('\n'));
  await goTo('Continue watching');
  await find('Right', 'Spring');
  await press('Enter');
  await see('.detail .play.selected');
  await press('Enter');
  await wait('tv.state === "playing"');
  await press('Down');
  await see('.options .audio.selected');
  await press('Enter');
  await see('.drawer .selected');
  assert.deepEqual(await lines(), [['English, stereo'], ['French, stereo', 'AAC'], ['French, stereo (2)', 'AC3']]);
  await press('Escape', 'Right', 'Enter');
  await see('.drawer .selected');
  assert.deepEqual(await lines(), [['Off'], ['English', 'SRT · In a file of its own'], ['English (2)', 'ASS · In a file of its own'], ['French']]);
}, { onTv: true });
