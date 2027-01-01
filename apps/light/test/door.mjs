// Signing in as somebody new, as somebody the server has signed out, as several people at once and without the password, all
// with the keys on the screen.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { openBrowser } from '../../../tool/cast_page/browser.mjs';
import { handsOn } from './hands.mjs';
import { serve } from './server.mjs';
import { enter } from './typing.mjs';

const people = JSON.parse(readFileSync('site/try/library.json')).people.filter(({ Name }) => Name !== 'Robin');

/** A TV on which [here] are signed in, of a server with a number for each place. */
async function walk(what, steps, { here = [], answers = {} } = {}) {
  const it = { asked: [], approved: {}, numbers: 0, answers };
  const usual = {
    '/Users/Public': people.map(({ Id, Name }) => ({ Id, Name })),
    '/QuickConnect/Enabled': true,
    '/QuickConnect/Initiate': ({ json }) => json({ Code: String(100000 + ++it.numbers), Secret: String(it.numbers) }),
    '/QuickConnect/Connect': ({ json, search }) => json({ Authenticated: !!it.approved[new URLSearchParams(search).get('secret')] }),
    '/Users/AuthenticateWithQuickConnect': ({ body, session }) => session(it.approved[body.Secret]),
    '/Users/AuthenticateByName': ({ body, send, session }) => body.Pw === 'right' ? session(people.find(one => one.Name === body.Username)) : send(401),
  };
  const server = await serve(process.env.LIGHT_BUILD, 0, { sample: true, reply(asked) {
    const { path, body, json, send, server } = asked;
    it.asked.push({ path, body });
    const session = ({ Id, Name }) => json({ User: server.describePerson(server.people.find(one => one.Id === Id)), AccessToken: 'try-' + Name.toLowerCase(), ServerId: 'x' });
    const answer = it.answers[path] ?? usual[path];
    if (answer === undefined) return false;
    if (typeof answer === 'function') answer({ ...asked, session });
    else typeof answer === 'number' ? send(answer) : json(answer);
    return true;
  } });
  const { Id } = await (await fetch(server.origin + '/System/Info/Public')).json();
  const accounts = here.map(({ Name, at = Id, home = 'Home', url = server.origin, ...more }) => ({ serverId: at, serverName: home, userId: (people.find(one => one.Name === Name) ?? { Id: 'e'.repeat(32) }).Id, userName: Name, token: 'try-' + Name.toLowerCase(), baseUrl: url, ...more }));
  const last = accounts.at(-1);
  const stored = last ? { accounts: JSON.stringify(accounts), active_account: `${last.serverId}/${last.userId}`, ask_who: 'off' } : {};
  const page = await openBrowser(process.env.BROWSER, server.origin, { early: `if (!localStorage.length) for (const [key, value] of Object.entries(${JSON.stringify(stored)})) localStorage.setItem('everyfin-light:' + key, value);` });
  const hands = handsOn(page);
  const { all, press, see, text, wait } = hands;
  const go = async name => {
    for (const key of ['Down', 'Up']) for (let i = 0; i < 9 && !(await text('.selected')).startsWith(name); i++) await press(key);
    assert.ok((await text('.selected')).startsWith(name), name + ' is out of reach');
    await press('Enter');
  };
  const known = () => hands.run("JSON.parse(localStorage['everyfin-light:accounts'])");
  const whoever = Name => wait(async () => (await all('.navigation .bar .avatar')).length === 1 && await hands.run("localStorage['everyfin-light:active_account']") === `${Id}/${people.find(one => one.Name === Name).Id}`);
  /** From home to the people who can take over. */
  const askWho = async () => {
    await see('.home .card.selected');
    await press('Up', 'Left', 'Left', 'Enter');
    await see('.who .selected');
  };
  /** To the page for signing in, where nobody is here yet. */
  const approach = async () => {
    await see('.address .selected');
    await press('Enter');
    await enter(hands, server.origin);
    await see('.sign-in .avatar');
  };
  try {
    await steps({ ...hands, approach, askWho, go, it, known, server, whoever, enter: words => enter(hands, words) });
    assert.deepEqual(page.problems, []);
    console.log(what);
  } catch (error) {
    throw Error(what, { cause: error });
  } finally {
    await page.close();
    server.close();
  }
}

await Promise.all([
  walk('The servers of those who are here come first, and one of them lets somebody else in', async ({ all, askWho, enter, go, it, known, press, see, text, whoever }) => {
    await askWho();
    await go('Add someone');
    await see('.address .selected');
    assert.deepEqual((await all('.address .listed .option-label')), ['Cabin', 'Home', 'Enter an address']);
    await go('Home');
    await see('.sign-in .avatar');
    assert.deepEqual(await all('.sign-in .listed .option-label'), ['Alex', 'Sam', 'Kim', 'Someone else', 'Forgot your password?']);
    await go('Sam');
    await enter('right');
    await whoever('Sam');
    assert.deepEqual(it.asked.find(({ path }) => path === '/Users/AuthenticateByName').body, { Username: 'Sam', Pw: 'right' });
    assert.deepEqual((await known()).map(one => one.userName), ['Una', 'Alex', 'Sam']);
    await see('.home .card.selected');
  }, { here: [{ Name: 'Una', at: 'cabin', home: 'Cabin', url: 'http://localhost:9' }, { Name: 'Alex' }] }),

  walk('The keys on the screen type letters, capitals, signs and whole parts of an address', async ({ all, press, repeat, down, up, see, text, type }) => {
    await see('.address .selected');
    await press('Enter');
    await see('.typing .selected');
    const line = () => text('.typing .typed');
    assert.equal(await text('.typing .selected'), 'q');
    await press('Enter', 'Right', 'Enter');
    assert.equal(await line(), 'qw');
    await press('Down', 'Down', 'Down', 'Enter');
    assert.equal(await line(), 'qwhttps://', 'The part of an address is straight below');
    await press('Down', 'Enter', 'Up', 'Up', 'Up', 'Up');
    assert.equal(await text('.typing .selected'), 'Q');
    await press('Enter', 'Enter');
    assert.equal(await line(), 'qwhttps://Qq', 'Shift is for one letter');
    await press('Down', 'Down', 'Down', 'Down', 'Right', 'Enter');
    assert.deepEqual((await all('.typing .key-row:nth-child(2) .button')).join(''), '!@#$%^&*()');
    await press('Enter', 'Right', 'Enter', 'Right', 'Enter');
    assert.equal(await text('.typing .selected'), 'Delete');
    assert.equal(await line(), 'qwhttps://Qq', 'The space is gone again');
    await down('Enter');
    for (let i = 0; i < 20; i++) await repeat('Enter');
    await up('Enter');
    assert.equal(await line(), '');
    await type('3.-x');
    assert.equal(await line(), '3.-x', 'A real keyboard types too');
    await press('Escape');
    await see('.address .selected');
  }),

  walk('Somebody the server has signed out comes first, and gets in without their PIN, which stays', async ({ all, askWho, enter, go, known, press, see, text, wait, whoever }) => {
    await wait(async () => (await text('.people .selected')) === 'Sam\nSigned out');
    await press('Enter');
    await wait(async () => (await all('.sign-in .listed .option-label'))[1] === 'Alex' && (await text('.sign-in .selected')) === 'Sam');
    await press('Enter');
    await enter('right');
    await whoever('Sam');
    assert.equal((await known()).find(one => one.userName === 'Sam').pin, '1234');
    await askWho();
    await go('Alex');
    await whoever('Alex');
    await askWho();
    await go('Sam');
    await see('.pin .selected');
  }, { here: [{ Name: 'Alex' }, { Name: 'Sam', token: null, pin: '1234' }] }),

  walk('Somebody whose server is away can look again, or go back to everybody', async ({ gone, it, press, says, see, text }) => {
    await see('.people .selected');
    it.answers['/System/Info/Public'] = 500;
    await press('Enter');
    await says("Home doesn't answer");
    await press('Right', 'Right', 'Enter');
    await gone('.question');
    assert.match(await text('.people .selected'), /^Sam/);
    await press('Enter');
    await says("Home doesn't answer");
    delete it.answers['/System/Info/Public'];
    await press('Enter');
    await see('.sign-in .avatar');
  }, { here: [{ Name: 'Alex' }, { Name: 'Sam', token: null }] }),

  walk('Whoever forgot their password types the PIN from the server, and is in with that', async ({ approach, enter, go, it, press, says, see }) => {
    await approach();
    await go('Forgot your password?');
    await enter('Kim');
    await says('Whoever runs the server finds it in this file: /config/reset.json');
    await enter('12-ab');
    await says("That's not the right PIN.");
    it.answers['/Users/ForgotPassword/Pin'] = { Success: true };
    it.answers['/Users/AuthenticateByName'] = ({ body, session, send }) => body.Pw === '12AB' ? session(people[2]) : send(401);
    await enter('12-ab');
    await says('Your password is now 12AB');
    await press('Enter');
    await see('.home .card.selected');
    assert.deepEqual(it.asked.find(({ path }) => path === '/Users/ForgotPassword').body, { EnteredUsername: 'Kim' });
  }, { answers: { '/Users/ForgotPassword': { Action: 'PinCode', PinFile: '/config/reset.json' }, '/Users/ForgotPassword/Pin': 404 } }),

  walk('A server says why it lets nobody in, and what it has to say', async ({ approach, enter, go, it, press, says, see, text, wait }) => {
    await approach();
    await wait(async () => (await text('.door-notice')) === 'Be kind to this server.');
    await go('Alex');
    await enter('wrong');
    await wait(async () => (await text('.door-message')) === "That name and password don't match");
    assert.equal(await text('.selected'), 'Alex', 'The remote stays where it was');
    it.answers['/Users/AuthenticateByName'] = 403;
    await press('Enter');
    await enter('wrong');
    await says("can't sign in right now");
    await go('Forgot your password?');
    await enter('Alex');
    await says("This server doesn't allow that");
    await press('Enter');
    await see('.sign-in .selected');
  }, { answers: { '/Users/ForgotPassword': 403, '/Branding/Configuration': { LoginDisclaimer: '**Be kind** to this server.' } } }),

  walk('Several people come in at once, also while somebody types a password', async ({ all, approach, go, it, known, press, run, see, wait, whoever }) => {
    await approach();
    await wait(async () => (await run("document.querySelector('.sign-in .type-code').innerText")) === '100 001');
    await see('.sign-in .qr:not([hidden])');
    assert.match(await run("document.querySelector('.sign-in .qr').dataset.text"), /100001.*100002.*100006/);
    await go('Alex');
    await see('.typing .selected');
    Object.assign(it.approved, { 2: people[0], 3: people[2] });
    await wait(async () => (await all('.guest')).length === 2);
    assert.deepEqual(await all('.guest'), ['Alex', 'Kim']);
    await press('Escape');
    await see('.door-code .button.selected');
    await press('Enter');
    await whoever('Alex');
    assert.deepEqual((await known()).map(one => one.userName), ['Alex', 'Kim']);
  }),

  walk('Whoever goes to the people stays there when somebody else comes in', async ({ all, approach, it, press, see, text, wait }) => {
    await approach();
    await see('.sign-in .qr:not([hidden])');
    it.approved[2] = people[0];
    await see('.door-code .button.selected');
    await press('Right', 'Down');
    const here = await text('.sign-in .listed .selected');
    it.approved[3] = people[2];
    await wait(async () => (await all('.guest')).length === 2);
    assert.equal(await text('.sign-in .selected'), here);
    await press('Left');
    await see('.door-code .button.selected');
  }),

  walk('There is a place for the numbers before anybody knows whether the server has them', async ({ approach, it, see, text }) => {
    let letGo;
    it.answers['/QuickConnect/Enabled'] = ({ json }) => { letGo = () => json(true); };
    await approach();
    await see('.door-code .fins');
    assert.equal(await text('.door-code'), 'Quick Connect');
    letGo();
    await see('.sign-in .qr:not([hidden])');
    assert.equal(await text('.door-code .type-heading'), 'Quick Connect');
  }),

  walk('Without numbers from the server the people stand alone', async ({ all, approach, go, press, see, wait }) => {
    await approach();
    await see('.sign-in.without-code');
    await wait(async () => (await all('.door-title'))[0] === 'Sign in with a password');
    await go('Someone else');
    await see('.typing .selected');
    await press('Escape', 'Escape');
    await see('.address .selected');
  }, { answers: { '/QuickConnect/Enabled': false } }),
]);
