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

  // 2. Conectar a Angel (user1) y Nicole (user2) con la MISMA mascota + un vecino (Michi)
  const wsAngel = new WebSocket(`ws://127.0.0.1:${port}`);
  const wsNicole = new WebSocket(`ws://127.0.0.1:${port}`);
  const wsNeighbor = new WebSocket(`ws://127.0.0.1:${port}`);
  await Promise.all([
    new Promise((r) => wsAngel.once('open', r)),
    new Promise((r) => wsNicole.once('open', r)),
    new Promise((r) => wsNeighbor.once('open', r)),
  ]);

  // Angel entra primero con Saguate (pareja, 1 conectado)
  const wAngelP = waitForMessage(wsAngel, (m) => m.t === 'welcome');
  wsAngel.send(JSON.stringify({
    t: 'join', id: 'pet_saguate', userId: 'u_angel', userName: 'Angel',
    isCouple: true, name: 'Saguate', owners: 'Angel y Nicole', level: 4, streak: 7, x: 0.3, y: 0.4,
  }));
  const wAngel = await wAngelP;
  assert.strictEqual(wAngel.roomNumber, 1);
  assert.strictEqual(wAngel.onlineOwners, 1);
  assert.strictEqual(wAngel.isCouple, true);

  // Vecino Michi (soltero) entra al mismo parque
  const wNeighborP = waitForMessage(wsNeighbor, (m) => m.t === 'welcome');
  wsNeighbor.send(JSON.stringify({
    t: 'join', id: 'pet_michi', userId: 'u_sofi', userName: 'Sofi',
    isCouple: false, name: 'Michi', owners: 'Sofi', level: 2, streak: 3, x: 0.7, y: 0.6,
  }));
  const wNeighbor = await wNeighborP;
  assert.strictEqual(wNeighbor.peers.length, 1);
  assert.strictEqual(wNeighbor.peers[0].isCouple, true);
  assert.strictEqual(wNeighbor.peers[0].onlineOwners, 1);

  // Nicole entra con el MISMO pet_saguate: NO debe expulsar a Angel y onlineOwners sube a 2!
  const angelUpdateP = waitForMessage(wsAngel, (m) => m.t === 'peer_update' && m.id === 'pet_saguate');
  const neighborUpdateP = waitForMessage(wsNeighbor, (m) => m.t === 'peer_update' && m.id === 'pet_saguate');
  const wNicoleP = waitForMessage(wsNicole, (m) => m.t === 'welcome');
  wsNicole.send(JSON.stringify({
    t: 'join', id: 'pet_saguate', userId: 'u_nicole', userName: 'Nicole',
    isCouple: true, name: 'Saguate', owners: 'Angel y Nicole', level: 4, streak: 7, x: 0.8, y: 0.8,
  }));
  const [angelUpdate, neighborUpdate, wNicole] = await Promise.all([angelUpdateP, neighborUpdateP, wNicoleP]);
  assert.strictEqual(wNicole.roomNumber, 1);
  assert.strictEqual(wNicole.onlineOwners, 2);
  assert.strictEqual(wNicole.x, 0.3); // Conserva posición real de Saguate
  assert.strictEqual(wNicole.joinedPartnerName, 'Angel');
  assert.strictEqual(angelUpdate.onlineOwners, 2);
  assert.strictEqual(neighborUpdate.onlineOwners, 2);

  // Nicole mueve a Saguate -> Angel y el vecino reciben el movimiento
  const angelMoveP = waitForMessage(wsAngel, (m) => m.t === 'move' && m.id === 'pet_saguate');
  const neighborMoveP = waitForMessage(wsNeighbor, (m) => m.t === 'move' && m.id === 'pet_saguate');
  wsNicole.send(JSON.stringify({ t: 'move', x: 0.55, y: 0.65 }));
  const [angelMove, neighborMove] = await Promise.all([angelMoveP, neighborMoveP]);
  assert.strictEqual(angelMove.x, 0.55);
  assert.strictEqual(neighborMove.y, 0.65);

  // Nicole envía chat con su color de borde personalizado -> Angel y vecino reciben el color
  const angelChatP = waitForMessage(wsAngel, (m) => m.t === 'chat' && m.id === 'pet_saguate');
  wsNicole.send(JSON.stringify({ t: 'chat', text: '¡Hola amor!', bubbleColor: 0xFF2E86AB }));
  const angelChat = await angelChatP;
  assert.strictEqual(angelChat.text, '¡Hola amor!');
  assert.strictEqual(angelChat.bubbleColor, 0xFF2E86AB);

  // Duelo en el parque: Angel reta al vecino Michi a Conecta 4, Michi acepta y juegan en vivo
  const incomingP = waitForMessage(wsNeighbor, (m) => m.t === 'duel_incoming' && m.fromPetId === 'pet_saguate');
  wsAngel.send(JSON.stringify({ t: 'duel_invite', targetPetId: 'pet_michi', gameKey: 'p2p_conecta4' }));
  const incoming = await incomingP;
  assert.strictEqual(incoming.gameKey, 'p2p_conecta4');

  const startHostP = waitForMessage(wsAngel, (m) => m.t === 'duel_start');
  const startGuestP = waitForMessage(wsNeighbor, (m) => m.t === 'duel_start');
  wsNeighbor.send(JSON.stringify({ t: 'duel_response', inviteId: incoming.inviteId, accept: true }));
  const [startHost, startGuest] = await Promise.all([startHostP, startGuestP]);
  assert.strictEqual(startHost.isHost, true);
  assert.strictEqual(startGuest.isHost, false);
  assert.strictEqual(startHost.duelId, startGuest.duelId);

  const relayP = waitForMessage(wsNeighbor, (m) => m.t === 'duel_msg' && m.duelId === startHost.duelId);
  wsAngel.send(JSON.stringify({ t: 'duel_msg', duelId: startHost.duelId, payload: { t: 'drop', col: 3 } }));
  const relayed = await relayP;
  assert.strictEqual(relayed.payload.col, 3);

  const endedP = waitForMessage(wsNeighbor, (m) => m.t === 'duel_ended' && m.duelId === startHost.duelId);
  wsAngel.send(JSON.stringify({ t: 'duel_leave', duelId: startHost.duelId }));
  await endedP;

  // Angel sale -> Saguate SIGUE en el parque porque Nicole sigue adentro (onlineOwners baja a 1)
  const nicoleDownP = waitForMessage(wsNicole, (m) => m.t === 'peer_update' && m.id === 'pet_saguate');
  wsAngel.close();
  const nicoleDown = await nicoleDownP;
  assert.strictEqual(nicoleDown.onlineOwners, 1);

  // Nicole sale -> ahora sí Saguate abandona el parque (peer_leave)
  const leaveP = waitForMessage(wsNeighbor, (m) => m.t === 'peer_leave' && m.id === 'pet_saguate');
  wsNicole.close();
  const leaveMsg = await leaveP;
  assert.strictEqual(leaveMsg.id, 'pet_saguate');

  wsNeighbor.close();
  wss.close();
  await new Promise((r) => server.close(r));
  console.log('OK: park-server pruebas cooperativas + colores pasaron 100%');
  process.exit(0);
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
