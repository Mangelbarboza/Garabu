import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../auth/data/auth_repository.dart';
import '../../canvas/presentation/widgets/eye_widget.dart';
import '../../lobby/domain/couple_model.dart';
import '../../minigames/garabu_hockey_screen.dart';
import '../../minigames/p2p_2v2_games_screen.dart';
import '../../minigames/p2p_batalla_naval_screen.dart';
import '../../minigames/p2p_billar_screen.dart';
import '../../minigames/p2p_bingo_screen.dart';
import '../../minigames/p2p_conecta4_screen.dart';
import '../../minigames/p2p_damas_screen.dart';
import '../../minigames/p2p_disco_garabu_screen.dart';
import '../../minigames/p2p_domino_screen.dart';
import '../../minigames/p2p_duelo_reflejos_screen.dart';
import '../../minigames/p2p_futbol_chapas_screen.dart';
import '../../minigames/p2p_memorama_duelo_screen.dart';
import '../../minigames/p2p_mini_golf_screen.dart';
import '../../minigames/p2p_othello_screen.dart';
import '../../minigames/p2p_penales_screen.dart';
import '../../minigames/p2p_pong_screen.dart';
import '../../minigames/p2p_puntos_cajas_screen.dart';
import '../../minigames/p2p_tiro_blanco_screen.dart';
import '../../minigames/p2p_uno_frutal_screen.dart';
import '../../minigames/widgets/game_custom_icon.dart';
import '../../minigames/widgets/garabu_minigame_widgets.dart';
import '../../minigames/widgets/p2p_game_shell.dart';
import '../../pet/domain/pet_model.dart';
import '../../settings/data/park_chat_color_provider.dart';
import '../../settings/presentation/settings_bottom_sheet.dart';
import '../data/park_duel_repository.dart';
import '../data/park_duel_session.dart';
import '../data/park_friends_repository.dart';
import '../data/park_quick_phrases_provider.dart';
import '../data/park_socket_service.dart';
import '../domain/park_pet.dart';
import 'widgets/beauty_contest_sheet.dart';
import 'widgets/park_2v2_lobby_overlay.dart';
import 'widgets/park_friends_drawer.dart';

class ParkScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel couple;

  const ParkScreen({
    super.key,
    required this.pet,
    required this.couple,
  });

  @override
  ConsumerState<ParkScreen> createState() => _ParkScreenState();
}

class _ParkScreenState extends ConsumerState<ParkScreen> with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey _spriteCaptureKey = GlobalKey();
  final TextEditingController _chatController = TextEditingController();
  final FocusNode _chatFocusNode = FocusNode();

  // Lista lateral de amigos del Parquecito (en vivo vía stream de Firestore)
  List<ParkFriendship> _friendships = const [];
  Map<String, ParkFriendOnlineInfo> _friendsOnline = const {};
  bool _loadingFriends = false;
  StreamSubscription<List<ParkFriendship>>? _friendsSub;

  ParkSocketService? _socket;
  ParkConnectionState _connState = ParkConnectionState.connecting;
  int _wakeupSecondsLeft = 45;
  String? _offlineHint;
  DateTime _lastActivityAt = DateTime.now();
  Timer? _afkCheckTimer;
  static const Duration _kAfkTimeout = Duration(minutes: 30);

  int _roomNumber = 1;
  int _maxPlayers = 25;
  int? _parkPingMs;
  final Map<String, ParkPet> _pets = {};
  final List<_TapDestinationRipple> _ripples = [];

  Timer? _tickTimer;
  double _parkClock = 0.0;
  DateTime _lastTickAt = DateTime.now();
  String _capturedSpriteBase64 = '';
  String? _coopBannerText;
  Timer? _coopBannerTimer;
  final Set<String> _blockedPetIds = {};
  static const String _kBlockedPetsPrefKey = 'garabu_blocked_pets_v1';

  // Retos en vivo del Parquecito (solo juegos P2P, 0 Firebase en partida)
  final Map<String, _IncomingParkInvite> _incomingInvites = {};
  final Map<String, IncomingLobby2v2Invite> _incomingLobbyInvites = {};
  Park2v2LobbyState? _activeLobby2v2;
  String? _outgoingInviteId;
  String? _outgoingTargetPetId;
  String? _outgoingTargetName;
  String? _outgoingGameKey;
  ParkDuelSession? _activeDuelSession;

  int get _totalPeopleInRoom =>
      _pets.values.fold<int>(0, (acc, p) => acc + max(1, p.onlineOwners));

  static const List<String> _parkDuel2v2Keys = [
    'p2p_2v2_hockey',
    'p2p_2v2_guerra_frutas',
    'p2p_2v2_tira_cuerda',
  ];

  static const List<String> _parkDuelGameKeys = [
    'p2p_disco_garabu',
    'p2p_mini_golf',
    'p2p_billar',
    'p2p_puntos_cajas',
    'p2p_damas',
    'p2p_domino',
    'p2p_bingo',
    'garabu_hockey',
    'p2p_uno_frutal',
    'p2p_conecta4',
    'p2p_futbol_chapas',
    'p2p_pong',
    'p2p_penales',
    'p2p_batalla_naval',
    'p2p_othello',
    'p2p_tiro_blanco',
    'p2p_duelo_reflejos',
    'p2p_memorama_duelo',
  ];

  bool get _hasPartnerOrGuest =>
      !widget.couple.isSoloMode || widget.couple.hasActiveGuestVisit();

  String get _myUserId =>
      ref.read(currentUserProvider)?.id ??
      ref.read(authRepositoryProvider).currentUser?.id ??
      widget.couple.user1Id;

  bool get _amUser1 => _myUserId == widget.couple.user1Id;

  String get _myUserName {
    final authName = ref.read(currentUserProvider)?.name;
    if (authName != null && authName.isNotEmpty) return authName;
    if (_amUser1) return widget.couple.user1Name;
    if (widget.couple.isGuestVisitor(_myUserId)) {
      return widget.couple.guestVisitUserName ?? 'Visita';
    }
    return widget.couple.user2Name ?? 'Pareja';
  }

  int _resolvedMyBubbleColor() {
    final saved = ref.read(parkChatColorProvider);
    return resolveParkBubbleColor(savedColor: saved, isUser1: _amUser1);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastActivityAt = DateTime.now();
    _afkCheckTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkClientAfk());
    final spawnX = 0.35 + Random().nextDouble() * 0.30;
    final spawnY = 0.64 + Random().nextDouble() * 0.16;
    _pets[widget.pet.id] = ParkPet(
      id: widget.pet.id,
      name: widget.pet.name,
      owners: _ownersLabel(),
      level: widget.pet.level,
      streak: widget.couple.streak,
      isMe: true,
      isCouple: _hasPartnerOrGuest,
      onlineOwners: 1,
      x: spawnX,
      y: spawnY,
    );

    _lastTickAt = DateTime.now();
    _resumeTickTimer();
    _loadBlockedPets();

    // Suscripción en tiempo real a amistades y solicitudes para evitar inconsistencias entre dispositivos
    _friendsSub = ref
        .read(parkFriendsRepositoryProvider)
        .watchFriendships(widget.pet.id)
        .listen((list) {
      if (!mounted) return;
      setState(() {
        _friendships = list;
        _loadingFriends = false;
      });
      final friendPetIds = list
          .where((f) => f.isAccepted)
          .map((f) => f.otherPetId(widget.pet.id))
          .toList();
      if (_connState == ParkConnectionState.connected && friendPetIds.isNotEmpty) {
        _socket?.sendFriendsStatus(friendPetIds);
      }
    });

    // Capturar sprite aplanado (con timeout seguro para Flutter Web) y conectar enseguida
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 220), () async {
        if (!mounted) return;
        _capturedSpriteBase64 = await _captureOwnPetSprite();
        if (mounted) {
          _startParkConnection();
        }
      });
    });
  }

  String _ownersLabel() {
    if (widget.couple.isSoloMode) {
      if (widget.couple.hasActiveGuestVisit()) {
        return '${widget.couple.user1Name} y ${widget.couple.guestVisitUserName ?? "Visita"}';
      }
      return widget.couple.user1Name;
    }
    return '${widget.couple.user1Name} y ${widget.couple.user2Name ?? "Pareja"}';
  }

  String _fallbackBodySprite() {
    final raw = widget.pet.bodyImageUrl;
    if (raw.contains('base64,')) {
      final b64 = raw.split('base64,').last.trim();
      if (b64.isNotEmpty && b64.length <= 75000) {
        return b64;
      }
    }
    return '';
  }

  Future<String> _captureOwnPetSprite() async {
    try {
      final result = await () async {
        final boundary =
            _spriteCaptureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
        if (boundary == null) return '';
        final image = await boundary.toImage(pixelRatio: 1.0);
        try {
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          if (byteData == null) return '';
          final encoded = base64Encode(byteData.buffer.asUint8List());
          return encoded.length <= 85000 ? encoded : '';
        } finally {
          image.dispose();
        }
      }()
          .timeout(const Duration(milliseconds: 1200), onTimeout: () => '');

      if (result.isNotEmpty) return result;
      return _fallbackBodySprite();
    } catch (_) {
      return _fallbackBodySprite();
    }
  }

  void _pauseTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  void _resumeTickTimer() {
    if (!mounted || _activeDuelSession != null) return;
    if (_tickTimer != null) return;
    _lastTickAt = DateTime.now();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 16), (_) => _onTick());
  }

  Future<void> _loadBlockedPets() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_kBlockedPetsPrefKey) ?? const [];
      if (mounted && list.isNotEmpty) {
        setState(() => _blockedPetIds.addAll(list));
      }
    } catch (_) {}
  }

  Future<void> _toggleBlockPet(String petId) async {
    setState(() {
      if (_blockedPetIds.contains(petId)) {
        _blockedPetIds.remove(petId);
      } else {
        _blockedPetIds.add(petId);
        _pets[petId]?.chatBubbles.clear();
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_kBlockedPetsPrefKey, _blockedPetIds.toList());
    } catch (_) {}
  }

  Future<void> _reportParkPet(ParkPet target, String reason) async {
    if (!_blockedPetIds.contains(target.id)) {
      await _toggleBlockPet(target.id);
    }
    try {
      if (Firebase.apps.isNotEmpty) {
        await FirebaseFirestore.instance.collection('ugc_reports').add({
          'reporterId': _myUserId,
          'targetPetId': target.id,
          'targetPetName': target.name,
          'targetOwners': target.owners,
          'source': 'park',
          'reason': reason,
          'lastChat': target.chatBubbles.map((b) => b.text).join(' | '),
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } catch (_) {}
  }

  void _showCoopNotice(String text) {
    _coopBannerTimer?.cancel();
    setState(() => _coopBannerText = text);
    _coopBannerTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _coopBannerText = null);
    });
  }

  Future<void> _loadFriendsList() async {
    if (_loadingFriends) return;
    setState(() => _loadingFriends = true);
    try {
      final list = await ref
          .read(parkFriendsRepositoryProvider)
          .getFriendships(widget.pet.id);
      if (!mounted) return;
      setState(() {
        _friendships = list;
        _loadingFriends = false;
      });
      final friendPetIds = list
          .where((f) => f.isAccepted)
          .map((f) => f.otherPetId(widget.pet.id))
          .toList();
      if (_connState == ParkConnectionState.connected && friendPetIds.isNotEmpty) {
        _socket?.sendFriendsStatus(friendPetIds);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingFriends = false);
    }
  }

  void _markParkActivity() {
    _lastActivityAt = DateTime.now();
  }

  void _checkClientAfk() {
    if (!mounted) return;
    if (_connState != ParkConnectionState.connected) return;
    if (_activeDuelSession != null) {
      _lastActivityAt = DateTime.now();
      return;
    }
    if (DateTime.now().difference(_lastActivityAt) >= _kAfkTimeout) {
      _socket?.dispose();
      _socket = null;
      setState(() {
        _connState = ParkConnectionState.afkDisconnected;
        _activeLobby2v2 = null;
        _outgoingInviteId = null;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkClientAfk();
      _resumeTickTimer();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _pauseTickTimer();
    }
  }

  Future<void> _startParkConnection({int? preferredRoomNumber}) async {
    await _socket?.dispose();
    if (!mounted) return;
    final me = _pets[widget.pet.id]!;
    _markParkActivity();
    setState(() {
      _offlineHint = null;
      _connState = ParkConnectionState.connecting;
    });

    _socket = ParkSocketService(
      onStateChanged: (nextState, {wakeupSecondsLeft, errorHint}) {
        if (!mounted) return;
        setState(() {
          _connState = nextState;
          if (wakeupSecondsLeft != null) {
            _wakeupSecondsLeft = wakeupSecondsLeft;
          }
          if (errorHint != null) {
            _offlineHint = errorHint;
          }
        });
      },
      onPingUpdated: (ms) {
        if (mounted) setState(() => _parkPingMs = ms);
      },
      onMessage: _handleServerMessage,
    );

    await _socket!.connect({
      't': 'join',
      'id': me.id,
      'userId': _myUserId,
      'userName': _myUserName,
      'isCouple': _hasPartnerOrGuest,
      'name': me.name,
      'owners': me.owners,
      'level': me.level,
      'streak': me.streak,
      'sprite': _capturedSpriteBase64,
      'x': me.x,
      'y': me.y,
      if (preferredRoomNumber != null) 'preferredRoomNumber': preferredRoomNumber,
    });
  }

  void _handleServerMessage(Map<String, dynamic> msg) {
    if (!mounted) return;
    final type = msg['t'] as String?;
    switch (type) {
      case 'welcome':
        final joinedPartner = msg['joinedPartnerName'] as String?;
        setState(() {
          _roomNumber = (msg['roomNumber'] as num?)?.toInt() ?? 1;
          _maxPlayers = (msg['maxPlayers'] as num?)?.toInt() ?? 25;
          final me = _pets[widget.pet.id]!;
          final sx = (msg['x'] as num?)?.toDouble();
          final sy = (msg['y'] as num?)?.toDouble();
          if (sx != null && sy != null) {
            me.x = sx;
            me.y = sy;
            me.targetX = sx;
            me.targetY = sy;
          }
          if (msg['isCouple'] is bool) {
            me.isCouple = msg['isCouple'] as bool;
          }
          me.onlineOwners = (msg['onlineOwners'] as num?)?.toInt() ?? 1;

          _pets.removeWhere((key, _) => key != widget.pet.id);
          final peers = (msg['peers'] as List<dynamic>?) ?? const [];
          for (final raw in peers) {
            if (raw is Map<String, dynamic>) {
              final peer = ParkPet.fromServerMap(raw);
              if (peer.id.isNotEmpty && peer.id != widget.pet.id) {
                _pets[peer.id] = peer;
              }
            }
          }
        });
        if (joinedPartner != null && joinedPartner.isNotEmpty) {
          _showCoopNotice('¡Te uniste al paseo con $joinedPartner!');
        }
        ref.read(audioServiceProvider).playWin();
        _loadFriendsList();
        break;

      case 'peer_join':
        final rawPeer = msg['peer'];
        if (rawPeer is Map<String, dynamic>) {
          final peer = ParkPet.fromServerMap(rawPeer);
          if (peer.id.isNotEmpty && peer.id != widget.pet.id) {
            setState(() => _pets[peer.id] = peer);
          }
        }
        break;

      case 'peer_update':
        final id = msg['id'] as String?;
        if (id != null && _pets.containsKey(id)) {
          final target = _pets[id]!;
          final prevOnline = target.onlineOwners;
          final nextOnline = (msg['onlineOwners'] as num?)?.toInt() ?? target.onlineOwners;
          final partnerName = msg['partnerJoinedName'] as String?;
          setState(() {
            if (msg['isCouple'] is bool) {
              target.isCouple = msg['isCouple'] as bool;
            }
            target.onlineOwners = nextOnline;
            final spriteRaw = msg['sprite'] as String?;
            if (target.spriteBytes == null && spriteRaw != null && spriteRaw.isNotEmpty) {
              target.spriteBytes = ParkPet.decodeSprite(spriteRaw);
            }
          });
          if (id == widget.pet.id && nextOnline > prevOnline) {
            _showCoopNotice(
              partnerName != null && partnerName.isNotEmpty
                  ? '¡$partnerName se unió al paseo!'
                  : '¡Tu pareja se unió al paseo!',
            );
            ref.read(audioServiceProvider).playWin();
          }
        }
        break;

      case 'peer_game_status':
        final id = msg['id'] as String?;
        final playing = msg['inGame'] == true;
        if (id != null && _pets.containsKey(id)) {
          setState(() => _pets[id]!.inGame = playing);
        }
        break;

      case 'peer_leave':
        final id = msg['id'] as String?;
        if (id != null && id != widget.pet.id) {
          setState(() {
            _pets.remove(id);
            _incomingInvites.remove(id);
            if (_outgoingTargetPetId == id) {
              _outgoingInviteId = null;
              _outgoingTargetPetId = null;
              _outgoingTargetName = null;
              _outgoingGameKey = null;
            }
          });
        }
        break;

      case 'move':
        final id = msg['id'] as String?;
        final nx = (msg['x'] as num?)?.toDouble();
        final ny = (msg['y'] as num?)?.toDouble();
        if (id != null && nx != null && ny != null && _pets.containsKey(id)) {
          _pets[id]!.setDestination(nx, ny);
          if (id == widget.pet.id) {
            _ripples.add(_TapDestinationRipple(x: nx, y: ny));
          }
        }
        break;

      case 'chat':
        final id = msg['id'] as String?;
        final senderId = msg['senderId'] as String?;
        final text = msg['text'] as String?;
        final bubbleColor = (msg['bubbleColor'] as num?)?.toInt();
        if (id != null &&
            text != null &&
            _pets.containsKey(id) &&
            !_blockedPetIds.contains(id)) {
          setState(() {
            _pets[id]!.showChat(
              text,
              bubbleColor: bubbleColor,
              senderId: senderId,
            );
          });
          if (id != widget.pet.id || (senderId != null && senderId != _myUserId)) {
            ref.read(audioServiceProvider).playPop();
          }
        }
        break;

      case 'duel_invite_sent':
        final inviteId = msg['inviteId'] as String?;
        final targetPetId = msg['targetPetId'] as String?;
        final targetName = msg['targetName'] as String?;
        final gameKey = msg['gameKey'] as String?;
        if (inviteId != null && targetPetId != null && gameKey != null) {
          setState(() {
            _outgoingInviteId = inviteId;
            _outgoingTargetPetId = targetPetId;
            _outgoingTargetName = targetName ?? _pets[targetPetId]?.name ?? 'Vecino';
            _outgoingGameKey = gameKey;
          });
        }
        break;

      case 'duel_incoming':
        final inviteId = msg['inviteId'] as String?;
        final fromPetId = msg['fromPetId'] as String?;
        final fromName = msg['fromName'] as String?;
        final gameKey = msg['gameKey'] as String?;
        if (inviteId != null &&
            fromPetId != null &&
            gameKey != null &&
            fromPetId != widget.pet.id) {
          setState(() {
            _incomingInvites[fromPetId] = _IncomingParkInvite(
              inviteId: inviteId,
              fromPetId: fromPetId,
              fromName: fromName ?? _pets[fromPetId]?.name ?? 'Vecino',
              gameKey: gameKey,
            );
          });
          ref.read(audioServiceProvider).playTap();
          ref.read(audioServiceProvider).hapticMedium();
        }
        break;

      case 'duel_cancelled':
        final inviteId = msg['inviteId'] as String?;
        setState(() {
          if (inviteId != null) {
            _incomingInvites.removeWhere((_, v) => v.inviteId == inviteId);
            if (_outgoingInviteId == inviteId) {
              _outgoingInviteId = null;
              _outgoingTargetPetId = null;
              _outgoingTargetName = null;
              _outgoingGameKey = null;
            }
          }
        });
        break;

      case 'duel_declined':
      case 'duel_expired':
        final inviteId = msg['inviteId'] as String?;
        final targetName = (msg['targetName'] as String?) ?? _outgoingTargetName ?? 'Tu rival';
        final reason = msg['reason'] as String?;
        final wasOutgoing = inviteId == null || _outgoingInviteId == inviteId;
        setState(() {
          if (inviteId != null) {
            _incomingInvites.removeWhere((_, v) => v.inviteId == inviteId);
          }
          if (wasOutgoing) {
            _outgoingInviteId = null;
            _outgoingTargetPetId = null;
            _outgoingTargetName = null;
            _outgoingGameKey = null;
          }
        });
        if (wasOutgoing) {
          if (type == 'duel_expired') {
            _showCoopNotice('El reto a $targetName expiró');
          } else if (reason == 'offline') {
            _showCoopNotice('Ese vecino ya salió del parque');
          } else {
            _showCoopNotice('$targetName rechazó el reto');
          }
        }
        break;

      case 'friends_status':
        final rawOnline = msg['online'];
        if (rawOnline is Map) {
          final parsed = <String, ParkFriendOnlineInfo>{};
          rawOnline.forEach((key, val) {
            if (val is Map) {
              parsed[key.toString()] = ParkFriendOnlineInfo(
                roomNumber: (val['roomNumber'] as num?)?.toInt() ?? 1,
                name: (val['name'] as String?) ?? 'Garabu',
                onlineOwners: (val['onlineOwners'] as num?)?.toInt() ?? 1,
              );
            }
          });
          setState(() => _friendsOnline = parsed);
        }
        break;

      case 'duel_start':
        final duelId = msg['duelId'] as String?;
        final gameKey = msg['gameKey'] as String?;
        final isHost = msg['isHost'] == true;
        final slot = (msg['slot'] as num?)?.toInt() ?? (isHost ? 0 : 1);
        final teamSizeA = (msg['teamSizeA'] as num?)?.toInt() ?? 1;
        final teamSizeB = (msg['teamSizeB'] as num?)?.toInt() ?? 1;
        final myTeamName = msg['myTeamName'] as String?;
        final opponentPetId = msg['opponentPetId'] as String?;
        final opponentName = (msg['opponentName'] as String?) ?? 'Rival';
        if (duelId != null && gameKey != null && opponentPetId != null) {
          _launchParkDuel(
            duelId: duelId,
            gameKey: gameKey,
            isHost: isHost,
            slot: slot,
            teamSizeA: teamSizeA,
            teamSizeB: teamSizeB,
            myTeamLabel: myTeamName,
            opponentPetId: opponentPetId,
            opponentName: opponentName,
          );
        }
        break;

      case 'lobby2v2_state':
        final nextLobby = Park2v2LobbyState.fromServerMap(msg);
        final notice = msg['notice'] as String?;
        setState(() {
          _activeLobby2v2 = nextLobby;
          _incomingLobbyInvites.removeWhere((_, v) => v.lobbyId == nextLobby.lobbyId);
        });
        if (notice != null && notice.isNotEmpty) {
          _showCoopNotice(notice);
        }
        break;

      case 'lobby2v2_closed':
        final closedId = msg['lobbyId'] as String?;
        final reason = msg['reason'] as String?;
        setState(() {
          if (closedId == null || _activeLobby2v2?.lobbyId == closedId) {
            _activeLobby2v2 = null;
          }
          if (closedId != null) {
            _incomingLobbyInvites.removeWhere((_, v) => v.lobbyId == closedId);
          }
        });
        if (reason == 'host_left') {
          _showCoopNotice('El anfitrión cerró la sala 2 vs 2');
        }
        break;

      case 'lobby2v2_incoming':
        final inviteId = msg['inviteId'] as String?;
        final lobbyId = msg['lobbyId'] as String?;
        final gameKey = msg['gameKey'] as String?;
        final slotIndex = (msg['slotIndex'] as num?)?.toInt() ?? 2;
        final team = (msg['team'] as String?) ?? (slotIndex < 2 ? 'A' : 'B');
        final fromPetId = (msg['fromPetId'] as String?) ?? '';
        final fromName = (msg['fromName'] as String?) ?? 'Vecino';
        if (inviteId != null && lobbyId != null && gameKey != null) {
          setState(() {
            _incomingLobbyInvites[inviteId] = IncomingLobby2v2Invite(
              inviteId: inviteId,
              lobbyId: lobbyId,
              gameKey: gameKey,
              slotIndex: slotIndex,
              team: team,
              fromPetId: fromPetId,
              fromName: fromName,
            );
          });
          ref.read(audioServiceProvider).playTap();
          ref.read(audioServiceProvider).hapticMedium();
        }
        break;

      case 'lobby2v2_invite_cleared':
        final inviteId = msg['inviteId'] as String?;
        if (inviteId != null) {
          setState(() => _incomingLobbyInvites.remove(inviteId));
        }
        break;

      case 'lobby2v2_error':
        final code = msg['code'] as String?;
        if (code == 'not_enough_players') {
          final avail = (msg['available'] as num?)?.toInt() ?? _totalPeopleInRoom;
          _showNotEnoughFor2v2Dialog(available: avail);
        } else if (code == 'need_4_players') {
          _showCoopNotice('Se necesitan 4 jugadores reales para jugar 2 vs 2 (sin bots)');
        } else if (code == 'slot_full') {
          _showCoopNotice('Ese espacio de la sala ya se llenó');
        } else if (code == 'target_unavailable') {
          _showCoopNotice('Esa persona no está disponible ahora');
        }
        break;

      case 'duel_spectate':
        final duelId = msg['duelId'] as String?;
        final gameKey = msg['gameKey'] as String?;
        final watchAsHost = msg['watchAsHost'] == true;
        final hostPetId = (msg['hostPetId'] as String?) ?? '';
        final hostName = (msg['hostName'] as String?) ?? 'Garabu';
        final guestPetId = (msg['guestPetId'] as String?) ?? '';
        final guestName = (msg['guestName'] as String?) ?? 'Garabu';
        if (duelId != null && gameKey != null) {
          _launchSpectatorDuel(
            duelId: duelId,
            gameKey: gameKey,
            watchAsHost: watchAsHost,
            hostPetId: hostPetId,
            hostName: hostName,
            guestPetId: guestPetId,
            guestName: guestName,
          );
        }
        break;

      case 'duel_msg':
        final duelId = msg['duelId'] as String?;
        final payload = msg['payload'];
        if (_activeDuelSession != null &&
            duelId == _activeDuelSession!.duelId &&
            payload is Map) {
          _activeDuelSession!.dispatchIncoming(Map<String, dynamic>.from(payload));
        }
        break;

      case 'duel_ended':
        final duelId = msg['duelId'] as String?;
        if (_activeDuelSession != null && duelId == _activeDuelSession!.duelId) {
          _activeDuelSession!.dispatchEnded();
        }
        break;
    }
  }

  void _launchSpectatorDuel({
    required String duelId,
    required String gameKey,
    required bool watchAsHost,
    required String hostPetId,
    required String hostName,
    required String guestPetId,
    required String guestName,
  }) {
    final gameScreen = _buildParkDuelGameScreen(gameKey);
    if (gameScreen == null) return;

    setState(() {
      _outgoingInviteId = null;
      _outgoingTargetPetId = null;
      _outgoingTargetName = null;
      _outgoingGameKey = null;
      _incomingInvites.clear();
    });

    final session = ParkDuelSession(
      duelId: duelId,
      gameKey: gameKey,
      isHost: watchAsHost,
      isSpectator: true,
      myPetId: widget.pet.id,
      myPetName: widget.pet.name,
      opponentPetId: watchAsHost ? guestPetId : hostPetId,
      opponentName: watchAsHost ? guestName : hostName,
      sendRelay: (_, __) {},
      sendLeave: (id) => _socket?.sendDuelLeave(id),
      duelRepo: ref.read(parkDuelRepositoryProvider),
    );
    _activeDuelSession = session;
    _pauseTickTimer();
    ParkDuelBridge.stage(session);

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ParkSpectatorGameScreen(
              session: session,
              hostName: hostName,
              guestName: guestName,
              child: gameScreen,
            ),
          ),
        )
        .then((_) {
      ParkDuelBridge.clear();
      if (_activeDuelSession == session) {
        session.leave();
        _activeDuelSession = null;
      }
      _resumeTickTimer();
    });
  }

  void _launchParkDuel({
    required String duelId,
    required String gameKey,
    required bool isHost,
    required int slot,
    required int teamSizeA,
    required int teamSizeB,
    String? myTeamLabel,
    required String opponentPetId,
    required String opponentName,
  }) {
    final screen = _buildParkDuelGameScreen(gameKey);
    if (screen == null) return;

    setState(() {
      _activeLobby2v2 = null;
      _incomingLobbyInvites.clear();
      _outgoingInviteId = null;
      _outgoingTargetPetId = null;
      _outgoingTargetName = null;
      _outgoingGameKey = null;
      _incomingInvites.remove(opponentPetId);
    });

    final session = ParkDuelSession(
      duelId: duelId,
      gameKey: gameKey,
      isHost: isHost,
      slot: slot,
      teamSizeA: teamSizeA,
      teamSizeB: teamSizeB,
      myPetId: widget.pet.id,
      myPetName: widget.pet.name,
      myTeamLabel: myTeamLabel,
      opponentPetId: opponentPetId,
      opponentName: opponentName,
      sendRelay: (id, payload) => _socket?.sendDuelMessage(id, payload),
      sendLeave: (id) => _socket?.sendDuelLeave(id),
      duelRepo: ref.read(parkDuelRepositoryProvider),
    );
    _activeDuelSession = session;
    _pauseTickTimer();
    ParkDuelBridge.stage(session);

    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((_) {
      ParkDuelBridge.clear();
      if (_activeDuelSession == session) {
        session.leave();
        _activeDuelSession = null;
      }
      _resumeTickTimer();
      if (mounted) {
        ref
            .read(parkDuelRepositoryProvider)
            .getRecord(widget.pet.id, opponentPetId, forceRefresh: true);
      }
    });
  }

  Widget? _buildParkDuelGameScreen(String gameKey) {
    switch (gameKey) {
      case 'garabu_hockey':
        return GarabuHockeyScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_uno_frutal':
        return P2PUnoFrutalScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_conecta4':
        return P2PConecta4Screen(pet: widget.pet, couple: widget.couple);
      case 'p2p_futbol_chapas':
        return P2PFutbolChapasScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_pong':
        return P2PPongScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_penales':
        return P2PPenalesScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_batalla_naval':
        return P2PBatallaNavalScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_othello':
        return P2POthelloScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_tiro_blanco':
        return P2PTiroBlancoScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_duelo_reflejos':
        return P2PDueloReflejosScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_memorama_duelo':
        return P2PMemoramaDueloScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_mini_golf':
        return P2PMiniGolfScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_billar':
        return P2PBillarScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_puntos_cajas':
        return P2PPuntosCajasScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_damas':
        return P2PDamasScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_domino':
        return P2PDominoScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_bingo':
        return P2PBingoScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_disco_garabu':
        return P2PDiscoGarabuScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_2v2_hockey':
        return P2P2v2HockeyDoblesScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_2v2_guerra_frutas':
        return P2P2v2GuerraFrutasScreen(pet: widget.pet, couple: widget.couple);
      case 'p2p_2v2_tira_cuerda':
        return P2P2v2TiraCuerdaScreen(pet: widget.pet, couple: widget.couple);
      default:
        return null;
    }
  }

  void _onTick() {
    if (!mounted) return;
    final now = DateTime.now();
    final dt = (now.difference(_lastTickAt).inMilliseconds / 1000.0).clamp(0.004, 0.05);
    _lastTickAt = now;
    _parkClock += dt;

    for (final pet in _pets.values) {
      pet.step(dt, now);
    }

    for (final r in _ripples) {
      r.progress += dt * 2.2;
    }
    _ripples.removeWhere((r) => r.progress >= 1.0);

    setState(() {});
  }

  void _onTapPark(Offset localPos, Size mapSize) {
    _markParkActivity();
    if (_chatFocusNode.hasFocus) {
      _chatFocusNode.unfocus();
    }
    final nx = (localPos.dx / mapSize.width).clamp(0.07, 0.93);
    final ny = (localPos.dy / mapSize.height).clamp(0.11, 0.91);

    final me = _pets[widget.pet.id];
    if (me == null) return;
    me.setDestination(nx, ny);
    _ripples.add(_TapDestinationRipple(x: nx, y: ny));
    ref.read(audioServiceProvider).hapticSelection();

    if (_connState == ParkConnectionState.connected) {
      _socket?.sendMove(nx, ny);
    }
  }

  void _sendChatMessage([String? preset]) {
    _markParkActivity();
    final text = (preset ?? _chatController.text).trim();
    if (text.isEmpty) return;
    final clipped = text.length > 65 ? text.substring(0, 65) : text;

    if (preset == null) {
      _chatController.clear();
    }

    final myColor = _resolvedMyBubbleColor();
    final me = _pets[widget.pet.id];
    if (me != null) {
      setState(() => me.showChat(clipped, bubbleColor: myColor, senderId: _myUserId));
    }
    ref.read(audioServiceProvider).playPop();

    if (_connState == ParkConnectionState.connected) {
      _socket?.sendChat(clipped, bubbleColor: myColor);
    }
  }

  void _showPetInspectDialog(ParkPet target) {
    _markParkActivity();
    ref.read(audioServiceProvider).hapticSelection();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8EE),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: GarabuTheme.primaryBrown, width: 2.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.park_rounded, size: 18, color: Color(0xFF2E7D32)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      target.isMe
                          ? ref.read(appStringsProvider).tr('Tu Garabu en el Parque', 'Your Garabu in the Park')
                          : ref.read(appStringsProvider).tr('Vecino del Parque', 'Park Neighbor'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                width: 148,
                height: 148,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
                ),
                child: target.isMe
                    ? GarabuPetAvatar(
                        pet: widget.pet,
                        size: 126,
                        emotion: PetEmotion.happy,
                      )
                    : (target.spriteBytes != null
                        ? Image.memory(
                            target.spriteBytes!,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          )
                        : const Icon(Icons.pets_rounded, size: 64, color: GarabuTheme.primaryBrown)),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    target.name,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                  const SizedBox(width: 6),
                  _buildPresenceHearts(target, size: 14),
                ],
              ),
              if (target.owners.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'De ${target.owners}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: GarabuTheme.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _buildInspectChip(
                    Icons.star_rounded,
                    ref.read(appStringsProvider).tr('Nivel ${target.level}', 'Level ${target.level}'),
                    const Color(0xFFFFA000),
                  ),
                  const SizedBox(width: 8),
                  _buildInspectChip(
                    Icons.local_fire_department_rounded,
                    ref.read(appStringsProvider).tr('${target.streak} días', '${target.streak} days'),
                    const Color(0xFFFF7043),
                  ),
                ],
              ),
              if (!target.isMe) ...[
                const SizedBox(height: 12),
                _buildHeadToHeadScoreStrip(target.id, target.name),
                const SizedBox(height: 10),
                _buildFriendActionButton(target),
                if (_connState == ParkConnectionState.connected) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        final incoming = _incomingInvites[target.id];
                        Navigator.of(ctx).pop();
                        if (incoming != null) {
                          _showIncomingDuelDialog(target, incoming);
                        } else {
                          _showDuelGamePickerSheet(target);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _incomingInvites.containsKey(target.id)
                            ? const Color(0xFFD84315)
                            : GarabuTheme.primaryBrown,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const _CrossedSwordsIcon(size: 19, color: Colors.white),
                          const SizedBox(width: 8),
                          Text(
                            _incomingInvites.containsKey(target.id)
                                ? ref.read(appStringsProvider).respondChallenge
                                : ref.read(appStringsProvider).challenge,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        final wasBlocked = _blockedPetIds.contains(target.id);
                        await _toggleBlockPet(target.id);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          final s = ref.read(appStringsProvider);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                wasBlocked
                                    ? s.tr('Mensajes de ${target.name} activados', 'Unmuted ${target.name}')
                                    : s.tr('Silenciaste a ${target.name}', 'Muted ${target.name}'),
                              ),
                            ),
                          );
                        }
                      },
                      icon: Icon(
                        _blockedPetIds.contains(target.id)
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        size: 16,
                        color: GarabuTheme.textSecondary,
                      ),
                      label: Text(
                        _blockedPetIds.contains(target.id)
                            ? ref.read(appStringsProvider).tr('Activar chat', 'Unmute')
                            : ref.read(appStringsProvider).tr('Silenciar', 'Mute'),
                        style: const TextStyle(fontSize: 12, color: GarabuTheme.textSecondary),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton.icon(
                      onPressed: () async {
                        final s = ref.read(appStringsProvider);
                        await _reportParkPet(target, 'inappropriate_content');
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                s.tr(
                                  'Reporte enviado y ${target.name} fue silenciado.',
                                  'Report submitted and ${target.name} was muted.',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.flag_outlined, size: 16, color: Color(0xFFD32F2F)),
                      label: Text(
                        ref.read(appStringsProvider).tr('Reportar', 'Report'),
                        style: const TextStyle(fontSize: 12, color: Color(0xFFD32F2F)),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeadToHeadScoreStrip(String opponentPetId, String opponentName) {
    return FutureBuilder<ParkDuelRecord?>(
      future: ref
          .read(parkDuelRepositoryProvider)
          .getRecord(widget.pet.id, opponentPetId, forceRefresh: true),
      builder: (context, snap) {
        final rec = snap.data;
        final myWins = rec?.winsFor(widget.pet.id) ?? 0;
        final oppWins = rec?.lossesFor(widget.pet.id) ?? 0;
        final draws = rec?.draws ?? 0;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GarabuTheme.warmSand),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _CrossedSwordsIcon(size: 15, color: GarabuTheme.primaryBrown),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  '${widget.pet.name} $myWins — $oppWins $opponentName${draws > 0 ? ' · $draws emp.' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFriendActionButton(ParkPet target) {
    final s = ref.read(appStringsProvider);
    final pairKey = ParkFriendsRepository.canonicalPair(widget.pet.id, target.id).pairKey;
    return StreamBuilder<List<ParkFriendship>>(
      stream: ref.read(parkFriendsRepositoryProvider).watchFriendships(widget.pet.id),
      initialData: _friendships,
      builder: (context, snap) {
        final list = snap.data ?? _friendships;
        ParkFriendship? rel;
        for (final f in list) {
          if (f.pairKey == pairKey) {
            rel = f;
            break;
          }
        }
        final isFriend = rel?.isAccepted == true;
        final isOutgoing = rel?.isOutgoingFor(widget.pet.id) == true;
        final isIncoming = rel?.isIncomingFor(widget.pet.id) == true;

        if (isFriend && rel != null) {
          final activeRel = rel;
          return Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(
                    s.alreadyFriends,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GarabuTheme.deepEspresso,
                    side: const BorderSide(color: GarabuTheme.warmSand, width: 1.4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  ref.read(audioServiceProvider).playTap();
                  showDialog(
                    context: context,
                    builder: (dCtx) => AlertDialog(
                      backgroundColor: GarabuTheme.paperWhite,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      title: Text(
                        s.removeFriend,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                      content: Text(
                        s.tr(
                          '¿Quieres eliminar a ${target.name} de tu lista de amigos?',
                          'Do you want to remove ${target.name} from your friends list?',
                        ),
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: GarabuTheme.textSecondary,
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(dCtx).pop(),
                          child: Text(s.cancel,
                              style: const TextStyle(color: GarabuTheme.textSecondary)),
                        ),
                        ElevatedButton(
                          onPressed: () async {
                            Navigator.of(dCtx).pop();
                            await ref
                                .read(parkFriendsRepositoryProvider)
                                .removeFriendship(activeRel.pairKey);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD32F2F),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(s.remove),
                        ),
                      ],
                    ),
                  );
                },
                icon: const Icon(Icons.person_remove_outlined,
                    size: 18, color: Color(0xFFD32F2F)),
                label: Text(
                  s.remove,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Color(0xFFD32F2F),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD32F2F),
                  side: const BorderSide(color: Color(0xFFEF9A9A), width: 1.4),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ],
          );
        }

        if (isOutgoing && rel != null) {
          final pendingRel = rel;
          return Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.schedule_rounded, size: 17),
                  label: Text(
                    s.friendRequestSent,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GarabuTheme.textSecondary,
                    side: const BorderSide(color: GarabuTheme.warmSand, width: 1.3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () async {
                  ref.read(audioServiceProvider).playTap();
                  await ref
                      .read(parkFriendsRepositoryProvider)
                      .removeFriendship(pendingRel.pairKey);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFD32F2F),
                  side: const BorderSide(color: Color(0xFFEF9A9A), width: 1.3),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                child: Text(
                  s.cancel,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
              ),
            ],
          );
        }

        return SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () async {
              ref.read(audioServiceProvider).playTap();
              await ref
                  .read(parkFriendsRepositoryProvider)
                  .sendOrAcceptFriendRequest(
                    myPetId: widget.pet.id,
                    myPetName: widget.pet.name,
                    targetPetId: target.id,
                    targetPetName: target.name,
                  );
            },
            icon: Icon(
              isIncoming ? Icons.check_circle_outline_rounded : Icons.person_add_alt_1_rounded,
              size: 18,
            ),
            label: Text(
              isIncoming ? s.accept : s.addFriend,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: isIncoming ? const Color(0xFF2E7D32) : GarabuTheme.deepEspresso,
              side: BorderSide(
                color: isIncoming ? const Color(0xFF66BB6A) : GarabuTheme.warmSand,
                width: 1.4,
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        );
      },
    );
  }

  void _showNotEnoughFor2v2Dialog({required int available}) {
    final s = ref.read(appStringsProvider);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.groups_outlined, color: Color(0xFFE65100)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr('No hay suficientes jugadores', 'Not enough players'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          s.tr(
            'Los juegos dobles (2 vs 2) requieren 4 jugadores reales (sin bots). Ahora hay $available/4 personas en este parquecito.\n\nCuando entren más personas o pasees con tu pareja, podrás abrir la sala e invitar a otros vecinos del parque para completar los 4 lugares.',
            '2 vs 2 games require 4 real players (no bots). There are currently $available/4 people in this park.\n\nOnce more people join, you can open the 2 vs 2 room and invite neighbors from the park to fill all 4 slots.',
          ),
          style: const TextStyle(
            fontSize: 13,
            color: GarabuTheme.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            style: ElevatedButton.styleFrom(
              backgroundColor: GarabuTheme.primaryBrown,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(s.tr('Entendido', 'Got it')),
          ),
        ],
      ),
    );
  }

  void _showDuelGamePickerSheet(ParkPet target) {
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).hapticSelection();
    final myOnline = _pets[widget.pet.id]?.onlineOwners ?? 1;
    final totalPeople = _totalPeopleInRoom;

    Widget buildGameCard(BuildContext ctx, String gameKey, {bool highlight2v2 = false}) {
      return Material(
        color: highlight2v2 ? const Color(0xFFFFF8E1) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            ref.read(audioServiceProvider).playTap();
            Navigator.of(ctx).pop();
            if (highlight2v2) {
              if (totalPeople < 4) {
                _showNotEnoughFor2v2Dialog(available: totalPeople);
                return;
              }
              if (myOnline >= 2 && target.onlineOwners >= 2) {
                // Ambas parejas están completas (4/4): reto directo
                _socket?.sendDuelInvite(
                  targetPetId: target.id,
                  gameKey: gameKey,
                );
              } else {
                // Alguno anda solo o sin pareja conectada: abrir Sala 2 vs 2 para invitar del parque
                _socket?.sendLobby2v2Create(
                  gameKey: gameKey,
                  targetPetId: target.id,
                );
              }
            } else {
              _socket?.sendDuelInvite(
                targetPetId: target.id,
                gameKey: gameKey,
              );
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: highlight2v2 ? const Color(0xFFFFB74D) : GarabuTheme.warmSand,
                width: 1.3,
              ),
            ),
            child: Row(
              children: [
                GameCustomIcon(gameId: gameKey, size: 38),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    p2pGameDisplayTitle(gameKey, isEn: s.isEn),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: GarabuTheme.deepEspresso,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.78,
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        decoration: const BoxDecoration(
          color: Color(0xFFFDF8EE),
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: GarabuTheme.warmSand,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const _CrossedSwordsIcon(size: 22, color: GarabuTheme.primaryBrown),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.tr('Retar a ${target.name}', 'Challenge ${target.name}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.tr('Parejas 2 vs 2', 'Couples 2 vs 2'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFE65100),
                      ),
                    ),
                    const SizedBox(height: 6),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _parkDuel2v2Keys.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.35,
                      ),
                      itemBuilder: (_, i) =>
                          buildGameCard(ctx, _parkDuel2v2Keys[i], highlight2v2: true),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '1 vs 1',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _parkDuelGameKeys.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 2.35,
                      ),
                      itemBuilder: (_, i) => buildGameCard(ctx, _parkDuelGameKeys[i]),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showIncomingDuelDialog(ParkPet challenger, _IncomingParkInvite invite) {
    ref.read(audioServiceProvider).hapticSelection();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8EE),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: const Color(0xFFD84315), width: 2.0),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const _CrossedSwordsIcon(size: 20, color: Color(0xFFD84315)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      ref.read(appStringsProvider).tr(
                        '${challenger.name} te está retando',
                        '${challenger.name} is challenging you',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 66,
                    height: 66,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: GarabuTheme.warmSand),
                    ),
                    child: challenger.spriteBytes != null
                        ? Image.memory(
                            challenger.spriteBytes!,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          )
                        : const Icon(Icons.pets_rounded, size: 36, color: GarabuTheme.primaryBrown),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10),
                    child: _CrossedSwordsIcon(size: 22, color: GarabuTheme.primaryBrown),
                  ),
                  GameCustomIcon(gameId: invite.gameKey, size: 62),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                p2pGameDisplayTitle(invite.gameKey, isEn: ref.read(appStringsProvider).isEn),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: GarabuTheme.primaryBrown,
                ),
              ),
              const SizedBox(height: 10),
              _buildHeadToHeadScoreStrip(challenger.id, challenger.name),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        ref.read(audioServiceProvider).playTap();
                        Navigator.of(ctx).pop();
                        setState(() => _incomingInvites.remove(challenger.id));
                        _socket?.sendDuelResponse(
                          inviteId: invite.inviteId,
                          accept: false,
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GarabuTheme.textSecondary,
                        side: const BorderSide(color: GarabuTheme.warmSand, width: 1.5),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        ref.read(appStringsProvider).reject,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        ref.read(audioServiceProvider).playTap();
                        Navigator.of(ctx).pop();
                        setState(() => _incomingInvites.remove(challenger.id));
                        _socket?.sendDuelResponse(
                          inviteId: invite.inviteId,
                          accept: true,
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFD84315),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        ref.read(appStringsProvider).accept,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInspectChip(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GarabuTheme.warmSand),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: GarabuTheme.deepEspresso,
            ),
          ),
        ],
      ),
    );
  }

  /// Corazoncitos minimalistas:
  /// - Soltero: 1 corazón encendido
  /// - En pareja (1 paseando): 1 encendido + 1 gris
  /// - En pareja (los 2 juntos): 2 encendidos
  Widget _buildPresenceHearts(ParkPet pet, {double size = 9.5, bool onDarkBg = false}) {
    final total = pet.totalHearts;
    final lit = pet.litHearts;
    final litColor = onDarkBg ? const Color(0xFFFFCDD2) : const Color(0xFFE55B6E);
    final offColor = onDarkBg ? Colors.white.withValues(alpha: 0.35) : const Color(0xFFBDBDBD);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 1.5),
          Icon(
            Icons.favorite_rounded,
            size: size,
            color: i < lit ? litColor : offColor,
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _friendsSub?.cancel();
    _afkCheckTimer?.cancel();
    _tickTimer?.cancel();
    _coopBannerTimer?.cancel();
    if (_outgoingInviteId != null) {
      _socket?.sendDuelCancel(_outgoingInviteId!);
    }
    if (_activeLobby2v2 != null) {
      _socket?.sendLobby2v2Leave();
    }
    _activeDuelSession?.leave();
    ParkDuelBridge.clear();
    _socket?.dispose();
    _chatController.dispose();
    _chatFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isParkInteractive = _connState == ParkConnectionState.connected;
    final myPet = _pets[widget.pet.id];
    final walkingTogether = (myPet?.onlineOwners ?? 1) >= 2;
    final myBubbleColor = Color(
      resolveParkBubbleColor(
        savedColor: ref.watch(parkChatColorProvider),
        isUser1: _amUser1,
      ),
    );

    final sortedPets = _pets.values.toList()..sort((a, b) => a.y.compareTo(b.y));
    final s = ref.watch(appStringsProvider);
    final pendingFriendReqs =
        _friendships.where((f) => f.isIncomingFor(widget.pet.id)).length;

    return PopScope(
      canPop: _activeLobby2v2 == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _activeLobby2v2 != null) {
          _socket?.sendLobby2v2Leave();
          setState(() => _activeLobby2v2 = null);
        }
      },
      child: Scaffold(
      key: _scaffoldKey,
      backgroundColor: GarabuTheme.background,
      resizeToAvoidBottomInset: true,
      endDrawer: ParkFriendsDrawer(
        myPetId: widget.pet.id,
        currentRoomNumber: _roomNumber,
        friendships: _friendships,
        onlineMap: _friendsOnline,
        loading: _loadingFriends,
        onRefresh: _loadFriendsList,
        onJoinRoom: (roomNum) => _startParkConnection(preferredRoomNumber: roomNum),
        onAcceptRequest: (req) async {
          await ref.read(parkFriendsRepositoryProvider).acceptRequest(req.pairKey);
          await _loadFriendsList();
        },
        onRemoveFriendship: (req) async {
          await ref.read(parkFriendsRepositoryProvider).removeFriendship(req.pairKey);
          await _loadFriendsList();
        },
      ),
      body: SafeArea(
        child: Stack(
          children: [
            // Capturador dentro del viewport (opacity 0.005) para garantizar pintura 100% fiable en Flutter Web
            Positioned(
              left: 0,
              top: 0,
              child: IgnorePointer(
                child: Opacity(
                  opacity: 0.005,
                  child: RepaintBoundary(
                    key: _spriteCaptureKey,
                    child: SizedBox(
                      width: 112,
                      height: 112,
                      child: GarabuPetAvatar(
                        pet: widget.pet,
                        size: 112,
                        emotion: PetEmotion.neutral,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            Column(
              children: [
                // 1. Barra superior ultra minimalista (sin "Parquecito #1" ni subtítulo)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: s.back,
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            size: 19, color: GarabuTheme.deepEspresso),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: GarabuTheme.warmSand),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      if (walkingTogether) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEBEE),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFEF9A9A)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.favorite_rounded,
                                  size: 11, color: Color(0xFFE55B6E)),
                              const SizedBox(width: 1.5),
                              const Icon(Icons.favorite_rounded,
                                  size: 11, color: Color(0xFFE55B6E)),
                              const SizedBox(width: 4),
                              Text(
                                s.together,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFC62828),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Spacer(),
                      // Botón Concurso de moda justo a la par de la cantidad de jugadores
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          ref.read(audioServiceProvider).playTap();
                          if (_capturedSpriteBase64.isEmpty) {
                            _capturedSpriteBase64 = await _captureOwnPetSprite();
                          }
                          if (!context.mounted) return;
                          BeautyContestSheet.show(
                            context: context,
                            pet: widget.pet,
                            ownersLabel: _ownersLabel(),
                            voterUid: _myUserId,
                            capturedSpriteBase64: _capturedSpriteBase64,
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFFFB74D),
                              width: 1.3,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: Color(0xFFE65100),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                s.fashionContest,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: GarabuTheme.deepEspresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _connState == ParkConnectionState.connected
                              ? const Color(0xFFE8F5E9)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _connState == ParkConnectionState.connected
                                ? const Color(0xFF66BB6A)
                                : GarabuTheme.warmSand,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _connState == ParkConnectionState.connected
                                    ? const Color(0xFF2E7D32)
                                    : const Color(0xFFFFA000),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_pets.length}/$_maxPlayers',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: GarabuTheme.deepEspresso,
                              ),
                            ),
                            if (_connState == ParkConnectionState.connected && _parkPingMs != null) ...[
                              const SizedBox(width: 6),
                              Text(
                                '${_parkPingMs}ms',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: P2PPingBadge.colorForPing(
                                    _parkPingMs,
                                    connected: true,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Ícono temático lateral derecho de Amigos
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          IconButton(
                            tooltip: s.friends,
                            icon: const Icon(Icons.people_alt_rounded,
                                size: 20, color: GarabuTheme.primaryBrown),
                            style: IconButton.styleFrom(
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: GarabuTheme.warmSand),
                            ),
                            onPressed: () {
                              ref.read(audioServiceProvider).playTap();
                              _loadFriendsList();
                              _scaffoldKey.currentState?.openEndDrawer();
                            },
                          ),
                          if (pendingFriendReqs > 0)
                            Positioned(
                              right: 2,
                              top: 2,
                              child: Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE53935),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.4),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 4),
                      // Botón de Ajustes directo en el Parquecito
                      IconButton(
                        tooltip: s.settings,
                        icon: const Icon(Icons.settings_rounded,
                            size: 20, color: GarabuTheme.primaryBrown),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: GarabuTheme.warmSand),
                        ),
                        onPressed: () {
                          ref.read(audioServiceProvider).playTap();
                          SettingsBottomSheet.show(
                            context: context,
                            couple: widget.couple,
                            pet: widget.pet,
                          );
                        },
                      ),
                    ],
                  ),
                ),

                // 2. Área del Parquecito Cenital (o pantalla amigable de despertar)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
                        ),
                        child: Stack(
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final mapSize = Size(constraints.maxWidth, constraints.maxHeight);
                                return GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTapUp: isParkInteractive
                                      ? (d) => _onTapPark(d.localPosition, mapSize)
                                      : null,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned.fill(
                                        child: CustomPaint(
                                          painter: _DoodleParkMapPainter(
                                            clock: _parkClock,
                                            ripples: _ripples,
                                          ),
                                        ),
                                      ),
                                      if (isParkInteractive)
                                        for (final p in sortedPets)
                                          _buildParkPetWidget(p, mapSize),
                                    ],
                                  ),
                                );
                              },
                            ),

                            // Aviso sutil cuando tu pareja se une al paseo compartido
                            if (_coopBannerText != null && isParkInteractive)
                              Positioned(
                                top: 10,
                                left: 16,
                                right: 16,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(alpha: 0.94),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: const Color(0xFFEF9A9A), width: 1.4),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.08),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(Icons.favorite_rounded, size: 13, color: Color(0xFFE55B6E)),
                                        const SizedBox(width: 6),
                                        Text(
                                          _coopBannerText!,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: GarabuTheme.deepEspresso,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                            // Pill superior cuando estás esperando que acepten tu reto
                            if (_outgoingInviteId != null && isParkInteractive)
                              Positioned(
                                top: _coopBannerText != null ? 48 : 10,
                                left: 14,
                                right: 14,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF3E0),
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: const Color(0xFFD84315),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.10),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _CrossedSwordsIcon(
                                          size: 16,
                                          color: const Color(0xFFD84315),
                                          clashPhase: sin(_parkClock * 7.5),
                                        ),
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: Text(
                                            s.tr(
                                              'Retando a ${_outgoingTargetName ?? "Vecino"} · ${p2pGameDisplayTitle(_outgoingGameKey ?? "", isEn: false)}',
                                              'Challenging ${_outgoingTargetName ?? "Neighbor"} · ${p2pGameDisplayTitle(_outgoingGameKey ?? "", isEn: true)}',
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: GarabuTheme.deepEspresso,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        InkWell(
                                          borderRadius: BorderRadius.circular(12),
                                          onTap: () {
                                            final id = _outgoingInviteId;
                                            if (id != null) {
                                              _socket?.sendDuelCancel(id);
                                            }
                                            setState(() {
                                              _outgoingInviteId = null;
                                              _outgoingTargetPetId = null;
                                              _outgoingTargetName = null;
                                              _outgoingGameKey = null;
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: GarabuTheme.warmSand),
                                            ),
                                            child: Text(
                                              s.cancel,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFFD84315),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                            // Invitación entrante para completar una Sala 2 vs 2 en el parquecito
                            if (_incomingLobbyInvites.isNotEmpty &&
                                _activeLobby2v2 == null &&
                                isParkInteractive)
                              Positioned(
                                top: (_coopBannerText != null ? 48 : 10) +
                                    (_outgoingInviteId != null ? 44 : 0),
                                left: 12,
                                right: 12,
                                child: Builder(
                                  builder: (_) {
                                    final inv = _incomingLobbyInvites.values.first;
                                    return Container(
                                      padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFFF8E1),
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: const Color(0xFFE65100),
                                          width: 1.7,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.14),
                                            blurRadius: 10,
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        children: [
                                          GameCustomIcon(gameId: inv.gameKey, size: 34),
                                          const SizedBox(width: 9),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '${inv.fromName} · ${p2pGameDisplayTitle(inv.gameKey, isEn: s.isEn)}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w900,
                                                    color: GarabuTheme.deepEspresso,
                                                  ),
                                                ),
                                                Text(
                                                  s.tr(
                                                    'Te invita a completar el Equipo ${inv.team}',
                                                    'Invites you to join Team ${inv.team}',
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: GarabuTheme.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          IconButton(
                                            visualDensity: VisualDensity.compact,
                                            icon: const Icon(Icons.close_rounded,
                                                size: 19, color: GarabuTheme.textSecondary),
                                            onPressed: () {
                                              ref.read(audioServiceProvider).playTap();
                                              setState(() =>
                                                  _incomingLobbyInvites.remove(inv.inviteId));
                                              _socket?.sendLobby2v2Respond(
                                                lobbyId: inv.lobbyId,
                                                inviteId: inv.inviteId,
                                                accept: false,
                                              );
                                            },
                                          ),
                                          ElevatedButton(
                                            onPressed: () {
                                              ref.read(audioServiceProvider).playTap();
                                              setState(() =>
                                                  _incomingLobbyInvites.remove(inv.inviteId));
                                              _socket?.sendLobby2v2Respond(
                                                lobbyId: inv.lobbyId,
                                                inviteId: inv.inviteId,
                                                accept: true,
                                              );
                                            },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: const Color(0xFF2E7D32),
                                              foregroundColor: Colors.white,
                                              elevation: 0,
                                              padding: const EdgeInsets.symmetric(
                                                  horizontal: 10, vertical: 6),
                                              minimumSize: const Size(0, 32),
                                              shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(11)),
                                            ),
                                            child: Text(
                                              s.joinParkRoom,
                                              style: const TextStyle(
                                                  fontSize: 11.5, fontWeight: FontWeight.bold),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),

                            if (!isParkInteractive) _buildWakeupOrOfflineOverlay(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // 3. Barra de chat inferior estilo Club Penguin (con borde indicador de tu color)
                if (isParkInteractive) _buildClubPenguinChatBar(myBubbleColor),
              ],
            ),

            // Overlay de Sala Previa 2 vs 2 (4 jugadores reales sin bots)
            if (_activeLobby2v2 != null)
              Park2v2LobbyOverlay(
                lobby: _activeLobby2v2!,
                roomPets: _pets.values.toList(),
                onInviteNeighbor: (slotIndex, neighbor) {
                  final lob = _activeLobby2v2;
                  if (lob == null) return;
                  _socket?.sendLobby2v2Invite(
                    lobbyId: lob.lobbyId,
                    targetPetId: neighbor.id,
                    slotIndex: slotIndex,
                  );
                },
                onCancelSlotInvite: (inviteId) {
                  final lob = _activeLobby2v2;
                  if (lob == null) return;
                  _socket?.sendLobby2v2CancelInvite(
                    lobbyId: lob.lobbyId,
                    inviteId: inviteId,
                  );
                },
                onStartMatch: () {
                  final lob = _activeLobby2v2;
                  if (lob == null || !lob.canStart) return;
                  ref.read(audioServiceProvider).playTap();
                  _socket?.sendLobby2v2Start(lob.lobbyId);
                },
                onLeaveLobby: () {
                  ref.read(audioServiceProvider).playTap();
                  _socket?.sendLobby2v2Leave();
                  setState(() => _activeLobby2v2 = null);
                },
              ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildParkPetWidget(ParkPet pet, Size mapSize) {
    final petSize = (min(mapSize.width, mapSize.height) * 0.19).clamp(56.0, 78.0);
    final cx = pet.x * mapSize.width;
    final cy = pet.y * mapSize.height;
    final idleBob = pet.isMoving ? 0.0 : sin(_parkClock * 2.8 + pet.id.hashCode) * 1.6;

    final bubbleMaxWidth = min(176.0, mapSize.width * 0.48);
    final bubbleLeft = (cx - bubbleMaxWidth / 2).clamp(8.0, mapSize.width - bubbleMaxWidth - 8.0);
    final bubbleBorderColor = pet.chatBubbleColor != null
        ? Color(pet.chatBubbleColor!)
        : (pet.isMe ? GarabuTheme.primaryBrown : const Color(0xFF5D4037));
    final incomingInvite = _incomingInvites[pet.id];
    final challengeWidth = min(168.0, mapSize.width * 0.46);
    final challengeLeft =
        (cx - challengeWidth / 2).clamp(6.0, mapSize.width - challengeWidth - 6.0);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Aviso animado "Te está retando" con dos espaditas chocando arriba del retador
        if (incomingInvite != null)
          Positioned(
            left: challengeLeft,
            top: max(6.0, cy - petSize * 0.85 - 54.0 + pet.hopOffsetY),
            width: challengeWidth,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _showIncomingDuelDialog(pet, incomingInvite),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFD84315),
                        width: 1.9,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD84315).withValues(alpha: 0.24),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _CrossedSwordsIcon(
                              size: 16,
                              color: const Color(0xFFD84315),
                              clashPhase: sin(_parkClock * 8.0),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                ref.watch(appStringsProvider).challengingYou,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFFBF360C),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          p2pGameDisplayTitle(incomingInvite.gameKey, isEn: ref.watch(appStringsProvider).isEn),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: GarabuTheme.deepEspresso,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const CustomPaint(
                    size: Size(12, 6),
                    painter: _SpeechPointerPainter(
                      borderColor: Color(0xFFD84315),
                      fillColor: Color(0xFFFFF3E0),
                    ),
                  ),
                ],
              ),
            ),
          )
        // Hasta 2 globos de chat apilados (1 por cada miembro de la pareja con su propio color)
        else if (pet.chatBubbles.isNotEmpty && !_blockedPetIds.contains(pet.id))
          Positioned(
            left: bubbleLeft,
            top: max(
              4.0,
              cy -
                  petSize * 0.85 -
                  (pet.chatBubbles.length > 1 ? 88.0 : 48.0) +
                  pet.hopOffsetY,
            ),
            width: bubbleMaxWidth,
            child: IgnorePointer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < pet.chatBubbles.length; i++) ...[
                    if (i > 0) const SizedBox(height: 4),
                    Builder(
                      builder: (_) {
                        final bubble = pet.chatBubbles[i];
                        final bColor = bubble.bubbleColor != null
                            ? Color(bubble.bubbleColor!)
                            : bubbleBorderColor;
                        final isBottomBubble = i == pet.chatBubbles.length - 1;
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.96),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: bColor,
                                  width: 1.9,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: bColor.withValues(alpha: 0.16),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                bubble.text,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: GarabuTheme.deepEspresso,
                                  height: 1.2,
                                ),
                              ),
                            ),
                            if (isBottomBubble)
                              CustomPaint(
                                size: const Size(12, 6),
                                painter: _SpeechPointerPainter(
                                  borderColor: bColor,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          )
        // Etiqueta flotante "Jugando" con espaditas animadas arriba de la mascota en duelo
        else if (pet.inGame)
          Positioned(
            left: challengeLeft,
            top: max(6.0, cy - petSize * 0.85 - 30.0 + pet.hopOffsetY),
            width: challengeWidth,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3E0).withValues(alpha: 0.96),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFD84315),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFD84315).withValues(alpha: 0.2),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CrossedSwordsIcon(
                        size: 13,
                        color: const Color(0xFFD84315),
                        clashPhase: sin(_parkClock * 8.5),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        ref.read(appStringsProvider).tr('Jugando', 'Playing'),
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFBF360C),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

        // Sombra en el pasto + Mascota saltarina + Etiqueta de nombre con corazoncitos minimalistas
        Positioned(
          left: cx - petSize * 0.75,
          top: cy - petSize * 0.72,
          width: petSize * 1.5,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _showPetInspectDialog(pet),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: petSize,
                  height: petSize,
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        bottom: 2,
                        child: Transform.scale(
                          scale: pet.shadowScale,
                          child: Container(
                            width: petSize * 0.62,
                            height: petSize * 0.18,
                            decoration: BoxDecoration(
                              color: const Color(0xFF3E2F26).withValues(alpha: 0.20),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: Offset(0, pet.hopOffsetY + idleBob),
                        child: Transform.rotate(
                          angle: pet.hopTiltRad,
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.diagonal3Values(
                              pet.facingLeft ? -1.0 : 1.0,
                              1.0,
                              1.0,
                            ),
                            child: pet.isMe
                                ? GarabuPetAvatar(
                                    pet: widget.pet,
                                    size: petSize * 0.94,
                                    emotion: pet.isMoving ? PetEmotion.happy : PetEmotion.neutral,
                                  )
                                : (pet.spriteBytes != null
                                    ? Image.memory(
                                        pet.spriteBytes!,
                                        width: petSize * 0.94,
                                        height: petSize * 0.94,
                                        fit: BoxFit.contain,
                                        gaplessPlayback: true,
                                      )
                                    : Container(
                                        width: petSize * 0.78,
                                        height: petSize * 0.78,
                                        decoration: BoxDecoration(
                                          color: GarabuTheme.paperWhite,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: GarabuTheme.primaryBrown,
                                            width: 2,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.pets_rounded,
                                          color: GarabuTheme.primaryBrown,
                                        ),
                                      )),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 1),
                // Dos espaditas animadas arriba del nombre cuando la mascota está jugando un duelo
                if (pet.inGame)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3E0).withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: const Color(0xFFD84315),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFD84315).withValues(alpha: 0.22),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: _CrossedSwordsIcon(
                        size: 13,
                        color: const Color(0xFFD84315),
                        clashPhase: sin(_parkClock * 8.5),
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: pet.isMe
                        ? GarabuTheme.primaryBrown.withValues(alpha: 0.92)
                        : Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: pet.isMe ? GarabuTheme.primaryBrown : GarabuTheme.warmSand,
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          pet.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: pet.isMe ? Colors.white : GarabuTheme.deepEspresso,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _buildPresenceHearts(pet, size: 9.5, onDarkBg: pet.isMe),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWakeupOrOfflineOverlay() {
    final s = ref.watch(appStringsProvider);
    final isWaking = _connState == ParkConnectionState.wakingServer;
    final isAfk = _connState == ParkConnectionState.afkDisconnected;
    final isOffline = _connState == ParkConnectionState.offline;
    final bounceY = -sin(_parkClock * 6.5).abs() * 10.0;
    final progress = isWaking ? (1.0 - (_wakeupSecondsLeft / 45.0)).clamp(0.05, 0.96) : null;

    return Positioned.fill(
      child: Container(
        color: const Color(0xE8F8F4EC),
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 330),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: GarabuTheme.warmSand, width: 1.8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.07),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: Offset(0, (isOffline || isAfk) ? 0 : bounceY),
                  child: GarabuPetAvatar(
                    pet: widget.pet,
                    size: 92,
                    emotion: (isOffline || isAfk) ? PetEmotion.sad : PetEmotion.happy,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isAfk
                      ? s.tr(
                          'Se te ha desconectado por inactividad',
                          'You were disconnected due to inactivity',
                        )
                      : (isOffline
                          ? s.tr('El parquecito está descansando', 'The park is resting')
                          : (isWaking
                              ? (s.isEn
                                  ? 'Waking up the communal park...'
                                  : buildParkWakeupMessage(_wakeupSecondsLeft))
                              : s.tr('Entrando al parquecito...', 'Entering the park...'))),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: GarabuTheme.deepEspresso,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),
                if (isWaking) ...[
                  Text(
                    _wakeupSecondsLeft > 0
                        ? s.tr(
                            'Tiempo aproximado: ${_wakeupSecondsLeft}s',
                            'Estimated time: ${_wakeupSecondsLeft}s',
                          )
                        : s.tr('Casi listo...', 'Almost ready...'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: GarabuTheme.warmSand.withValues(alpha: 0.4),
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF43A047)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.tr(
                      'Eres la primera mascota en llegar hoy, estamos abriendo el parque para todos.',
                      "You're the first pet to arrive today, opening the park for everyone.",
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: GarabuTheme.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ] else if (!isOffline && !isAfk) ...[
                  const SizedBox(height: 8),
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Color(0xFF43A047),
                    ),
                  ),
                ] else ...[
                  if (isOffline)
                    Text(
                      _offlineHint ??
                          s.tr(
                            'Revisa tu conexión e inténtalo de nuevo.',
                            'Check your connection and try again.',
                          ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: GarabuTheme.textSecondary,
                        height: 1.35,
                      ),
                    )
                  else
                    Text(
                      s.tr(
                        'Pasaron 30 minutos sin actividad en el parquecito.',
                        '30 minutes passed with no activity in the park.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: GarabuTheme.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: GarabuTheme.deepEspresso,
                            side: const BorderSide(color: GarabuTheme.warmSand, width: 1.4),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          child: Text(
                            s.tr('Volver a casa', 'Back home'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _startParkConnection,
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: Text(
                            s.tr('Reconectar', 'Reconnect'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: GarabuTheme.primaryBrown,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEditQuickPhrasesDialog() {
    final s = ref.read(appStringsProvider);
    final current = ref.read(localizedParkQuickPhrasesProvider);
    final controllers = List.generate(
      5,
      (i) => TextEditingController(text: i < current.length ? current[i] : ''),
    );

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8EE),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: GarabuTheme.primaryBrown, width: 1.8),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.edit_rounded, size: 19, color: GarabuTheme.primaryBrown),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.editQuickPhrases,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: GarabuTheme.deepEspresso,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (int i = 0; i < controllers.length; i++) ...[
                  TextField(
                    controller: controllers[i],
                    maxLength: 40,
                    style: const TextStyle(fontSize: 13.5, color: GarabuTheme.deepEspresso),
                    decoration: InputDecoration(
                      counterText: '',
                      isDense: true,
                      hintText: '${s.tr("Mensaje", "Message")} ${i + 1}',
                      filled: true,
                      fillColor: Colors.white,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: GarabuTheme.warmSand),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final edited = controllers.map((c) => c.text.trim()).toList();
                      ref.read(parkQuickPhrasesProvider.notifier).savePhrases(edited);
                      ref.read(audioServiceProvider).playTap();
                      Navigator.of(ctx).pop();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GarabuTheme.primaryBrown,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      s.save,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).then((_) {
      for (final c in controllers) {
        c.dispose();
      }
    });
  }

  Widget _buildClubPenguinChatBar(Color myBubbleColor) {
    final s = ref.watch(appStringsProvider);
    final quickPhrases = ref.watch(localizedParkQuickPhrasesProvider);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      decoration: BoxDecoration(
        color: GarabuTheme.background,
        border: Border(top: BorderSide(color: GarabuTheme.warmSand.withValues(alpha: 0.7))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 32,
            child: Row(
              children: [
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: quickPhrases.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 6),
                    itemBuilder: (_, i) {
                      final phrase = quickPhrases[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _sendChatMessage(phrase),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: GarabuTheme.warmSand),
                          ),
                          child: Text(
                            phrase,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 6),
                // Lapicito a la derecha para editar los mensajes predeterminados
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    ref.read(audioServiceProvider).playTap();
                    _showEditQuickPhrasesDialog();
                  },
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: GarabuTheme.primaryBrown.withValues(alpha: 0.55)),
                    ),
                    child: const Icon(
                      Icons.edit_rounded,
                      size: 16,
                      color: GarabuTheme.primaryBrown,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _chatController,
                  focusNode: _chatFocusNode,
                  maxLength: 65,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendChatMessage(),
                  style: const TextStyle(fontSize: 13.5, color: GarabuTheme.deepEspresso),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: s.saySomethingPark,
                    hintStyle: const TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(color: myBubbleColor.withValues(alpha: 0.65), width: 1.4),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(color: myBubbleColor.withValues(alpha: 0.65), width: 1.4),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide(color: myBubbleColor, width: 1.9),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: myBubbleColor,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _sendChatMessage(),
                  child: const SizedBox(
                    width: 40,
                    height: 40,
                    child: Icon(Icons.send_rounded, color: Colors.white, size: 19),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IncomingParkInvite {
  final String inviteId;
  final String fromPetId;
  final String fromName;
  final String gameKey;

  const _IncomingParkInvite({
    required this.inviteId,
    required this.fromPetId,
    required this.fromName,
    required this.gameKey,
  });
}

class _CrossedSwordsIcon extends StatelessWidget {
  final double size;
  final Color color;
  final double clashPhase;

  const _CrossedSwordsIcon({
    this.size = 18,
    this.color = GarabuTheme.deepEspresso,
    this.clashPhase = 0.0,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CrossedSwordsPainter(color: color, clashPhase: clashPhase),
      ),
    );
  }
}

class _CrossedSwordsPainter extends CustomPainter {
  final Color color;
  final double clashPhase;

  const _CrossedSwordsPainter({
    required this.color,
    this.clashPhase = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final swing = clashPhase * 0.16;

    void drawSword(double angle) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);

      final len = size.height * 0.44;
      final bladePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = (size.width * 0.11).clamp(1.6, 2.8)
        ..strokeCap = StrokeCap.round;

      final guardPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = (size.width * 0.12).clamp(1.8, 3.0)
        ..strokeCap = StrokeCap.round;

      // Hoja y empuñadura
      canvas.drawLine(Offset(0, -len), Offset(0, len * 0.92), bladePaint);
      // Guarda cruzada cerca de la empuñadura
      final guardY = len * 0.36;
      canvas.drawLine(
        Offset(-len * 0.42, guardY),
        Offset(len * 0.42, guardY),
        guardPaint,
      );
      canvas.restore();
    }

    drawSword(pi / 4 + swing);
    drawSword(-pi / 4 - swing);
  }

  @override
  bool shouldRepaint(covariant _CrossedSwordsPainter oldDelegate) =>
      oldDelegate.color != color || (oldDelegate.clashPhase - clashPhase).abs() > 0.01;
}

class _TapDestinationRipple {
  final double x;
  final double y;
  double progress = 0.0;

  _TapDestinationRipple({required this.x, required this.y});
}

class _SpeechPointerPainter extends CustomPainter {
  final Color borderColor;
  final Color fillColor;
  const _SpeechPointerPainter({
    required this.borderColor,
    this.fillColor = Colors.white,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = fillColor;
    final stroke = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0);
    canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);
  }

  @override
  bool shouldRepaint(covariant _SpeechPointerPainter oldDelegate) =>
      oldDelegate.borderColor != borderColor || oldDelegate.fillColor != fillColor;
}

/// Painter artesanal del Parquecito Comunal con vista cenital estilo cuaderno de garabatos.
class _DoodleParkMapPainter extends CustomPainter {
  final double clock;
  final List<_TapDestinationRipple> ripples;

  const _DoodleParkMapPainter({
    required this.clock,
    required this.ripples,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w * 0.5, h * 0.46);

    final ink = Paint()
      ..color = const Color(0xFF4A3B31)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFE3EFD3),
    );

    final gridPaint = Paint()
      ..color = const Color(0xFF8CA67B).withValues(alpha: 0.14)
      ..strokeWidth = 1.0;
    const step = 28.0;
    for (double x = 0; x < w; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), gridPaint);
    }
    for (double y = 0; y < h; y += step) {
      canvas.drawLine(Offset(0, y), Offset(w, y), gridPaint);
    }

    final pathFill = Paint()
      ..color = const Color(0xFFF3E6D0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = min(w, h) * 0.14
      ..strokeCap = StrokeCap.round;

    final pathBorder = Paint()
      ..color = const Color(0xFF8D7257).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = min(w, h) * 0.14 + 3.2
      ..strokeCap = StrokeCap.round;

    final verticalWalk = Path()
      ..moveTo(w * 0.50, -10)
      ..quadraticBezierTo(w * 0.46, h * 0.25, center.dx, center.dy)
      ..quadraticBezierTo(w * 0.54, h * 0.72, w * 0.50, h + 10);

    final horizontalWalk = Path()
      ..moveTo(-10, h * 0.48)
      ..quadraticBezierTo(w * 0.25, h * 0.43, center.dx, center.dy)
      ..quadraticBezierTo(w * 0.76, h * 0.50, w + 10, h * 0.45);

    canvas.drawPath(verticalWalk, pathBorder);
    canvas.drawPath(horizontalWalk, pathBorder);
    canvas.drawPath(verticalWalk, pathFill);
    canvas.drawPath(horizontalWalk, pathFill);

    final plazaR = min(w, h) * 0.17;
    canvas.drawCircle(center, plazaR + 1.5, Paint()..color = const Color(0xFF8D7257).withValues(alpha: 0.45));
    canvas.drawCircle(center, plazaR, Paint()..color = const Color(0xFFF5E9D6));

    _drawPicnicBlanket(canvas, Offset(w * 0.20, h * 0.76), min(w, h) * 0.16, ink);
    _drawWoodenBench(canvas, Offset(w * 0.79, h * 0.24), min(w, h) * 0.13, ink);
    _drawWoodenBench(canvas, Offset(w * 0.79, h * 0.77), min(w, h) * 0.13, ink);
    _drawAnimatedFountain(canvas, center, min(w, h) * 0.088, ink);

    final treeR = min(w, h) * 0.085;
    _drawDoodleTree(canvas, Offset(w * 0.11, h * 0.13), treeR * 1.15, const Color(0xFFA9D18E), ink);
    _drawDoodleTree(canvas, Offset(w * 0.22, h * 0.08), treeR * 0.85, const Color(0xFF93C47D), ink);
    _drawDoodleTree(canvas, Offset(w * 0.89, h * 0.10), treeR * 1.10, const Color(0xFFA9D18E), ink);
    _drawDoodleTree(canvas, Offset(w * 0.09, h * 0.56), treeR * 0.85, const Color(0xFFB6D7A8), ink);
    _drawDoodleTree(canvas, Offset(w * 0.91, h * 0.62), treeR * 0.92, const Color(0xFF93C47D), ink);
    _drawDoodleTree(canvas, Offset(w * 0.12, h * 0.92), treeR * 0.90, const Color(0xFFA9D18E), ink);
    _drawDoodleTree(canvas, Offset(w * 0.88, h * 0.92), treeR * 0.95, const Color(0xFFB6D7A8), ink);

    const flowerSpots = [
      (0.28, 0.28, Color(0xFFFFD54F)),
      (0.72, 0.34, Color(0xFFF48FB1)),
      (0.24, 0.60, Color(0xFFFFFFFF)),
      (0.68, 0.64, Color(0xFFFFD54F)),
      (0.36, 0.84, Color(0xFFF48FB1)),
      (0.65, 0.18, Color(0xFFFFFFFF)),
    ];
    for (final f in flowerSpots) {
      _drawTinyFlower(canvas, Offset(w * f.$1, h * f.$2), f.$3, ink);
    }

    for (final r in ripples) {
      final alpha = (1.0 - r.progress).clamp(0.0, 1.0);
      final radius = 8.0 + r.progress * 26.0;
      canvas.drawCircle(
        Offset(r.x * w, r.y * h),
        radius,
        Paint()
          ..color = GarabuTheme.primaryBrown.withValues(alpha: alpha * 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }
  }

  void _drawAnimatedFountain(Canvas canvas, Offset c, double r, Paint ink) {
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFE6DDD0));
    canvas.drawCircle(c, r, ink);
    canvas.drawCircle(c, r * 0.78, Paint()..color = const Color(0xFF9AD9F5));
    canvas.drawCircle(c, r * 0.78, ink..strokeWidth = 1.3);

    final wave1 = ((clock * 0.75) % 1.0);
    final wave2 = ((clock * 0.75 + 0.5) % 1.0);
    for (final wp in [wave1, wave2]) {
      canvas.drawCircle(
        c,
        r * (0.22 + wp * 0.50),
        Paint()
          ..color = Colors.white.withValues(alpha: (1.0 - wp) * 0.75)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawCircle(c, r * 0.22, Paint()..color = const Color(0xFFD7CCC8));
    canvas.drawCircle(c, r * 0.22, ink..strokeWidth = 1.4);
  }

  void _drawWoodenBench(Canvas canvas, Offset c, double width, Paint ink) {
    final rect = Rect.fromCenter(center: c, width: width, height: width * 0.42);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
    canvas.drawRRect(rrect.shift(const Offset(2, 3)), Paint()..color = Colors.black.withValues(alpha: 0.1));
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFD2A679));
    canvas.drawRRect(rrect, ink..strokeWidth = 1.5);
    canvas.drawLine(
      Offset(rect.left + 4, c.dy),
      Offset(rect.right - 4, c.dy),
      ink..strokeWidth = 1.1,
    );
  }

  void _drawPicnicBlanket(Canvas canvas, Offset c, double s, Paint ink) {
    final rect = Rect.fromCenter(center: c, width: s, height: s * 0.82);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      Paint()..color = const Color(0xFFFFF8E1),
    );
    final stripePaint = Paint()..color = const Color(0xFFEF9A9A).withValues(alpha: 0.55);
    for (int i = 0; i < 3; i++) {
      final rx = rect.left + (rect.width / 3) * i;
      canvas.drawRect(Rect.fromLTWH(rx, rect.top, rect.width / 6, rect.height), stripePaint);
    }
    for (int j = 0; j < 2; j++) {
      final ry = rect.top + (rect.height / 2) * j;
      canvas.drawRect(Rect.fromLTWH(rect.left, ry, rect.width, rect.height / 4), stripePaint);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      ink..strokeWidth = 1.5,
    );
  }

  void _drawDoodleTree(Canvas canvas, Offset c, double r, Color leafColor, Paint ink) {
    canvas.drawCircle(
      c + Offset(r * 0.15, r * 0.18),
      r * 0.95,
      Paint()..color = const Color(0xFF3E2F26).withValues(alpha: 0.11),
    );
    final puffs = [
      c + Offset(-r * 0.38, -r * 0.12),
      c + Offset(r * 0.36, -r * 0.16),
      c + Offset(-r * 0.22, r * 0.32),
      c + Offset(r * 0.28, r * 0.28),
      c,
    ];
    final fill = Paint()..color = leafColor;
    for (final p in puffs) {
      canvas.drawCircle(p, r * 0.58, fill);
    }
    canvas.drawCircle(c, r * 0.92, ink..strokeWidth = 1.6);
    final swirl = Path()
      ..moveTo(c.dx - r * 0.25, c.dy)
      ..quadraticBezierTo(c.dx, c.dy - r * 0.28, c.dx + r * 0.25, c.dy + r * 0.05);
    canvas.drawPath(swirl, ink..strokeWidth = 1.2);
  }

  void _drawTinyFlower(Canvas canvas, Offset c, Color petalColor, Paint ink) {
    final petal = Paint()..color = petalColor;
    for (int i = 0; i < 4; i++) {
      final angle = i * (pi / 2);
      canvas.drawCircle(c + Offset(cos(angle) * 3.8, sin(angle) * 3.8), 3.0, petal);
    }
    canvas.drawCircle(c, 2.2, Paint()..color = const Color(0xFFFFA000));
  }

  @override
  bool shouldRepaint(covariant _DoodleParkMapPainter oldDelegate) => true;
}
