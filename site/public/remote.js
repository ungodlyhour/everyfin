// The other way into the app (?way=b): a remote lies below the TV. Whoever points at the TV wakes it up, and the remote does what
// the keys of a keyboard do. Everything about the app itself is in live.js, which comes only once somebody wants it.

/** In milliseconds: how long a pointer rests on the TV until that is meant, and not only on its way. */
const REST = 250;
const link = Object.assign(document.createElement('link'), { rel: 'stylesheet', href: 'remote.css' });
const glass = document.querySelector('.glass');
const set = document.querySelector('.set');

const KEYS = [
  ['power', 'Switch on', 'M11 3h2v9h-2zM7.76 5.68l1.3 1.56a5.5 5.5 0 1 0 5.88 0l1.3-1.56a7.5 7.5 0 1 1-8.48 0z'],
  ['ArrowLeft', 'Left', 'M14.5 6l1.4 1.4-4.6 4.6 4.6 4.6-1.4 1.4-6-6z'],
  ['ArrowUp', 'Up', 'M6 14.5l6-6 6 6-1.4 1.4-4.6-4.6-4.6 4.6z'],
  ['ArrowDown', 'Down', 'M6 9.5l6 6 6-6-1.4-1.4-4.6 4.6-4.6-4.6z'],
  ['ArrowRight', 'Right', 'M9.5 6l-1.4 1.4 4.6 4.6-4.6 4.6 1.4 1.4 6-6z'],
  ['Enter', 'OK'],
  ['BrowserBack', 'Back', 'M9 5l1.4 1.4-3.6 3.6H14a6 6 0 0 1 0 12h-4v-2h4a4 4 0 0 0 0-8H6.8l3.6 3.6L9 17l-6-6z'],
  ['full', 'Full screen', 'M4 4h6v2H6v4H4zM14 4h6v6h-2V6h-4zM4 14h2v4h4v2H4zM18 14h2v6h-6v-2h4z'],
];

function draw(path) {
  const make = (kind, facts) => {
    const it = document.createElementNS('http://www.w3.org/2000/svg', kind);
    Object.entries(facts).forEach(([name, value]) => it.setAttribute(name, value));
    return it;
  };
  const picture = make('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true' });
  picture.append(make('path', { d: path }));
  return picture;
}

/** Only a mouse can point. On a line that somebody may pay for by the MB, nothing comes without a press. */
function canWakeItself() {
  const { saveData, effectiveType, type } = navigator.connection ?? {};
  return matchMedia('(hover: hover)').matches && !saveData && !/2g|3g/.test(effectiveType) && type !== 'cellular';
}

/** Puts the remote there. [now] says which picture is on the TV. */
export function layOut(now) {
  const remote = Object.assign(document.createElement('div'), { className: 'remote' });
  remote.setAttribute('role', 'group');
  remote.setAttribute('aria-label', 'Remote');
  const keys = Object.fromEntries(KEYS.map(([name, label, path]) => {
    const key = Object.assign(document.createElement('button'), { type: 'button', className: `key ${name}`, title: label });
    key.append(path ? draw(path) : 'OK');
    if (path) key.setAttribute('aria-label', label);
    // On a keyboard its own keys do the same, so Tab passes these.
    if (name !== 'power' && name !== 'full') key.tabIndex = -1;
    return [name, key];
  }));
  const ring = Object.assign(document.createElement('div'), { className: 'ring' });
  ring.append(keys.ArrowUp, keys.ArrowLeft, keys.Enter, keys.ArrowRight, keys.ArrowDown);
  const lamp = Object.assign(document.createElement('span'), { className: 'led' });
  remote.append(keys.power, ring, keys.BrowserBack, keys.full, lamp);
  const words = Object.assign(document.createElement('p'), { className: 'label' });
  words.setAttribute('role', 'status');
  const about = [Object.assign(document.createElement('b'), { textContent: 'This TV works' }), ' ', `${canWakeItself() ? 'Point at it, or take' : 'Take'} the remote. The real app, with parts of free films and an invented server. About 4 MB.`];
  words.append(...about);
  // The fins of the logo, in the corner of the TV, while the app is on its way.
  const fins = document.querySelector('.invite .fins').cloneNode(true);
  fins.classList.add('wakes');
  glass.append(fins);
  const table = Object.assign(document.createElement('div'), { className: 'table' });
  table.append(remote, words);
  document.head.append(link);
  link.onload = () => set.append(table);

  // Somebody pressed for it, the page got the keys back, and it was switched off, after which only a press starts it again.
  let [isWanted, hasLetGo, isOff] = [false, false, false];
  let [live, panel, waking, waiting, rests] = [];

  const name = (label) => {
    keys.power.title = label;
    keys.power.setAttribute('aria-label', label);
  };
  const rest = (...text) => {
    clearTimeout(waiting);
    panel?.remove();
    live = panel = waking = null;
    isWanted = false;
    table.className = 'table';
    fins.classList.remove('is-starting');
    words.replaceChildren(...(text.length ? text : about));
    name('Switch on');
  };

  async function start() {
    table.classList.add('is-waking');
    fins.classList.add('is-starting');
    let kit;
    try {
      kit = await import('./live.js');
    } catch {
      return rest('It did not come. The pictures stay.');
    }
    if (!kit.isAble()) {
      remote.hidden = isOff = true;
      return rest(kit.WORDS.old);
    }

    const mine = live = new kit.Live(kit.STARTS[now()]);
    waiting = setTimeout(() => (words.textContent = kit.WORDS.long), 4000);
    mine.addEventListener('end', ({ detail: { hadFocus } }) => {
      rest();
      if (hadFocus) {
        keys.power.focus({ preventScroll: true });
      }
    });
    mine.addEventListener('change', () => {
      table.classList.toggle('has-keys', mine.hasKeys);
      hasLetGo ||= mine.isUsed && !mine.hasKeys;
    });
    mine.addEventListener('press', ({ detail }) => {
      const key = keys[detail];
      key?.classList.add('is-down');
      setTimeout(() => key?.classList.remove('is-down'), 160);
    });
    try {
      await mine.load();
    } catch (error) {
      if (live === mine) {
        mine.end();
        rest(kit.nameProblem(error));
      }
      return;
    }

    clearTimeout(waiting);
    words.replaceChildren(...about);
    table.className = 'table is-on';
    fins.classList.remove('is-starting');
    name('Switch off');
    if (!mine.isAlone) {
      panel = kit.makePanel(mine, []);
      glass.after(panel);
    }
    mine.show();
    if (isWanted || mine.isAlone) {
      mine.take();
    }
    // Who never touched it has only come by.
    const watch = new IntersectionObserver(([{ isIntersecting }]) => isIntersecting || mine.isUsed || mine.end());
    watch.observe(glass);
    mine.addEventListener('end', () => watch.disconnect());
  }

  /** Done once the app is there, or does not come. [isPressed] says that somebody has pressed for it, and did not only point at the TV. */
  const wake = ({ isPressed }) => {
    isWanted ||= isPressed;
    return (waking ??= start());
  };

  glass.addEventListener('pointerenter', ({ pointerType }) => {
    hasLetGo = false;
    if (pointerType === 'mouse' && !isOff && canWakeItself()) {
      rests = setTimeout(() => wake({ isPressed: false }), REST);
    }
  });
  glass.addEventListener('pointerleave', () => clearTimeout(rests));

  // Whoever points at the TV and presses an arrow means the TV.
  addEventListener('keydown', (event) => {
    const isFree = document.activeElement === document.body || glass.contains(document.activeElement);
    const isMeant = live?.isOn && !live.hasKeys && !hasLetGo && glass.matches(':hover') && isFree;
    if (isMeant && (event.key === 'Enter' || event.key.startsWith('Arrow')) && !event.ctrlKey && !event.altKey && !event.metaKey) {
      event.preventDefault();
      event.stopImmediatePropagation();
      live.take();
      live.app.frame.press(event.key);
    }
  }, true);

  // The remote. A long press on OK is a long press in the app.
  keys.power.addEventListener('click', () => {
    if (live && (live.isOn || isWanted)) {
      isOff = true;
      return live.end();
    }

    wake({ isPressed: true });
  });
  keys.full.addEventListener('click', async () => {
    await wake({ isPressed: true });
    live?.fill(true);
  });
  for (const [name, key] of Object.entries(keys)) {
    if (name === 'power' || name === 'full') {
      continue;
    }

    const lift = () => key.matches('.is-held') && (key.classList.remove('is-held'), live?.app?.frame.press(name, 'keyup'));
    key.addEventListener('pointerdown', (event) => {
      if (!live?.isOn || event.button) {
        return;
      }

      key.setPointerCapture(event.pointerId);
      key.classList.add('is-held');
      if (!live.hasKeys) live.take();
      live.app.frame.press(name, 'keydown');
    });
    key.addEventListener('pointerup', lift);
    key.addEventListener('pointercancel', lift);
    // The keys stay with the app.
    key.addEventListener('mousedown', (event) => event.preventDefault());
    key.addEventListener('click', ({ detail }) => {
      if (!live?.isOn) {
        wake({ isPressed: true });
      } else if (!detail) {
        live.take();
        live.app.frame.press(name);
      }
    });
  }
}
