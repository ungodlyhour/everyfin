// What the settings change for a person, the way to the server and the films, and what the server says by itself.
import assert from 'node:assert/strict';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serveSimple } from './simple_server.mjs';
import { enter } from './typing.mjs';

const person = { PrimaryImageTag: 'try', Name: 'Alex' };
let isAdministrator = false, current = 'films';
const sent = [];
const it = await serveSimple(process.env.LIGHT_BUILD, {
  on: false,
  features: { subtitles: { on: true, v: [1] }, downloads: { on: true, v: [1], from: '01:00', to: '07:00' } },
  reply({ path, search, method, body, headers, send, json, server }) {
    if (path === '/Users/Me') {
      server.answer({ method, path, search, body, headers: new Headers(headers) }).then(({ json: found }) => {
        const Policy = { ...found.Policy, IsAdministrator: isAdministrator };
        const { PrimaryImageTag: _, ...others } = found;
        json({ ...others, ...person, Policy, Configuration: { ...found.Configuration, AudioLanguagePreference: 'ger' } });
      });
      return true;
    }
    if (path === '/UserImage' && method === 'DELETE') {
      sent.push('picture');
      delete person.PrimaryImageTag;
      return send(204), true;
    }
    if (path === '/Users/Password') {
      if (!body.ResetPassword && body.CurrentPw !== current) return send(403, JSON.stringify("Invalid user or password entered.")), true;
      sent.push(body.ResetPassword ? 'no password' : body.NewPw);
      return send(204), true;
    }
    if (path === '/QuickConnect/Enabled') return json(true), true;
    if (path === '/QuickConnect/Authorize') {
      const asked = new URLSearchParams(search);
      sent.push(`${asked.get('code')} for ${server.people.find(one => one.Id === asked.get('userId')).Name}`);
      return asked.get('code') === '111111' ? json(true) : send(404), true;
    }
    if (path === '/Users') return json(server.people.map(({ Id, Name }) => ({ Id, Name }))), true;
    if (path !== '/Localization/Cultures') return false;
    json([['German', 'ger', 'de'], ['French', 'fre', 'fr'], ['English', 'eng', 'en']].map(([DisplayName, ThreeLetterISOLanguageName, TwoLetterISOLanguageName]) =>
      ({ Name: DisplayName, DisplayName, ThreeLetterISOLanguageName, TwoLetterISOLanguageName, ThreeLetterISOLanguageNames: [ThreeLetterISOLanguageName] })));
    return true;
  },
});
const { origin } = it.server;
const page = await openBrowser(process.env.BROWSER, origin, { early: it.signIn(['Alex', 'Sam']) });
const { all, press, rest, run, see, gone, text, type, wait, says } = handsOn(page);
const lit = async () => (await text('.selected')) ?? '';
const isLit = start => wait(async () => (await lit()).startsWith(start));
const say = (MessageType, Data = {}) => it.lines.forEach(line => line.say({ MessageType, Data }));
const names = () => all('.setting .option-label');

async function reach(name) {
  for (let i = 0; i < 24 && !await run("document.querySelector('.setting').matches('.selected')"); i++) await press('Up');
  for (let i = 0; i < 24 && !(await lit()).startsWith(name); i++) await press('Down');
  assert.ok((await lit()).startsWith(name), `${name} and not ${await lit()}`);
}

/** Goes to the page with this name from wherever the remote is among the settings. */
async function open(name) {
  if (!await run("!!document.querySelector('.setting-name.selected')")) await press('Escape');
  await see('.setting-name.selected');
  const all = await run("Array.from(document.querySelectorAll('.setting-name'), one => one.innerText.trim())");
  const steps = all.indexOf(name) - await run("Array.from(document.querySelectorAll('.setting-name')).findIndex(one => one.matches('.selected'))");
  await press(...Array(Math.abs(steps)).fill(steps < 0 ? 'Up' : 'Down'));
  await press('Enter');
  await see('.setting.selected');
}

async function checkOwn() {
  await open('Profile');
  assert.deepEqual((await names()).slice(0, 3), ['Change password', 'Remove password', 'Remove picture']);

  await reach('Remove picture');
  await press('Enter');
  await see('.question .selected');
  assert.equal(await text('.question-title'), 'Remove your picture?');
  assert.equal(await lit(), 'Cancel', 'The remote starts on what changes nothing');
  await press('Right', 'Enter');
  await gone('.question');
  await wait("!document.querySelector('.navigation .avatar img') && !document.querySelector('.profile .avatar img')");
  await see('.setting.selected');
  assert.ok(!(await names()).includes('Remove picture'));
  assert.deepEqual(sent, ['picture']);

  await open('Profile');
  await reach('Remove password');
  await press('Enter');
  await see('.question .selected');
  await press('Right', 'Enter');
  await wait(async () => (await text('.question-title')) === 'Your password was removed');
  await press('Enter');
  await isLit('Remove password');
  assert.deepEqual(sent, ['picture', 'no password']);

  // Nobody loses theirs by going on too soon.
  await open('Profile');
  await reach('Change password');
  await press('Enter');
  const hands = { press, type, see };
  await enter(hands, 'old');
  await says('New password');
  await enter(hands, '');
  await says('Enter a new one. To have none, choose Remove password.');
  await enter(hands, 'new');
  await says('New password once more');
  await enter(hands, 'other');
  await says('Those two were not the same.');
  await enter(hands, 'new');
  await enter(hands, 'new');
  await says("That wasn't your password.");
  await press('Escape');
  await isLit('Change password');

  // The server tells of it when somebody has another name or face, whoever has changed that.
  Object.assign(person, { Name: 'Alexandra', PrimaryImageTag: 'new' });
  say('UserUpdated');
  await wait("!!document.querySelector('.navigation .avatar img')");
  await wait(async () => (await text('.profile .type-title')) === 'Alexandra');

  await press(...Array(9).fill('Down'));
  await press('Enter');
  await wait(async () => (await text('.question-title')) === 'Sign out Alexandra?');
  await press('Escape');
  await isLit('Sign out');
  console.log('Somebody can go without a picture and a password, and is asked before they go');
}

async function checkPlace() {
  await open('Server');
  assert.deepEqual(await names(), ['Speed', 'Server address', 'Add another address']);
  await reach('Add another address');
  await press('Enter');
  await see('.typing .selected');
  assert.equal(await text('.typing .field'), '');
  const other = origin.replace('127.0.0.1', 'localhost');
  await enter({ press, type, see }, other);
  await see('.setting.selected');
  assert.deepEqual((await names()).slice(0, 4).sort(), ['Add another address', 'Speed', origin, other].sort());
  await says('In use now');
  await reach(other);
  await press('Enter');
  await wait(async () => (await text('.question-title')) === 'Remove this address?');
  await press('Enter');
  await wait(async () => (await names()).includes('Server address'));
  assert.ok((await text('.setting-pane')).includes(origin));

  // Whoever runs the server reads what our plugin does there.
  isAdministrator = true;
  sent.length = 0;
  say('UserUpdated');
  await wait(async () => (await names()).includes('Subtitles without waiting'));
  assert.match(await text('.setting-pane'), /from 1:00 to 7:00|from 01:00 to 07:00/);
  await reach('Subtitles without waiting');
  await press('Enter');
  await see('.question .selected');
  assert.match(await text('.question-detail'), /Dashboard/);
  await press('Enter');
  await isLit('Subtitles without waiting');
  isAdministrator = false;
  say('UserUpdated');
  await wait(async () => !(await names()).includes('Subtitles without waiting'));
  console.log('A server can have two addresses, and says what it does');
}

/** Up from the first line leads on to what is above it, also where there is only something to read. */
async function checkAbove() {
  await open('Home');
  await press('Up');
  await see('.navigation .selected[data-settings]');
  await press('Down');
  await see('.setting-name.selected');
  await open('Home');
  await reach('Rows');
  await press('Enter');
  await see('.alone .setting.selected');
  const first = await lit();
  await press('Up');
  await see('.alone .corner.selected');
  await press('Down');
  assert.equal(await lit(), first);
  await press('Enter');
  await see('.library-options .selected');
  assert.ok((await all('.library-options .option-label')).includes('Continue reading'), 'Every row can be put there');
  await press('Escape');
  await gone('.library-options');
  await press('Escape');
  await isLit('Rows');

  await open('About Everyfin');
  await reach('Privacy');
  await press('Enter');
  await see('.alone .about-text');
  await press('Up');
  await see('.alone .corner.selected');
  await press('Enter');
  await see('.who .selected');
  await press('Escape', 'Escape', 'Escape');
  await isLit('Privacy');
  console.log('Up from a page of the settings leads to the places or to the face');
}

async function checkPlayback() {
  await open('Playback');
  await wait(async () => /Preferred audio language\s*German/.test(await text('.setting-pane')));
  await reach('Converting videos');
  await press('Enter');
  await see('.alone .setting.selected');
  await press('Enter');
  await see('.library-options .selected');
  assert.deepEqual(await all('.library-options .option-label'), ['As in the file', '4K', '1080p', '720p', '480p', '360p']);
  await press('Down', 'Down', 'Enter');
  await gone('.library-options .selected');
  assert.match(await lit(), /^Largest picture\s*1080p/);
  await press('Escape');
  await isLit('Converting videos');
  await press('Down', 'Enter');
  await see('.story .story-format');
  assert.match(await text('.story'), /^What this TV can play[^]*Video[^]*Up to \d+ × \d+[^]*Audio/);
  await press('Escape');
  await isLit('What this TV can play');

  await reach('Other audio languages');
  await press('Enter');
  await see('.alone .setting.selected');
  assert.deepEqual(await names(), ['Second language', 'Third language', 'Fourth language']);
  assert.match(await text('.setting-text'), /without audio in German/);
  await press('Enter');
  await see('.library-options .selected');
  const choices = await all('.library-options .option-label');
  assert.equal(choices[0], 'No preference');
  await press(...Array(choices.indexOf('French')).fill('Down'), 'Enter');
  await wait(async () => /^Second language\s*French/.test(await lit()));
  await press('Escape');
  await wait(async () => /^Other audio languages\s*French/.test(await lit()));
  console.log('Everyone can say what the server makes, and which other languages do');
}

/** What the server says of itself stands in the corner. */
/** Another device is let in by its code, and by whoever looks after the server also as somebody else. */
async function checkCode() {
  isAdministrator = true;
  sent.length = 0;
  say('UserUpdated', { Id: it.server.people[0].Id });
  await open('Profile');
  await wait(async () => !(await names()).includes('Remove password'));
  await reach('Sign in another device');
  await press('Enter');
  await see('.approval .button.selected');
  assert.equal(await lit(), '1');
  await press(1, 2);
  assert.deepEqual(await all('.digit'), ['1', '2', '', '', '', '']);
  await press('Down', 'Down', 'Right', 'Down');
  assert.equal(await lit(), 'Delete');
  await press('Enter');
  assert.deepEqual(await all('.digit'), ['1', '', '', '', '', '']);
  await press(2, 3, 4, 5, 6);
  await wait(async () => (await text('.digits-message.wrong'))?.startsWith("That code doesn't work"));
  assert.deepEqual(await all('.digit'), Array(6).fill(''));

  await press('Down', 'Enter');
  await see('.drawer .selected');
  assert.match(await lit(), /^Alex/);
  await press('Down', 'Enter');
  assert.match(await lit(), /For Sam$/);
  await press('Up', ...Array(3).fill('Up'));
  assert.equal(await lit(), '2', 'The key above it');
  await press('Up');
  await see('.corner.selected');
  await press('Down', 'Left', ...Array(6).fill('Enter'));
  await says('signing in as Sam');
  assert.deepEqual(sent, ['123456 for Alex', '111111 for Sam']);
  await press('Enter');
  await isLit('Sign in another device');
  console.log('A device is let in by its code, also as somebody else');
}

async function checkNotices() {
  say('ServerRestarting');
  await wait(async () => (await text('.recording-notice')) === 'Your server is restarting');
  console.log('The server says when it goes');
}

try {
  await see('.home .card.selected');
  await wait(() => it.lines.size === 1);
  await press('Up', 'Left', 'Left', 'Left', 'Left');
  for (let i = 0; i < 16 && !await run("!!document.querySelector('.navigation .selected[data-settings]')"); i++) await press('Right');
  await press('Enter');
  await see('.setting-name.selected');
  await checkOwn();
  await checkPlace();
  await checkAbove();
  await checkPlayback();
  await checkCode();
  await checkNotices();
  assert.deepEqual(page.problems, []);
} catch (error) {
  if (process.env.LIGHT_SHOTS) await page.shoot(`${process.env.LIGHT_SHOTS}/settings-problem.png`);
  console.error(page.logged.slice(-6).join('\n'));
  throw error;
} finally {
  await page.close();
  it.server.close();
}
