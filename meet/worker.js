// https://meet.everyfin.org: where a device that shows a QR code and the phone that has read it find each other, when the
// phone cannot reach the device itself.
//
// The device opens a WebSocket at /<name>, and the phone posts a letter there. The name comes from the key in the QR code and
// says nothing about it, and the letter can only be read with that key (packages/core/lib/src/accounts/letter_key.dart).
// Nothing of it is written down: a letter goes on to whoever waits at that moment, or to nobody.

const names = /^\/[0-9a-f]{32}$/;
const mostBytes = 16 * 1024;
// How long the device has to say that it could read a letter.
const answerLimit = 3000;
// Whoever still waits after this long is asked to come again, with a new name.
const waitLimit = 60 * 60 * 1000;
// The page for phones without the app posts letters too.
const page = { 'Access-Control-Allow-Origin': 'https://everyfin.org' };

const say = (status) => new Response(null, { status, headers: page });

export default {
  async fetch(request, { MEETINGS, LIMIT }) {
    const { pathname } = new URL(request.url);
    const isWaiting = request.method === 'GET' && request.headers.get('Upgrade') === 'websocket';
    if (!names.test(pathname) || !(isWaiting || request.method === 'POST')) {
      return say(404);
    }

    const { success } = await LIMIT.limit({ key: request.headers.get('CF-Connecting-IP') ?? '' });
    if (!success) {
      return say(429);
    }

    if (Number(request.headers.get('Content-Length') ?? 0) > mostBytes) {
      return say(413);
    }

    return MEETINGS.get(MEETINGS.idFromName(pathname)).fetch(request);
  },
};

export class Meeting {
  constructor(state) {
    this.state = state;
    // Who waits for the answer to a letter, by the ID that it has on its way.
    this.answers = new Map();
  }

  async fetch(request) {
    return request.method === 'POST' ? this.handOn(request) : this.wait();
  }

  async wait() {
    // Only one device has the name. When it comes again, its line before is a dead one.
    this.end(1000);
    const { 0: outside, 1: inside } = new WebSocketPair();
    // The meeting sleeps meanwhile, and the line stays.
    this.state.acceptWebSocket(inside);
    await this.state.storage.setAlarm(Date.now() + waitLimit);
    return new Response(null, { status: 101, webSocket: outside });
  }

  async handOn(request) {
    const letter = new Uint8Array(await request.arrayBuffer());
    const [device] = this.state.getWebSockets();
    if (letter.length === 0 || letter.length > mostBytes || !device) {
      return say(404);
    }

    const id = crypto.randomUUID();
    const answer = new Promise((tell) => {
      this.answers.set(id, tell);
      setTimeout(() => tell(false), answerLimit);
    });
    try {
      device.send(JSON.stringify({ id, letter: btoa(String.fromCharCode(...letter)) }));
      return say((await answer) ? 204 : 404);
    } catch {
      return say(404);
    } finally {
      this.answers.delete(id);
    }
  }

  webSocketMessage(_, message) {
    try {
      const { id, isRead } = JSON.parse(message);
      this.answers.get(id)?.(isRead === true);
    } catch {
      // Nothing that a device of ours says.
    }
  }

  async webSocketClose(line) {
    // Until it is answered, the other end waits.
    line.close();
    if (this.state.getWebSockets().length === 0) {
      await this.state.storage.deleteAll();
      await this.state.storage.deleteAlarm();
    }
  }

  async alarm() {
    this.end(1001);
    await this.state.storage.deleteAll();
  }

  end(code) {
    for (const line of this.state.getWebSockets()) {
      line.close(code);
    }
  }
}
