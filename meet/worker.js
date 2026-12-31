// https://meet.everyfin.org: where a device that shows a QR code and the phone that has read it find each other, when the
// phone cannot reach the device itself.
//
// The device opens a WebSocket at /<name>, and the phone posts a letter there. The name comes from the key in the QR code and
// says nothing about it, and the letter can only be read with that key (packages/core/lib/src/accounts/letter_key.dart).
// Nothing of it is written down: a letter goes on to whoever waits at that moment, or to nobody.

const names = /^\/[0-9a-f]{32}$/;
const mostBytes = 16 * 1024;
// How long the device has to say whether it could read a letter.
const answerLimit = 3000;
// Whoever still waits after this long is asked to come again, with a new name.
const waitLimit = 60 * 60 * 1000;
// The page for phones without the app posts letters too, and so do the pages that are an app on a TV.
// Nobody knows what somebody has written into an answer, so no browser may take it for a page of this place.
const headers = {
  'Access-Control-Allow-Origin': '*',
  'Content-Type': 'application/octet-stream',
  'X-Content-Type-Options': 'nosniff',
  'Content-Security-Policy': "default-src 'none'; sandbox",
};
// A letter that no device can read, and each says so.
const nothing = new Uint8Array(1);
// How a device that is a page makes sure that the line stays.
const beat = '{}';

const say = (status, letter = null) => new Response(letter, { status, headers });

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
    // Nobody has to wake up for that.
    state.setWebSocketAutoResponse(new WebSocketRequestResponsePair(beat, beat));
  }

  async fetch(request) {
    return request.method === 'POST' ? this.handOn(request) : this.wait();
  }

  async wait() {
    // Only one device has the name, and whoever has read its code knows that as well. So it keeps its place for as long as it
    // answers. When it comes again itself, its line before is a dead one.
    let device;
    while ((device = this.findDevice())) {
      if ((await this.ask(device, nothing)) !== undefined) {
        return say(409);
      }
      device.close(1000);
    }

    const { 0: outside, 1: inside } = new WebSocketPair();
    // The meeting sleeps meanwhile, and the line stays.
    this.state.acceptWebSocket(inside);
    await this.state.storage.setAlarm(Date.now() + waitLimit);
    return new Response(null, { status: 101, webSocket: outside });
  }

  async handOn(request) {
    const letter = new Uint8Array(await request.arrayBuffer());
    const device = this.findDevice();
    if (letter.length === 0 || letter.length > mostBytes || !device) {
      return say(404);
    }

    const written = await this.ask(device, letter);
    return written ? say(written.length ? 200 : 204, written.length ? written : null) : say(404);
  }

  findDevice() {
    return this.state.getWebSockets().find((line) => line.readyState === WebSocket.READY_STATE_OPEN);
  }

  // Returns what the device writes back, null when it could not read the letter, and undefined when it says nothing.
  async ask(device, letter) {
    const id = crypto.randomUUID();
    try {
      return await new Promise((tell) => {
        this.answers.set(id, tell);
        setTimeout(tell, answerLimit);
        device.send(JSON.stringify({ id, letter: btoa(String.fromCharCode(...letter)) }));
      });
    } catch {
      return undefined;
    } finally {
      this.answers.delete(id);
    }
  }

  webSocketMessage(_, message) {
    try {
      const { id, isRead, letter = '' } = JSON.parse(message);
      const written = Uint8Array.from(atob(letter), (sign) => sign.charCodeAt(0));
      this.answers.get(id)?.(isRead === true && written.length <= mostBytes ? written : null);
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
