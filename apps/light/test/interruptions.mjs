import assert from 'node:assert/strict';

// Another tab can protect the previous viewer while Remove is waiting for OK.
export async function checkSwitch(controls) {
  const { run, press, wait, see, text, server, advance } = controls;
  const { live } = server;
  await see('.guide .live-cell.selected');
  live.hold = true;
  await press('Enter');
  await see('.item-menu .selected');
  assert.equal(await text('.item-menu .selected'), 'Live');
  await press('Enter');
  await wait(() => !!live.reply);
  const id = 'stream-' + live.opens.length;
  await press('Escape');
  await see('.guide .live-cell.selected');
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  await settings(controls);
  await press('Down', 'Down', 'Enter', 'Down', 'Down', 'Down', 'Down');
  await see('.setting.selected .flag');
  let release;
  server.followed = {};
  server.holdSettings = new Promise(resolve => release = resolve);
  await press('Enter');
  await wait(() => server.readingSettings);
  await press('Escape', 'Escape', 'Escape');
  await see('.home .card.selected');
  server.approved = true;
  await press('Up', 'Left', 'Left', 'Enter', ...Array(5).fill('Down'), 'Up', 'Enter');
  await see('.address');
  await press('Enter', 'Enter');
  await see('.sign-in');
  await press('Enter');
  await see('.quick');
  await wait("document.body.innerText.includes('123456')");
  await advance(5000);
  await see('.home .card.selected');
  assert.equal(await run("document.querySelector('.bar .button').textContent"), 'Sam');
  release();
  await wait(() => server.saved?.clock_shown?.[0] === 'off');
  await press('Up', 'Left', 'Left', 'Enter', ...Array(5).fill('Down'), 'Enter', 'Left');
  await see('.people .face.selected');
  assert.match(await text('.face.selected'), /Alex/);
  await press('Down', 'Right', 'Enter');
  await see('.remove-person .selected');
  const change = pin => run(`(() => {
    const key = 'everyfin-light:accounts';
    const all = JSON.parse(localStorage.getItem(key));
    all.find(p => p.userName === 'Alex').pin = ${JSON.stringify(pin)};
    localStorage.setItem(key, JSON.stringify(all));
    window.dispatchEvent(new StorageEvent('storage', {key}));
  })()`);
  const count = () => run("JSON.parse(localStorage.getItem('everyfin-light:accounts')).length");
  await change('1234');
  await press('Down', 'Enter');
  await wait("!!document.querySelector('.pin, .people')");
  assert.equal(await count(), 2, 'Remove must respect the new PIN');
  await see('.pin');
  await press('Escape');
  await see('.locked.selected');
  const from = server.requests.length;
  await press('Down', 'Right', 'Right', 'Enter');
  await see('.pin');
  for (const n of '1234') await run(`document.dispatchEvent(new KeyboardEvent('keydown',{keyCode:${n.charCodeAt(0)}}))`);
  await see('.people .face.selected');
  assert.equal(await count(), 1);
  live.hold = false;
  live.reply();
  await wait(() => live.returned.includes(id) && server.requests.slice(from).includes('/Sessions/Logout'));
  const paths = server.requests.slice(from);
  const returned = paths.findIndex(p => p === '/LiveStreams/Close' || p === '/Sessions/Playing/Stopped');
  assert.ok(returned >= 0 && returned < paths.indexOf('/Sessions/Logout'), 'The tuner must be returned before logout');
  console.log('A changed PIN protects Remove and a previous viewer keeps the sign-in until the tuner is back');
}

async function settings({run, press, see}) {
  await see('.home .card.selected');
  const index = await run('document.querySelectorAll(".bar .button").length - 1');
  await press('Up', ...Array(index - 2).fill('Right'), 'Enter');
  await see('.settings .setting-name.selected');
}

export async function checkRows({run, press, see, server, wait, advance}) {
  await run('window.tizen = {}');
  for (const panel of [true, false]) {
    if (panel) await press('Up', 'Left', 'Left', 'Enter');
    else await press('Escape', 'Escape');
    const where = panel ? '.who .selected' : '.question .selected';
    await see(where);
    const value = panel ? 'on' : 'off';
    server.followed = { merged_next_up: [value, panel ? 1 : 2] };
    await run('visible(false); visible(true)');
    await wait(`Object.keys(localStorage).some(k => k.endsWith('/merged_next_up') && localStorage[k] === '${value}')`);
    await advance(1000);
    assert.ok(await run(`!!document.querySelector('${where}')`), 'Rearranging Home closed ' + where);
    await press('Escape', 'Down');
    await see('.home .card.selected');
  }
  await run('delete window.tizen');
}

export async function checkOrder(controls) {
  const {run, press, see, text, server, wait} = controls;
  await settings(controls);
  const names = () => run('Array.from(document.querySelectorAll(".bar [data-library]"), b => b.textContent)');
  const before = await names();
  await press('Down', 'Enter', ...Array(6).fill('Down'), 'Enter');
  await see('.alone .setting.selected');
  assert.equal(await text('.setting.selected .option-label'), before[0]);
  await press('Enter', 'Enter');
  await see('.drawer .chosen.selected');
  let release;
  server.holdOrder = new Promise(resolve => release = resolve);
  await press('Down', 'Enter');
  await wait(() => server.ordering);
  await press('Escape', 'Escape', 'Escape', 'Up', 'Up', 'Left', 'Enter');
  await see('.favorites');
  assert.deepEqual(await names(), before);
  release();
  await wait("document.querySelector('.bar [data-library]').textContent === " + JSON.stringify(before[1]));
  assert.deepEqual(await names(), [before[1], before[0], ...before.slice(2)]);
  await press('Escape', 'Escape');
  await see('.home .card.selected');
  assert.equal((await names())[0], before[1]);
}
