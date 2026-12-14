import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Marcador histórico permanente (NO reiniciable) entre dos mascotas que se retan en el Parquecito.
class ParkDuelRecord {
  final String pairKey;
  final String petAId;
  final String petAName;
  final String petBId;
  final String petBName;
  final int winsA;
  final int winsB;
  final int draws;

  const ParkDuelRecord({
    required this.pairKey,
    required this.petAId,
    required this.petAName,
    required this.petBId,
    required this.petBName,
    this.winsA = 0,
    this.winsB = 0,
    this.draws = 0,
  });

  int winsFor(String petId) {
    if (petId == petAId) return winsA;
    if (petId == petBId) return winsB;
    return 0;
  }

  int lossesFor(String petId) {
    if (petId == petAId) return winsB;
    if (petId == petBId) return winsA;
    return 0;
  }

  int get totalPlayed => winsA + winsB + draws;

  factory ParkDuelRecord.fromMap(Map<String, dynamic> map, String docId) {
    return ParkDuelRecord(
      pairKey: docId,
      petAId: (map['petAId'] as String?) ?? '',
      petAName: (map['petAName'] as String?) ?? 'Garabu',
      petBId: (map['petBId'] as String?) ?? '',
      petBName: (map['petBName'] as String?) ?? 'Garabu',
      winsA: (map['winsA'] as num?)?.toInt() ?? 0,
      winsB: (map['winsB'] as num?)?.toInt() ?? 0,
      draws: (map['draws'] as num?)?.toInt() ?? 0,
    );
  }
}

final parkDuelRepositoryProvider = Provider<ParkDuelRepository>((ref) {
  return ParkDuelRepository();
});

class ParkDuelRepository {
  final FirebaseFirestore? _firestore;

  static final Map<String, ParkDuelRecord> _memoryCache = {};

  ParkDuelRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  /// Clave determinística ordenada alfabéticamente para asociar dos mascotas de forma permanente.
  static ({String pairKey, String petAId, String petBId, bool firstIsA}) canonicalPair(
    String petId1,
    String petId2,
  ) {
    final firstIsA = petId1.compareTo(petId2) <= 0;
    final petAId = firstIsA ? petId1 : petId2;
    final petBId = firstIsA ? petId2 : petId1;
    return (
      pairKey: '${petAId}__$petBId',
      petAId: petAId,
      petBId: petBId,
      firstIsA: firstIsA,
    );
  }

  Future<ParkDuelRecord?> getRecord(String petId1, String petId2, {bool forceRefresh = false}) async {
    final pair = canonicalPair(petId1, petId2);
    if (!forceRefresh && _memoryCache.containsKey(pair.pairKey)) {
      return _memoryCache[pair.pairKey];
    }

    if (_firestore != null) {
      try {
        final doc = await _firestore!.collection('park_duels').doc(pair.pairKey).get();
        if (!doc.exists || doc.data() == null) return null;
        final rec = ParkDuelRecord.fromMap(doc.data()!, doc.id);
        _memoryCache[pair.pairKey] = rec;
        return rec;
      } catch (_) {
        return _memoryCache[pair.pairKey];
      }
    }
    return _memoryCache[pair.pairKey];
  }

  /// Incrementa de forma permanente (no reiniciable) el marcador entre dos mascotas.
  /// Para evitar duplicados con 1 sola escritura por duelo:
  /// - Si hubo ganador: solo el ganador suma +1 victoria.
  /// - Si hubo empate: solo el host suma +1 empate.
  Future<ParkDuelRecord?> recordDuelOutcome({
    required String myPetId,
    required String myPetName,
    required String opponentPetId,
    required String opponentPetName,
    required bool isHost,
    required bool iWon,
    bool isDraw = false,
  }) async {
    final shouldWriteWin = iWon && !isDraw;
    final shouldWriteDraw = isDraw && isHost;
    if (!shouldWriteWin && !shouldWriteDraw) {
      return getRecord(myPetId, opponentPetId, forceRefresh: true);
    }

    final pair = canonicalPair(myPetId, opponentPetId);
    final petAName = pair.firstIsA ? myPetName : opponentPetName;
    final petBName = pair.firstIsA ? opponentPetName : myPetName;
    final incWinsA = shouldWriteWin && pair.firstIsA ? 1 : 0;
    final incWinsB = shouldWriteWin && !pair.firstIsA ? 1 : 0;
    final incDraws = shouldWriteDraw ? 1 : 0;

    if (_firestore != null) {
      final ref = _firestore!.collection('park_duels').doc(pair.pairKey);
      await _firestore!.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists || snap.data() == null) {
          tx.set(ref, {
            'petAId': pair.petAId,
            'petAName': petAName,
            'petBId': pair.petBId,
            'petBName': petBName,
            'winsA': incWinsA,
            'winsB': incWinsB,
            'draws': incDraws,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          });
        } else {
          final data = snap.data()!;
          final curA = (data['winsA'] as num?)?.toInt() ?? 0;
          final curB = (data['winsB'] as num?)?.toInt() ?? 0;
          final curD = (data['draws'] as num?)?.toInt() ?? 0;
          tx.update(ref, {
            'petAName': petAName,
            'petBName': petBName,
            'winsA': curA + incWinsA,
            'winsB': curB + incWinsB,
            'draws': curD + incDraws,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          });
        }
      });
      return getRecord(myPetId, opponentPetId, forceRefresh: true);
    } else {
      final prev = _memoryCache[pair.pairKey];
      final updated = ParkDuelRecord(
        pairKey: pair.pairKey,
        petAId: pair.petAId,
        petAName: petAName,
        petBId: pair.petBId,
        petBName: petBName,
        winsA: (prev?.winsA ?? 0) + incWinsA,
        winsB: (prev?.winsB ?? 0) + incWinsB,
        draws: (prev?.draws ?? 0) + incDraws,
      );
      _memoryCache[pair.pairKey] = updated;
      return updated;
    }
  }
}
