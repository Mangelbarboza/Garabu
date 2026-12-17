const http = require('http');
const { WebSocketServer } = require('ws');

const PORT = Number(process.env.PORT) || 8080;
const MAX_PETS_PER_ROOM = 25;
const MAX_SPRITE_CHARS = 90000; // ~65 KB en base64 (suficiente para sprite aplanado 112x112)
const MAX_CHAT_LENGTH = 65;
const MIN_CHAT_INTERVAL_MS = 850;
const MIN_MOVE_INTERVAL_MS = 120;
const INVITE_TTL_MS = 35000;
const AFK_TIMEOUT_MS = Number(process.env.AFK_TIMEOUT_MS) || 30 * 60 * 1000; // 30 min sin actividad -> desconexión AFK

/**
 * Salas en memoria: roomNumber -> Map<petId, PeerState>
 * Cada mascota (petId) es ÚNICA en el parque (sin clones):
 * una pareja o visita 24h comparte la misma mascota vía `peer.sockets` (Map<userId, ws>).
 * Además, retransmite retos y partidas en vivo (duelos del parque) con 0 consumo en Firebase.
 */
const rooms = new Map();
const pendingInvites = new Map(); // inviteId -> { inviteId, roomNumber, fromPetId, fromName, fromSocket, targetPetId, gameKey, timer }
const activeDuels = new Map(); // duelId -> { duelId, gameKey, hostPetId, hostName, hostSocket, guestPetId, guestName, guestSocket }
const lobbies2v2 = new Map(); // lobbyId -> { lobbyId, roomNumber, gameKey, hostSocket, slots: [slot0..3], pendingInvites: Map }
const coupleRooms = new Map(); // roomKey (coupleId:gameKey) -> { host: { ws, userId, name }, guest: { ws, userId, name } | null }
const CHAT_BUBBLE_TTL_MS = 5500;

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

function isPetInActiveDuel(petId) {
  if (!petId) return false;
  for (const duel of activeDuels.values()) {
    if (duel.petIds && duel.petIds.has(petId)) {
      return true;
    }
    if (duel.hostPetId === petId || duel.guestPetId === petId) {
      return true;
    }
  }
  return false;
}

function broadcastDuelStatusForPets(roomNumber, petIds) {
  if (!roomNumber || !petIds) return;
  for (const petId of petIds) {
    if (!petId) continue;
    broadcastRoom(roomNumber, {
      t: 'peer_game_status',
      id: petId,
      inGame: isPetInActiveDuel(petId),
    });
  }
}

function activeChatsList(peer) {
  const now = Date.now();
  if (!peer.chats) return [];
  const valid = [];
  for (const [uid, entry] of peer.chats.entries()) {
    if (now - entry.ts <= CHAT_BUBBLE_TTL_MS) {
      valid.push(entry);
    } else {
      peer.chats.delete(uid);
    }
  }
  valid.sort((a, b) => a.ts - b.ts);
  return valid.slice(-2);
}

function serializePeer(peer) {
  const chats = activeChatsList(peer);
  const latest = chats.length > 0 ? chats[chats.length - 1] : null;
  return {
    id: peer.id,
    name: peer.name,
    owners: peer.owners,
    level: peer.level,
    streak: peer.streak,
    sprite: peer.sprite,
    isCouple: Boolean(peer.isCouple || peer.sockets.size >= 2),
    onlineOwners: peer.sockets.size,
    inGame: isPetInActiveDuel(peer.id),
    x: peer.x,
    y: peer.y,
    chat: latest ? latest.text : null,
    chatTs: latest ? latest.ts : null,
    bubbleColor: latest ? latest.bubbleColor ?? null : null,
    chats,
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

function isSocketInActiveDuel(ws) {
  for (const duel of activeDuels.values()) {
    if (duel.playerSockets.has(ws) || duel.spectatorSockets.has(ws)) {
      return true;
    }
  }
  return false;
}

function isSocketInLobby2v2(ws) {
  for (const lobby of lobbies2v2.values()) {
    if (lobby.slots.some((s) => s && s.ws === ws)) {
      return true;
    }
  }
  return false;
}

function isSocketBusy(ws) {
  return isSocketInActiveDuel(ws) || isSocketInLobby2v2(ws);
}

function countAvailableSocketsInRoom(room) {
  if (!room) return 0;
  let count = 0;
  for (const peer of room.values()) {
    for (const sock of peer.sockets.values()) {
      if (sock.readyState === sock.OPEN && !isSocketBusy(sock)) {
        count += 1;
      }
    }
  }
  return count;
}

function clearLobbyInvite(lobby, inviteId, notifyTarget = true) {
  const inv = lobby.pendingInvites.get(inviteId);
  if (!inv) return;
  clearTimeout(inv.timer);
  lobby.pendingInvites.delete(inviteId);
  if (notifyTarget) {
    sendToPet(lobby.roomNumber, inv.targetPetId, {
      t: 'lobby2v2_invite_cleared',
      lobbyId: lobby.lobbyId,
      inviteId,
    });
  }
}

function serializeLobby2v2(lobby, forWs) {
  let mySlot = -1;
  let filledCount = 0;
  const slots = lobby.slots.map((s, idx) => {
    if (!s) return null;
    filledCount += 1;
    if (s.ws === forWs) mySlot = idx;
    return {
      slot: idx,
      petId: s.petId,
      petName: s.petName,
      userId: s.userId,
      userName: s.userName,
      isMe: s.ws === forWs,
    };
  });
  const pendingBySlot = {};
  for (const inv of lobby.pendingInvites.values()) {
    pendingBySlot[String(inv.slotIndex)] = {
      inviteId: inv.inviteId,
      targetPetId: inv.targetPetId,
      targetName: inv.targetName,
    };
  }
  return {
    lobbyId: lobby.lobbyId,
    gameKey: lobby.gameKey,
    mySlot,
    isHost: forWs === lobby.hostSocket,
    filledCount,
    canStart: filledCount === 4,
    slots,
    pendingBySlot,
  };
}

function broadcastLobby2v2(lobby, notice = null) {
  for (const s of lobby.slots) {
    if (!s || s.ws.readyState !== s.ws.OPEN) continue;
    const payload = {
      t: 'lobby2v2_state',
      ...serializeLobby2v2(lobby, s.ws),
    };
    if (notice) payload.notice = notice;
    sendJson(s.ws, payload);
  }
}

function closeLobby2v2(lobbyId, reason = 'closed', exceptWs = null) {
  const lobby = lobbies2v2.get(lobbyId);
  if (!lobby) return;
  for (const inviteId of Array.from(lobby.pendingInvites.keys())) {
    clearLobbyInvite(lobby, inviteId, true);
  }
  lobbies2v2.delete(lobbyId);
  for (const s of lobby.slots) {
    if (s && s.ws !== exceptWs) {
      sendJson(s.ws, { t: 'lobby2v2_closed', lobbyId, reason });
    }
  }
}

function sendLobbySlotInvite(lobby, room, slotIndex, targetPetId, fromName, fromPetId) {
  const targetPeer = room.get(targetPetId);
  if (!targetPeer) return { ok: false, reason: 'offline' };

  const availableTargets = Array.from(targetPeer.sockets.values()).filter(
    (sock) => sock.readyState === sock.OPEN && !isSocketBusy(sock)
  );
  if (availableTargets.length === 0) {
    return { ok: false, reason: 'busy' };
  }

  // Reemplazar invitación previa para ese mismo slot si existía
  for (const [oldId, oldInv] of lobby.pendingInvites.entries()) {
    if (oldInv.slotIndex === slotIndex) {
      clearLobbyInvite(lobby, oldId, true);
    }
  }

  const inviteId = `linv_${Date.now()}_${Math.floor(Math.random() * 9999)}`;
  const timer = setTimeout(() => {
    const live = lobbies2v2.get(lobby.lobbyId);
    if (!live) return;
    if (live.pendingInvites.has(inviteId)) {
      clearLobbyInvite(live, inviteId, true);
      broadcastLobby2v2(live, `La invitación a ${targetPeer.name} expiró`);
    }
  }, INVITE_TTL_MS);
  if (timer.unref) timer.unref();

  lobby.pendingInvites.set(inviteId, {
    inviteId,
    targetPetId: targetPeer.id,
    targetName: targetPeer.name,
    slotIndex,
    fromName,
    timer,
  });

  const payload = {
    t: 'lobby2v2_incoming',
    inviteId,
    lobbyId: lobby.lobbyId,
    gameKey: lobby.gameKey,
    slotIndex,
    team: slotIndex < 2 ? 'A' : 'B',
    fromPetId,
    fromName,
  };
  for (const sock of availableTargets) {
    sendJson(sock, payload);
  }
  return { ok: true, inviteId };
}

function cleanupLobbiesForSocket(ws) {
  for (const [lobbyId, lobby] of lobbies2v2.entries()) {
    const idx = lobby.slots.findIndex((s) => s && s.ws === ws);
    if (idx === -1) continue;
    if (ws === lobby.hostSocket) {
      closeLobby2v2(lobbyId, 'host_left', ws);
    } else {
      const leftName = lobby.slots[idx]?.petName || 'Un jugador';
      lobby.slots[idx] = null;
      broadcastLobby2v2(lobby, `${leftName} salió de la sala`);
    }
  }
}

function endDuelAndNotify(duelId, exceptWs = null) {
  const duel = activeDuels.get(duelId);
  if (!duel) return;
  activeDuels.delete(duelId);
  for (const sock of duel.playerSockets.keys()) {
    if (sock !== exceptWs) sendJson(sock, { t: 'duel_ended', duelId });
  }
  for (const sock of duel.spectatorSockets) {
    if (sock !== exceptWs) sendJson(sock, { t: 'duel_ended', duelId });
  }
  const affectedPets = duel.petIds || new Set([duel.hostPetId, duel.guestPetId].filter(Boolean));
  broadcastDuelStatusForPets(duel.roomNumber, affectedPets);
}

function cleanupCoupleRoomForSocket(ws) {
  const roomKey = ws._coupleRoomKey;
  if (!roomKey) return;
  ws._coupleRoomKey = null;
  const cRoom = coupleRooms.get(roomKey);
  if (!cRoom) return;

  if (cRoom.host && cRoom.host.ws === ws) {
    if (cRoom.guest && cRoom.guest.ws && cRoom.guest.ws.readyState === ws.OPEN) {
      cRoom.guest.ws._coupleRoomKey = null;
      sendJson(cRoom.guest.ws, { t: 'couple_peer_left', roomKey });
    }
    coupleRooms.delete(roomKey);
  } else if (cRoom.guest && cRoom.guest.ws === ws) {
    if (cRoom.host && cRoom.host.ws && cRoom.host.ws.readyState === ws.OPEN) {
      cRoom.host.ws._coupleRoomKey = null;
      sendJson(cRoom.host.ws, { t: 'couple_peer_left', roomKey });
    }
    coupleRooms.delete(roomKey);
  }
}

function cleanupDuelsForSocket(ws) {
  cleanupCoupleRoomForSocket(ws);
  cleanupLobbiesForSocket(ws);
  for (const [inviteId, inv] of pendingInvites.entries()) {
    if (inv.fromSocket === ws) {
      clearPendingInvite(inviteId, 'cancelled');
    }
  }
  for (const [duelId, duel] of activeDuels.entries()) {
    if (duel.spectatorSockets.has(ws)) {
      duel.spectatorSockets.delete(ws);
      continue;
    }
    if (duel.playerSockets.has(ws)) {
      endDuelAndNotify(duelId, ws);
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
        coupleRooms: coupleRooms.size,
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
    for (const lobby of lobbies2v2.values()) {
      let changed = false;
      for (const [linvId, linv] of lobby.pendingInvites.entries()) {
        if (linv.targetPetId === id) {
          clearLobbyInvite(lobby, linvId, false);
          changed = true;
        }
      }
      if (changed) broadcastLobby2v2(lobby);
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
  ws._lastActivityAt = Date.now();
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

    // Cualquier interacción real (join, moverse, chatear, retos, sala, etc.) reinicia el reloj AFK
    ws._lastActivityAt = Date.now();

    // =========================================================================
    // SALAS DIRECTAS DE PAREJA (RELAY WEBSOCKET 100% CONFIABLE, 0 FIREBASE)
    // =========================================================================
    if (msg.t === 'couple_ping') {
      ws.isAlive = true;
      sendJson(ws, { t: 'couple_pong', ts: msg.ts || Date.now() });
      return;
    }

    if (msg.t === 'couple_leave') {
      cleanupCoupleRoomForSocket(ws);
      return;
    }

    if (msg.t === 'couple_join') {
      cleanupCoupleRoomForSocket(ws);
      const roomKey = sanitizeText(String(msg.roomKey || ''), 120);
      const userId = sanitizeText(String(msg.userId || ''), 64);
      const name = sanitizeText(msg.name, 28) || 'Jugador';
      if (!roomKey || !userId) {
        sendJson(ws, { t: 'couple_error', code: 'invalid_room' });
        return;
      }

      const existing = coupleRooms.get(roomKey);
      if (!existing || !existing.host || existing.host.ws.readyState !== ws.OPEN) {
        coupleRooms.set(roomKey, {
          host: { ws, userId, name },
          guest: null,
        });
        ws._coupleRoomKey = roomKey;
        sendJson(ws, { t: 'couple_waiting', roomKey, isHost: true });
        return;
      }

      if (existing.host.userId === userId) {
        const oldWs = existing.host.ws;
        if (oldWs !== ws) {
          oldWs._coupleRoomKey = null;
          try {
            oldWs.close(1000, 'reconnected');
          } catch (_) {}
        }
        existing.host = { ws, userId, name };
        ws._coupleRoomKey = roomKey;
        if (existing.guest && existing.guest.ws.readyState === ws.OPEN) {
          sendJson(ws, {
            t: 'couple_matched',
            roomKey,
            isHost: true,
            partnerName: existing.guest.name,
          });
          sendJson(existing.guest.ws, {
            t: 'couple_matched',
            roomKey,
            isHost: false,
            partnerName: existing.host.name,
          });
        } else {
          sendJson(ws, { t: 'couple_waiting', roomKey, isHost: true });
        }
        return;
      }

      if (
        existing.guest &&
        existing.guest.ws.readyState === ws.OPEN &&
        existing.guest.userId !== userId
      ) {
        sendJson(ws, { t: 'couple_error', code: 'room_full' });
        return;
      }

      if (existing.guest && existing.guest.ws !== ws) {
        existing.guest.ws._coupleRoomKey = null;
        try {
          existing.guest.ws.close(1000, 'reconnected');
        } catch (_) {}
      }

      existing.guest = { ws, userId, name };
      ws._coupleRoomKey = roomKey;
      sendJson(existing.host.ws, {
        t: 'couple_matched',
        roomKey,
        isHost: true,
        partnerName: existing.guest.name,
      });
      sendJson(existing.guest.ws, {
        t: 'couple_matched',
        roomKey,
        isHost: false,
        partnerName: existing.host.name,
      });
      return;
    }

    if (msg.t === 'couple_msg') {
      const roomKey = ws._coupleRoomKey;
      if (!roomKey) return;
      const cRoom = coupleRooms.get(roomKey);
      if (!cRoom) return;
      const target =
        cRoom.host && cRoom.host.ws === ws
          ? cRoom.guest?.ws
          : cRoom.guest && cRoom.guest.ws === ws
            ? cRoom.host?.ws
            : null;
      if (target && target.readyState === ws.OPEN) {
        sendJson(target, { t: 'couple_msg', payload: msg.payload });
      }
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

      const preferredRoom = Number(msg.preferredRoomNumber);
      let roomNumber;
      if (
        Number.isInteger(preferredRoom) &&
        preferredRoom >= 1 &&
        preferredRoom <= 999 &&
        (!rooms.has(preferredRoom) || rooms.get(preferredRoom).size < MAX_PETS_PER_ROOM)
      ) {
        roomNumber = preferredRoom;
      } else {
        roomNumber = findAvailableRoomNumber();
      }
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
        chats: new Map(),
        lastMoveAt: 0,
        lastChatAt: 0,
        lastChatByUser: new Map(),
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

    if (msg.t === 'friends_status') {
      const petIds = Array.isArray(msg.petIds) ? msg.petIds.slice(0, 60) : [];
      const online = {};
      for (const rawId of petIds) {
        const fid = sanitizeText(String(rawId || ''), 48);
        if (!fid) continue;
        const found = findExistingPetRoom(fid);
        if (found) {
          online[fid] = {
            roomNumber: found.roomNumber,
            name: found.peer.name,
            onlineOwners: found.peer.sockets.size,
          };
        }
      }
      sendJson(ws, { t: 'friends_status', online });
      return;
    }

    if (msg.t === 'move') {
      if (isSocketInActiveDuel(ws)) return;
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
      if (isSocketInActiveDuel(ws)) return;
      const now = Date.now();
      if (!peer.lastChatByUser) peer.lastChatByUser = new Map();
      const prevUserChatAt = peer.lastChatByUser.get(meta.userId) || 0;
      if (now - prevUserChatAt < MIN_CHAT_INTERVAL_MS) return;
      const text = sanitizeText(msg.text, MAX_CHAT_LENGTH);
      if (!text) return;
      const bubbleColor = sanitizeColor(msg.bubbleColor);
      peer.lastChatByUser.set(meta.userId, now);
      peer.lastChatAt = now;
      peer.chat = text;
      peer.chatTs = now;
      peer.bubbleColor = bubbleColor;
      if (!peer.chats) peer.chats = new Map();
      peer.chats.set(meta.userId, {
        senderId: meta.userId,
        text,
        bubbleColor,
        ts: now,
      });
      activeChatsList(peer);
      broadcastRoom(meta.roomNumber, {
        t: 'chat',
        id: peer.id,
        senderId: meta.userId,
        text,
        bubbleColor,
        ts: now,
      });
      return;
    }

    // =========================================================================
    // RETOS Y DUELOS EN VIVO EN EL PARQUE (1v1 + ESPECTADOR Y 2v2, 0 FIREBASE)
    // =========================================================================
    if (msg.t === 'duel_invite') {
      if (isSocketBusy(ws)) return;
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
      const is2v2 = inv.gameKey.startsWith('p2p_2v2_');
      const hostPeer = room.get(inv.fromPetId);
      const guestPeer = peer;

      const playerSockets = new Map(); // ws -> slot (0..3)
      const spectatorSockets = new Set();

      if (is2v2) {
        // 2v2 estricto: requiere 4 jugadores reales (sin bots).
        // Equipo A (hostPet): slot 0 = retador, slot 1 = pareja del retador
        playerSockets.set(inv.fromSocket, 0);
        let teamSizeA = 1;
        if (hostPeer) {
          for (const sock of hostPeer.sockets.values()) {
            if (sock !== inv.fromSocket && sock.readyState === ws.OPEN && !isSocketBusy(sock) && teamSizeA < 2) {
              playerSockets.set(sock, 1);
              teamSizeA++;
            }
          }
        }
        // Equipo B (guestPet): slot 2 = quien aceptó, slot 3 = su pareja
        playerSockets.set(ws, 2);
        let teamSizeB = 1;
        if (guestPeer) {
          for (const sock of guestPeer.sockets.values()) {
            if (sock !== ws && sock.readyState === ws.OPEN && !isSocketBusy(sock) && teamSizeB < 2) {
              playerSockets.set(sock, 3);
              teamSizeB++;
            }
          }
        }

        if (teamSizeA < 2 || teamSizeB < 2) {
          sendJson(inv.fromSocket, { t: 'lobby2v2_error', code: 'need_4_players' });
          sendJson(ws, { t: 'lobby2v2_error', code: 'need_4_players' });
          return;
        }

        const duelPetIds = new Set([inv.fromPetId, peer.id]);
        activeDuels.set(duelId, {
          duelId,
          roomNumber: inv.roomNumber,
          petIds: duelPetIds,
          mode: '2v2',
          gameKey: inv.gameKey,
          hostPetId: inv.fromPetId,
          hostName: inv.fromName,
          guestPetId: peer.id,
          guestName: peer.name,
          playerSockets,
          spectatorSockets,
        });
        broadcastDuelStatusForPets(inv.roomNumber, duelPetIds);

        for (const [sock, slot] of playerSockets.entries()) {
          const isTeamA = slot < 2;
          sendJson(sock, {
            t: 'duel_start',
            duelId,
            mode: '2v2',
            gameKey: inv.gameKey,
            isHost: slot === 0,
            slot,
            teamSizeA,
            teamSizeB,
            myTeamName: isTeamA ? inv.fromName : peer.name,
            opponentPetId: isTeamA ? peer.id : inv.fromPetId,
            opponentName: isTeamA ? peer.name : inv.fromName,
          });
        }
      } else {
        // Duelo 1v1: quien mandó el reto (slot 0) vs el primero en aceptar (slot 1).
        // Cualquier otro dueño conectado de cualquiera de las 2 mascotas entra automáticamente como ESPECTADOR.
        playerSockets.set(inv.fromSocket, 0);
        playerSockets.set(ws, 1);

        const hostSpectators = [];
        if (hostPeer) {
          for (const sock of hostPeer.sockets.values()) {
            if (sock !== inv.fromSocket && sock.readyState === ws.OPEN) {
              spectatorSockets.add(sock);
              hostSpectators.push(sock);
            }
          }
        }
        const guestSpectators = [];
        if (guestPeer) {
          for (const sock of guestPeer.sockets.values()) {
            if (sock !== ws && sock.readyState === ws.OPEN) {
              spectatorSockets.add(sock);
              guestSpectators.push(sock);
            }
          }
        }

        const duelPetIds = new Set([inv.fromPetId, peer.id]);
        activeDuels.set(duelId, {
          duelId,
          roomNumber: inv.roomNumber,
          petIds: duelPetIds,
          mode: '1v1',
          gameKey: inv.gameKey,
          hostPetId: inv.fromPetId,
          hostName: inv.fromName,
          guestPetId: peer.id,
          guestName: peer.name,
          playerSockets,
          spectatorSockets,
        });
        broadcastDuelStatusForPets(inv.roomNumber, duelPetIds);

        sendJson(inv.fromSocket, {
          t: 'duel_start',
          duelId,
          mode: '1v1',
          gameKey: inv.gameKey,
          isHost: true,
          slot: 0,
          opponentPetId: peer.id,
          opponentName: peer.name,
        });

        sendJson(ws, {
          t: 'duel_start',
          duelId,
          mode: '1v1',
          gameKey: inv.gameKey,
          isHost: false,
          slot: 1,
          opponentPetId: inv.fromPetId,
          opponentName: inv.fromName,
        });

        for (const spec of hostSpectators) {
          sendJson(spec, {
            t: 'duel_spectate',
            duelId,
            gameKey: inv.gameKey,
            watchAsHost: true,
            hostPetId: inv.fromPetId,
            hostName: inv.fromName,
            guestPetId: peer.id,
            guestName: peer.name,
          });
        }
        for (const spec of guestSpectators) {
          sendJson(spec, {
            t: 'duel_spectate',
            duelId,
            gameKey: inv.gameKey,
            watchAsHost: false,
            hostPetId: inv.fromPetId,
            hostName: inv.fromName,
            guestPetId: peer.id,
            guestName: peer.name,
          });
        }
      }
      return;
    }

    if (msg.t === 'duel_msg') {
      const duelId = sanitizeText(String(msg.duelId || ''), 64);
      const duel = activeDuels.get(duelId);
      if (!duel) return;
      // Los espectadores son solo lectura: nunca pueden inyectar jugadas
      if (!duel.playerSockets.has(ws)) return;
      const fromSlot = duel.playerSockets.get(ws);

      const relayedPayload =
        msg.payload && typeof msg.payload === 'object'
          ? { ...msg.payload, _slot: fromSlot }
          : msg.payload;

      for (const sock of duel.playerSockets.keys()) {
        if (sock !== ws) {
          sendJson(sock, {
            t: 'duel_msg',
            duelId,
            fromSlot,
            payload: relayedPayload,
          });
        }
      }
      for (const spec of duel.spectatorSockets) {
        sendJson(spec, {
          t: 'duel_msg',
          duelId,
          fromSlot,
          payload: relayedPayload,
        });
      }
      return;
    }

    // =========================================================================
    // SALA PREVIA 2 vs 2 (4 JUGADORES REALES SIN BOTS, INVITAR VECINOS DEL PARQUE)
    // =========================================================================
    if (msg.t === 'lobby2v2_create') {
      if (isSocketBusy(ws)) return;
      const gameKey = sanitizeText(String(msg.gameKey || ''), 40);
      if (!gameKey.startsWith('p2p_2v2_')) return;

      const available = countAvailableSocketsInRoom(room);
      if (available < 4) {
        sendJson(ws, { t: 'lobby2v2_error', code: 'not_enough_players', available });
        return;
      }

      const lobbyId = `lob2v2_${Date.now()}_${Math.floor(Math.random() * 9999)}`;
      const slots = [null, null, null, null];
      slots[0] = {
        ws,
        petId: peer.id,
        petName: peer.name,
        userId: meta.userId,
        userName: meta.userName || peer.name,
      };

      // Si su pareja también está paseando en el parque, entra directo al slot 1 (Equipo A)
      for (const [partnerUid, sock] of peer.sockets.entries()) {
        if (sock !== ws && sock.readyState === ws.OPEN && !isSocketBusy(sock) && !slots[1]) {
          slots[1] = {
            ws: sock,
            petId: peer.id,
            petName: peer.name,
            userId: partnerUid,
            userName: peer.socketNames.get(partnerUid) || peer.name,
          };
        }
      }

      const lobby = {
        lobbyId,
        roomNumber: meta.roomNumber,
        gameKey,
        hostSocket: ws,
        slots,
        pendingInvites: new Map(),
      };
      lobbies2v2.set(lobbyId, lobby);

      const targetPetId = sanitizeText(String(msg.targetPetId || ''), 48);
      if (targetPetId && targetPetId !== peer.id) {
        sendLobbySlotInvite(lobby, room, 2, targetPetId, peer.name, peer.id);
      }

      broadcastLobby2v2(lobby);
      return;
    }

    if (msg.t === 'lobby2v2_invite') {
      const lobbyId = sanitizeText(String(msg.lobbyId || ''), 64);
      const targetPetId = sanitizeText(String(msg.targetPetId || ''), 48);
      const slotIndex = Number(msg.slotIndex);
      const lobby = lobbies2v2.get(lobbyId);
      if (!lobby || lobby.roomNumber !== meta.roomNumber) return;
      const mySlot = lobby.slots.findIndex((s) => s && s.ws === ws);
      if (mySlot === -1) return;
      if (!Number.isInteger(slotIndex) || slotIndex < 1 || slotIndex > 3) return;
      if (lobby.slots[slotIndex] !== null) return;
      // El anfitrión puede invitar a cualquier espacio vacío; otros jugadores a su propio equipo
      const sameTeam = (mySlot < 2 && slotIndex < 2) || (mySlot >= 2 && slotIndex >= 2);
      if (ws !== lobby.hostSocket && !sameTeam) return;

      const res = sendLobbySlotInvite(lobby, room, slotIndex, targetPetId, peer.name, peer.id);
      if (!res.ok) {
        sendJson(ws, { t: 'lobby2v2_error', code: 'target_unavailable' });
        return;
      }
      broadcastLobby2v2(lobby);
      return;
    }

    if (msg.t === 'lobby2v2_cancel_invite') {
      const lobbyId = sanitizeText(String(msg.lobbyId || ''), 64);
      const inviteId = sanitizeText(String(msg.inviteId || ''), 64);
      const lobby = lobbies2v2.get(lobbyId);
      if (!lobby) return;
      if (ws !== lobby.hostSocket && !lobby.slots.some((s) => s && s.ws === ws)) return;
      clearLobbyInvite(lobby, inviteId, true);
      broadcastLobby2v2(lobby);
      return;
    }

    if (msg.t === 'lobby2v2_respond') {
      const lobbyId = sanitizeText(String(msg.lobbyId || ''), 64);
      const inviteId = sanitizeText(String(msg.inviteId || ''), 64);
      const accept = Boolean(msg.accept);
      const lobby = lobbies2v2.get(lobbyId);
      if (!lobby) {
        sendJson(ws, { t: 'lobby2v2_invite_cleared', lobbyId, inviteId });
        return;
      }
      const inv = lobby.pendingInvites.get(inviteId);
      if (!inv || inv.targetPetId !== peer.id) return;

      clearLobbyInvite(lobby, inviteId, true);

      if (!accept) {
        broadcastLobby2v2(lobby, `${peer.name} rechazó la invitación`);
        return;
      }

      if (isSocketBusy(ws)) {
        sendJson(ws, { t: 'lobby2v2_error', code: 'already_busy' });
        return;
      }

      // Buscar el espacio invitado o el otro espacio libre del mismo equipo
      let chosenSlot = lobby.slots[inv.slotIndex] === null ? inv.slotIndex : -1;
      if (chosenSlot === -1) {
        const teamIndices = inv.slotIndex < 2 ? [0, 1] : [2, 3];
        chosenSlot = teamIndices.find((i) => lobby.slots[i] === null) ?? -1;
      }
      if (chosenSlot === -1) {
        sendJson(ws, { t: 'lobby2v2_error', code: 'slot_full' });
        return;
      }

      lobby.slots[chosenSlot] = {
        ws,
        petId: peer.id,
        petName: peer.name,
        userId: meta.userId,
        userName: meta.userName || peer.name,
      };

      // Si su pareja está paseando con él/ella y hay espacio libre en el mismo equipo, entra también
      const mateSlot = chosenSlot < 2 ? (chosenSlot === 0 ? 1 : 0) : (chosenSlot === 2 ? 3 : 2);
      if (lobby.slots[mateSlot] === null) {
        for (const [partnerUid, sock] of peer.sockets.entries()) {
          if (sock !== ws && sock.readyState === ws.OPEN && !isSocketBusy(sock)) {
            lobby.slots[mateSlot] = {
              ws: sock,
              petId: peer.id,
              petName: peer.name,
              userId: partnerUid,
              userName: peer.socketNames.get(partnerUid) || peer.name,
            };
            // Cancelar invitación pendiente en mateSlot si existía
            for (const [oldId, oldInv] of lobby.pendingInvites.entries()) {
              if (oldInv.slotIndex === mateSlot) {
                clearLobbyInvite(lobby, oldId, true);
              }
            }
            break;
          }
        }
      }

      broadcastLobby2v2(lobby, `${peer.name} se unió a la sala`);
      return;
    }

    if (msg.t === 'lobby2v2_start') {
      const lobbyId = sanitizeText(String(msg.lobbyId || ''), 64);
      const lobby = lobbies2v2.get(lobbyId);
      if (!lobby || ws !== lobby.hostSocket) return;

      const allReady = lobby.slots.every((s) => s && s.ws.readyState === ws.OPEN);
      if (!allReady) {
        sendJson(ws, { t: 'lobby2v2_error', code: 'need_4_players' });
        return;
      }

      const [s0, s1, s2, s3] = lobby.slots;
      const duelId = `duel_${Date.now()}_${Math.floor(Math.random() * 9999)}`;
      const playerSockets = new Map([
        [s0.ws, 0],
        [s1.ws, 1],
        [s2.ws, 2],
        [s3.ws, 3],
      ]);

      const teamALabel = s0.petId === s1.petId ? s0.petName : `${s0.petName} + ${s1.petName}`;
      const teamBLabel = s2.petId === s3.petId ? s2.petName : `${s2.petName} + ${s3.petName}`;

      for (const inviteId of Array.from(lobby.pendingInvites.keys())) {
        clearLobbyInvite(lobby, inviteId, true);
      }
      lobbies2v2.delete(lobbyId);

      const duelPetIds = new Set(lobby.slots.filter(Boolean).map((s) => s.petId));
      activeDuels.set(duelId, {
        duelId,
        roomNumber: lobby.roomNumber,
        petIds: duelPetIds,
        mode: '2v2',
        gameKey: lobby.gameKey,
        hostPetId: s0.petId,
        hostName: teamALabel,
        guestPetId: s2.petId,
        guestName: teamBLabel,
        playerSockets,
        spectatorSockets: new Set(),
      });
      broadcastDuelStatusForPets(lobby.roomNumber, duelPetIds);

      for (const [sock, slot] of playerSockets.entries()) {
        const isTeamA = slot < 2;
        sendJson(sock, {
          t: 'duel_start',
          duelId,
          mode: '2v2',
          gameKey: lobby.gameKey,
          isHost: slot === 0,
          slot,
          teamSizeA: 2,
          teamSizeB: 2,
          myTeamName: isTeamA ? teamALabel : teamBLabel,
          opponentPetId: isTeamA ? s2.petId : s0.petId,
          opponentName: isTeamA ? teamBLabel : teamALabel,
        });
      }
      return;
    }

    if (msg.t === 'lobby2v2_leave') {
      cleanupLobbiesForSocket(ws);
      return;
    }

    if (msg.t === 'duel_leave') {
      const duelId = sanitizeText(String(msg.duelId || ''), 64);
      const duel = activeDuels.get(duelId);
      if (!duel) return;
      if (duel.spectatorSockets.has(ws)) {
        duel.spectatorSockets.delete(ws);
        return;
      }
      if (!duel.playerSockets.has(ws)) return;
      endDuelAndNotify(duelId, ws);
    }
  });

  ws.on('close', () => removeSocketFromRoom(ws));
  ws.on('error', () => removeSocketFromRoom(ws));
});

const heartbeatTimer = setInterval(() => {
  const now = Date.now();
  for (const ws of wss.clients) {
    if (ws.isAlive === false) {
      removeSocketFromRoom(ws);
      ws.terminate();
      continue;
    }
    if (ws._parkMeta && now - (ws._lastActivityAt || now) >= AFK_TIMEOUT_MS) {
      sendJson(ws, { t: 'afk_disconnect', reason: 'inactivity' });
      removeSocketFromRoom(ws);
      try {
        ws.close(4001, 'afk');
      } catch (_) {}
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

module.exports = { server, wss, rooms, pendingInvites, activeDuels, lobbies2v2, coupleRooms, MAX_PETS_PER_ROOM };
