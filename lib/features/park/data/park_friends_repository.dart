import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ParkFriendship {
  final String pairKey;
  final String petAId;
  final String petAName;
  final String petBId;
  final String petBName;
  final String status; // 'pending' | 'accepted'
  final String requestedByPetId;

  const ParkFriendship({
    required this.pairKey,
    required this.petAId,
    required this.petAName,
    required this.petBId,
    required this.petBName,
    required this.status,
    required this.requestedByPetId,
  });

  bool get isAccepted => status == 'accepted';
  bool get isPending => status == 'pending';

  String otherPetId(String myPetId) => myPetId == petAId ? petBId : petAId;
  String otherPetName(String myPetId) => myPetId == petAId ? petBName : petAName;
  bool isIncomingFor(String myPetId) => isPending && requestedByPetId != myPetId;
  bool isOutgoingFor(String myPetId) => isPending && requestedByPetId == myPetId;

  factory ParkFriendship.fromMap(Map<String, dynamic> map, String docId) {
    return ParkFriendship(
      pairKey: docId,
      petAId: (map['petAId'] as String?) ?? '',
      petAName: (map['petAName'] as String?) ?? 'Garabu',
      petBId: (map['petBId'] as String?) ?? '',
      petBName: (map['petBName'] as String?) ?? 'Garabu',
      status: (map['status'] as String?) ?? 'pending',
      requestedByPetId: (map['requestedByPetId'] as String?) ?? '',
    );
  }
}

final parkFriendsRepositoryProvider = Provider<ParkFriendsRepository>((ref) {
  return ParkFriendsRepository();
});

class ParkFriendsRepository {
  final FirebaseFirestore? _firestore;
  static final Map<String, ParkFriendship> _mockStore = {};
  static final StreamController<void> _mockChanges = StreamController<void>.broadcast();

  ParkFriendsRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  /// Stream en tiempo real de todas las amistades y solicitudes de `myPetId`.
  Stream<List<ParkFriendship>> watchFriendships(String myPetId) {
    if (_firestore != null) {
      return _firestore!
          .collection('park_friendships')
          .where('participantPetIds', arrayContains: myPetId)
          .limit(60)
          .snapshots()
          .map(
            (snap) => snap.docs
                .map((d) => ParkFriendship.fromMap(d.data(), d.id))
                .toList(),
          );
    }
    List<ParkFriendship> current() => _mockStore.values
        .where((f) => f.petAId == myPetId || f.petBId == myPetId)
        .toList();
    return Stream<List<ParkFriendship>>.multi((controller) {
      controller.add(current());
      final sub = _mockChanges.stream.listen((_) {
        if (!controller.isClosed) controller.add(current());
      });
      controller.onCancel = sub.cancel;
    });
  }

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

  Future<List<ParkFriendship>> getFriendships(String myPetId) async {
    if (_firestore != null) {
      try {
        final snap = await _firestore!
            .collection('park_friendships')
            .where('participantPetIds', arrayContains: myPetId)
            .limit(60)
            .get();
        return snap.docs
            .map((d) => ParkFriendship.fromMap(d.data(), d.id))
            .toList();
      } catch (_) {
        return const [];
      }
    }
    return _mockStore.values
        .where((f) => f.petAId == myPetId || f.petBId == myPetId)
        .toList();
  }

  Future<ParkFriendship?> getRelation(String myPetId, String otherPetId) async {
    final pair = canonicalPair(myPetId, otherPetId);
    if (_firestore != null) {
      try {
        final doc = await _firestore!.collection('park_friendships').doc(pair.pairKey).get();
        if (!doc.exists || doc.data() == null) return null;
        return ParkFriendship.fromMap(doc.data()!, doc.id);
      } catch (_) {
        return null;
      }
    }
    return _mockStore[pair.pairKey];
  }

  Future<ParkFriendship> sendOrAcceptFriendRequest({
    required String myPetId,
    required String myPetName,
    required String targetPetId,
    required String targetPetName,
  }) async {
    if (myPetId == targetPetId) {
      throw ArgumentError('No puedes agregarte a ti mismo como amigo.');
    }
    final pair = canonicalPair(myPetId, targetPetId);
    final petAName = pair.firstIsA ? myPetName : targetPetName;
    final petBName = pair.firstIsA ? targetPetName : myPetName;

    if (_firestore != null) {
      final docRef = _firestore!.collection('park_friendships').doc(pair.pairKey);
      return _firestore!.runTransaction<ParkFriendship>((tx) async {
        final snap = await tx.get(docRef);
        final existing = (snap.exists && snap.data() != null)
            ? ParkFriendship.fromMap(snap.data()!, snap.id)
            : null;
        final nextStatus =
            (existing != null && existing.isPending && existing.requestedByPetId != myPetId)
                ? 'accepted'
                : (existing?.status ?? 'pending');
        final data = {
          'petAId': pair.petAId,
          'petAName': petAName,
          'petBId': pair.petBId,
          'petBName': petBName,
          'participantPetIds': [pair.petAId, pair.petBId],
          'status': nextStatus,
          'requestedByPetId': existing?.requestedByPetId ?? myPetId,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        };
        tx.set(docRef, data);
        return ParkFriendship.fromMap(data, pair.pairKey);
      });
    } else {
      final existing = _mockStore[pair.pairKey];
      final nextStatus =
          (existing != null && existing.isPending && existing.requestedByPetId != myPetId)
              ? 'accepted'
              : (existing?.status ?? 'pending');
      final data = {
        'petAId': pair.petAId,
        'petAName': petAName,
        'petBId': pair.petBId,
        'petBName': petBName,
        'participantPetIds': [pair.petAId, pair.petBId],
        'status': nextStatus,
        'requestedByPetId': existing?.requestedByPetId ?? myPetId,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };
      _mockStore[pair.pairKey] = ParkFriendship.fromMap(data, pair.pairKey);
      _mockChanges.add(null);
      return ParkFriendship.fromMap(data, pair.pairKey);
    }
  }

  Future<void> acceptRequest(String pairKey) async {
    if (_firestore != null) {
      await _firestore!.collection('park_friendships').doc(pairKey).update({
        'status': 'accepted',
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
    } else {
      final prev = _mockStore[pairKey];
      if (prev != null) {
        _mockStore[pairKey] = ParkFriendship(
          pairKey: prev.pairKey,
          petAId: prev.petAId,
          petAName: prev.petAName,
          petBId: prev.petBId,
          petBName: prev.petBName,
          status: 'accepted',
          requestedByPetId: prev.requestedByPetId,
        );
        _mockChanges.add(null);
      }
    }
  }

  Future<void> removeFriendship(String pairKey) async {
    if (_firestore != null) {
      await _firestore!.collection('park_friendships').doc(pairKey).delete();
    } else {
      _mockStore.remove(pairKey);
      _mockChanges.add(null);
    }
  }
}
