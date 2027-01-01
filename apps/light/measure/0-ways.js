// Each walk begins and ends at Home, also after one that stopped halfway.
async function lightHome(until) {
  const lit = () => document.querySelector('.selected');
  const isHome = () => document.querySelector('.home .card.selected');
  for (let i = 0; i < 9 && !isHome(); i++) {
    const last = lit();
    await until('Back', () => lit() && lit() !== last);
  }
  if (!isHome()) throw Error('No way back to Home');
}

/** Brings the remote to the place at [selector] in the bar. */
async function lightBar(until, selector) {
  await lightHome(until);
  const get = query => document.querySelector(query);
  const at = () => get('.navigation .selected');
  for (let i = 0; !at() && i < 30; i++) {
    const last = get('.home .selected');
    await until('Up', () => get('.home .selected') !== last);
  }
  const target = () => get(selector);
  if (!target()) throw Error('Missing place');
  while (target() !== at()) {
    const last = at();
    await until(last.compareDocumentPosition(target()) & 4 ? 'Right' : 'Left', () => last !== at());
  }
}
