class RelativePoint {
  final double x;
  final double y;

  const RelativePoint({required this.x, required this.y});

  Map<String, dynamic> toMap() => {'x': x, 'y': y};

  factory RelativePoint.fromMap(Map<String, dynamic> map) {
    return RelativePoint(
      x: (map['x'] as num?)?.toDouble() ?? 0.5,
      y: (map['y'] as num?)?.toDouble() ?? 0.5,
    );
  }

  RelativePoint copyWith({double? x, double? y}) {
    return RelativePoint(
      x: x ?? this.x,
      y: y ?? this.y,
    );
  }
}

class EyesConfig {
  final RelativePoint leftEye;
  final RelativePoint rightEye;
  final RelativePoint? mouth;
  final int color;
  final bool hasEyelashes;

  const EyesConfig({
    required this.leftEye,
    required this.rightEye,
    this.mouth,
    this.color = 0xFF2C2420,
    this.hasEyelashes = false,
  });

  RelativePoint get resolvedMouth {
    if (mouth != null) return mouth!;
    final midX = (leftEye.x + rightEye.x) / 2.0;
    final maxY = leftEye.y > rightEye.y ? leftEye.y : rightEye.y;
    final mouthY = (maxY + 0.08).clamp(0.0, 1.0);
    return RelativePoint(x: midX, y: mouthY);
  }

  Map<String, dynamic> toMap() {
    return {
      'leftEye': leftEye.toMap(),
      'rightEye': rightEye.toMap(),
      'mouth': mouth?.toMap(),
      'color': color,
      'hasEyelashes': hasEyelashes,
    };
  }

  factory EyesConfig.fromMap(Map<String, dynamic> map) {
    return EyesConfig(
      leftEye: RelativePoint.fromMap(
        map['leftEye'] is Map<String, dynamic> ? map['leftEye'] : {},
      ),
      rightEye: RelativePoint.fromMap(
        map['rightEye'] is Map<String, dynamic> ? map['rightEye'] : {},
      ),
      mouth: map['mouth'] is Map<String, dynamic>
          ? RelativePoint.fromMap(map['mouth'] as Map<String, dynamic>)
          : null,
      color: (map['color'] as num?)?.toInt() ?? 0xFF2C2420,
      hasEyelashes: map['hasEyelashes'] as bool? ?? false,
    );
  }

  EyesConfig copyWith({
    RelativePoint? leftEye,
    RelativePoint? rightEye,
    RelativePoint? mouth,
    int? color,
    bool? hasEyelashes,
  }) {
    return EyesConfig(
      leftEye: leftEye ?? this.leftEye,
      rightEye: rightEye ?? this.rightEye,
      mouth: mouth ?? this.mouth,
      color: color ?? this.color,
      hasEyelashes: hasEyelashes ?? this.hasEyelashes,
    );
  }
}

class GarmentItem {
  final String id;
  final String name;
  final String imageUrl;
  final String createdBy;
  final DateTime createdAt;
  final double offsetX;
  final double offsetY;
  final double scale;
  final double rotation;

  const GarmentItem({
    required this.id,
    required this.name,
    required this.imageUrl,
    this.createdBy = '',
    required this.createdAt,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
    this.scale = 1.0,
    this.rotation = 0.0,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'imageUrl': imageUrl,
      'createdBy': createdBy,
      'createdAt': createdAt.toIso8601String(),
      'offsetX': offsetX,
      'offsetY': offsetY,
      'scale': scale,
      'rotation': rotation,
    };
  }

  factory GarmentItem.fromMap(Map<String, dynamic> map) {
    return GarmentItem(
      id: map['id'] ?? '',
      name: map['name'] ?? 'Prenda',
      imageUrl: map['imageUrl'] ?? '',
      createdBy: map['createdBy'] ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      offsetX: (map['offsetX'] as num?)?.toDouble() ?? 0.0,
      offsetY: (map['offsetY'] as num?)?.toDouble() ?? 0.0,
      scale: (map['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: (map['rotation'] as num?)?.toDouble() ?? 0.0,
    );
  }

  GarmentItem copyWith({
    String? id,
    String? name,
    String? imageUrl,
    String? createdBy,
    DateTime? createdAt,
    double? offsetX,
    double? offsetY,
    double? scale,
    double? rotation,
  }) {
    return GarmentItem(
      id: id ?? this.id,
      name: name ?? this.name,
      imageUrl: imageUrl ?? this.imageUrl,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
    );
  }
}

class PetModel {
  final String id;
  final String coupleId;
  final String name;
  final String bodyImageUrl;
  final String? clothesImageUrl;
  final String? backgroundUrl;
  final EyesConfig eyesConfig;
  final List<GarmentItem> closet;
  final String? activeGarmentId;
  final List<String> equippedGarmentIds;
  final List<String?> backgroundSlots;
  final int activeBackgroundSlotIndex;
  final Map<String, String> drawnFruits;
  final Map<String, int> foodInventory;
  final List<String> customPhrases;
  final int coins;
  final DateTime? lastFedAt;
  final DateTime? lastWateredAt;
  final DateTime? lastPettedAt;
  final DateTime? sleepStartedAt;
  final DateTime? lastSleptAt;
  final bool isSleeping;
  final bool isArchivedPaused;
  final int level;
  final int experience;
  final double hungerValue;
  final double thirstValue;
  final double happinessValue;
  final double energyValue;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Ritmos realistas y equilibrados de decaimiento y recarga
  static const double kHungerFullDecayHours = 8.0; // ~12.5%/hora despierto
  static const double kThirstFullDecayHours = 7.0; // ~14.3%/hora despierto
  static const double kAwakeFullDecayHours = 12.0; // ~8.33%/hora despierto (ej. 8am → 8pm listo para dormir)
  static const double kSleepFullRechargeHours = 7.5; // ~13.3%/hora (noche completa de sueño)
  static const double kHappinessFullDecayHours = 8.0; // ~12.5%/hora
  static const double kSleepVitalSlowdownFactor = 3.0; // 3× más lento el hambre y sed al dormir

  // Impacto suave de acciones y minijuegos
  static const double kFruitHungerBoost = 0.26;
  static const double kWaterThirstBoost = 0.32;
  static const double kPetHappinessBoost = 0.25;
  static const double kGameHungerDrain = 0.03;
  static const double kGameThirstDrain = 0.04;
  static const double kGameEnergyDrain = 0.03;
  static const double kGameHappinessBoost = 0.12;

  static const List<String> defaultPhrases = [
    '¡Te quiero un montón!',
    '¡Qué rico día a tu lado!',
    '¡Gracias por cuidarme tanto!',
    '¡Eres mi persona favorita!',
  ];

  const PetModel({
    required this.id,
    required this.coupleId,
    required this.name,
    required this.bodyImageUrl,
    this.clothesImageUrl,
    this.backgroundUrl,
    required this.eyesConfig,
    this.closet = const [],
    this.activeGarmentId,
    this.equippedGarmentIds = const [],
    this.backgroundSlots = const [null, null, null],
    this.activeBackgroundSlotIndex = 0,
    this.drawnFruits = const {},
    this.foodInventory = const {},
    this.customPhrases = defaultPhrases,
    this.coins = 120,
    this.level = 1,
    this.experience = 0,
    this.lastFedAt,
    this.lastWateredAt,
    this.lastPettedAt,
    this.sleepStartedAt,
    this.lastSleptAt,
    this.isSleeping = false,
    this.isArchivedPaused = false,
    this.hungerValue = 1.0,
    this.thirstValue = 1.0,
    this.happinessValue = 1.0,
    this.energyValue = 1.0,
    required this.createdAt,
    required this.updatedAt,
  });

  int get maxExperienceForLevel => level * 100;
  double get levelProgress => (experience / maxExperienceForLevel).clamp(0.0, 1.0);

  /// Hasta 5 prendas seleccionadas simultáneamente con retrocompatibilidad
  List<String> get resolvedEquippedGarmentIds {
    if (equippedGarmentIds.isNotEmpty) return equippedGarmentIds.take(5).toList();
    if (activeGarmentId != null && activeGarmentId!.isNotEmpty) return [activeGarmentId!];
    return [];
  }

  /// Fondo activo resuelto de los 3 slots o fondo legacy
  String? get resolvedBackgroundUrl {
    if (backgroundSlots.isNotEmpty &&
        activeBackgroundSlotIndex >= 0 &&
        activeBackgroundSlotIndex < backgroundSlots.length) {
      final slotUrl = backgroundSlots[activeBackgroundSlotIndex];
      if (slotUrl != null && slotUrl.isNotEmpty) return slotUrl;
    }
    return backgroundUrl;
  }

  /// Calcula horas efectivas de decaimiento aplicando desaceleración 3× mientras duerme (UTC-safe).
  double _effectiveVitalDecayHours(DateTime anchor, DateTime now) {
    final aUtc = anchor.toUtc();
    final nUtc = now.toUtc();
    final totalHours = nUtc.difference(aUtc).inSeconds / 3600.0;
    if (totalHours <= 0) return 0.0;
    if (!isSleeping) return totalHours;
    final sleepStart = sleepStartedAt?.toUtc();
    if (sleepStart == null || !sleepStart.isAfter(aUtc)) {
      return totalHours / kSleepVitalSlowdownFactor;
    }
    final awakeHours = (sleepStart.difference(aUtc).inSeconds / 3600.0).clamp(0.0, totalHours);
    final asleepHours = (totalHours - awakeHours).clamp(0.0, totalHours);
    return awakeHours + (asleepHours / kSleepVitalSlowdownFactor);
  }

  // Getters de salud y vitalidad normalizados (0.05 a 1.0) con cálculo continuo realista y UTC-safe
  double hungerAt(DateTime now) {
    if (isArchivedPaused) return hungerValue.clamp(0.05, 1.0);
    final anchor = lastFedAt ?? createdAt;
    final effHours = _effectiveVitalDecayHours(anchor, now);
    final lost = effHours / kHungerFullDecayHours;
    return (hungerValue - lost).clamp(0.05, 1.0);
  }

  double thirstAt(DateTime now) {
    if (isArchivedPaused) return thirstValue.clamp(0.05, 1.0);
    final anchor = lastWateredAt ?? createdAt;
    final effHours = _effectiveVitalDecayHours(anchor, now);
    final lost = effHours / kThirstFullDecayHours;
    return (thirstValue - lost).clamp(0.05, 1.0);
  }

  /// Energía continua realista (UTC-safe):
  /// - Despierto: aguanta 12h reales (100% → 0%, ~8.3%/hora) para llegar con sueño a la noche.
  /// - Dormido: recarga continuamente (+13.3%/hora, ~7.5h de 0% a 100%).
  double energyAt(DateTime now) {
    if (isArchivedPaused) return energyValue.clamp(0.05, 1.0);
    final nUtc = now.toUtc();
    if (isSleeping) {
      final sleepTime = (sleepStartedAt ?? createdAt).toUtc();
      final sleptHours = (nUtc.difference(sleepTime).inSeconds / 3600.0).clamp(0.0, 48.0);
      final gained = sleptHours / kSleepFullRechargeHours;
      return (energyValue + gained).clamp(0.05, 1.0);
    } else {
      final wakeTime = (lastSleptAt ?? createdAt).toUtc();
      final awakeHours = (nUtc.difference(wakeTime).inSeconds / 3600.0).clamp(0.0, 72.0);
      final lost = awakeHours / kAwakeFullDecayHours;
      return (energyValue - lost).clamp(0.05, 1.0);
    }
  }

  double happinessAt(DateTime now) {
    if (isArchivedPaused) return happinessValue.clamp(0.05, 1.0);
    final anchor = (lastPettedAt ?? createdAt).toUtc();
    final diffHours = now.toUtc().difference(anchor).inSeconds / 3600.0;
    final lost = (diffHours > 0 ? diffHours : 0.0) / kHappinessFullDecayHours;
    return (happinessValue - lost).clamp(0.05, 1.0);
  }

  double get hunger => hungerAt(DateTime.now());
  double get thirst => thirstAt(DateTime.now());
  double get energy => energyAt(DateTime.now());
  double get happiness => happinessAt(DateTime.now());

  /// True cuando está durmiendo y ya recuperó el 100% de su energía.
  bool get isFullyRested => isSleeping && energy >= 0.99;

  /// True cuando está despierto y se está cayendo de sueño (<= 20% energía).
  bool get isFallingAsleep => !isSleeping && energy <= 0.20;

  /// El personaje enferma si pasa más de 22h continuas despierto y energía crítica.
  bool get isSick {
    if (isSleeping) return false;
    final wakeTime = lastSleptAt ?? createdAt;
    final awakeHours = DateTime.now().difference(wakeTime).inMinutes / 60.0;
    return awakeHours >= 22.0 && energy <= 0.05;
  }

  int get hungerPercent => (hunger * 100).round();
  int get thirstPercent => (thirst * 100).round();
  int get energyPercent => (energy * 100).round();
  int get happinessPercent => (happiness * 100).round();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'coupleId': coupleId,
      'name': name,
      'bodyImageUrl': bodyImageUrl,
      'clothesImageUrl': clothesImageUrl,
      'backgroundUrl': backgroundUrl,
      'eyesConfig': eyesConfig.toMap(),
      'closet': closet.map((g) => g.toMap()).toList(),
      'activeGarmentId': activeGarmentId,
      'equippedGarmentIds': equippedGarmentIds,
      'backgroundSlots': backgroundSlots,
      'activeBackgroundSlotIndex': activeBackgroundSlotIndex,
      'drawnFruits': drawnFruits,
      'foodInventory': foodInventory,
      'customPhrases': customPhrases,
      'coins': coins,
      'level': level,
      'experience': experience,
      'lastFedAt': lastFedAt?.toUtc().toIso8601String(),
      'lastWateredAt': lastWateredAt?.toUtc().toIso8601String(),
      'lastPettedAt': lastPettedAt?.toUtc().toIso8601String(),
      'sleepStartedAt': sleepStartedAt?.toUtc().toIso8601String(),
      'lastSleptAt': lastSleptAt?.toUtc().toIso8601String(),
      'isSleeping': isSleeping,
      'isArchivedPaused': isArchivedPaused,
      'hungerValue': hungerValue,
      'thirstValue': thirstValue,
      'happinessValue': happinessValue,
      'energyValue': energyValue,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory PetModel.fromMap(Map<String, dynamic> map, String docId) {
    final rawClothesUrl = map['clothesImageUrl'] as String?;
    final rawCloset = (map['closet'] as List<dynamic>?)
            ?.map((item) => GarmentItem.fromMap(item as Map<String, dynamic>))
            .toList() ??
        [];

    // Migración automática de primera prenda a Slot 1
    List<GarmentItem> resolvedCloset = List.from(rawCloset);
    String? resolvedActiveGarmentId = map['activeGarmentId'] as String?;

    if (resolvedCloset.isEmpty && rawClothesUrl != null && rawClothesUrl.isNotEmpty) {
      final initialGarment = GarmentItem(
        id: 'initial_garment',
        name: 'Prenda Inicial',
        imageUrl: rawClothesUrl,
        createdAt: DateTime.now(),
      );
      resolvedCloset.add(initialGarment);
      resolvedActiveGarmentId ??= 'initial_garment';
    }

    // Soporte para hasta 5 prendas equipadas
    List<String> rawEquipped = [];
    if (map['equippedGarmentIds'] is List) {
      rawEquipped = (map['equippedGarmentIds'] as List).map((e) => e.toString()).toList();
    } else if (resolvedActiveGarmentId != null && resolvedActiveGarmentId.isNotEmpty) {
      rawEquipped = [resolvedActiveGarmentId];
    }

    // Soporte para 3 slots de fondo
    List<String?> rawSlots = [null, null, null];
    if (map['backgroundSlots'] is List) {
      final list = map['backgroundSlots'] as List;
      rawSlots = List.generate(3, (i) => i < list.length ? list[i]?.toString() : null);
    } else if (map['backgroundUrl'] != null && (map['backgroundUrl'] as String).isNotEmpty) {
      rawSlots[0] = map['backgroundUrl'] as String;
    }

    final rawFruits = (map['drawnFruits'] as Map<String, dynamic>?)?.map(
          (key, value) => MapEntry(key, value.toString()),
        ) ??
        {};

    final rawInventory = (map['foodInventory'] as Map<String, dynamic>?)?.map(
          (key, value) {
            final v = (value as num?)?.toInt() ?? 0;
            return MapEntry(key, v < 0 ? 0 : v);
          },
        ) ??
        {};

    final rawPhrases = (map['customPhrases'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        PetModel.defaultPhrases;

    final rawCoins = ((map['coins'] as num?)?.toInt() ?? 120).clamp(0, 999999);
    final rawHungerValue = (map['hungerValue'] as num?)?.toDouble() ?? 1.0;
    final rawThirstValue = (map['thirstValue'] as num?)?.toDouble() ?? 1.0;
    final rawHappinessValue = (map['happinessValue'] as num?)?.toDouble() ?? 1.0;
    final rawEnergyValue = (map['energyValue'] as num?)?.toDouble() ?? 1.0;

    return PetModel(
      id: docId,
      coupleId: map['coupleId'] ?? '',
      name: map['name'] ?? 'Garabito',
      bodyImageUrl: map['bodyImageUrl'] ?? '',
      clothesImageUrl: rawClothesUrl,
      backgroundUrl: map['backgroundUrl'] as String?,
      eyesConfig: EyesConfig.fromMap(
        map['eyesConfig'] is Map<String, dynamic> ? map['eyesConfig'] : {},
      ),
      closet: resolvedCloset,
      activeGarmentId: resolvedActiveGarmentId,
      equippedGarmentIds: rawEquipped,
      backgroundSlots: rawSlots,
      activeBackgroundSlotIndex: (map['activeBackgroundSlotIndex'] as num?)?.toInt() ?? 0,
      drawnFruits: rawFruits,
      foodInventory: rawInventory,
      customPhrases: rawPhrases,
      coins: rawCoins,
      level: (map['level'] as num?)?.toInt() ?? 1,
      experience: (map['experience'] as num?)?.toInt() ?? 0,
      lastFedAt: map['lastFedAt'] != null
          ? DateTime.tryParse(map['lastFedAt'])
          : null,
      lastWateredAt: map['lastWateredAt'] != null
          ? DateTime.tryParse(map['lastWateredAt'])
          : null,
      lastPettedAt: map['lastPettedAt'] != null
          ? DateTime.tryParse(map['lastPettedAt'])
          : null,
      sleepStartedAt: map['sleepStartedAt'] != null
          ? DateTime.tryParse(map['sleepStartedAt'])
          : null,
      lastSleptAt: map['lastSleptAt'] != null
          ? DateTime.tryParse(map['lastSleptAt'])
          : null,
      isSleeping: map['isSleeping'] as bool? ?? false,
      isArchivedPaused: map['isArchivedPaused'] as bool? ?? false,
      hungerValue: rawHungerValue,
      thirstValue: rawThirstValue,
      happinessValue: rawHappinessValue,
      energyValue: rawEnergyValue,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt']) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  PetModel copyWith({
    String? id,
    String? coupleId,
    String? name,
    String? bodyImageUrl,
    String? clothesImageUrl,
    String? backgroundUrl,
    EyesConfig? eyesConfig,
    List<GarmentItem>? closet,
    String? activeGarmentId,
    List<String>? equippedGarmentIds,
    List<String?>? backgroundSlots,
    int? activeBackgroundSlotIndex,
    Map<String, String>? drawnFruits,
    Map<String, int>? foodInventory,
    List<String>? customPhrases,
    int? coins,
    int? level,
    int? experience,
    DateTime? lastFedAt,
    DateTime? lastWateredAt,
    DateTime? lastPettedAt,
    DateTime? sleepStartedAt,
    DateTime? lastSleptAt,
    bool? isSleeping,
    bool? isArchivedPaused,
    double? hungerValue,
    double? thirstValue,
    double? happinessValue,
    double? energyValue,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PetModel(
      id: id ?? this.id,
      coupleId: coupleId ?? this.coupleId,
      name: name ?? this.name,
      bodyImageUrl: bodyImageUrl ?? this.bodyImageUrl,
      clothesImageUrl: clothesImageUrl ?? this.clothesImageUrl,
      backgroundUrl: backgroundUrl ?? this.backgroundUrl,
      eyesConfig: eyesConfig ?? this.eyesConfig,
      closet: closet ?? this.closet,
      activeGarmentId: activeGarmentId ?? this.activeGarmentId,
      equippedGarmentIds: equippedGarmentIds ?? this.equippedGarmentIds,
      backgroundSlots: backgroundSlots ?? this.backgroundSlots,
      activeBackgroundSlotIndex: activeBackgroundSlotIndex ?? this.activeBackgroundSlotIndex,
      drawnFruits: drawnFruits ?? this.drawnFruits,
      foodInventory: foodInventory ?? this.foodInventory,
      customPhrases: customPhrases ?? this.customPhrases,
      coins: coins ?? this.coins,
      level: level ?? this.level,
      experience: experience ?? this.experience,
      lastFedAt: lastFedAt ?? this.lastFedAt,
      lastWateredAt: lastWateredAt ?? this.lastWateredAt,
      lastPettedAt: lastPettedAt ?? this.lastPettedAt,
      sleepStartedAt: sleepStartedAt ?? this.sleepStartedAt,
      lastSleptAt: lastSleptAt ?? this.lastSleptAt,
      isSleeping: isSleeping ?? this.isSleeping,
      isArchivedPaused: isArchivedPaused ?? this.isArchivedPaused,
      hungerValue: hungerValue ?? this.hungerValue,
      thirstValue: thirstValue ?? this.thirstValue,
      happinessValue: happinessValue ?? this.happinessValue,
      energyValue: energyValue ?? this.energyValue,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
