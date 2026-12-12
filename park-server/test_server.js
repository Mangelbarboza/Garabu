const assert = require('assert');
const http = require('http');
const WebSocket = require('ws');
const { server, wss } = require('./server');

function waitForMessage(ws, predicate) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Timeout esperando mensaje WS')), 4000);
    const handler = (raw) => {
      const msg = JSON.parse(raw.toString('utf8'));
      if (predicate(msg)) {
        clearTimeout(timer);
        ws.off('message', handler);
        resolve(msg);
      }
    };
    ws.on('message', handler);
  });
}

async function run() {
  await new Promise((resolve) => server.listen(0, resolve));
  const port = server.address().port;

  // 1. Verificar /health
  const health = await new Promise((resolve, reject) => {
    http.get(`http://127.0.0.1:${port}/health`, (res) => {
      let body = '';
      res.on('data', (c) => (body += c));
      res.on('end', () => resolve(JSON.parse(body)));
    }).on('error', reject);
  });
  assert.strictEqual(health.ok, true);
  assert.strictEqual(health.maxPerRoom, 25);

  // 2. Conectar 2 mascotas y verificar join, move, chat y leave
  const ws1 = new WebSocket(`ws://127.0.0.1:${port}`);
  const ws2 = new WebSocket(`ws://127.0.0.1:${port}`);
  await Promise.all([
    new Promise((r) => ws1.once('open', r)),
    new Promise((r) => ws2.once('open', r)),
  ]);

  const w1Promise = waitForMessage(ws1, (m) => m.t === 'welcome');
  ws1.send(JSON.stringify({ t: 'join', id: 'pet_a', name: 'Saguate', owners: 'Angel y Nicole', level: 4, streak: 7, x: 0.3, y: 0.4 }));
  const w1 = await w1Promise;
  assert.strictEqual(w1.roomNumber, 1);
  assert.strictEqual(w1.peers.length, 0);

  const joinNotifPromise = waitForMessage(ws1, (m) => m.t === 'peer_join' && m.peer.id === 'pet_b');
  const w2Promise = waitForMessage(ws2, (m) => m.t === 'welcome');
  ws2.send(JSON.stringify({ t: 'join', id: 'pet_b', name: 'Michi', owners: 'Sofi', level: 2, streak: 3, x: 0.7, y: 0.6 }));
  const [joinNotif, w2] = await Promise.all([joinNotifPromise, w2Promise]);
  assert.strictEqual(joinNotif.peer.name, 'Michi');
  assert.strictEqual(w2.peers.length, 1);
  assert.strictEqual(w2.peers[0].id, 'pet_a');

  const moveNotifPromise = waitForMessage(ws2, (m) => m.t === 'move' && m.id === 'pet_a');
  ws1.send(JSON.stringify({ t: 'move', x: 0.55, y: 0.65 }));
  const moveNotif = await moveNotifPromise;
  assert.strictEqual(moveNotif.x, 0.55);
  assert.strictEqual(moveNotif.y, 0.65);

  const chatNotifPromise = waitForMessage(ws2, (m) => m.t === 'chat' && m.id === 'pet_a');
  ws1.send(JSON.stringify({ t: 'chat', text: '¡Hola desde el parquecito!' }));
  const chatNotif = await chatNotifPromise;
  assert.strictEqual(chatNotif.text, '¡Hola desde el parquecito!');

  const leavePromise = waitForMessage(ws2, (m) => m.t === 'peer_leave' && m.id === 'pet_a');
  ws1.close();
  const leaveMsg = await leavePromise;
  assert.strictEqual(leaveMsg.id, 'pet_a');

  ws2.close();
  wss.close();
  await new Promise((r) => server.close(r));
  console.log('OK: park-server pruebas WebSocket pasaron 100%');
  process.exit(0);
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
