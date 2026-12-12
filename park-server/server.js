const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = Number(process.env.PORT) || 8080;
const MAX_PETS_PER_ROOM = 25;
const MAX_SPRITE_CHARS = 65000; // ~48 KB en base64 (suficiente para sprite aplanado 112x112)
const MAX_CHAT_LENGTH = 65;
const MIN_CHAT_INTERVAL_MS = 850;
const MIN_MOVE_INTERVAL_MS = 140;

/**
 * Salas en memoria: roomNumber -> Map<petId, PeerState>
 * 0 base de datos, 0 lecturas/escrituras externas.
 */
const rooms = new Map();

function clampCoord(value, fallback = 0.5) {
  const n = Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(0.07, Math.min(0.93, n));
}

function sanitizeText(raw, maxLen) {
  if (typeof raw !== 'string') return '';
  return raw.replace(/\s+/g, ' ').trim().slice(0, maxLen);
}

function findAvailableRoomNumber() {
  let num = 1;
  while (true) {
    const room = rooms.get(num);
    if (!room || room.size < MAX_PETS_PER_ROOM) {
      return num;
    }
    num += 1;
  }
}

function serializePeer(peer) {
  return {
    id: peer.id,
    name: peer.name,
    owners: peer.owners,
    level: peer.level,
    streak: peer.streak,
    sprite: peer.sprite,
    x: peer.x,
    y: peer.y,
    chat: peer.chat || null,
    chatTs: peer.chatTs || null,
  };
}

function sendJson(ws, payload) {
  if (ws.readyState === ws.OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function broadcastRoom(roomNumber, payload, excludeWs = null) {
  const room = rooms.get(roomNumber);
  if (!room) return;
  const serialized = JSON.stringify(payload);
  for (const peer of room.values()) {
    if (peer.ws !== excludeWs && peer.ws.readyState === peer.ws.OPEN) {
      peer.ws.send(serialized);
    }
  }
}

function totalPlayersCount() {
  let total = 0;
  for (const room of rooms.values()) {
    total += room.size;
  }
  return total;
}

const server = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  if (req.url === '/health' || req.url === '/') {
    res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8' });
    res.end(
      JSON.stringify({
        ok: true,
        service: 'garabu-park',
        rooms: rooms.size,
        players: totalPlayersCount(),
        maxPerRoom: MAX_PETS_PER_ROOM,
      })
    );
    return;
  }

  res.writeHead(404, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify({ ok: false, error: 'not_found' }));
});

const wss = new WebSocketServer({
  server,
  maxPayload: 128 * 1024, // 128 KB max por mensaje
});

function removePeerFromRoom(ws) {
  const meta = ws._parkMeta;
  if (!meta) return;
  const { roomNumber, id } = meta;
  ws._parkMeta = null;

  const room = rooms.get(roomNumber);
  if (!room) return;
  const existing = room.get(id);
  if (existing && existing.ws === ws) {
    room.delete(id);
    broadcastRoom(roomNumber, { t: 'peer_leave', id });
    if (room.size === 0) {
      rooms.delete(roomNumber);
    }
  }
}

wss.on('connection', (ws) => {
  ws.isAlive = true;
  ws.on('pong', () => {
    ws.isAlive = true;
  });

  ws.on('message', (rawData) => {
    let msg;
    try {
      msg = JSON.parse(rawData.toString('utf8'));
    } catch (_) {
      return;
    }
    if (!msg || typeof msg.t !== 'string') return;

    if (msg.t === 'ping') {
      ws.isAlive = true;
      sendJson(ws, { t: 'pong', ts: msg.ts || Date.now() });
      return;
    }

    if (msg.t === 'join') {
      // Si ya estaba en una sala, salir primero limpiamente
      removePeerFromRoom(ws);

      const id = sanitizeText(String(msg.id || ''), 48) || `pet_${Date.now()}_${Math.floor(Math.random() * 999)}`;
      const name = sanitizeText(msg.name, 22) || 'Garabu';
      const owners = sanitizeText(msg.owners, 40) || '';
      const level = Math.max(1, Math.min(999, Number(msg.level) || 1));
      const streak = Math.max(0, Math.min(9999, Number(msg.streak) || 1));
      const sprite =
        typeof msg.sprite === 'string' && msg.sprite.length <= MAX_SPRITE_CHARS
          ? msg.sprite
          : '';
      const x = clampCoord(msg.x, 0.3 + Math.random() * 0.4);
      const y = clampCoord(msg.y, 0.35 + Math.random() * 0.4);

      // Si el mismo petId ya estaba en alguna sala (reconexión rápida), limpiar la sesión vieja
      for (const [rNum, rMap] of rooms.entries()) {
        const old = rMap.get(id);
        if (old) {
          rMap.delete(id);
          broadcastRoom(rNum, { t: 'peer_leave', id }, old.ws);
          if (old.ws !== ws) {
            try {
              old.ws.close(1000, 'reconnected');
            } catch (_) {}
          }
          if (rMap.size === 0) rooms.delete(rNum);
        }
      }

      const roomNumber = findAvailableRoomNumber();
      if (!rooms.has(roomNumber)) {
        rooms.set(roomNumber, new Map());
      }
      const room = rooms.get(roomNumber);

      const peer = {
        id,
        name,
        owners,
        level,
        streak,
        sprite,
        x,
        y,
        chat: null,
        chatTs: null,
        lastMoveAt: 0,
        lastChatAt: 0,
        ws,
      };

      const existingPeers = Array.from(room.values()).map(serializePeer);
      room.set(id, peer);
      ws._parkMeta = { roomNumber, id };

      sendJson(ws, {
        t: 'welcome',
        roomNumber,
        myId: id,
        maxPlayers: MAX_PETS_PER_ROOM,
        x,
        y,
        peers: existingPeers,
      });

      broadcastRoom(roomNumber, { t: 'peer_join', peer: serializePeer(peer) }, ws);
      return;
    }

    const meta = ws._parkMeta;
    if (!meta) return;
    const room = rooms.get(meta.roomNumber);
    if (!room) return;
    const peer = room.get(meta.id);
    if (!peer) return;

    if (msg.t === 'move') {
      const now = Date.now();
      if (now - peer.lastMoveAt < MIN_MOVE_INTERVAL_MS) return;
      peer.lastMoveAt = now;
      peer.x = clampCoord(msg.x, peer.x);
      peer.y = clampCoord(msg.y, peer.y);
      broadcastRoom(
        meta.roomNumber,
        { t: 'move', id: peer.id, x: peer.x, y: peer.y },
        ws
      );
      return;
    }

    if (msg.t === 'chat') {
      const now = Date.now();
      if (now - peer.lastChatAt < MIN_CHAT_INTERVAL_MS) return;
      const text = sanitizeText(msg.text, MAX_CHAT_LENGTH);
      if (!text) return;
      peer.lastChatAt = now;
      peer.chat = text;
      peer.chatTs = now;
      broadcastRoom(meta.roomNumber, {
        t: 'chat',
        id: peer.id,
        text,
        ts: now,
      });
    }
  });

  ws.on('close', () => removePeerFromRoom(ws));
  ws.on('error', () => removePeerFromRoom(ws));
});

// Limpieza automática de conexiones móviles muertas cada 30s
const heartbeatTimer = setInterval(() => {
  for (const ws of wss.clients) {
    if (ws.isAlive === false) {
      removePeerFromRoom(ws);
      ws.terminate();
      continue;
    }
    ws.isAlive = false;
    try {
      ws.ping();
    } catch (_) {}
  }
}, 30000);
heartbeatTimer.unref();

wss.on('close', () => {
  clearInterval(heartbeatTimer);
});

if (require.main === module) {
  server.listen(PORT, () => {
    console.log(`[garabu-park] Servidor WebSocket activo en puerto ${PORT} (máx ${MAX_PETS_PER_ROOM} por sala)`);
  });
}

module.exports = { server, wss, rooms, MAX_PETS_PER_ROOM };
