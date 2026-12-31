// Opens the plugin's page in Jellyfin's dashboard and uses it, as an administrator would. For tool/test_plugin_in_jellyfin.py:
//   node plugin_page.mjs <browser> <server> <token> <user> <version> [--features]
// With --features the plugin has those of the tests as well. Then everything is deleted at the end. PICTURES=<folder> keeps how it looked.
import assert from 'node:assert/strict';
import { join } from 'node:path';
import { openBrowser, sleep } from './cast_page/browser.mjs';

const [path, server, token, user, version, features] = process.argv.slice(2);
const { Id, ServerName } = await (await fetch(`${server}/System/Info/Public`)).json();
const known = { Servers: [{ Id, Name: ServerName, ManualAddress: server, LastConnectionMode: 2, AccessToken: token, UserId: user, DateLastAccessed: Date.now() }] };
const early = `localStorage.setItem('jellyfin_credentials', ${JSON.stringify(JSON.stringify(known))}); localStorage.setItem('enableAutoLogin', 'true');`;
const page = await openBrowser(path, `${server}/web/#/configurationpage?name=Everyfin`, { width: 1280, height: 1100, early });

const $ = (what) => `document.querySelector(${JSON.stringify(`#EveryfinPage ${what}`)})`;
const until = async (code, what) => {
  for (let i = 0; i < 200; i++) {
    if (await page.run(`Boolean(${code})`)) return;
    await sleep(100);
  }
  await shoot('failed');
  throw new Error(`Waited 20 seconds for ${what}: ${await page.run('document.body.innerText')} ${page.problems} ${page.logged}`);
};
const isSeen = (what) => page.run(`${$(what)}.checkVisibility()`);
const shoot = async (name) => process.env.PICTURES && (await page.shoot(join(process.env.PICTURES, `${name}.png`)));
const untilSaved = () => until(`document.querySelector('.toast')`, 'the word of Jellyfin that it is saved');
/** What has more to set is closed at first. */
const openAll = () => page.run(`for (const part of everyfinPage.querySelectorAll('details[data-feature]')) part.open = true`);
const text = (what) => page.run(`${$(what)}.textContent.trim()`);

try {
  await until(`${$('.everyfin-open')}?.href === ${JSON.stringify(`${server}/everyfin/`)}`, 'the page');
  assert.match(await text('.content-primary'), new RegExp(`Version ${version.replaceAll('.', '\\.')}\\s`));
  if (features) await use();
  else {
    await until(`${$('[data-feature=requests]')}.before`, 'what is set');
    assert.equal(await isSeen('[data-feature=requests] [name=address]'), false);
    assert.equal(await isSeen('[data-feature=downloads] [name=room]'), false);
    await openAll();
    assert.equal(await isSeen('[data-feature=requests] [name=address]'), true);
    const orders = await page.run(`[...${$('.everyfin-list')}.children].map((card) => Number(card.style.order))`);
    assert.deepEqual(orders, orders.toSorted((a, b) => a - b));
    await useSubtitles();
    await useRequests();
    await useLimits();
    await useDownloads();
    await useDebug();
    await useFront();
  }
  // Those of Jellyfin's own files are not ours. The page's script has no file.
  assert.deepEqual(page.problems.filter((problem) => problem.includes('<anonymous>:')), []);
} finally {
  await page.close();
}

async function useDebug() {
  const field = name => $('.debug-' + name);
  const click = name => page.run(`${field(name)}.click()`);
  await until(`${field('until')}.textContent === 'Off'`, 'debug information');
  assert.equal(await page.run(`${field('hours')}.value`), '24');
  await page.run(`${field('who')}.value = 'some'; ${field('who')}.dispatchEvent(new Event('change'))`);
  assert.equal(await page.run(`${field('start')}.disabled`), true);
  await page.run(`${field('people')}.querySelector('input').click()`);
  await click('start');
  await until(`${field('until')}.textContent.includes(' until ')`, 'the end of collection');
  assert.equal(await page.run("everyfinPage.ask('GET', 'debug/1/status').then(status => status.selected.length)"), 1);
  await click('stop');
  await until(`${field('until')}.textContent === 'Off'`, 'collection to stop');
  await page.run(`${field('who')}.value = 'all'; ${field('who')}.dispatchEvent(new Event('change'))`);
  await click('start');
  await until(`${field('until')}.textContent.startsWith('Everybody until ')`, 'everybody');
  // The dashboard has another device ID. Send from the sign-in that set up the server.
  const headers = { Authorization: `MediaBrowser Client="test-server", Device="setup", DeviceId="setup", Version="1", Token="${token}"`, 'Content-Type': 'application/json' };
  const { period } = (await (await fetch(server + '/everyfin/api/about', { headers })).json()).features.debug;
  const body = JSON.stringify({ period, stream: crypto.randomUUID(), number: 1, text: 'Report' });
  const sent = await fetch(server + '/everyfin/api/debug/1/batch', { method: 'POST', headers, body });
  assert.equal(sent.status, 200);
  await click('refresh');
  await until(`${field('devices')}.textContent.includes('6 bytes')`, 'the report');
  await page.run(`window.saveLink = HTMLAnchorElement.prototype.click;
    HTMLAnchorElement.prototype.click = async function () {
      HTMLAnchorElement.prototype.click = window.saveLink;
      window.savedDebug = [this.download, (await (await fetch(this.href)).blob()).type];
    }`);
  await click('download');
  await until("window.savedDebug || document.querySelector('.debug-problem').textContent", 'the zip');
  assert.deepEqual(await page.run('window.savedDebug'), ['everyfin-debug.zip', 'application/zip']);
  await page.run(`${$('[data-feature=debug]')}.show({people: [], devices: [{person: 'Kim', device: '<b>TV</b>', last: new Date(), version: '1.2', size: 45, off: true}]})`);
  assert.match(await text('.debug-devices'), /Kim · <b>TV<.b> · Version 1.2 · .*45 bytes · Turned off/);
  await click('delete');
  await until("document.querySelector('.dialog .btnOption[data-id=ok]')", 'delete reports');
  await page.run("document.querySelector('.dialog .btnOption[data-id=ok]').click()");
  await until(`${field('devices')}.textContent.startsWith('No devices')`, 'no reports left');
}

async function useSubtitles() {
  const [part, box] = ['[data-feature=subtitles]', '[data-feature=subtitles] [name=isOn]'];
  await until(`${$(`${part} .everyfin-state`)}?.textContent === 'Nothing is ready yet.'`, 'the subtitles');
  assert.deepEqual([await page.run(`${$(box)}.checked`), await isSeen(box)], [true, true]);
  // There is a button for it only while there is something to save.
  assert.equal(await isSeen('.everyfin-save'), false);
  await page.run(`${$(box)}.click()`);
  assert.equal(await isSeen('.everyfin-save'), true);
  assert.deepEqual(await page.run(`(({ top, bottom }) => [top > 0, bottom <= innerHeight])(${$('.everyfin-bar')}.getBoundingClientRect())`), [true, true]);
  // On a keyboard, Enter would else send the form.
  await page.run(`${$(box)}.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }))`);
  assert.deepEqual([await page.run(`${$(box)}.checked`), await isSeen('.everyfin-save')], [true, false]);
  await shoot('subtitles');
  for (const isOn of [false, true]) {
    await page.run(`${$(box)}.click(); ${$('.everyfin-save')}.click()`);
    await untilSaved();
    assert.equal(await page.run(`everyfinPage.ask('GET', 'settings').then(({ features }) => features.subtitles.settings.isOn)`), isOn);
    await until(`!document.querySelector('.toast')`, 'the end of that word');
  }
}

async function useRequests() {
  const requests = '[data-feature=requests]';
  const person = `[...${$(`${requests} .everyfin-without`)}.querySelectorAll('label')].find((label) => label.textContent.trim() === 'tester')?.querySelector('input')`;
  const [button, answer, state] = ['.everyfin-test', '.everyfin-answer', '.everyfin-state'].map((what) => requests + ' ' + what);
  const [address, key, failed, save] = ['[name=address]', '[name=key]', '.everyfin-failed', '.everyfin-save'].map($);
  const type = (field, value) => page.run(`${field}.value = ${JSON.stringify(value)}; ${field}.dispatchEvent(new Event('input', { bubbles: true }))`);
  await until(person, 'the names of everybody');
  assert.deepEqual([await isSeen('.everyfin-save'), await isSeen('.everyfin-delete'), await text('.everyfin-problems'), await text('.everyfin-failed')], [false, true, '', '']);
  assert.equal(await text(state), 'Not connected.');
  assert.equal(await text(button), 'Test the connection');
  assert.equal(await page.run(`${$(answer)}.getAttribute('role')`), 'status');

  await matchPeople(requests);
  await until(person, 'the names again');

  // Keep an answer on its way until somebody has changed a field.
  const works = 'It works. This is Seerr 3.5.2, and it knows 12 people. Save changes to use it.';
  await page.run(`everyfinPage.askBefore = everyfinPage.ask;
    everyfinPage.ask = () => new Promise((done) => { everyfinPage.finish = () => done({ answer: '${works}' }); });
    ${$(button)}.click()`);
  assert.equal(await page.run(`${$(button)}.disabled`), true);
  await type(address, 'file:///etc/passwd');
  await page.run('everyfinPage.finish()');
  await until(`!${$(button)}.disabled`, 'the end of the first test');
  assert.equal(await text(answer), '');
  await page.run(`${$(button)}.click(); everyfinPage.finish(); everyfinPage.ask = everyfinPage.askBefore; delete everyfinPage.finish; delete everyfinPage.askBefore`);
  await until(`${$(answer)}.textContent === '${works}'`, 'what worked');
  await type(key, 'a-key');
  assert.equal(await text(answer), '');

  await page.run(`${$(button)}.click()`);
  await until(`${$(answer)}.textContent.startsWith('This is no address.')`, 'what is wrong with the address');
  const problem = await text(answer);
  assert.equal(await text(state), 'Not connected.');
  assert.equal(await text('.everyfin-failed'), '');
  await page.run(`${save}.click()`);
  await until(`${failed}.textContent.includes('Requests with Seerr')`, 'the refusal beside Save');
  assert.equal(await page.run(`${failed}.nextElementSibling === ${save} && ${failed}.getAttribute('role') === 'alert' && ${failed}.checkVisibility()`), true);
  assert.equal(await text(state), problem);
  assert.equal(await text('.everyfin-failed'), 'Not saved\nRequests with Seerr: ' + problem);
  assert.equal(await page.run(`${key}.value`), 'a-key');
  await type(address, 'http://127.0.0.1:8096');
  assert.equal(await text('.everyfin-failed'), '');
  assert.equal(await text(state), 'Not connected.');
  const downloads = $('[data-feature=downloads] [name=isOn]');
  await page.run(`${downloads}.click(); ${save}.click()`);
  await until(`${$(state)}.textContent === 'There is no Seerr at http://127.0.0.1:8096.'`, 'what is wrong with whoever answers there');
  assert.match(await text('.everyfin-failed'), /Downloads made overnight: Say how much room they may take, in GB\./);
  assert.match(await text('.everyfin-failed'), /Requests with Seerr: There is no Seerr/);
  await shoot('requests');
  await page.run(`${downloads}.click(); ${person}.click(); ${address}.value = ''; ${key}.value = ''; ${save}.click()`);
  await untilSaved();
  assert.deepEqual([await page.run(`${person}.checked`), await text(state), await text('.everyfin-failed')], [true, 'Not connected.', '']);
}

// The dashboard with a large household. The numbers in the choices belong to Seerr alone.
async function matchPeople(requests) {
  const part = $(requests);
  const found = await page.run(`(async () => {
    const part = ${part};
    const ask = everyfinPage.ask;
    const saved = (await ask('GET', 'settings')).features.requests.settings;
    const people = Array.from({ length: 200 }, (_, i) => ({ id: String(i), name: 'Reader' + i, hasAgeLimit: i === 7 }));
    const users = people.map(({ name }, i) => ({
      name, username: name.toUpperCase(), email: name + '@example.org', account: { id: i + 1, createdAt: '2026-01-01T00:00:00Z' },
    }));
    users[0].username = 'other';
    users[0].email = 'reader1@example.org';
    users[0].plexUsername = 'READER0';
    users[2].username = null;
    const gone = { id: 4, createdAt: '2025-12-01T00:00:00Z' };
    const matching = { address: 'http://seerr.example.org', kind: 1, choices: { 3: gone, 4: null } };
    let sent;
    everyfinPage.ask = async (method, path, settings) => {
      sent = settings;
      return { answer: 'This Seerr uses Plex.', details: { matching: structuredClone(matching), users } };
    };
    try {
      part.show({ people, without: ['5'], address: matching.address });
      part.querySelector('.everyfin-test').click();
      await new Promise(requestAnimationFrame);
      const rows = [...part.querySelector('.everyfin-matches').children];
      const select = (i) => rows[i].querySelector('select');
      const note = (i) => rows[i].querySelector('.fieldDescription').textContent;
      const choose = (i, value) => {
        select(i).dispatchEvent(new Event('pointerdown'));
        select(i).focus();
        select(i).value = value;
        select(i).dispatchEvent(new Event('change', { bubbles: true }));
      };
      const before = [rows.length, sent.matching == null, select(0).value, select(1).value, select(2).value, select(3).value,
        select(4).value, select(5).disabled, select(7).disabled, select(199).value, note(0), note(3), note(4)];
      choose(1, '1');
      const shared = [note(0), note(1), select(1).options[0].textContent, select(1).options.length, select(1).selectedOptions[0]?.textContent];
      const choices = part.read().matching.choices;
      choose(0, '');
      const search = part.querySelector('input[type=search]');
      search.value = 'Reader199';
      search.dispatchEvent(new Event('input', { bubbles: true }));
      const key = part.querySelector('[name=key]');
      key.value = 'replacement';
      key.dispatchEvent(new Event('input', { bubbles: true }));
      const draft = part.read().matching?.choices;
      part.querySelector('.everyfin-test').click();
      await new Promise(requestAnimationFrame);
      const again = part.read().matching?.choices;
      return [before, shared, [choices[0].id, choices[1].id, choices[3], choices[4], part.read().matching.choices[0], note(1)],
        rows.filter((row) => !row.hidden).length, [draft?.[0], draft?.[1]?.id, again?.[0], again?.[1]?.id]];
    } finally {
      everyfinPage.ask = ask;
      part.show(saved);
    }
  })()`);
  assert.deepEqual(found[0], [200, true, '1', '', '3', 'gone', '', true, true, '200', 'Suggested. Save changes to use it.', 'This account has gone.', 'No match.']);
  assert.match(found[1][0], /share limits/);
  assert.match(found[1][1], /share limits/);
  assert.deepEqual(found[1].slice(2), ['Nobody', 201, 'Reader0 · reader1@example.org']);
  assert.deepEqual(found[2], [1, 1, { id: 4, createdAt: '2025-12-01T00:00:00Z' }, null, null, '']);
  assert.equal(found[3], 1);
  assert.deepEqual(found[4], [null, 1, null, 1]);
}

// Kim and the administrator are the only people here.
async function useCare(kim) {
  const administrator = user.replaceAll('-', '');
  const part = "everyfinPage.querySelector('[data-feature=care]')";
  const select = `${part}.querySelector('select')`;
  const choose = (id) => page.run(`${select}.value = '${id}'; ${select}.dispatchEvent(new Event('change', { bubbles: true }))`);
  const box = `${part}.querySelector('.checkboxList input')`;
  await choose(kim);
  assert.equal(await page.run(`${part}.querySelector('h3').textContent`), 'Who can change the home page of Kim');
  assert.equal(await page.run(`${part}.querySelector('.checkboxList').textContent.trim()`), 'tester');
  await page.run(`${box}.click()`);
  await choose(administrator);
  assert.equal(await page.run(`${box}.checked`), false);
  await choose(kim);
  assert.equal(await page.run(`${box}.checked`), true);
  await page.run(`${part}.scrollIntoView()`);
  await shoot('care');
  const save = async () => {
    await until(`!document.querySelector('.toast')`, 'the end of the last word');
    await page.run("everyfinPage.querySelector('.everyfin-save').click()");
    await untilSaved();
  };
  await save();
  assert.equal(await page.run(`${box}.checked`), true);
  assert.deepEqual(await page.run(`everyfinPage.ask('GET', 'care/1/people').then(({ people }) => people.find(one => one.id === '${kim}').helpers)`), [administrator]);
  await page.run(`${box}.click()`);
  await save();
  assert.equal(await page.run(`${box}.checked`), false);
  await until(`!document.querySelector('.toast')`, 'the end of that word');
}

async function useLimits() {
  const limits = '[data-feature=limits]';
  const ask = (type, path, content) => page.run(`ApiClient.ajax({ type: '${type}', url: ApiClient.getUrl('${path}'), contentType: 'application/json', dataType: 'json', data: ${JSON.stringify(JSON.stringify(content))} })`);
  const load = async () => {
    // Jellyfin may keep the page. Then its old fields are there until new ones are drawn, which would undo what is typed into them.
    await page.run(`everyfinPage.querySelector('${limits} .everyfin-children').textContent = ''; everyfinPage.querySelector('${limits}').before = null; Dashboard.navigate('dashboard')`);
    await until(`!${$('')}?.checkVisibility()`, 'another page');
    await page.run(`Dashboard.navigate('configurationpage?name=Everyfin')`);
    await until(`window.everyfinPage.checkVisibility() && everyfinPage.querySelector('${limits}').before`, 'the page again');
    await openAll();
  };
  // An administrator has none.
  const fields = () => page.run(`[...everyfinPage.querySelectorAll('${limits} .everyfin-child')].map((child) => [child.querySelector('h3').textContent, child.querySelector('input').value])`);
  const save = async (minutes, zone) => {
    await page.run(`everyfinPage.querySelector('${limits} .everyfin-children input').value = '${minutes}'; everyfinPage.querySelector('${limits} [name=zone]').value = '${zone}'; everyfinPage.querySelector('.everyfin-save').click()`);
  };
  const line = `everyfinPage.querySelector('${limits} .everyfin-state').textContent`;
  assert.deepEqual(await fields(), []);
  const { Id: kim } = await ask('POST', 'Users/New', { Name: 'Kim', Password: 'only-for-this-test' });
  await load();
  await until(`everyfinPage.querySelector('${limits} .everyfin-children input')`, 'a field for whoever is new');
  await useCare(kim.replaceAll('-', ''));
  assert.deepEqual(await fields(), [['Kim', '']]);
  assert.equal(await page.run(`everyfinPage.querySelector('${limits} [name=zone]').value`), await page.run('Intl.DateTimeFormat().resolvedOptions().timeZone'));

  // What is wrong with a field can only be said where it can be seen.
  await page.run(`everyfinPage.querySelector('${limits}').open = false`);
  await save(2000, 'Europe/Berlin');
  assert.equal(await page.run(`everyfinPage.querySelector('${limits}').open`), true);

  await save(45, 'Berlin');
  await until(`${line} === 'This is no time zone. One looks like this: Europe/Berlin'`, 'what is wrong with the zone');
  assert.match(await text('.everyfin-failed'), /Screen time for children: This is no time zone/);
  await save(45, 'Europe/Berlin');
  await untilSaved();
  assert.equal(await text('.everyfin-failed'), '');
  await until(`${line} === 'Watched today: Kim 0 of 45 minutes.'`, 'how much was watched');
  const child = `everyfinPage.querySelector('${limits} .everyfin-child')`;
  const untilTold = (words, isGiven, what) => until(`${child}?.querySelector('[role=status]')?.textContent.trim() === '${words}' && ${child}.querySelector('.everyfin-less').checkVisibility() === ${isGiven}`, what);
  const press = (button) => page.run(`${child}.querySelector('.everyfin-${button}').click()`);
  await untilTold('', false, 'nothing to take back');
  await press('more');
  await untilTold('Now 60 minutes are left today. 15 minutes were given for today.', true, 'more time for today');
  await load();
  await untilTold('15 minutes were given for today.', true, 'what was given before this page was opened');
  await press('less');
  await untilTold('Now 45 minutes are left today.', false, 'that it was taken back');
  await press('more');
  await untilTold('Now 60 minutes are left today. 15 minutes were given for today.', true, 'more time once more');
  await page.run(`${child}.querySelector('details').open = true; [...${child}.querySelectorAll(':scope details input')].slice(5).forEach((input) => { input.value = '90'; })`);
  await page.run(`everyfinPage.querySelector('${limits}').scrollIntoView()`);
  await shoot('limits');
  await load();
  // What was not saved is gone.
  await until(`${child}?.querySelector('details').open === false && ${child}.querySelector('input').value === '45'`, 'the minutes that were saved');
  // Kim can take films along on one device, once the app there has said that it counts.
  const devices = `${child}?.querySelector('select')`;
  await until(devices, 'the choice of a device');
  assert.deepEqual(await page.run(`[...${devices}.options].map((option) => option.textContent)`), ['On no device']);
  assert.equal(await page.run(`${devices}.labels[0].textContent`), 'Downloads');
  assert.match(await page.run(`${child}.textContent`), /Open Everyfin on their phone or tablet once/);
  await countOn("Kim's tablet");
  await load();
  await until(`${devices}?.options.length === 2`, 'the device');
  await page.run(`${child}.querySelector('select').value = 'tablet-of-kim'`);
  await page.run(`${child}.scrollIntoView()`);
  await shoot('limits-device');
  await until(`!document.querySelector('.toast')`, 'the end of the last word');
  await page.run(`everyfinPage.querySelector('.everyfin-save').click()`);
  await until(`everyfinPage.ask('GET', 'limits/1/people').then(({ people }) => { window.everyfinKim = people[0]; }) && window.everyfinKim?.device?.id === 'tablet-of-kim'`, 'the device that was saved');
  // Until then the page draws what was saved, also over what is loaded next.
  await untilSaved();
  await load();
  await until(`${devices}?.value === 'tablet-of-kim'`, 'the device that was chosen');
  // Somebody changes it in an app while this page is open.
  const { rev } = await ask('PUT', `everyfin/api/limits/1/people/${kim}`, { minutes: 45, days: { sat: 90 }, rev: '45@tablet-of-kim' });
  assert.equal(rev, '45.sat90@tablet-of-kim');
  await save(50, 'Europe/Berlin');
  await until(`${line} === 'Somebody else has changed the time of Kim meanwhile. Load this page again.'`, 'that somebody else was quicker');
  await load();
  await until(`${child}?.querySelector('details').open`, 'the day that has a time of its own');
  assert.equal(await page.run(`${child}.querySelectorAll(':scope details input')[5].value`), '90');
  await page.run(`${child}.querySelectorAll(':scope details input')[5].value = ''`);
  await save('', 'Europe/Berlin');
  await until(`${line} === ''`, 'the end of the limit');
  await page.run(`ApiClient.ajax({ type: 'DELETE', url: ApiClient.getUrl('Users/${kim}') })`);
}

/** What the app does by itself on a phone or tablet of somebody with a limit. */
async function countOn(device) {
  const send = async (path, content, token = '') => (await fetch(`${server}/${path}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `MediaBrowser Client="page-test", Device="${device}", DeviceId="tablet-of-kim", Version="1"${token}` },
    body: JSON.stringify(content),
  })).json();
  const { AccessToken } = await send('Users/AuthenticateByName', { Username: 'Kim', Pw: 'only-for-this-test' });
  await send('everyfin/api/limits/1/me/away', { until: null, watched: [] }, `, Token="${AccessToken}"`);
}

async function useDownloads() {
  const part = '[data-feature=downloads]';
  const save = (room, isOn) => page.run(`${$(`${part} [name=room]`)}.value = '${room}'; ${$(`${part} [name=isOn]`)}.checked = ${isOn}; ${$('.everyfin-save')}.click()`);
  await until(`!document.querySelector('.toast')`, 'the end of the last word');
  await save('', true);
  await until(`${$(`${part} .everyfin-state`)}.textContent === 'Say how much room they may take, in GB.'`, 'what is missing');
  await save('50', true);
  await untilSaved();
  // The hours count by the clock of whoever sits here.
  const zone = await page.run('Intl.DateTimeFormat().resolvedOptions().timeZone');
  const settings = await page.run(`everyfinPage.ask('GET', 'settings').then(({ features }) => features.downloads.settings)`);
  assert.deepEqual(settings, { isOn: true, room: 50, from: '01:00', to: '07:00', zone });
  assert.equal(await text(`${part} .everyfin-state`), '0 waiting, 0 ready. 0 GB used.');
  await shoot('downloads');
  await save('50', false);
  await until(`!${$(`${part} .everyfin-state`)}.textContent`, 'the end of it');
}

async function useFront() {
  // Jellyfin may still hold earlier ones of this page.
  const find = (what) => `everyfinPage.querySelector('${what}')`;
  const box = find('[data-feature=front] [name=isOn]');
  const save = async (isOn) => {
    await until(`!document.querySelector('.toast') && window.everyfinPage?.checkVisibility() && ${find('[data-feature=front]')}.before && ${box}.checked === ${!isOn}`, 'the page');
    await page.run(`${box}.click(); ${find('.everyfin-save')}.click()`);
    await untilSaved();
  };
  /** Opens the address of the server, and waits until that has led to [folder]. */
  const open = async (folder) => {
    await page.send('Page.navigate', { url: server });
    await until(`location.pathname === '/${folder}/'`, `the page in ${folder}`);
  };
  assert.equal(await page.run(`${find('.everyfin-jellyfins')}.textContent`), `${server}/web/`);
  await save(true);
  await page.run(`${box}.scrollIntoView({ block: 'center' })`);
  await shoot('front');
  await open('everyfin');
  await page.send('Page.navigate', { url: `${server}/web/#/configurationpage?name=Everyfin` });
  await save(false);
  // It has not kept where that address led.
  await open('web');
}

async function use() {
  const [echo, lost] = ['[data-feature=echo]', '[data-feature=lost-method]'];
  const fields = () => page.run(`[...${$(echo)}.querySelectorAll('[name]')].map((field) => field.type === 'checkbox' ? field.checked : field.value)`);
  await until(`${$(`${echo} .everyfin-state`)}?.textContent.includes('looked at')`, 'the feature that works');
  assert.deepEqual(await fields(), ['Hello', '1', false]);
  assert.equal(await isSeen('.everyfin-save'), false);
  // The one with a part says it there, in place of its field. The others have a line below.
  assert.deepEqual([await isSeen(`${lost} [name=never]`), await text(`${lost} .everyfin-state`)], [false, 'Does not work with this version of Jellyfin. The log says why.']);
  assert.match(await text('.everyfin-problems'), /Lost-service: Does not work .*\nWorker: Stopped because of an error/s);
  // By their own order and not by that of the build.
  assert.ok(await page.run(`${$(echo)}.offsetTop < ${$(lost)}.offsetTop`));
  await shoot('with-features');

  await page.run(`${$('[name=word]')}.value = ''; ${$('.everyfin-save')}.click()`);
  await until(`${$(`${echo} .everyfin-state`)}.textContent === 'It needs a word.'`, 'what is wrong');
  await page.run(`${$('[name=word]')}.value = 'Moin'; ${$('[name=times]')}.value = '3'; ${$('[name=isLoud]')}.click(); ${$('.everyfin-save')}.click()`);
  await untilSaved();
  assert.deepEqual(await fields(), ['Moin', '3', true]);
  // Away and back again, which Jellyfin may do with the page that it still has.
  await page.run(`Dashboard.navigate('dashboard')`);
  await until(`!${$('')}?.checkVisibility()`, 'another page');
  await page.run(`Dashboard.navigate('configurationpage?name=Everyfin')`);
  await until(`window.everyfinPage.checkVisibility() && everyfinPage.querySelector('[name=word]').value === 'Moin'`, 'the page again');

  await page.run(`everyfinPage.querySelector('.everyfin-delete').click()`);
  await until(`document.querySelector('.formDialog, .dialog .btnOption')`, 'the question');
  await sleep(500);
  await shoot('question');
  await page.run(`document.querySelector('.dialog .btnOption[data-id=cancel]').click()`);
  await sleep(500);
  assert.equal(await page.run(`everyfinPage.querySelector('[name=word]').value`), 'Moin');
  await page.run(`everyfinPage.querySelector('.everyfin-delete').click()`);
  await until(`document.querySelector('.dialog .btnOption[data-id=ok]')`, 'the question again');
  await page.run(`document.querySelector('.dialog .btnOption[data-id=ok]').click()`);
  await until(`everyfinPage.querySelector('.everyfin-deleted').textContent.startsWith('Everything is deleted')`, 'the end');
  assert.equal(await page.run(`everyfinPage.querySelector('.everyfin-save').checkVisibility()`), false);
  await sleep(500);
  await shoot('deleted');
}
