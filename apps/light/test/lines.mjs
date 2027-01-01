import { createHash } from 'node:crypto';

/** The apps that hear at once what happens on the server of this [http]. */
export function linesOf(http) {
  const lines = new Set();
  http.on('upgrade', (request, socket) => {
    const accept = createHash('sha1').update(request.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64');
    socket.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ' + accept + '\r\n\r\n');
    const line = { address: request.url, say(message) {
      const text = Buffer.from(JSON.stringify(message));
      const head = text.length < 126 ? Buffer.from([0x81, text.length]) : Buffer.from([0x81, 126, text.length >> 8, text.length & 255]);
      socket.write(Buffer.concat([head, text]));
    } };
    lines.add(line);
    // Whatever the app says, it is only that it is still there, or that it goes.
    socket.on('data', ([head]) => (head & 15) === 8 ? socket.end() : line.say({ MessageType: 'KeepAlive' }));
    socket.on('error', () => {});
    socket.on('close', () => lines.delete(line));
  });
  return lines;
}
