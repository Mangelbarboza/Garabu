class CoupleModel {
  final String id;
  final String user1Id;
  final String user1Name;
  final String? user2Id;
  final String? user2Name;
  final String inviteCode;
  final int streak;
  final String? lastStreakDate;
  final bool isStreakFrozen;
  final DateTime lastInteraction;
  final String? petId;
  final String? user1PetId;
  final String? user2PetId;
  final String? activePetId;
  final String status; // 'waiting_partner' | 'drawing_body' | 'drawing_clothes' | 'ready'
  final String originMode; // 'couple' | 'solo'
  final String? creatorUserId;
  final int user1CareScore;
  final int user2CareScore;
  final Map<String, dynamic>? activeCustodyRequest;
  final String? guestVisitCode;
  final String? guestVisitUserId;
  final String? guestVisitUserName;
  final DateTime? guestVisitExpiresAt;
  final Map<String, int> gameRecords;
  final Map<String, dynamic>? activeTrivia;
  final Map<String, dynamic>? activePinturillo;
  final Map<String, dynamic>? activeTicTacToe;
  final Map<String, dynamic>? activeP2PGame;
  final Map<String, dynamic>? widgetNote;
  final Map<String, dynamic>? dailyQuestion;
  final List<Map<String, dynamic>> dailyQuestionHistory;
  final List<int> usedTriviaIds;
  final List<int> claimedStreakMilestones;
  final String? user1LastInteractionDate;
  final String? user2LastInteractionDate;
  final DateTime? user1LastSeen;
  final DateTime? user2LastSeen;
  final DateTime createdAt;

  const CoupleModel({
    required this.id,
    required this.user1Id,
    required this.user1Name,
    this.user2Id,
    this.user2Name,
    required this.inviteCode,
    this.streak = 1,
    this.lastStreakDate,
    this.isStreakFrozen = false,
    required this.lastInteraction,
    this.petId,
    this.user1PetId,
    this.user2PetId,
    this.activePetId,
    required this.status,
    this.originMode = 'couple',
    this.creatorUserId,
    this.user1CareScore = 0,
    this.user2CareScore = 0,
    this.activeCustodyRequest,
    this.guestVisitCode,
    this.guestVisitUserId,
    this.guestVisitUserName,
    this.guestVisitExpiresAt,
    this.gameRecords = const {},
    this.activeTrivia,
    this.activePinturillo,
    this.activeTicTacToe,
    this.activeP2PGame,
    this.widgetNote,
    this.dailyQuestion,
    this.dailyQuestionHistory = const [],
    this.usedTriviaIds = const [],
    this.claimedStreakMilestones = const [],
    this.user1LastInteractionDate,
    this.user2LastInteractionDate,
    this.user1LastSeen,
    this.user2LastSeen,
    required this.createdAt,
  });

  String? get resolvedUser1PetId => user1PetId ?? petId;
  String? get resolvedActivePetId => activePetId ?? resolvedUser1PetId;
  String get resolvedCreatorUserId =>
      (creatorUserId != null && creatorUserId!.isNotEmpty) ? creatorUserId! : user1Id;

  bool get isSoloMode => user2Id == null || user2Id!.isEmpty;
  bool get isSoloOrigin => originMode == 'solo';
  bool get isCoupleOrigin => !isSoloOrigin;

  bool hasActiveGuestVisit([DateTime? now]) {
    if (guestVisitUserId == null || guestVisitUserId!.isEmpty) return false;
    if (guestVisitExpiresAt == null) return false;
    return guestVisitExpiresAt!.isAfter(now ?? DateTime.now());
  }

  bool hasValidGuestPassCode([DateTime? now]) {
    if (guestVisitCode == null || guestVisitCode!.isEmpty) return false;
    if (guestVisitExpiresAt == null) return false;
    return guestVisitExpiresAt!.isAfter(now ?? DateTime.now());
  }

  bool isGuestVisitor(String? uid, [DateTime? now]) {
    if (uid == null || uid.isEmpty) return false;
    return uid == guestVisitUserId && hasActiveGuestVisit(now);
  }

  bool isRealMember(String? uid) {
    if (uid == null || uid.isEmpty) return false;
    return uid == user1Id || uid == user2Id;
  }

  bool hasAccessForUser(String? uid, [DateTime? now]) {
    return isRealMember(uid) || isGuestVisitor(uid, now);
  }

  bool hasCoParentOrGuest([DateTime? now]) => !isSoloMode || hasActiveGuestVisit(now);

  Duration? guestVisitRemaining([DateTime? now]) {
    if (guestVisitExpiresAt == null) return null;
    final diff = guestVisitExpiresAt!.difference(now ?? DateTime.now());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Determina el ganador automático de una disputa de custodia según puntajes congelados de cuidado.
  static String resolveCustodyWinnerId(CoupleModel couple) {
    final req = couple.activeCustodyRequest;
    final s1 = (req?['frozenUser1Score'] as num?)?.toInt() ?? couple.user1CareScore;
    final s2 = (req?['frozenUser2Score'] as num?)?.toInt() ?? couple.user2CareScore;
    if (s1 > s2) return couple.user1Id;
    if (s2 > s1 && couple.user2Id != null && couple.user2Id!.isNotEmpty) {
      return couple.user2Id!;
    }

    // Desempate 1: suma de récords en minijuegos
    int g1 = 0;
    int g2 = 0;
    for (final entry in couple.gameRecords.entries) {
      if (entry.key.endsWith('_${couple.user1Id}')) g1 += entry.value;
      if (couple.user2Id != null && entry.key.endsWith('_${couple.user2Id}')) {
        g2 += entry.value;
      }
    }
    if (g1 > g2) return couple.user1Id;
    if (g2 > g1 && couple.user2Id != null && couple.user2Id!.isNotEmpty) {
      return couple.user2Id!;
    }

    // Desempate 2: creador original de la sala
    return couple.resolvedCreatorUserId;
  }

  /// True si existe una solicitud/disputa de custodia cuyo plazo automático ya venció.
  bool isCustodyDeadlineExpired([DateTime? now]) {
    final req = activeCustodyRequest;
    if (req == null) return false;
    final targetNow = now ?? DateTime.now();
    final reqStatus = req['status'] as String?;
    if (reqStatus == 'pending') {
      final rawAuto = req['autoApproveAt'] as String?;
      final autoAt = rawAuto != null ? DateTime.tryParse(rawAuto) : null;
      return autoAt != null && !targetNow.isBefore(autoAt);
    }
    if (reqStatus == 'disputed') {
      final rawEnd = req['disputeEndsAt'] as String?;
      final endAt = rawEnd != null ? DateTime.tryParse(rawEnd) : null;
      return endAt != null && !targetNow.isBefore(endAt);
    }
    return false;
  }

  bool hasUser1InteractedToday([DateTime? now]) {
    final target = now ?? DateTime.now();
    final todayStr = '${target.year}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';
    return user1LastInteractionDate == todayStr;
  }

  bool hasUser2InteractedToday([DateTime? now]) {
    final target = now ?? DateTime.now();
    final todayStr = '${target.year}-${target.month.toString().padLeft(2, '0')}-${target.day.toString().padLeft(2, '0')}';
    return user2LastInteractionDate == todayStr;
  }

  bool hasBothInteractedToday([DateTime? now]) {
    if (isSoloMode) return hasUser1InteractedToday(now);
    return hasUser1InteractedToday(now) && hasUser2InteractedToday(now);
  }

  bool isUser1Online([DateTime? now]) {
    if (user1LastSeen == null) return false;
    final target = now ?? DateTime.now();
    return target.difference(user1LastSeen!).inSeconds < 120;
  }

  bool isUser2Online([DateTime? now]) {
    if (user2LastSeen == null) return false;
    final target = now ?? DateTime.now();
    return target.difference(user2LastSeen!).inSeconds < 120;
  }

  bool hasUserInteractedToday(String userId, [DateTime? now]) {
    if (userId == user1Id) return hasUser1InteractedToday(now);
    if (userId == user2Id) return hasUser2InteractedToday(now);
    return false;
  }

  bool isUserOnline(String userId, [DateTime? now]) {
    if (userId == user1Id) return isUser1Online(now);
    if (userId == user2Id) return isUser2Online(now);
    return false;
  }

  /// Devuelve la notita dibujada RECIBIDA por `viewerUserId` si todavía no han pasado 24 horas.
  /// Quien envía una notita no la ve en su propio widget (salvo en modo solitario sin pareja).
  Map<String, dynamic>? receivedWidgetNoteFor(String? viewerUserId, [DateTime? now]) {
    final raw = widgetNote;
    if (raw == null || raw.isEmpty) return null;
    final refNow = now ?? DateTime.now();

    Map<String, dynamic>? candidate;
    if (viewerUserId != null && viewerUserId.isNotEmpty) {
      final slot = raw['for_$viewerUserId'];
      if (slot is Map) {
        candidate = Map<String, dynamic>.from(slot);
      }
    }

    // Compatibilidad con notas anteriores guardadas en la raíz
    if (candidate == null && raw['imageDataUrl'] is String) {
      final senderId = raw['senderId'] as String?;
      if (isSoloMode || viewerUserId == null || senderId != viewerUserId) {
        candidate = Map<String, dynamic>.from(raw);
      }
    }

    if (candidate == null) return null;
    final img = candidate['imageDataUrl'] as String?;
    if (img == null || img.isEmpty) return null;

    // Expiración estricta a las 24 horas
    final expRaw = candidate['expiresAt'] as String?;
    final updRaw = candidate['updatedAt'] as String?;
    DateTime? expiresAt = expRaw != null ? DateTime.tryParse(expRaw) : null;
    if (expiresAt == null && updRaw != null) {
      final upd = DateTime.tryParse(updRaw);
      if (upd != null) expiresAt = upd.add(const Duration(hours: 24));
    }
    if (expiresAt != null && !refNow.isBefore(expiresAt)) {
      return null;
    }
    return candidate;
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user1Id': user1Id,
      'user1Name': user1Name,
      'user2Id': user2Id,
      'user2Name': user2Name,
      'inviteCode': inviteCode,
      'streak': streak,
      'lastStreakDate': lastStreakDate,
      'isStreakFrozen': isStreakFrozen,
      'lastInteraction': lastInteraction.toIso8601String(),
      'petId': petId ?? user1PetId,
      'user1PetId': user1PetId ?? petId,
      'user2PetId': user2PetId,
      'activePetId': activePetId ?? petId ?? user1PetId,
      'status': status,
      'originMode': originMode,
      'creatorUserId': creatorUserId ?? user1Id,
      'user1CareScore': user1CareScore,
      'user2CareScore': user2CareScore,
      'activeCustodyRequest': activeCustodyRequest,
      'guestVisitCode': guestVisitCode,
      'guestVisitUserId': guestVisitUserId,
      'guestVisitUserName': guestVisitUserName,
      'guestVisitExpiresAt': guestVisitExpiresAt?.toIso8601String(),
      'gameRecords': gameRecords,
      'activeTrivia': activeTrivia,
      'activePinturillo': activePinturillo,
      'activeTicTacToe': activeTicTacToe,
      'activeP2PGame': activeP2PGame,
      'widgetNote': widgetNote,
      'dailyQuestion': dailyQuestion,
      'dailyQuestionHistory': dailyQuestionHistory,
      'usedTriviaIds': usedTriviaIds,
      'claimedStreakMilestones': claimedStreakMilestones,
      'user1LastInteractionDate': user1LastInteractionDate,
      'user2LastInteractionDate': user2LastInteractionDate,
      'user1LastSeen': user1LastSeen?.toIso8601String(),
      'user2LastSeen': user2LastSeen?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory CoupleModel.fromMap(Map<String, dynamic> map, String docId) {
    final rawPetId = map['petId'] as String?;
    final rawUser1PetId = map['user1PetId'] as String? ?? rawPetId;
    final rawUser2PetId = map['user2PetId'] as String?;
    final rawActivePetId = map['activePetId'] as String? ?? rawUser1PetId;
    final rawRecords = (map['gameRecords'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, (v as num).toInt()),
        ) ??
        const <String, int>{};

    return CoupleModel(
      id: docId,
      user1Id: map['user1Id'] ?? '',
      user1Name: map['user1Name'] ?? 'Pareja 1',
      user2Id: map['user2Id'] as String?,
      user2Name: map['user2Name'] as String?,
      inviteCode: map['inviteCode'] ?? '',
      streak: (map['streak'] as num?)?.toInt() ?? 1,
      lastStreakDate: map['lastStreakDate'] as String?,
      isStreakFrozen: map['isStreakFrozen'] as bool? ?? false,
      lastInteraction: map['lastInteraction'] != null
          ? DateTime.tryParse(map['lastInteraction']) ?? DateTime.now()
          : DateTime.now(),
      petId: rawPetId,
      user1PetId: rawUser1PetId,
      user2PetId: rawUser2PetId,
      activePetId: rawActivePetId,
      status: map['status'] ?? 'waiting_partner',
      originMode: (map['originMode'] as String?) ?? 'couple',
      creatorUserId: (map['creatorUserId'] as String?) ?? (map['user1Id'] as String?),
      user1CareScore: (map['user1CareScore'] as num?)?.toInt() ?? 0,
      user2CareScore: (map['user2CareScore'] as num?)?.toInt() ?? 0,
      activeCustodyRequest: map['activeCustodyRequest'] is Map<String, dynamic>
          ? Map<String, dynamic>.from(map['activeCustodyRequest'] as Map<String, dynamic>)
          : null,
      guestVisitCode: map['guestVisitCode'] as String?,
      guestVisitUserId: map['guestVisitUserId'] as String?,
      guestVisitUserName: map['guestVisitUserName'] as String?,
      guestVisitExpiresAt: map['guestVisitExpiresAt'] != null
          ? DateTime.tryParse(map['guestVisitExpiresAt'])
          : null,
      gameRecords: rawRecords,
      activeTrivia: map['activeTrivia'] is Map<String, dynamic>
          ? map['activeTrivia'] as Map<String, dynamic>
          : null,
      activePinturillo: map['activePinturillo'] is Map<String, dynamic>
          ? map['activePinturillo'] as Map<String, dynamic>
          : null,
      activeTicTacToe: map['activeTicTacToe'] is Map<String, dynamic>
          ? map['activeTicTacToe'] as Map<String, dynamic>
          : null,
      activeP2PGame: map['activeP2PGame'] is Map<String, dynamic>
          ? map['activeP2PGame'] as Map<String, dynamic>
          : null,
      widgetNote: map['widgetNote'] is Map
          ? Map<String, dynamic>.from(map['widgetNote'] as Map)
          : null,
      dailyQuestion: map['dailyQuestion'] is Map
          ? Map<String, dynamic>.from(map['dailyQuestion'] as Map)
          : null,
      dailyQuestionHistory: (map['dailyQuestionHistory'] as List?)
              ?.whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList() ??
          const [],
      usedTriviaIds: (map['usedTriviaIds'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      claimedStreakMilestones: (map['claimedStreakMilestones'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      user1LastInteractionDate: map['user1LastInteractionDate'] as String?,
      user2LastInteractionDate: map['user2LastInteractionDate'] as String?,
      user1LastSeen: map['user1LastSeen'] != null
          ? DateTime.tryParse(map['user1LastSeen'])
          : null,
      user2LastSeen: map['user2LastSeen'] != null
          ? DateTime.tryParse(map['user2LastSeen'])
          : null,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  CoupleModel copyWith({
    String? id,
    String? user1Id,
    String? user1Name,
    String? user2Id,
    String? user2Name,
    bool clearUser2 = false,
    String? inviteCode,
    int? streak,
    String? lastStreakDate,
    bool? isStreakFrozen,
    DateTime? lastInteraction,
    String? petId,
    String? user1PetId,
    String? user2PetId,
    String? activePetId,
    String? status,
    String? originMode,
    String? creatorUserId,
    int? user1CareScore,
    int? user2CareScore,
    Map<String, dynamic>? activeCustodyRequest,
    bool clearCustodyRequest = false,
    String? guestVisitCode,
    String? guestVisitUserId,
    String? guestVisitUserName,
    DateTime? guestVisitExpiresAt,
    bool clearGuestVisit = false,
    Map<String, int>? gameRecords,
    Map<String, dynamic>? activeTrivia,
    Map<String, dynamic>? activePinturillo,
    Map<String, dynamic>? activeTicTacToe,
    Map<String, dynamic>? activeP2PGame,
    Map<String, dynamic>? widgetNote,
    Map<String, dynamic>? dailyQuestion,
    List<Map<String, dynamic>>? dailyQuestionHistory,
    List<int>? usedTriviaIds,
    List<int>? claimedStreakMilestones,
    String? user1LastInteractionDate,
    String? user2LastInteractionDate,
    DateTime? user1LastSeen,
    DateTime? user2LastSeen,
    DateTime? createdAt,
  }) {
    return CoupleModel(
      id: id ?? this.id,
      user1Id: user1Id ?? this.user1Id,
      user1Name: user1Name ?? this.user1Name,
      user2Id: clearUser2 ? null : (user2Id ?? this.user2Id),
      user2Name: clearUser2 ? null : (user2Name ?? this.user2Name),
      inviteCode: inviteCode ?? this.inviteCode,
      streak: streak ?? this.streak,
      lastStreakDate: lastStreakDate ?? this.lastStreakDate,
      isStreakFrozen: isStreakFrozen ?? this.isStreakFrozen,
      lastInteraction: lastInteraction ?? this.lastInteraction,
      petId: petId ?? this.petId,
      user1PetId: user1PetId ?? this.user1PetId,
      user2PetId: user2PetId ?? this.user2PetId,
      activePetId: activePetId ?? this.activePetId,
      status: status ?? this.status,
      originMode: originMode ?? this.originMode,
      creatorUserId: creatorUserId ?? this.creatorUserId,
      user1CareScore: user1CareScore ?? this.user1CareScore,
      user2CareScore: user2CareScore ?? this.user2CareScore,
      activeCustodyRequest: clearCustodyRequest
          ? null
          : (activeCustodyRequest ?? this.activeCustodyRequest),
      guestVisitCode: clearGuestVisit ? null : (guestVisitCode ?? this.guestVisitCode),
      guestVisitUserId: clearGuestVisit ? null : (guestVisitUserId ?? this.guestVisitUserId),
      guestVisitUserName: clearGuestVisit ? null : (guestVisitUserName ?? this.guestVisitUserName),
      guestVisitExpiresAt: clearGuestVisit ? null : (guestVisitExpiresAt ?? this.guestVisitExpiresAt),
      gameRecords: gameRecords ?? this.gameRecords,
      activeTrivia: activeTrivia ?? this.activeTrivia,
      activePinturillo: activePinturillo ?? this.activePinturillo,
      activeTicTacToe: activeTicTacToe ?? this.activeTicTacToe,
      activeP2PGame: activeP2PGame ?? this.activeP2PGame,
      widgetNote: widgetNote ?? this.widgetNote,
      dailyQuestion: dailyQuestion ?? this.dailyQuestion,
      dailyQuestionHistory: dailyQuestionHistory ?? this.dailyQuestionHistory,
      usedTriviaIds: usedTriviaIds ?? this.usedTriviaIds,
      claimedStreakMilestones: claimedStreakMilestones ?? this.claimedStreakMilestones,
      user1LastInteractionDate:
          user1LastInteractionDate ?? this.user1LastInteractionDate,
      user2LastInteractionDate:
          user2LastInteractionDate ?? this.user2LastInteractionDate,
      user1LastSeen: user1LastSeen ?? this.user1LastSeen,
      user2LastSeen: user2LastSeen ?? this.user2LastSeen,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
