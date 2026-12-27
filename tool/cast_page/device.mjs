// A pretended Chromecast: what it says to the page on it, whether that has Google's script or the one that stands in for it.
import { listen } from './line.mjs';

const SYSTEM = 'urn:x-cast:com.google.cast.system';
const MEDIA = 'urn:x-cast:com.google.cast.media';
const EVERYFIN = 'urn:x-cast:org.everyfin.cast';
/** Where Google's script looks for the device that it runs on. */
const PORT = 8008;
const PHONE = 'phone';

/** [facts] is what the device says of itself. */
export async function openDevice({ facts = {} } = {}) {
  /** Everything that the page has said, to whomever. */
  const heard = [];
  let write = () => {};
  let count = 0;
  const say = (namespace, senderId, data) => write(JSON.stringify({ namespace, senderId, data: JSON.stringify(data) }));
  const about = { applicationId: 'EVERYFIN', applicationName: 'Everyfin', sessionId: 'one', launchingSenderId: PHONE, launchedFrom: 'cast' };
  const greet = () => {
    const deviceCapabilities = { display_supported: true, is_hdr_supported: false, is_dv_supported: false, ...facts };
    say(SYSTEM, 'SystemSender', { type: 'ready', messagesVersion: '1.0', version: '1.68', closedCaption: {}, ...about, deviceCapabilities });
    say(SYSTEM, 'SystemSender', { type: 'visibilitychanged', visible: true });
    say(SYSTEM, 'SystemSender', { type: 'standbychanged', standby: false });
    say(SYSTEM, 'SystemSender', { type: 'senderconnected', senderId: PHONE, userAgent: 'Everyfin' });
  };
  const line = await listen(PORT, (writeNew) => {
    write = writeNew;
    return (text) => {
      const message = JSON.parse(text);
      const data = JSON.parse(message.data);
      heard.push({ namespace: message.namespace, to: message.senderId, data });
      if (message.namespace === SYSTEM && data.type === 'ready') greet();
    };
  });
  return {
    heard,
    /** What the page has said of itself, from first to last. */
    get states() {
      return heard.filter(({ namespace }) => namespace === EVERYFIN).map(({ data }) => data);
    },
    /** What the player has said last. */
    get status() {
      const { data } = heard.findLast((it) => it.namespace === MEDIA && it.data.type === 'MEDIA_STATUS' && it.data.status.length) || {};
      return data && data.status[0];
    },
    /** From the app on a phone, in our own words. */
    say: (data) => say(EVERYFIN, PHONE, data),
    /** The same in those of Google. Another sender is anything in the same network, such as the remote of the TV. */
    order(type, more, sender = PHONE) {
      const requestId = ++count;
      say(MEDIA, sender, { requestId, mediaSessionId: this.status?.mediaSessionId, type, ...more });
      return requestId;
    },
    press(type, more) {
      return this.order(type, more, 'other');
    },
    /** What the player has said to an order. The first is that it has heard it. */
    answersTo: (id) => heard.filter(({ namespace, data }) => namespace === MEDIA && data.requestId === id).map(({ data }) => data.type),
    /** A phone is there, or gone. It has said goodbye when that is `closed_by_peer`. */
    join: (senderId = PHONE) => say(SYSTEM, 'SystemSender', { type: 'senderconnected', senderId, userAgent: '' }),
    leave: (reason = 'transport_closed', senderId = PHONE) => say(SYSTEM, 'SystemSender', { type: 'senderdisconnected', senderId, reason }),
    close: line.close,
  };
}
