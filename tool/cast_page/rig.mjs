// The page in a browser on a pretended Chromecast, with a real server behind a door.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { openBrowser, sleep } from './browser.mjs';
import { openDevice } from './device.mjs';
import { openDoor } from './door.mjs';
import { openSite } from './site.mjs';

/** An example of everything that the app and the page say to each other. The app is tried with the same ones. */
export const words = JSON.parse(readFileSync(new URL('../cast_page_words.json', import.meta.url), 'utf8'));
const [SITE, DOOR] = [18977, 18978];
const SECOND = 1000;
/** What the PC may take for something on a bad day. */
const PATIENCE = 60 * SECOND;
/** What the browser of a TV with high contrast says to Google's script: it knows the film, and nothing of its screen. */
const claims = `{
  const known = /hvc1|hev1/;
  const [isKnown, find] = [MediaSource.isTypeSupported.bind(MediaSource), navigator.mediaCapabilities.decodingInfo.bind(navigator.mediaCapabilities)];
  MediaSource.isTypeSupported = (type) => known.test(type) || isKnown(type);
  navigator.mediaCapabilities.decodingInfo = async (wish) =>
    known.test(JSON.stringify(wish)) ? { supported: true, smooth: true, powerEfficient: true } : find(wish);
}`;

/** A device ends the page when that closes its window, and a browser refuses. So here it only shows. */
const ending = 'window.close = () => { window.isEnded = true; };';

/** [account] is what tool/test_server/start.py has written. [safety] is there when Google's own script is to be tried. */
export async function openRig({ browser, account, safety, facts, isBright = false }) {
  const id = `cast-page-${process.pid}`;
  const sign = (client) => ({
    Authorization: `MediaBrowser Client="${client}", Device="${id}", DeviceId="${id}-test", Version="1", Token="${account.token}"`,
  });
  const ask = async (path, { client = 'test-cast-page' } = {}) => {
    const answer = await fetch(account.url + path, { headers: sign(client) });
    return answer.ok ? answer.json() : Promise.reject(new Error(`${answer.status} ${path}`));
  };
  const { Id: user } = await ask('/Users/Me');
  const { Items: library } = await ask(`/Items?userId=${user}&recursive=true&includeItemTypes=Movie,Episode,Audio&fields=MediaSources`);

  const plays = isBright ? ['avc1', 'mp4a', 'hvc1'] : undefined;
  const address = `${safety ? 'https' : 'http'}://127.0.0.1:${SITE}/cast/`;
  const opened = [];
  const keep = (it) => opened.push(it) && it;
  // Whatever stays open has every test after this one fail, and keeps the program from ending.
  const close = () => Promise.allSettled(opened.splice(0).map((it) => it.close()));
  const openAll = async () => [
    keep(await openSite(SITE, safety ? { safety } : { stand: fileURLToPath(new URL('google.js', import.meta.url)) })),
    keep(await openDoor(DOOR, account.url)),
    keep(await openDevice({ facts: { is_hdr_supported: isBright, plays, ...facts } })),
    keep(await openBrowser(browser, address, { early: isBright ? ending + claims : ending })),
  ];
  const [, door, device, page] = await openAll().catch((problem) => close().then(() => Promise.reject(problem)));

  const wait = async (what, find, patience = PATIENCE) => {
    for (const end = Date.now() + patience; Date.now() < end; await sleep(50)) {
      const found = await find();
      if (found) return found;
    }
    const { items, streams, ...last } = device.states.pop() || {};
    const log = page.problems.concat(page.logged).slice(-3).join('; ');
    throw new Error(`${what} never happened. The page says ${JSON.stringify(last)}, and its log ${log}`);
  };
  const text = (element) => page.run(`document.getElementById('${element}').textContent`);

  const state = (is, patience) =>
    wait(is, () => {
      const said = device.states.pop();
      return said && is(said) && said;
    }, patience);
  await state(({ phase }) => phase === 'ready').catch((problem) => close().then(() => Promise.reject(problem)));

  return {
    account,
    door,
    device,
    page,
    ask,
    user,
    wait,
    text,
    find: (name) => library.find(({ Name }) => Name === name) || library.find(({ SeriesName }) => SeriesName === name),
    findAll: (series) => library.filter(({ SeriesName }) => SeriesName === series),
    /** Completes with the last that the page has said, as soon as [is] is true of it. */
    state,
    /** What the server knows of what plays here. */
    async session() {
      const [found] = (await ask(`/Sessions?deviceId=${id}`)).filter(({ Client }) => Client === 'Everyfin Chromecast');
      return found;
    },
    play(titles, { at = 0, index = 0, autoplay = true, ...more } = {}) {
      const { media, customData } = words.app.LOAD;
      const items = titles.map(({ Id }) => Id);
      const server = { address: door.address, user };
      return device.order('LOAD', {
        autoplay,
        currentTime: at,
        credentials: account.token,
        media: { ...media, contentId: items[index] },
        customData: { ...customData, run: 'first', server, device: { ...customData.device, id }, items, index, tracks: {}, ...more },
      });
    },
    /** Orders for these tracks have all that are to be on, also those that stay. */
    choose: ({ audio, subtitle }) => device.order('EDIT_TRACKS_INFO', { activeTrackIds: [audio, subtitle].filter((id) => id >= 0) }),
    /** What the player says to whoever asks for its list of titles. */
    async list(...itemIds) {
      const asked = device.press('QUEUE_GET_ITEMS', { itemIds });
      const isAnswer = ({ data }) => data.type === 'QUEUE_ITEMS' && data.requestId === asked;
      const { data } = await wait('the list of titles', () => device.heard.find(isAnswer));
      return data.items.map(({ media, customData }) => ({ contentId: media.contentId, customData }));
    },
    /** Waits until the film is seen to go on from [at], and not only to stand there. */
    async moves(at, within = 15) {
      return wait(`playing from ${at}`, async () => {
        const place = await page.run('cast.framework.CastReceiverContext.getInstance().getPlayerManager().getCurrentTimeSec()');
        return place > at + 0.3 && place < at + within && { place };
      });
    },
    isEnded: () => page.run('window.isEnded === true'),
    /** Whether the device that the token was made for still has the name that `ask` has given it. */
    async isNamed() {
      const { Items: devices } = await ask('/Devices', { client: 'Chromecast' });
      return devices.some(({ Name }) => Name === id);
    },
    /** Every place where the token of somebody could turn up. */
    async findLeaks() {
      const kept = await page.run('JSON.stringify([Object.entries(localStorage), Object.entries(sessionStorage), document.cookie, location.href])');
      const places = { asked: page.asked, logged: page.logged, kept: [kept], said: device.heard.map((it) => JSON.stringify(it)) };
      return Object.entries(places).flatMap(([name, all]) => all.filter((it) => it.includes(account.token)).map((it) => `${name}: ${it}`));
    },
    close,
  };
}
