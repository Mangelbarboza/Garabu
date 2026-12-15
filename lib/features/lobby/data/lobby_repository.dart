import 'dart:async';
import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import '../domain/couple_model.dart';

final lobbyRepositoryProvider = Provider<LobbyRepository>((ref) {
  return LobbyRepository();
});

final currentCoupleProvider = StreamProvider.family<CoupleModel?, String>((ref, coupleId) {
  final repo = ref.watch(lobbyRepositoryProvider);
  return repo.watchCouple(coupleId);
});

class LobbyRepository {
  final FirebaseFirestore? _firestore;

  // Memoria local reactiva para modo offline / sin credenciales de Firebase configuradas
  static final Map<String, CoupleModel> _mockCouples = {};
  static final Map<String, StreamController<CoupleModel?>> _mockControllers = {};

  LobbyRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  String _generate6DigitCode() {
    final rand = Random();
    // Genera un código legible de 6 dígitos numéricos
    final code = 100000 + rand.nextInt(900000);
    return code.toString();
  }

  Stream<CoupleModel?> watchCouple(String coupleId) {
    if (_firestore != null) {
      return _firestore!.collection('couples').doc(coupleId).snapshots().map((doc) {
        if (!doc.exists || doc.data() == null) return null;
        return CoupleModel.fromMap(doc.data()!, doc.id);
      });
    } else {
      if (!_mockControllers.containsKey(coupleId)) {
        _mockControllers[coupleId] = StreamController<CoupleModel?>.broadcast();
      }
      // Emitir valor actual
      Future.microtask(() {
        if (_mockCouples.containsKey(coupleId)) {
          _mockControllers[coupleId]?.add(_mockCouples[coupleId]);
        }
      });
      return _mockControllers[coupleId]!.stream;
    }
  }

  Future<CoupleModel> createCoupleInvite({
    required String user1Id,
    required String user1Name,
  }) async {
    final code = _generate6DigitCode();
    final now = DateTime.now();

    if (_firestore != null) {
      final docRef = _firestore!.collection('couples').doc();
      final couple = CoupleModel(
        id: docRef.id,
        user1Id: user1Id,
        user1Name: user1Name,
        inviteCode: code,
        streak: 1,
        lastInteraction: now,
        status: 'waiting_partner',
        originMode: 'couple',
        creatorUserId: user1Id,
        createdAt: now,
      );
      await docRef.set(couple.toMap());
      return couple;
    } else {
      final coupleId = 'cpl_${DateTime.now().millisecondsSinceEpoch}';
      final couple = CoupleModel(
        id: coupleId,
        user1Id: user1Id,
        user1Name: user1Name,
        inviteCode: code,
        streak: 1,
        lastInteraction: now,
        status: 'waiting_partner',
        originMode: 'couple',
        creatorUserId: user1Id,
        createdAt: now,
      );
      _mockCouples[coupleId] = couple;
      _mockControllers.putIfAbsent(coupleId, () => StreamController.broadcast()).add(couple);
      return couple;
    }
  }

  /// Crea una sala en Modo Solitario (mascota personal) lista para dibujar cuerpo y prenda sin esperar pareja.
  Future<CoupleModel> createSoloProfile({
    required String user1Id,
    required String user1Name,
  }) async {
    final code = _generate6DigitCode();
    final now = DateTime.now();

    if (_firestore != null) {
      final docRef = _firestore!.collection('couples').doc();
      final couple = CoupleModel(
        id: docRef.id,
        user1Id: user1Id,
        user1Name: user1Name,
        inviteCode: code,
        streak: 1,
        lastInteraction: now,
        status: 'drawing_body',
        originMode: 'solo',
        creatorUserId: user1Id,
        createdAt: now,
      );
      await docRef.set(couple.toMap());
      return couple;
    } else {
      final coupleId = 'solo_${DateTime.now().millisecondsSinceEpoch}';
      final couple = CoupleModel(
        id: coupleId,
        user1Id: user1Id,
        user1Name: user1Name,
        inviteCode: code,
        streak: 1,
        lastInteraction: now,
        status: 'drawing_body',
        originMode: 'solo',
        creatorUserId: user1Id,
        createdAt: now,
      );
      _mockCouples[coupleId] = couple;
      _mockControllers.putIfAbsent(coupleId, () => StreamController.broadcast()).add(couple);
      return couple;
    }
  }

  /// Genera o renueva el código permanente de 6 dígitos para que una persona soltera enlace a su pareja.
  Future<String> generatePartnerLinkCode(String coupleId) async {
    final code = _generate6DigitCode();
    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'inviteCode': code,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(
        inviteCode: code,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
    return code;
  }

  /// Genera un Pase de Visita temporal de 24 horas (código de 6 dígitos que expira automáticamente).
  Future<({String code, DateTime expiresAt})> createGuestVisitPass(String coupleId) async {
    final code = _generate6DigitCode();
    final now = DateTime.now();
    final expiresAt = now.add(const Duration(hours: 24));
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'guestVisitCode': code,
        'guestVisitUserId': null,
        'guestVisitUserName': null,
        'guestVisitExpiresAt': expiresAt.toIso8601String(),
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(
        guestVisitCode: code,
        guestVisitUserId: null,
        guestVisitUserName: null,
        guestVisitExpiresAt: expiresAt,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
    return (code: code, expiresAt: expiresAt);
  }

  /// Revoca o finaliza una visita temporal de 24 horas.
  Future<void> revokeGuestVisit(String coupleId) async {
    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'guestVisitCode': null,
        'guestVisitUserId': null,
        'guestVisitUserName': null,
        'guestVisitExpiresAt': null,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(
        clearGuestVisit: true,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  Future<CoupleModel> joinWithCode({
    required String code,
    required String user2Id,
    required String user2Name,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    final now = DateTime.now();

    if (_firestore != null) {
      // 1) Intentar código permanente (sala en espera O mascota soltera sin user2Id)
      final permQuery = await _firestore!
          .collection('couples')
          .where('inviteCode', isEqualTo: cleanCode)
          .where('user2Id', isNull: true)
          .limit(1)
          .get();

      if (permQuery.docs.isNotEmpty) {
        final doc = permQuery.docs.first;
        final existing = CoupleModel.fromMap(doc.data(), doc.id);
        if (existing.user1Id == user2Id) {
          throw Exception('No puedes usar tu propio código.');
        }
        final nextStatus =
            existing.status == 'waiting_partner' ? 'drawing_body' : existing.status;
        final couple = existing.copyWith(
          user2Id: user2Id,
          user2Name: user2Name,
          status: nextStatus,
          clearGuestVisit: true,
          lastInteraction: now,
        );
        await doc.reference.set({
          'user2Id': user2Id,
          'user2Name': user2Name,
          'status': nextStatus,
          'guestVisitCode': null,
          'guestVisitUserId': null,
          'guestVisitUserName': null,
          'guestVisitExpiresAt': null,
          'lastInteraction': now.toIso8601String(),
        }, SetOptions(merge: true));
        return couple;
      }

      // 2) Intentar código de Pase de Visita temporal de 24 horas
      final guestQuery = await _firestore!
          .collection('couples')
          .where('guestVisitCode', isEqualTo: cleanCode)
          .limit(1)
          .get();

      if (guestQuery.docs.isNotEmpty) {
        final doc = guestQuery.docs.first;
        final existing = CoupleModel.fromMap(doc.data(), doc.id);
        if (existing.user1Id == user2Id || existing.user2Id == user2Id) {
          throw Exception('Ya eres parte de esta mascota.');
        }
        if (!existing.hasValidGuestPassCode(now)) {
          throw Exception('Este pase de visita de 24 h ya expiró.');
        }
        final updated = existing.copyWith(
          guestVisitUserId: user2Id,
          guestVisitUserName: user2Name,
          lastInteraction: now,
        );
        await doc.reference.set({
          'guestVisitUserId': user2Id,
          'guestVisitUserName': user2Name,
          'lastInteraction': now.toIso8601String(),
        }, SetOptions(merge: true));
        return updated;
      }

      throw Exception('Código no encontrado, expirado o ya fue utilizado.');
    } else {
      // Modo local / pruebas
      for (final c in _mockCouples.values) {
        if (c.inviteCode == cleanCode && c.isSoloMode) {
          if (c.user1Id == user2Id) {
            throw Exception('No puedes usar tu propio código.');
          }
          final nextStatus = c.status == 'waiting_partner' ? 'drawing_body' : c.status;
          final updated = c.copyWith(
            user2Id: user2Id,
            user2Name: user2Name,
            status: nextStatus,
            clearGuestVisit: true,
            lastInteraction: now,
          );
          _mockCouples[c.id] = updated;
          _mockControllers[c.id]?.add(updated);
          return updated;
        }
      }
      for (final c in _mockCouples.values) {
        if (c.guestVisitCode == cleanCode && c.hasValidGuestPassCode(now)) {
          if (c.user1Id == user2Id || c.user2Id == user2Id) {
            throw Exception('Ya eres parte de esta mascota.');
          }
          final updated = c.copyWith(
            guestVisitUserId: user2Id,
            guestVisitUserName: user2Name,
            lastInteraction: now,
          );
          _mockCouples[c.id] = updated;
          _mockControllers[c.id]?.add(updated);
          return updated;
        }
      }
      throw Exception('Código no encontrado, expirado o ya fue utilizado.');
    }
  }

  Future<void> updateCoupleStatus(String coupleId, String newStatus, {String? petId}) async {
    final Map<String, dynamic> updates = {
      'status': newStatus,
      'lastInteraction': DateTime.now().toIso8601String(),
    };
    if (petId != null) {
      updates['petId'] = petId;
    }

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set(
        updates,
        SetOptions(merge: true),
      );
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final current = _mockCouples[coupleId]!;
        final updated = current.copyWith(
          status: newStatus,
          petId: petId ?? current.petId,
          lastInteraction: DateTime.now(),
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  Future<void> switchActivePet({
    required String coupleId,
    required String petId,
  }) async {
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activePetId': petId,
      }, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final current = _mockCouples[coupleId]!;
        final updated = current.copyWith(activePetId: petId);
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  Future<void> assignPetToSlot({
    required String coupleId,
    required int slotNumber,
    required String petId,
  }) async {
    final field = slotNumber == 1 ? 'user1PetId' : 'user2PetId';
    final updates = <String, dynamic>{
      field: petId,
      'activePetId': petId,
      'status': 'ready',
    };
    if (slotNumber == 1) {
      updates['petId'] = petId;
    }

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set(
        updates,
        SetOptions(merge: true),
      );
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final current = _mockCouples[coupleId]!;
        final updated = current.copyWith(
          user1PetId: slotNumber == 1 ? petId : current.user1PetId,
          user2PetId: slotNumber == 2 ? petId : current.user2PetId,
          petId: slotNumber == 1 ? petId : current.petId,
          activePetId: petId,
          status: 'ready',
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Comprueba y actualiza la racha diaria por fecha calendario
  Future<void> verifyAndUpdateDailyStreak(String coupleId) async {
    CoupleModel? current;
    if (_firestore != null) {
      final doc = await _firestore!.collection('couples').doc(coupleId).get();
      if (doc.exists && doc.data() != null) {
        current = CoupleModel.fromMap(doc.data()!, doc.id);
      }
    } else {
      current = _mockCouples[coupleId];
    }
    if (current == null) return;

    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    if (current.lastStreakDate == todayStr) return;

    int newStreak = current.streak;
    bool isFrozen = current.isStreakFrozen;

    if (current.lastStreakDate == null) {
      newStreak = max(current.streak, 1);
      isFrozen = false;
    } else {
      try {
        final lastDateParts = current.lastStreakDate!.split('-').map(int.parse).toList();
        final lastDate = DateTime(lastDateParts[0], lastDateParts[1], lastDateParts[2]);
        final todayMidnight = DateTime(now.year, now.month, now.day);
        final diffDays = todayMidnight.difference(lastDate).inDays;

        if (diffDays == 1) {
          newStreak += 1;
          isFrozen = false;
        } else if (diffDays > 1) {
          isFrozen = true;
        }
      } catch (_) {}
    }

    final updates = <String, dynamic>{
      'streak': newStreak,
      'lastStreakDate': todayStr,
      'isStreakFrozen': isFrozen,
      'lastInteraction': now.toIso8601String(),
    };

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set(updates, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = current.copyWith(
          streak: newStreak,
          lastStreakDate: todayStr,
          isStreakFrozen: isFrozen,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Restablece gratis una racha congelada
  Future<void> restoreFrozenStreak(String coupleId) async {
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'isStreakFrozen': false,
        'lastStreakDate': todayStr,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final current = _mockCouples[coupleId]!;
        final updated = current.copyWith(
          isStreakFrozen: false,
          lastStreakDate: todayStr,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Registra una interacción diaria (cosquillas, comida, minijuegos, luz, etc.) para un usuario.
  /// Altamente optimizado para el plan gratuito: solo escribe en Firestore cuando el usuario
  /// aún no había completado su interacción de hoy o cuando se completa la racha de ambos.
  Future<void> recordUserInteraction({
    required String coupleId,
    required String userId,
  }) async {
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    CoupleModel? current;
    if (_firestore != null) {
      final doc = await _firestore!.collection('couples').doc(coupleId).get();
      if (doc.exists && doc.data() != null) {
        current = CoupleModel.fromMap(doc.data()!, doc.id);
      }
    } else {
      current = _mockCouples[coupleId];
    }
    if (current == null) return;

    final isUser1 = userId == current.user1Id;
    final isUser2 = userId == current.user2Id;
    if (!isUser1 && !isUser2) {
      // Un invitado temporal de 24h puede interactuar con la mascota sin alterar la racha/cuidado de los titulares
      return;
    }
    final alreadyDone = isUser1
        ? (current.user1LastInteractionDate == todayStr)
        : (current.user2LastInteractionDate == todayStr);

    final newUser1Date = isUser1 ? todayStr : current.user1LastInteractionDate;
    final newUser2Date = isUser2 ? todayStr : current.user2LastInteractionDate;
    final bothDone = current.isSoloMode
        ? (newUser1Date == todayStr)
        : ((newUser1Date == todayStr) && (newUser2Date == todayStr));
    final streakAlreadyRecordedForToday = (current.lastStreakDate == todayStr);

    // Sumar +1 punto de cuidado en esta misma escritura cuando aún no se consolida hoy
    // (0 escrituras extra en Firestore: aprovechamos el registro diario + los récords/juegos).
    if (alreadyDone && (!bothDone || streakAlreadyRecordedForToday)) {
      return;
    }

    int newStreak = current.streak;
    bool isFrozen = current.isStreakFrozen;
    String? newStreakDate = current.lastStreakDate;

    if (bothDone) {
      if (current.lastStreakDate != todayStr) {
        if (current.lastStreakDate == null) {
          newStreak = max(current.streak, 1);
          isFrozen = false;
        } else {
          try {
            final lastParts = current.lastStreakDate!.split('-').map(int.parse).toList();
            final lastDate = DateTime(lastParts[0], lastParts[1], lastParts[2]);
            final todayMidnight = DateTime(now.year, now.month, now.day);
            final diffDays = todayMidnight.difference(lastDate).inDays;

            if (diffDays == 1) {
              newStreak += 1;
              isFrozen = false;
            } else if (diffDays > 1) {
              isFrozen = false;
            }
          } catch (_) {
            isFrozen = false;
          }
        }
        newStreakDate = todayStr;
      } else {
        isFrozen = false;
      }
    }

    final nextU1Care = current.user1CareScore + (isUser1 && !alreadyDone ? 1 : 0);
    final nextU2Care = current.user2CareScore + (isUser2 && !alreadyDone ? 1 : 0);

    final updates = <String, dynamic>{
      isUser1 ? 'user1LastInteractionDate' : 'user2LastInteractionDate': todayStr,
      'lastInteraction': now.toIso8601String(),
      'streak': newStreak,
      'lastStreakDate': newStreakDate,
      'isStreakFrozen': isFrozen,
      'user1CareScore': nextU1Care,
      'user2CareScore': nextU2Care,
    };

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set(updates, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = current.copyWith(
          user1LastInteractionDate: newUser1Date,
          user2LastInteractionDate: newUser2Date,
          lastInteraction: now,
          streak: newStreak,
          lastStreakDate: newStreakDate,
          isStreakFrozen: isFrozen,
          user1CareScore: nextU1Care,
          user2CareScore: nextU2Care,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Obtiene el modelo de la pareja por su ID
  Future<CoupleModel?> getCouple(String coupleId) async {
    if (_firestore != null) {
      final doc = await _firestore!.collection('couples').doc(coupleId).get();
      if (doc.exists && doc.data() != null) {
        return CoupleModel.fromMap(doc.data()!, doc.id);
      }
      return null;
    } else {
      return _mockCouples[coupleId];
    }
  }

  /// Guarda el récord de un juego para un usuario específico de la pareja
  Future<void> recordGameScore({
    required String coupleId,
    required String gameKey,
    required String userId,
    required int score,
  }) async {
    // Cualquier partida jugada cuenta como interacción diaria
    await recordUserInteraction(coupleId: coupleId, userId: userId);

    final current = await getCouple(coupleId);
    if (current == null) return;

    final recordKey = '${gameKey}_$userId';
    final existingScore = current.gameRecords[recordKey] ?? 0;
    if (score <= existingScore) return;

    final newRecords = Map<String, int>.from(current.gameRecords);
    newRecords[recordKey] = score;
    final isUser1 = userId == current.user1Id;
    final isUser2 = userId == current.user2Id;
    final nextU1Care = current.user1CareScore + (isUser1 ? 1 : 0);
    final nextU2Care = current.user2CareScore + (isUser2 ? 1 : 0);

    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'gameRecords': newRecords,
        'user1CareScore': nextU1Care,
        'user2CareScore': nextU2Care,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = current.copyWith(
          gameRecords: newRecords,
          user1CareScore: nextU1Care,
          user2CareScore: nextU2Care,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Guarda o actualiza el estado de la ronda de Trivia de Pareja
  Future<void> updateActiveTrivia({
    required String coupleId,
    required Map<String, dynamic>? triviaData,
  }) async {
    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activeTrivia': triviaData,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = _mockCouples[coupleId]!.copyWith(
          activeTrivia: triviaData,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Guarda o actualiza el estado de la partida de Dibuja y Adivina (Pinturillo)
  Future<void> updateActivePinturillo({
    required String coupleId,
    required Map<String, dynamic>? pinturilloData,
  }) async {
    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activePinturillo': pinturilloData,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = _mockCouples[coupleId]!.copyWith(
          activePinturillo: pinturilloData,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Registra una única señal de entrada al abrir sesión (máximo 1 escritura cada 30 min,
  /// sin heartbeat periódico para proteger la cuota gratuita de Firestore).
  Future<void> markSessionOpened({
    required String coupleId,
    required String userId,
  }) async {
    final now = DateTime.now();
    final current = await getCouple(coupleId);
    if (current == null) return;

    final isUser1 = userId == current.user1Id;
    final lastSeen = isUser1 ? current.user1LastSeen : current.user2LastSeen;
    if (lastSeen != null && now.difference(lastSeen).inMinutes < 30) {
      return;
    }

    final field = isUser1 ? 'user1LastSeen' : 'user2LastSeen';
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set(
        {field: now.toIso8601String()},
        SetOptions(merge: true),
      );
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = current.copyWith(
        user1LastSeen: isUser1 ? now : current.user1LastSeen,
        user2LastSeen: !isUser1 ? now : current.user2LastSeen,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  /// Guarda o actualiza el estado de la partida por turnos de Gato (Tic-Tac-Toe)
  Future<void> updateActiveTicTacToe({
    required String coupleId,
    required Map<String, dynamic>? ticTacToeData,
  }) async {
    final now = DateTime.now();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activeTicTacToe': ticTacToeData,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = _mockCouples[coupleId]!.copyWith(
          activeTicTacToe: ticTacToeData,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  /// Señalización mínima WebRTC P2P (solo 1 escritura de oferta + 1 de respuesta;
  /// durante la partida en vivo se consumen 0 lecturas/escrituras de Firestore).
  ///
  /// Usa `SetOptions(mergeFields: ...)` en vez de `merge: true` para REEMPLAZAR
  /// por completo el mapa `activeP2PGame` y nunca arrastrar un `answerSdp` viejo
  /// de una partida anterior dentro de una oferta nueva.
  Future<void> updateActiveP2PGame({
    required String coupleId,
    required Map<String, dynamic>? p2pData,
  }) async {
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activeP2PGame': p2pData,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(mergeFields: ['activeP2PGame', 'lastInteraction']));
    } else {
      if (_mockCouples.containsKey(coupleId)) {
        final updated = _mockCouples[coupleId]!.copyWith(
          activeP2PGame: p2pData,
          lastInteraction: now,
        );
        _mockCouples[coupleId] = updated;
        _mockControllers[coupleId]?.add(updated);
      }
    }
  }

  // =========================================================================
  // SISTEMA DE CUSTODIA Y SEPARACIÓN (MASCOTA ÚNICA, SIN CLONES)
  // =========================================================================

  /// Limpia las cartas antiguas del buzón al separarse para iniciar una etapa limpia.
  Future<void> _clearCoupleLetters(String coupleId) async {
    if (_firestore == null) return;
    try {
      final snap = await _firestore!
          .collection('couples')
          .doc(coupleId)
          .collection('letters')
          .get();
      if (snap.docs.isEmpty) return;
      final batch = _firestore!.batch();
      for (final doc in snap.docs) {
        batch.delete(doc.reference);
      }
      await batch.commit();
    } catch (_) {}
  }

  /// Para mascotas creadas en modo solitario: el creador conserva siempre la mascota
  /// y la pareja invitada vuelve limpia al Lobby (sin copia ni clon).
  Future<void> unlinkSoloOriginPartner(String coupleId) async {
    final current = await getCouple(coupleId);
    if (current == null) return;
    final now = DateTime.now();
    final freshCode = _generate6DigitCode();

    await _clearCoupleLetters(coupleId);

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'user2Id': null,
        'user2Name': null,
        'user2LastInteractionDate': null,
        'user2LastSeen': null,
        'user2CareScore': 0,
        'activeCustodyRequest': null,
        'activeP2PGame': null,
        'activeTrivia': null,
        'activePinturillo': null,
        'activeTicTacToe': null,
        'inviteCode': freshCode,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = current.copyWith(
        clearUser2: true,
        clearCustodyRequest: true,
        user2CareScore: 0,
        inviteCode: freshCode,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  /// Abre una solicitud formal de custodia congelando los puntajes de cuidado actuales.
  Future<void> requestCustody({
    required String coupleId,
    required String requesterId,
    required String requesterName,
  }) async {
    final current = await getCouple(coupleId);
    if (current == null || current.isSoloMode) return;
    final now = DateTime.now().toUtc();
    final requestMap = <String, dynamic>{
      'requesterId': requesterId,
      'requesterName': requesterName,
      'status': 'pending',
      'requestedAt': now.toIso8601String(),
      'autoApproveAt': now.add(const Duration(hours: 72)).toIso8601String(),
      'disputeEndsAt': null,
      'frozenUser1Score': current.user1CareScore,
      'frozenUser2Score': current.user2CareScore,
    };

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activeCustodyRequest': requestMap,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(mergeFields: ['activeCustodyRequest', 'lastInteraction']));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = current.copyWith(
        activeCustodyRequest: requestMap,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  /// Cancela una solicitud pendiente (solo el solicitante puede retirarla antes de resolverse).
  Future<void> cancelCustodyRequest(String coupleId) async {
    final current = await getCouple(coupleId);
    if (current == null) return;
    final now = DateTime.now().toUtc();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activeCustodyRequest': null,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(mergeFields: ['activeCustodyRequest', 'lastInteraction']));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = current.copyWith(
        clearCustodyRequest: true,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  /// Rechaza la solicitud ("Yo también quiero a Garabu") y abre ventana de 48h de acuerdo / decisión automática.
  Future<void> rejectCustodyRequest({
    required String coupleId,
    required String rejecterId,
  }) async {
    final current = await getCouple(coupleId);
    if (current == null || current.activeCustodyRequest == null) return;
    final now = DateTime.now().toUtc();
    final updatedReq = Map<String, dynamic>.from(current.activeCustodyRequest!);
    updatedReq['status'] = 'disputed';
    updatedReq['rejectedBy'] = rejecterId;
    updatedReq['rejectedAt'] = now.toIso8601String();
    updatedReq['disputeEndsAt'] = now.add(const Duration(hours: 48)).toIso8601String();

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'activeCustodyRequest': updatedReq,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(mergeFields: ['activeCustodyRequest', 'lastInteraction']));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = current.copyWith(
        activeCustodyRequest: updatedReq,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  /// Transfiere la custodia exclusiva al ganador (pasa a modo solo como creador único, sin clones).
  Future<String?> transferCustodyToWinner({
    required String coupleId,
    required String winnerUserId,
  }) async {
    final current = await getCouple(coupleId);
    if (current == null) return null;
    final now = DateTime.now().toUtc();

    final winnerIsUser1 = winnerUserId == current.user1Id;
    final winnerName = winnerIsUser1
        ? current.user1Name
        : (current.user2Name ?? 'Dueño');
    final winnerCareScore = winnerIsUser1 ? current.user1CareScore : current.user2CareScore;
    final winnerLastInt = winnerIsUser1
        ? current.user1LastInteractionDate
        : current.user2LastInteractionDate;
    final freshCode = _generate6DigitCode();

    await _clearCoupleLetters(coupleId);

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'user1Id': winnerUserId,
        'user1Name': winnerName,
        'user2Id': null,
        'user2Name': null,
        'originMode': 'solo',
        'creatorUserId': winnerUserId,
        'user1CareScore': winnerCareScore,
        'user2CareScore': 0,
        'user1LastInteractionDate': winnerLastInt,
        'user2LastInteractionDate': null,
        'user2LastSeen': null,
        'activeCustodyRequest': null,
        'guestVisitCode': null,
        'guestVisitUserId': null,
        'guestVisitUserName': null,
        'guestVisitExpiresAt': null,
        'activeP2PGame': null,
        'activeTrivia': null,
        'activePinturillo': null,
        'activeTicTacToe': null,
        'inviteCode': freshCode,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = current.copyWith(
        user1Id: winnerUserId,
        user1Name: winnerName,
        clearUser2: true,
        originMode: 'solo',
        creatorUserId: winnerUserId,
        user1CareScore: winnerCareScore,
        user2CareScore: 0,
        user1LastInteractionDate: winnerLastInt,
        clearCustodyRequest: true,
        clearGuestVisit: true,
        inviteCode: freshCode,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
    return winnerUserId;
  }

  /// Resuelve automáticamente la custodia (por vencimiento o decisión inmediata) según el historial de cuidado.
  Future<String?> resolveCustodyAutomatically(String coupleId) async {
    final current = await getCouple(coupleId);
    if (current == null || current.activeCustodyRequest == null) return null;
    final req = current.activeCustodyRequest!;
    final String winnerId;
    if (req['status'] == 'pending' && current.isCustodyDeadlineExpired()) {
      // Si pasaron 72h sin respuesta, se aprueba automáticamente al solicitante
      winnerId = (req['requesterId'] as String?) ?? CoupleModel.resolveCustodyWinnerId(current);
    } else {
      winnerId = CoupleModel.resolveCustodyWinnerId(current);
    }
    return transferCustodyToWinner(coupleId: coupleId, winnerUserId: winnerId);
  }

  /// Guarda la notita dibujada para el RECEPTOR (dura 24h y sobrescribe/elimina la anterior).
  /// Quien la envía no la ve en su propio widget (en solitario sí se guarda para sí mismo).
  Future<void> saveWidgetNote({
    required String coupleId,
    required String imageDataUrl,
    required String senderId,
    required String senderName,
    String caption = '',
    int paperColor = 0xFFFFFBF2,
  }) async {
    final now = DateTime.now();
    final expiresAt = now.add(const Duration(hours: 24));
    final current = await getCouple(coupleId);

    String receiverId = senderId;
    if (current != null) {
      if (senderId == current.user1Id) {
        if (current.user2Id != null && current.user2Id!.isNotEmpty) {
          receiverId = current.user2Id!;
        } else if (current.hasActiveGuestVisit(now) &&
            current.guestVisitUserId != null &&
            current.guestVisitUserId!.isNotEmpty) {
          receiverId = current.guestVisitUserId!;
        }
      } else {
        receiverId = current.user1Id;
      }
    }

    final singleNote = <String, dynamic>{
      'imageDataUrl': imageDataUrl,
      'caption': caption.trim(),
      'paperColor': paperColor,
      'senderId': senderId,
      'senderName': senderName,
      'receiverId': receiverId,
      'updatedAt': now.toIso8601String(),
      'expiresAt': expiresAt.toIso8601String(),
    };

    // Conserva únicamente notas vigentes (<24h) de los otros buzones y sobrescribe la del receptor
    final nextMap = <String, dynamic>{};
    if (current?.widgetNote != null) {
      for (final entry in current!.widgetNote!.entries) {
        if (!entry.key.startsWith('for_')) continue;
        if (entry.key == 'for_$receiverId') continue;
        if (entry.value is Map) {
          final m = Map<String, dynamic>.from(entry.value as Map);
          final exp = DateTime.tryParse((m['expiresAt'] as String?) ?? '');
          if (exp == null || now.isBefore(exp)) {
            nextMap[entry.key] = m;
          }
        }
      }
    }
    nextMap['for_$receiverId'] = singleNote;
    nextMap['lastSenderId'] = senderId;
    nextMap['lastSenderName'] = senderName;
    nextMap['lastReceiverId'] = receiverId;
    nextMap['lastUpdatedAt'] = now.toIso8601String();

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'widgetNote': nextMap,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(
        widgetNote: nextMap,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }

    await recordUserInteraction(coupleId: coupleId, userId: senderId);
  }

  /// Guarda la respuesta de un usuario a la Pregunta Diaria y la revela cuando ambos responden.
  /// Retorna `true` si este envío acaba de destapar la pregunta del día (para entregar recompensa).
  Future<bool> submitDailyQuestionAnswer({
    required String coupleId,
    required String dateKey,
    required int questionIndex,
    required String userId,
    required String userName,
    required String answerText,
  }) async {
    final current = await getCouple(coupleId);
    if (current == null) return false;
    final clean = answerText.trim();
    if (clean.isEmpty) return false;

    final now = DateTime.now();
    final existing = current.dailyQuestion;
    final isSameDay = existing != null && existing['date'] == dateKey;

    final answers = isSameDay && existing['answers'] is Map
        ? Map<String, dynamic>.from(existing['answers'] as Map)
        : <String, dynamic>{};

    answers[userId] = {
      'text': clean,
      'name': userName,
      'answeredAt': now.toIso8601String(),
    };

    final wasRewarded = isSameDay && existing['rewarded'] == true;
    final bool bothReady;
    if (current.isSoloMode) {
      bothReady = answers.containsKey(current.user1Id);
    } else {
      bothReady = answers.containsKey(current.user1Id) &&
          current.user2Id != null &&
          answers.containsKey(current.user2Id);
    }
    final justRevealed = bothReady && !wasRewarded;

    final nextDaily = <String, dynamic>{
      'date': dateKey,
      'questionIndex': isSameDay
          ? ((existing['questionIndex'] as num?)?.toInt() ?? questionIndex)
          : questionIndex,
      'answers': answers,
      'rewarded': bothReady || wasRewarded,
      'updatedAt': now.toIso8601String(),
    };

    final history = List<Map<String, dynamic>>.from(current.dailyQuestionHistory);
    if (bothReady) {
      history.removeWhere((h) => h['date'] == dateKey);
      history.insert(0, {
        'date': dateKey,
        'questionIndex': nextDaily['questionIndex'],
        'answers': answers,
      });
      if (history.length > 30) {
        history.removeRange(30, history.length);
      }
    }

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'dailyQuestion': nextDaily,
        'dailyQuestionHistory': history,
        'lastInteraction': now.toIso8601String(),
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(
        dailyQuestion: nextDaily,
        dailyQuestionHistory: history,
        lastInteraction: now,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }

    await recordUserInteraction(coupleId: coupleId, userId: userId);
    return justRevealed;
  }

  /// Registra los IDs de preguntas de trivia usadas para evitar repeticiones.
  Future<void> recordUsedTriviaIds({
    required String coupleId,
    required List<int> newIds,
    required int totalBankSize,
  }) async {
    final current = await getCouple(coupleId);
    if (current == null) return;
    final set = <int>{...current.usedTriviaIds, ...newIds};
    final nextList = set.length >= totalBankSize ? <int>[] : set.toList();

    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'usedTriviaIds': nextList,
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(usedTriviaIds: nextList);
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
  }

  /// Marca un hito de racha (ej. 3, 7 o 14 días) como reclamado.
  Future<bool> claimStreakMilestone({
    required String coupleId,
    required int milestoneDay,
  }) async {
    final current = await getCouple(coupleId);
    if (current == null) return false;
    if (current.streak < milestoneDay) return false;
    if (current.claimedStreakMilestones.contains(milestoneDay)) return false;

    final next = <int>[...current.claimedStreakMilestones, milestoneDay]..sort();
    if (_firestore != null) {
      await _firestore!.collection('couples').doc(coupleId).set({
        'claimedStreakMilestones': next,
      }, SetOptions(merge: true));
    } else if (_mockCouples.containsKey(coupleId)) {
      final updated = _mockCouples[coupleId]!.copyWith(
        claimedStreakMilestones: next,
      );
      _mockCouples[coupleId] = updated;
      _mockControllers[coupleId]?.add(updated);
    }
    return true;
  }
}
