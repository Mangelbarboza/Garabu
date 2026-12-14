const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = Number(process.env.PORT) || 8080;
const MAX_PETS_PER_ROOM = 25;
const MAX_SPRITE_CHARS = 90000; // ~65 KB en base64 (suficiente para sprite aplanado 112x112)
const MAX_CHAT_LENGTH = 65;
const MIN_CHAT_INTERVAL_MS = 850;
const MIN_MOVE_INTERVAL_MS = 120;
const INVITE_TTL_MS = 35000;

/**
 * Salas en memoria: roomNumber -> Map<petId, PeerState>
 * Cada mascota (petId) es ÚNICA en el parque (sin clones):
 * una pareja o visita 24h comparte la misma mascota vía `peer.sockets` (Map<userId, ws>).
 * Además, retransmite retos y partidas en vivo (duelos del parque) con 0 consumo en Firebase.
 */
const rooms = new Map();
const pendingInvites = new Map(); // inviteId -> { inviteId, roomNumber, fromPetId, fromName, fromSocket, targetPetId, gameKey, timer }
const activeDuels = new Map(); // duelId -> { duelId, gameKey, hostPetId, hostName, hostSocket, guestPetId, guestName, guestSocket }

function clampCoord(value, fallback = 0.5) {
  const n = Number(value);
  if (!Number.isFinite(n)) return fallback;
  return Math.max(0.07, Math.min(0.93, n));
}

function sanitizeText(raw, maxLen) {
  if (typeof raw !== 'string') return '';
  return raw.replace(/\s+/g, ' ').trim().slice(0, maxLen);
}

function sanitizeColor(raw) {
  if (raw === null || raw === undefined) return null;
  const n = Number(raw);
  if (!Number.isInteger(n) || n < 0 || n > 0xffffffff) return null;
  return n;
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

function findExistingPetRoom(petId) {
  for (const [roomNumber, room] of rooms.entries()) {
    if (room.has(petId)) {
      return { roomNumber, room, peer: room.get(petId) };
    }
  }
  return null;
}

function serializePeer(peer) {
  return {
    id: peer.id,
    name: peer.name,
    owners: peer.owners,
    level: peer.level,
    streak: peer.streak,
    sprite: peer.sprite,
    isCouple: Boolean(peer.isCouple || peer.sockets.size >= 2),
    onlineOwners: peer.sockets.size,
    x: peer.x,
    y: peer.y,
    chat: peer.chat || null,
    chatTs: peer.chatTs || null,
    bubbleColor: peer.bubbleColor ?? null,
  };
}

function sendJson(ws, payload) {
  if (ws && ws.readyState === ws.OPEN) {
    ws.send(JSON.stringify(payload));
  }
}

function sendToPet(roomNumber, petId, payload) {
  const room = rooms.get(roomNumber);
  if (!room) return;
  const peer = room.get(petId);
  if (!peer) return;
  const serialized = JSON.stringify(payload);
  for (const sock of peer.sockets.values()) {
    if (sock.readyState === sock.OPEN) {
      sock.send(serialized);
    }
  }
}

function broadcastRoom(roomNumber, payload, excludeWs = null) {
  const room = rooms.get(roomNumber);
  if (!room) return;
  const serialized = JSON.stringify(payload);
  for (const peer of room.values()) {
    for (const sock of peer.sockets.values()) {
      if (sock !== excludeWs && sock.readyState === sock.OPEN) {
        sock.send(serialized);
      }
    }
  }
}

function totalPetsCount() {
  let total = 0;
  for (const room of rooms.values()) {
    total += room.size;
  }
  return total;
}

function clearPendingInvite(inviteId, notifyReason = null) {
  const inv = pendingInvites.get(inviteId);
  if (!inv) return;
  clearTimeout(inv.timer);
  pendingInvites.delete(inviteId);
  if (notifyReason === 'cancelled') {
    sendToPet(inv.roomNumber, inv.targetPetId, {
      t: 'duel_cancelled',
      inviteId: inv.inviteId,
      fromPetId: inv.fromPetId,
    });
  } else if (notifyReason === 'expired') {
    sendJson(inv.fromSocket, {
      t: 'duel_expired',
      inviteId: inv.inviteId,
      targetPetId: inv.targetPetId,
    });
    sendToPet(inv.roomNumber, inv.targetPetId, {
      t: 'duel_cancelled',
      inviteId: inv.inviteId,
      fromPetId: inv.fromPetId,
    });
  }
}

function cleanupDuelsForSocket(ws) {
  for (const [inviteId, inv] of pendingInvites.entries()) {
    if (inv.fromSocket === ws) {
      clearPendingInvite(inviteId, 'cancelled');
    }
  }
  for (const [duelId, duel] of activeDuels.entries()) {
    if (duel.hostSocket === ws || duel.guestSocket === ws) {
      activeDuels.delete(duelId);
      const other = duel.hostSocket === ws ? duel.guestSocket : duel.hostSocket;
      sendJson(other, { t: 'duel_ended', duelId });
    }
  }
}

const server = http.createServer((req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  res.setHeader('Cache-Control', 'no-store');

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
        players: totalPetsCount(),
        activeDuels: activeDuels.size,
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
  maxPayload: 256 * 1024, // 256 KB max por mensaje
});

function removeSocketFromRoom(ws) {
  cleanupDuelsForSocket(ws);

  const meta = ws._parkMeta;
  if (!meta) return;
  const { roomNumber, id, userId } = meta;
  ws._parkMeta = null;

  const room = rooms.get(roomNumber);
  if (!room) return;
  const peer = room.get(id);
  if (!peer) return;

  if (peer.sockets.get(userId) === ws) {
    peer.sockets.delete(userId);
    peer.socketNames.delete(userId);
  }

  if (peer.sockets.size > 0) {
    broadcastRoom(roomNumber, {
      t: 'peer_update',
      id: peer.id,
      isCouple: Boolean(peer.isCouple),
      onlineOwners: peer.sockets.size,
    });
  } else {
    // Limpiar retos dirigidos a esta mascota si ya no queda nadie conectado en ella
    for (const [inviteId, inv] of pendingInvites.entries()) {
      if (inv.targetPetId === id) {
        clearPendingInvite(inviteId, 'expired');
      }
    }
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
      removeSocketFromRoom(ws);

      const id =
        sanitizeText(String(msg.id || ''), 48) ||
        `pet_${Date.now()}_${Math.floor(Math.random() * 999)}`;
      const userId =
        sanitizeText(String(msg.userId || ''), 64) ||
        `usr_${Date.now()}_${Math.floor(Math.random() * 9999)}`;
      const userName = sanitizeText(msg.userName, 24) || '';
      const name = sanitizeText(msg.name, 22) || 'Garabu';
      const owners = sanitizeText(msg.owners, 40) || '';
      const isCouple = Boolean(msg.isCouple);
      const level = Math.max(1, Math.min(999, Number(msg.level) || 1));
      const streak = Math.max(0, Math.min(9999, Number(msg.streak) || 1));
      const sprite =
        typeof msg.sprite === 'string' && msg.sprite.length <= MAX_SPRITE_CHARS
          ? msg.sprite
          : '';
      const x = clampCoord(msg.x, 0.3 + Math.random() * 0.4);
      const y = clampCoord(msg.y, 0.35 + Math.random() * 0.4);

      const existing = findExistingPetRoom(id);
      if (existing) {
        const { roomNumber, room, peer } = existing;

        const prevSameUserSock = peer.sockets.get(userId);
        if (prevSameUserSock && prevSameUserSock !== ws) {
          prevSameUserSock._parkMeta = null;
          try {
            prevSameUserSock.close(1000, 'reconnected');
          } catch (_) {}
        }

        const otherPartnerNames = Array.from(peer.socketNames.entries())
          .filter(([uid]) => uid !== userId)
          .map(([, uname]) => uname)
          .filter(Boolean);

        peer.sockets.set(userId, ws);
        if (userName) peer.socketNames.set(userId, userName);
        peer.isCouple = Boolean(peer.isCouple || isCouple || peer.sockets.size >= 2);
        if (!peer.sprite && sprite) {
          peer.sprite = sprite;
        }
        if (name) peer.name = name;
        if (owners) peer.owners = owners;
        peer.level = Math.max(peer.level, level);
        peer.streak = Math.max(peer.streak, streak);

        ws._parkMeta = { roomNumber, id, userId, userName };

        const otherPeers = Array.from(room.values())
          .filter((p) => p.id !== id)
          .map(serializePeer);

        sendJson(ws, {
          t: 'welcome',
          roomNumber,
          myId: id,
          maxPlayers: MAX_PETS_PER_ROOM,
          x: peer.x,
          y: peer.y,
          isCouple: peer.isCouple,
          onlineOwners: peer.sockets.size,
          joinedPartnerName: otherPartnerNames[0] || null,
          peers: otherPeers,
        });

        broadcastRoom(
          roomNumber,
          {
            t: 'peer_update',
            id: peer.id,
            isCouple: peer.isCouple,
            onlineOwners: peer.sockets.size,
            partnerJoinedName: userName || null,
            sprite: peer.sprite,
          },
          ws
        );
        return;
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
        isCouple,
        level,
        streak,
        sprite,
        x,
        y,
        chat: null,
        chatTs: null,
        bubbleColor: null,
        lastMoveAt: 0,
        lastChatAt: 0,
        sockets: new Map([[userId, ws]]),
        socketNames: new Map(userName ? [[userId, userName]] : []),
      };

      const existingPeers = Array.from(room.values()).map(serializePeer);
      room.set(id, peer);
      ws._parkMeta = { roomNumber, id, userId, userName };

      sendJson(ws, {
        t: 'welcome',
        roomNumber,
        myId: id,
        maxPlayers: MAX_PETS_PER_ROOM,
        x,
        y,
        isCouple: peer.isCouple,
        onlineOwners: peer.sockets.size,
        joinedPartnerName: null,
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
      const bubbleColor = sanitizeColor(msg.bubbleColor);
      peer.lastChatAt = now;
      peer.chat = text;
      peer.chatTs = now;
      peer.bubbleColor = bubbleColor;
      broadcastRoom(meta.roomNumber, {
        t: 'chat',
        id: peer.id,
        text,
        bubbleColor,
        ts: now,
      });
      return;
    }

    // =========================================================================
    // RETOS Y DUELOS EN VIVO EN EL PARQUE (0 FIREBASE EN PARTIDA)
    // =========================================================================
    if (msg.t === 'duel_invite') {
      const targetPetId = sanitizeText(String(msg.targetPetId || ''), 48);
      const gameKey = sanitizeText(String(msg.gameKey || ''), 40);
      if (!targetPetId || !gameKey || targetPetId === peer.id) return;
      const targetPeer = room.get(targetPetId);
      if (!targetPeer) {
        sendJson(ws, { t: 'duel_declined', targetPetId, reason: 'offline' });
        return;
      }

      // Cancelar invitación anterior abierta de este mismo socket
      for (const [oldId, inv] of pendingInvites.entries()) {
        if (inv.fromSocket === ws) {
          clearPendingInvite(oldId, 'cancelled');
        }
      }

      const inviteId = `inv_${Date.now()}_${Math.floor(Math.random() * 9999)}`;
      const timer = setTimeout(() => {
        clearPendingInvite(inviteId, 'expired');
      }, INVITE_TTL_MS);
      if (timer.unref) timer.unref();

      pendingInvites.set(inviteId, {
        inviteId,
        roomNumber: meta.roomNumber,
        fromPetId: peer.id,
        fromName: peer.name,
        fromSocket: ws,
        targetPetId,
        gameKey,
        timer,
      });

      sendJson(ws, {
        t: 'duel_invite_sent',
        inviteId,
        targetPetId,
        targetName: targetPeer.name,
        gameKey,
      });

      sendToPet(meta.roomNumber, targetPetId, {
        t: 'duel_incoming',
        inviteId,
        fromPetId: peer.id,
        fromName: peer.name,
        gameKey,
      });
      return;
    }

    if (msg.t === 'duel_cancel') {
      const inviteId = sanitizeText(String(msg.inviteId || ''), 64);
      const inv = pendingInvites.get(inviteId);
      if (inv && inv.fromSocket === ws) {
        clearPendingInvite(inviteId, 'cancelled');
      }
      return;
    }

    if (msg.t === 'duel_response') {
      const inviteId = sanitizeText(String(msg.inviteId || ''), 64);
      const accept = Boolean(msg.accept);
      const inv = pendingInvites.get(inviteId);
      if (!inv || inv.targetPetId !== peer.id) return;

      clearTimeout(inv.timer);
      pendingInvites.delete(inviteId);

      // Limpiar aviso de reto en otros dispositivos de la misma mascota (si pasean en pareja)
      sendToPet(meta.roomNumber, peer.id, {
        t: 'duel_cancelled',
        inviteId,
        fromPetId: inv.fromPetId,
      });

      if (!accept) {
        sendJson(inv.fromSocket, {
          t: 'duel_declined',
          inviteId,
          targetPetId: peer.id,
          targetName: peer.name,
        });
        return;
      }

      if (inv.fromSocket.readyState !== ws.OPEN) {
        sendJson(ws, { t: 'duel_ended', duelId: inviteId });
        return;
      }

      const duelId = `duel_${Date.now()}_${Math.floor(Math.random() * 9999)}`;
      activeDuels.set(duelId, {
        duelId,
        gameKey: inv.gameKey,
        hostPetId: inv.fromPetId,
        hostName: inv.fromName,
        hostSocket: inv.fromSocket,
        guestPetId: peer.id,
        guestName: peer.name,
        guestSocket: ws,
      });

      sendJson(inv.fromSocket, {
        t: 'duel_start',
        duelId,
        gameKey: inv.gameKey,
        isHost: true,
        opponentPetId: peer.id,
        opponentName: peer.name,
      });

      sendJson(ws, {
        t: 'duel_start',
        duelId,
        gameKey: inv.gameKey,
        isHost: false,
        opponentPetId: inv.fromPetId,
        opponentName: inv.fromName,
      });
      return;
    }

    if (msg.t === 'duel_msg') {
      const duelId = sanitizeText(String(msg.duelId || ''), 64);
      const duel = activeDuels.get(duelId);
      if (!duel) return;
      if (duel.hostSocket !== ws && duel.guestSocket !== ws) return;
      const other = duel.hostSocket === ws ? duel.guestSocket : duel.hostSocket;
      sendJson(other, {
        t: 'duel_msg',
        duelId,
        payload: msg.payload,
      });
      return;
    }

    if (msg.t === 'duel_leave') {
      const duelId = sanitizeText(String(msg.duelId || ''), 64);
      const duel = activeDuels.get(duelId);
      if (!duel) return;
      if (duel.hostSocket !== ws && duel.guestSocket !== ws) return;
      activeDuels.delete(duelId);
      const other = duel.hostSocket === ws ? duel.guestSocket : duel.hostSocket;
      sendJson(other, { t: 'duel_ended', duelId });
    }
  });

  ws.on('close', () => removeSocketFromRoom(ws));
  ws.on('error', () => removeSocketFromRoom(ws));
});

const heartbeatTimer = setInterval(() => {
  for (const ws of wss.clients) {
    if (ws.isAlive === false) {
      removeSocketFromRoom(ws);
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

module.exports = { server, wss, rooms, pendingInvites, activeDuels, MAX_PETS_PER_ROOM };
