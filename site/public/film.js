// The link to the film opens it over the page, as in a cinema. What is shown there is the page that the link leads to, see film/film.js.
// The same page is in the band below the rooms, and plays there by itself.
(() => {
  const link = document.querySelector('.watch a');
  const cinema = document.querySelector('.cinema');
  const frame = cinema.querySelector('iframe');
  // What a browser shows in the place of a page that did not come is not ours to look into.
  const getFilm = (it = frame) => it.contentDocument?.defaultView.everyfinFilm;
  const frames = [...document.querySelectorAll('iframe.film')];
  const close = () => cinema.close();
  let [isComing, hasKeys, watcher] = [false, false];
  /** What had the keys before the film. */
  let home = link;
  const goHome = () => home.focus({ preventScroll: true });
  /** What to do once it is closed. */
  let next = goHome;

  // Safari plays with sound only within the press. So the page around the film is there before that, once all else is: a few small
  // files, and nothing of the film.
  const prepare = () => {
    if (!isComing && !getFilm()) {
      isComing = true;
      frame.src = link.href;
    }
  };
  addEventListener('load', () => setTimeout(prepare, 1000));

  /** There is only one film at a time: that in [mine]. */
  const endOther = (mine) => frames.forEach((it) => it !== mine && getFilm(it)?.rest());
  /** It is the same film in both places. Whoever has seen it in one finds what leads on in the other. */
  const tellSeen = () => frames.some((it) => getFilm(it)?.isSeen) && frames.forEach((it) => getFilm(it)?.see());
  /** Says that something about the film is not as it was. The app in the TV listens for that, see live.js. */
  const tell = () => frame.dispatchEvent(new Event('film', { bubbles: true }));
  document.addEventListener('film', ({ target }) => {
    if (getFilm(target)?.isPlaying) {
      endOther(target);
    }
    tellSeen();
  });
  frames.forEach((it) => it.addEventListener('load', tellSeen));

  /** Has a press opened it? The buttons of the browser do too, and then it waits for one. */
  let isPressed = false;
  const begin = () => {
    if (!getFilm()) {
      // The line broke off. The browser says so better.
      location.assign(link.href);
      return;
    }

    isPressed ? getFilm().begin(hasKeys) : getFilm().rest();
    // Chrome keeps the keys to itself while its own controls have them, but says that Escape was among them.
    const { CloseWatcher } = frame.contentWindow;
    watcher = CloseWatcher && new CloseWatcher();
    watcher?.addEventListener('close', close);
  };
  frame.addEventListener('load', () => {
    isComing = false;
    const page = frame.contentDocument;
    page?.addEventListener('keydown', ({ key }) => key === 'Escape' && !page.fullscreenElement && close());
    page?.querySelector('.get')?.addEventListener('click', (event) => {
      event.preventDefault();
      next = () => location.assign('#get');
      close();
    });
    if (cinema.open) {
      begin();
    }
  });
  cinema.addEventListener('try', (event) => {
    event.stopPropagation();
    next = () => document.dispatchEvent(new Event('try'));
    close();
  });

  // Whoever was in the app goes back to it. A press takes the keys from there before it counts as one.
  link.addEventListener('pointerdown', () => { home = document.activeElement.closest('.live, .live iframe') ? document.activeElement : link });
  /** Is this the step of the browser in which the film lies over the page? */
  const isItsStep = () => history.state?.everyfin === 'film';
  const open = (isByPress) => {
    isPressed = isByPress;
    prepare();
    endOther(frame);
    cinema.showModal();
    tell();
    // The page does not move behind it. With a part of the page in the address, browsers would go there once it is closed.
    history.scrollRestoration = 'manual';
    if (isByPress) {
      // The button of a phone that goes back closes the film, and does not leave the page.
      history.pushState({ everyfin: 'film' }, '');
    }
    if (!isComing) {
      begin();
    }
  };
  link.addEventListener('click', (event) => {
    if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) {
      return;
    }

    event.preventDefault();
    hasKeys = event.detail === 0;
    if (hasKeys) {
      home = link;
    }
    open(true);
  });

  cinema.querySelector('button').addEventListener('click', close);
  // Back closes it, and Forward opens it again. So does whoever loads the page anew with the film open.
  const follow = () => {
    if (!isItsStep()) {
      close();
    } else if (!cinema.open) {
      open(false);
    }
  };
  addEventListener('popstate', follow);
  // The arrow keys are for the TV behind it.
  cinema.addEventListener('keydown', (event) => event.stopPropagation());
  cinema.addEventListener('close', () => {
    watcher?.destroy();
    getFilm()?.stop();
    tell();
    const step = next;
    next = goHome;
    // Browsers move the page only after they have said that they went back.
    const goOn = () => setTimeout(() => {
      history.scrollRestoration = 'auto';
      step();
    });
    if (!isItsStep()) {
      goOn();
      return;
    }

    // That step goes first. The downloads and the app, on a phone, have one of their own.
    addEventListener('popstate', goOn, { once: true });
    history.back();
  });
  follow();
})();
