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

  // Test friends_status (0 Firebase!)
  const fStatusP = waitForMessage(wsAngel, (m) => m.t === 'friends_status');
  wsAngel.send(JSON.stringify({ t: 'friends_status', petIds: ['pet_michi', 'pet_offline'] }));
  const fStatus = await fStatusP;
  assert.strictEqual(fStatus.online.pet_michi.roomNumber, 1);
  assert.strictEqual(fStatus.online.pet_offline, undefined);

  // Test 1v1 con pareja conectada: Angel reta a Michi -> Nicole entra automático en duel_spectate
  const incSpecP = waitForMessage(wsNeighbor, (m) => m.t === 'duel_incoming');
  wsAngel.send(JSON.stringify({ t: 'duel_invite', targetPetId: 'pet_michi', gameKey: 'p2p_pong' }));
  const incSpec = await incSpecP;
  const specStartP = waitForMessage(wsNicole, (m) => m.t === 'duel_spectate');
  const hostStartP = waitForMessage(wsAngel, (m) => m.t === 'duel_start');
  wsNeighbor.send(JSON.stringify({ t: 'duel_response', inviteId: incSpec.inviteId, accept: true }));
  const [specStart, hostStart] = await Promise.all([specStartP, hostStartP]);
  assert.strictEqual(specStart.duelId, hostStart.duelId);

  // El espectador recibe duel_msg en vivo
  const specRelayP = waitForMessage(wsNicole, (m) => m.t === 'duel_msg');
  wsAngel.send(JSON.stringify({ t: 'duel_msg', duelId: hostStart.duelId, payload: { t: 's', p: 1 } }));
  const specRelay = await specRelayP;
  assert.strictEqual(specRelay.payload.p, 1);

  // Al salir el jugador, el espectador también recibe duel_ended
  const specEndP = waitForMessage(wsNicole, (m) => m.t === 'duel_ended');
  wsAngel.send(JSON.stringify({ t: 'duel_leave', duelId: hostStart.duelId }));
  await specEndP;

  // Test 2v2 sin bots: con solo 3 personas en la sala, crear sala 2v2 debe fallar
  const notEnoughP = waitForMessage(wsAngel, (m) => m.t === 'lobby2v2_error');
  wsAngel.send(JSON.stringify({ t: 'lobby2v2_create', gameKey: 'p2p_2v2_tira_cuerda', targetPetId: 'pet_michi' }));
  const notEnough = await notEnoughP;
  assert.strictEqual(notEnough.code, 'not_enough_players');

  // Entra una 4ta persona (Luna, soltera) al parquecito -> ahora sí se puede armar sala 2v2 (4/4 reales)
  const wsLuna = new WebSocket(`ws://127.0.0.1:${port}`);
  await new Promise((r) => wsLuna.once('open', r));
  const wLunaP = waitForMessage(wsLuna, (m) => m.t === 'welcome');
  wsLuna.send(JSON.stringify({
    t: 'join', id: 'pet_luna', userId: 'u_mateo', userName: 'Mateo',
    isCouple: false, name: 'Luna', owners: 'Mateo', level: 3, streak: 5, x: 0.4, y: 0.7,
  }));
  await wLunaP;

  // Angel abre sala 2v2 retando a Michi -> Angel (slot 0) y Nicole (slot 1) entran automático, Michi recibe invitación
  const angelLobP = waitForMessage(wsAngel, (m) => m.t === 'lobby2v2_state');
  const nicoleLobP = waitForMessage(wsNicole, (m) => m.t === 'lobby2v2_state');
  const michiInvP = waitForMessage(wsNeighbor, (m) => m.t === 'lobby2v2_incoming');
  wsAngel.send(JSON.stringify({ t: 'lobby2v2_create', gameKey: 'p2p_2v2_tira_cuerda', targetPetId: 'pet_michi' }));
  const [angelLob, nicoleLob, michiInv] = await Promise.all([angelLobP, nicoleLobP, michiInvP]);
  assert.strictEqual(angelLob.filledCount, 2);
  assert.strictEqual(angelLob.canStart, false);
  assert.strictEqual(nicoleLob.mySlot, 1);

  // Michi acepta -> entra a slot 2 (3/4). Intentar iniciar con 3/4 debe fallar (sin bots!)
  const lob3P = waitForMessage(wsAngel, (m) => m.t === 'lobby2v2_state' && m.filledCount === 3);
  wsNeighbor.send(JSON.stringify({ t: 'lobby2v2_respond', lobbyId: michiInv.lobbyId, inviteId: michiInv.inviteId, accept: true }));
  const lob3 = await lob3P;
  assert.strictEqual(lob3.canStart, false);

  const need4P = waitForMessage(wsAngel, (m) => m.t === 'lobby2v2_error');
  wsAngel.send(JSON.stringify({ t: 'lobby2v2_start', lobbyId: angelLob.lobbyId }));
  const need4 = await need4P;
  assert.strictEqual(need4.code, 'need_4_players');

  // Angel invita a Luna del mismo parquecito al slot 3 -> Luna acepta -> 4/4 listos!
  const lunaInvP = waitForMessage(wsLuna, (m) => m.t === 'lobby2v2_incoming');
  wsAngel.send(JSON.stringify({ t: 'lobby2v2_invite', lobbyId: angelLob.lobbyId, targetPetId: 'pet_luna', slotIndex: 3 }));
  const lunaInv = await lunaInvP;

  const lob4P = waitForMessage(wsAngel, (m) => m.t === 'lobby2v2_state' && m.filledCount === 4);
  wsLuna.send(JSON.stringify({ t: 'lobby2v2_respond', lobbyId: lunaInv.lobbyId, inviteId: lunaInv.inviteId, accept: true }));
  const lob4 = await lob4P;
  assert.strictEqual(lob4.canStart, true);

  // Iniciar partida 2v2 -> los 4 jugadores reales reciben duel_start con slots 0,1,2,3
  const s0P = waitForMessage(wsAngel, (m) => m.t === 'duel_start');
  const s1P = waitForMessage(wsNicole, (m) => m.t === 'duel_start');
  const s2P = waitForMessage(wsNeighbor, (m) => m.t === 'duel_start');
  const s3P = waitForMessage(wsLuna, (m) => m.t === 'duel_start');
  wsAngel.send(JSON.stringify({ t: 'lobby2v2_start', lobbyId: angelLob.lobbyId }));
  const [s0, s1, s2, s3] = await Promise.all([s0P, s1P, s2P, s3P]);
  assert.strictEqual(s0.slot, 0);
  assert.strictEqual(s1.slot, 1);
  assert.strictEqual(s2.slot, 2);
  assert.strictEqual(s3.slot, 3);
  assert.strictEqual(s0.opponentName, 'Michi + Luna');
  assert.strictEqual(s2.myTeamName, 'Michi + Luna');
  wsAngel.send(JSON.stringify({ t: 'duel_leave', duelId: s0.duelId }));
  wsLuna.close();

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
