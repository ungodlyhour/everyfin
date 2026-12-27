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
const text = (what) => page.run(`${$(what)}.textContent.trim()`);

try {
  await until(`${$('.everyfin-open')}?.href === ${JSON.stringify(`${server}/everyfin/`)}`, 'the page');
  assert.match(await text('.content-primary'), new RegExp(`Version ${version.replaceAll('.', '\\.')}\\s`));
  if (features) await use();
  else {
    await useSubtitles();
    await useRequests();
  }
  // Those of Jellyfin's own files are not ours. The page's script has no file.
  assert.deepEqual(page.problems.filter((problem) => problem.includes('<anonymous>:')), []);
} finally {
  await page.close();
}

async function useSubtitles() {
  const [part, box] = ['[data-feature=subtitles]', '[data-feature=subtitles] [name=isOn]'];
  await until(`${$(`${part} .everyfin-state`)}?.textContent === 'Nothing is ready yet.'`, 'the subtitles');
  // Jellyfin draws the tick only when the label holds the box and its text, and nothing else.
  await until(`${$(`${part} .checkboxIcon-checked`)}?.checkVisibility()`, 'the tick in the box');
  assert.equal(await page.run(`${$(box)}.checked`), true);
  await shoot('subtitles');
  for (const isOn of [false, true]) {
    await page.run(`${$(box)}.click(); ${$('.everyfin-save')}.click()`);
    await until(`document.querySelector('.toast')`, 'the word of Jellyfin that it is saved');
    assert.equal(await page.run(`everyfinPage.ask('GET', 'settings').then(({ features }) => features.subtitles.settings.isOn)`), isOn);
    await until(`!document.querySelector('.toast')`, 'the end of that word');
  }
}

async function useRequests() {
  const requests = '[data-feature=requests]';
  const person = `[...${$(`${requests} .everyfin-without`)}.querySelectorAll('label')].find((label) => label.textContent.trim() === 'tester')?.querySelector('input')`;
  const save = async (address, key) => {
    await page.run(`${$('[name=address]')}.value = ${JSON.stringify(address)}; ${$('[name=key]')}.value = ${JSON.stringify(key)}; ${$('.everyfin-save')}.click()`);
  };
  await until(person, 'the names of everybody');
  assert.deepEqual([await isSeen('.everyfin-save'), await isSeen('.everyfin-delete'), await text('.everyfin-problems'), await text('.everyfin-failed')], [true, true, '', '']);
  await save('file:///etc/passwd', 'a-key');
  await until(`${$(`${requests} .everyfin-state`)}.textContent.startsWith('This is no address.')`, 'what is wrong with the address');
  await save('http://127.0.0.1:8096', 'a-key');
  await until(`${$(`${requests} .everyfin-state`)}.textContent === 'There is no Seerr at http://127.0.0.1:8096.'`, 'what is wrong with whoever answers there');
  await shoot('requests');
  await page.run(`${person}.click()`);
  await save('', '');
  await until(`document.querySelector('.toast')`, 'the word of Jellyfin that it is saved');
  assert.deepEqual([await page.run(`${person}.checked`), await text(`${requests} .everyfin-state`)], [true, '']);
}

async function use() {
  const [echo, lost] = ['[data-feature=echo]', '[data-feature=lost-method]'];
  const fields = () => page.run(`[...${$(echo)}.querySelectorAll('[name]')].map((field) => field.type === 'checkbox' ? field.checked : field.value)`);
  await until(`${$(`${echo} .everyfin-state`)}?.textContent.includes('looked at')`, 'the feature that works');
  assert.deepEqual(await fields(), ['Hello', '1', false]);
  assert.equal(await isSeen('.everyfin-save'), true);
  // The one with a part says it there, in place of its field. The others have a line below.
  assert.deepEqual([await isSeen(`${lost} [name=never]`), await text(`${lost} .everyfin-state`)], [false, 'Does not work with this version of Jellyfin. The log says why.']);
  assert.match(await text('.everyfin-problems'), /Lost-service: Does not work .*\nWorker: Stopped because of an error/s);
  // By their own order and not by that of the build.
  assert.ok(await page.run(`${$(echo)}.offsetTop < ${$(lost)}.offsetTop`));
  await shoot('with-features');

  await page.run(`${$('[name=word]')}.value = ''; ${$('.everyfin-save')}.click()`);
  await until(`${$(`${echo} .everyfin-state`)}.textContent === 'It needs a word.'`, 'what is wrong');
  await page.run(`${$('[name=word]')}.value = 'Moin'; ${$('[name=times]')}.value = '3'; ${$('[name=isLoud]')}.click(); ${$('.everyfin-save')}.click()`);
  await until(`document.querySelector('.toast')`, 'the word of Jellyfin that it is saved');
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
