import { readFileSync } from 'node:fs';

const root = '/everyfin/api/requests/1/';
const day = 86400000;

/** Invented titles which the sample library does not have, and two that it does. */
const films = {
  101: ['Low Tide', 2019, 'spring'], 102: ['Night Ferry', 2021, 'coffee-run'], 103: ['Paper Moons', 2024, 'hero'],
  104: ['Salt Road', 2023, 'sintel'], 105: ['The Long Thaw', 2020, 'glass-half'], 106: ['Charge', 2022, 'charge'],
  107: ['North Window', 2022, 'wing-it'], 108: ['Big Buck Bunny', 2008, 'big-buck-bunny'], 109: ['Second Shore', 2025, 'elephants-dream'],
  110: ['A Room of Rain', 2016, 'singularity'], 111: ['The Lamplighter', 2014, 'cosmos-laundromat'], 112: ['Stone Orchard', 2012, 'tears-of-steel'],
  113: ['Slow Water', 2011, 'the-daily-dweebs'], 114: ['Wintering', 2009, 'sprite-fright'], 115: ['Copper Sky', 2017, 'spring'],
};
const series = { 201: ['Harbour Lights', 2018, 'caminandes'], 202: ['Quiet Hours', 2022, 'cosmos-laundromat'] };
const people = { 401: ['Mara Lindqvist', 'actor'], 402: ['Jon Ashby', 'actor'], 403: ['Ines Okoro', 'director'] };
const rows = { 4: [101, 102, 103, 108, 107, 109, 110, 111, 112, 113, 114, 115], 5: [106, 108, 104, 105, 101], 9: [201, 202] };

/** What our plugin hands on from Seerr. Whoever is signed in is number 1 there. */
export class SeerrServer {
  /** [here] has the seasons that the library has of a series. */
  constructor({ now = Date.now(), permissions = 2, facts = {}, quota = {}, library = {}, here = {}, wishes, rows = [4, 6, 5, 8, 9] } = {}) {
    Object.assign(this, { now, permissions, facts, quota, library, here, rows });
    this.asked = [];
    this.held = [];
    this.wishes = wishes || [
      { id: 1, number: 102, asker: 2, days: 1 },
      { id: 2, number: 201, asker: 3, days: 2, seasons: [4, 5] },
      { id: 3, number: 103, status: 2, days: 1, downloads: [this.file(103, 40, 24)] },
      { id: 4, number: 104, status: 2, days: 3, home: 40 },
      { id: 5, number: 106, status: 5, days: 4, changed: 1 },
      { id: 6, number: 105, status: 3, days: 5, changed: 2 },
      { id: 7, number: 107, days: 0 },
    ];
  }

  /** On its way, [done] percent of it, and here in so many [minutes]. */
  file(id, done, minutes, episode) {
    return { downloadId: String(id), status: 'downloading', size: 1000, sizeLeft: 1000 - 10 * done,
      timeLeft: '00:' + String(minutes).padStart(2, '0') + ':00', episode };
  }

  time(days) {
    return new Date(this.now - days * day).toISOString();
  }

  about() {
    return { plugin: '0.12.0', features: { requests: { v: [1], on: !this.isTaken, state: this.isTaken ? 'not_for_you' : 'on' } } };
  }

  request(wish) {
    const { id, number, status = 1, asker = 1, seasons = [], is4k = false } = wish;
    return { id, status, is4k, type: number > 200 ? 'tv' : 'movie', createdAt: this.time(wish.days),
      updatedAt: this.time(wish.changed ?? wish.days), requestedBy: { id: asker, displayName: ['Alex', 'Ann', 'Ben'][asker - 1] },
      seasons: seasons.map(seasonNumber => ({ seasonNumber, status })) };
  }

  media(number, only) {
    const about = this.wishes.filter(wish => wish.number === number && (!only || wish === only));
    const id = this.library[number];
    if (!about.length && !id) return null;
    const part = is4k => {
      const status = about.filter(wish => !!wish.is4k === is4k).map(wish => ({ 1: 2, 2: 3, 5: 5 })[wish.status || 1] || 1);
      return !is4k && id ? (this.here[number] ? 4 : 5) : Math.max(1, ...status);
    };
    return { tmdbId: number, mediaType: number > 200 ? 'tv' : 'movie', status: part(false), status4k: part(true), jellyfinMediaId: id,
      seasons: (this.here[number] || []).map(seasonNumber => ({ seasonNumber, status: 5 })),
      downloadStatus: about.flatMap(wish => wish.downloads || []), requests: about.map(wish => this.request(wish)) };
  }

  card(number) {
    const isFilm = number < 200;
    const [name, year, picture] = (isFilm ? films : series)[number];
    return { id: number, mediaType: isFilm ? 'movie' : 'tv', [isFilm ? 'title' : 'name']: name,
      [isFilm ? 'releaseDate' : 'firstAirDate']: year + '-03-01', posterPath: `/${picture}-poster.jpg`, voteCount: 90, voteAverage: 7.4,
      backdropPath: `/${picture}-behind-wide.jpg`, mediaInfo: this.media(number),
      overview: `${name} is about people who wait for something, and about what they do until it is there. Nobody knows how long that takes, least of all those who say so.` };
  }

  title(number) {
    const isFilm = number < 200;
    const home = this.wishes.find(wish => wish.number === number)?.home;
    return { ...this.card(number), tagline: 'It comes when it comes.', runtime: isFilm ? 104 : undefined, status: 'Returning Series',
      genres: [{ id: 28, name: 'Drama' }, { id: 35, name: 'Mystery' }], externalIds: { tvdbId: number },
      releases: { results: home ? [{ iso_3166_1: 'GB', release_dates: [{ type: 4, release_date: this.time(-home) }] }] : [] },
      collection: number === 101 ? { id: 501 } : null,
      credits: { cast: Object.keys(people).slice(0, 2).map(id => ({ ...this.person(id), character: 'Somebody' })),
        crew: [{ ...this.person(403), job: 'Director' }] },
      seasons: isFilm ? undefined : [0, 1, 2, 3, 4, 5].map(seasonNumber => ({ seasonNumber, episodeCount: seasonNumber ? 6 + seasonNumber : 3,
        name: seasonNumber ? 'Season ' + seasonNumber : 'Specials', airDate: `${2017 + seasonNumber}-03-01` })) };
  }

  person(id) {
    return { id: Number(id), name: people[id][0], mediaType: 'person', birthday: '1978-04-02', placeOfBirth: 'Bergen, Norway',
      biography: `${people[id][0]} began on small stages and went on to films in which little is said.` };
  }

  page(numbers) {
    return { page: 1, totalPages: 1, results: numbers.map(number => this.card(number)) };
  }

  /** Keeps the answers to [questions], such as /^POST request$/, until it is let go. It counts them. */
  hold(questions) {
    const hold = { questions, count: 0 };
    hold.over = new Promise(done => {
      hold.letGo = () => {
        this.held = this.held.filter(other => other !== hold);
        done();
      };
    });
    this.held.push(hold);
    return hold;
  }

  /** Answers for the server of the tests, and says whether it did. */
  reply(request) {
    const { method, path, search, body, json, send } = request;
    const question = `${method} ${path.replace(root + 'api/v1/', '').replace('/everyfin/api/', '')}`;
    const hold = path.startsWith('/everyfin/') && this.held.find(({ questions }) => questions.test(question));
    if (hold) {
      hold.count++;
      hold.over.then(() => this.reply(request));
      return true;
    }
    const refusal = this.isAway ? [424, 'unreachable'] : this.isClosed ? [403, 'unknown_there'] : this.isTaken ? [403, 'not_for_you'] : null;
    if (refusal && path.startsWith(root)) {
      send(refusal[0], JSON.stringify({ state: refusal[1] }));
      return true;
    }
    const answer = this.answer({ method, path, search, body });
    if (!answer) return false;
    if (answer.picture) send(200, readFileSync(answer.picture), 'image/webp');
    else if (answer.status) send(answer.status, '');
    else json(answer.json);
    return true;
  }

  /** What it says to a question of the app, or the file of a picture. Nothing when it is not for this. */
  answer({ method = 'GET', path, search = '', body }) {
    if (path === '/everyfin/api/about') return { json: this.about() };
    if (!path.startsWith(root)) return;
    const picture = /picture\/w\d+\/([\w-]+)\.jpg$/.exec(path);
    if (picture) return { picture: `site/try/pictures/${picture[1]}-${picture[1].endsWith('wide') ? 640 : 320}.webp` };
    const place = path.slice(root.length + 'api/v1/'.length);
    this.asked.push(place + (body ? ' ' + JSON.stringify(body) : ''));
    const query = new URLSearchParams(search);
    const [kind, id, act] = place.split('/');
    const wish = this.wishes.find(wish => wish.id === Number(id));
    if (method === 'DELETE' && kind === 'request') {
      this.wishes = this.wishes.filter(other => other !== wish);
      return { status: 204 };
    }
    if (kind === 'request' && act) Object.assign(wish, { status: { approve: 2, decline: 3 }[act], changed: 0 });
    if (kind === 'request' && wish) return { json: this.request(wish) };
    if (kind === 'request' && body) {
      const added = { id: this.wishes.length + 1, number: body.mediaId, seasons: body.seasons, is4k: body.is4k, days: 0,
        status: this.permissions === 2 ? 2 : 1 };
      this.wishes.unshift(added);
      return { json: { ...this.request(added), media: this.media(added.number, added) } };
    }
    if (place === 'request' || /^user\/1\/requests$/.test(place)) {
      const found = this.wishes.filter(wish => place === 'request' ? query.get('filter') === 'all' || (wish.status || 1) === 1 : (wish.asker || 1) === 1);
      return { json: { pageInfo: { results: found.length }, results: found.map(wish => ({ ...this.request(wish), media: this.media(wish.number, wish) })) } };
    }
    const numbers = Object.keys({ ...films, ...series }).map(Number);
    const answers = {
      'settings/public': { initialized: true, applicationTitle: 'Seerr', mediaServerType: 2, enableSpecialEpisodes: true, ...this.facts },
      'auth/me': { id: 1, displayName: 'Alex', permissions: this.permissions },
      'settings/discover': this.rows.map((type, index) => ({ id: index + 1, type, enabled: true })),
      'request/count': { pending: this.wishes.filter(wish => (wish.status || 1) === 1).length },
      'user/1/quota': { movie: {}, tv: {}, ...this.quota },
      'user/1/settings/main': {},
      'genres/movie': ['Drama', 'Mystery', 'Comedy', 'Thriller', 'Documentary', 'Romance', 'Family'].map((name, index) => ({ id: index + 1, name })),
      'discover/trending': this.page(rows[4]),
      'discover/movies': this.page(rows[5]),
      'discover/tv': this.page(rows[9]),
      'collection/501': { parts: [101, 109, 110].map(number => this.card(number)) },
      search: this.page(numbers.filter(number => this.card(number).title?.toLowerCase().includes((query.get('query') || '').toLowerCase()))),
    };
    if (place in answers) return { json: answers[place] };
    if (kind === 'person') {
      return { json: act ? { cast: [101, 109, 201].map(number => ({ ...this.card(number), character: 'Somebody' })), crew: [] } : this.person(id) };
    }
    if (act === 'recommendations') return { json: this.page([110, 111, 112, 113].filter(number => number !== Number(id))) };
    if (kind === 'movie' || kind === 'tv') return { json: this.title(Number(id)) };
    if (kind === 'discover') return { json: this.page(numbers.filter(number => (number > 200) === (id === 'tv'))) };
    return { status: 404 };
  }
}
