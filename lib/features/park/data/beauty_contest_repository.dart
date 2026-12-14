import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const int kWeeklyContestPrizeCoins = 500;

class WeeklyContestTheme {
  final String id;
  final String titleEs;
  final String titleEn;
  final IconData icon;
  final Color accent;

  const WeeklyContestTheme({
    required this.id,
    required this.titleEs,
    required this.titleEn,
    required this.icon,
    required this.accent,
  });
}

const List<WeeklyContestTheme> kWeeklyContestThemes = [
  WeeklyContestTheme(
    id: 'gala',
    titleEs: 'Gala de Noche',
    titleEn: 'Night Gala',
    icon: Icons.auto_awesome_rounded,
    accent: Color(0xFF7B1FA2),
  ),
  WeeklyContestTheme(
    id: 'halloween',
    titleEs: 'Disfraces & Halloween',
    titleEn: 'Costume & Halloween',
    icon: Icons.nights_stay_rounded,
    accent: Color(0xFFE65100),
  ),
  WeeklyContestTheme(
    id: 'beach',
    titleEs: 'Día de Playa',
    titleEn: 'Beach Day',
    icon: Icons.wb_sunny_rounded,
    accent: Color(0xFF0288D1),
  ),
  WeeklyContestTheme(
    id: 'cozy_winter',
    titleEs: 'Invierno Acogedor',
    titleEn: 'Cozy Winter',
    icon: Icons.ac_unit_rounded,
    accent: Color(0xFF00838F),
  ),
  WeeklyContestTheme(
    id: 'fantasy',
    titleEs: 'Fantasía Mágica',
    titleEn: 'Magic Fantasy',
    icon: Icons.stars_rounded,
    accent: Color(0xFF5E35B1),
  ),
  WeeklyContestTheme(
    id: 'retro',
    titleEs: 'Retro Urbano',
    titleEn: 'Urban Retro',
    icon: Icons.music_note_rounded,
    accent: Color(0xFFD81B60),
  ),
  WeeklyContestTheme(
    id: 'spring',
    titleEs: 'Primavera Floral',
    titleEn: 'Floral Spring',
    icon: Icons.local_florist_rounded,
    accent: Color(0xFF2E7D32),
  ),
  WeeklyContestTheme(
    id: 'pajama',
    titleEs: 'Fiesta de Pijamas',
    titleEn: 'Pajama Party',
    icon: Icons.bedtime_rounded,
    accent: Color(0xFF3949AB),
  ),
];

class ContestEntry {
  final String petId;
  final String petName;
  final String owners;
  final String spriteBase64;
  final int likes;
  final int dislikes;
  final bool prizeClaimed;

  const ContestEntry({
    required this.petId,
    required this.petName,
    required this.owners,
    required this.spriteBase64,
    this.likes = 0,
    this.dislikes = 0,
    this.prizeClaimed = false,
  });

  int get netScore => likes - dislikes;

  factory ContestEntry.fromMap(Map<String, dynamic> map, String docId) {
    return ContestEntry(
      petId: docId,
      petName: (map['petName'] as String?) ?? 'Garabu',
      owners: (map['owners'] as String?) ?? '',
      spriteBase64: (map['spriteBase64'] as String?) ?? '',
      likes: (map['likes'] as num?)?.toInt() ?? 0,
      dislikes: (map['dislikes'] as num?)?.toInt() ?? 0,
      prizeClaimed: map['prizeClaimed'] == true,
    );
  }
}

final beautyContestRepositoryProvider = Provider<BeautyContestRepository>((ref) {
  return BeautyContestRepository();
});

class BeautyContestRepository {
  final FirebaseFirestore? _firestore;

  static final Map<String, Map<String, ContestEntry>> _mockEntries = {};
  static final Map<String, Set<String>> _mockVotes = {};

  BeautyContestRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  static int _isoWeekNumber(DateTime d) {
    final startOfYear = DateTime(d.year, 1, 1);
    final dayOfYear = d.difference(startOfYear).inDays + 1;
    return ((dayOfYear - d.weekday + 10) / 7).floor().clamp(1, 53);
  }

  static String weekIdFor([DateTime? now]) {
    final d = (now ?? DateTime.now()).toUtc();
    final w = _isoWeekNumber(d);
    return '${d.year}-W${w.toString().padLeft(2, '0')}';
  }

  static String previousWeekIdFor([DateTime? now]) {
    final prev = (now ?? DateTime.now()).toUtc().subtract(const Duration(days: 7));
    return weekIdFor(prev);
  }

  static WeeklyContestTheme themeForWeek([DateTime? now]) {
    final d = (now ?? DateTime.now()).toUtc();
    final idx = (_isoWeekNumber(d) + d.year) % kWeeklyContestThemes.length;
    return kWeeklyContestThemes[idx];
  }

  Future<List<ContestEntry>> getEntries(String weekId) async {
    if (_firestore != null) {
      try {
        final snap = await _firestore!
            .collection('beauty_contests')
            .doc(weekId)
            .collection('entries')
            .limit(80)
            .get();
        return snap.docs.map((d) => ContestEntry.fromMap(d.data(), d.id)).toList();
      } catch (_) {
        return const [];
      }
    }
    return (_mockEntries[weekId]?.values ?? const <ContestEntry>[]).toList();
  }

  Future<Set<String>> getMyVotedPetIds(String weekId, String voterUid) async {
    if (_firestore != null) {
      try {
        final snap = await _firestore!
            .collection('beauty_contests')
            .doc(weekId)
            .collection('votes')
            .where('voterUid', isEqualTo: voterUid)
            .limit(80)
            .get();
        return snap.docs
            .map((d) => (d.data()['entryPetId'] as String?) ?? '')
            .where((id) => id.isNotEmpty)
            .toSet();
      } catch (_) {
        return const {};
      }
    }
    return _mockVotes['$weekId|$voterUid'] ?? const {};
  }

  Future<void> submitEntry({
    required String weekId,
    required String petId,
    required String petName,
    required String owners,
    required String spriteBase64,
  }) async {
    if (_firestore != null) {
      final ref = _firestore!
          .collection('beauty_contests')
          .doc(weekId)
          .collection('entries')
          .doc(petId);
      final existing = await ref.get();
      if (existing.exists) {
        await ref.update({
          'petName': petName,
          'owners': owners,
          'spriteBase64': spriteBase64,
          'updatedAt': DateTime.now().toUtc().toIso8601String(),
        });
      } else {
        await ref.set({
          'petId': petId,
          'petName': petName,
          'owners': owners,
          'spriteBase64': spriteBase64,
          'likes': 0,
          'dislikes': 0,
          'prizeClaimed': false,
          'submittedAt': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } else {
      final weekMap = _mockEntries.putIfAbsent(weekId, () => {});
      final prev = weekMap[petId];
      weekMap[petId] = ContestEntry(
        petId: petId,
        petName: petName,
        owners: owners,
        spriteBase64: spriteBase64,
        likes: prev?.likes ?? 0,
        dislikes: prev?.dislikes ?? 0,
        prizeClaimed: prev?.prizeClaimed ?? false,
      );
    }
  }

  Future<void> castVote({
    required String weekId,
    required String entryPetId,
    required String voterUid,
    required bool isLike,
  }) async {
    if (_firestore != null) {
      final voteId = '${entryPetId}__$voterUid';
      final voteRef = _firestore!
          .collection('beauty_contests')
          .doc(weekId)
          .collection('votes')
          .doc(voteId);
      final entryRef = _firestore!
          .collection('beauty_contests')
          .doc(weekId)
          .collection('entries')
          .doc(entryPetId);

      await _firestore!.runTransaction((tx) async {
        final voteSnap = await tx.get(voteRef);
        if (voteSnap.exists) return;
        final entrySnap = await tx.get(entryRef);
        if (!entrySnap.exists || entrySnap.data() == null) return;
        final data = entrySnap.data()!;
        final likes = (data['likes'] as num?)?.toInt() ?? 0;
        final dislikes = (data['dislikes'] as num?)?.toInt() ?? 0;
        tx.set(voteRef, {
          'voterUid': voterUid,
          'entryPetId': entryPetId,
          'isLike': isLike,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        });
        tx.update(entryRef, {
          'likes': isLike ? likes + 1 : likes,
          'dislikes': isLike ? dislikes : dislikes + 1,
        });
      });
    } else {
      final key = '$weekId|$voterUid';
      final set = _mockVotes.putIfAbsent(key, () => {});
      if (set.contains(entryPetId)) return;
      set.add(entryPetId);
      final entry = _mockEntries[weekId]?[entryPetId];
      if (entry != null) {
        _mockEntries[weekId]![entryPetId] = ContestEntry(
          petId: entry.petId,
          petName: entry.petName,
          owners: entry.owners,
          spriteBase64: entry.spriteBase64,
          likes: entry.likes + (isLike ? 1 : 0),
          dislikes: entry.dislikes + (isLike ? 0 : 1),
          prizeClaimed: entry.prizeClaimed,
        );
      }
    }
  }

  /// Devuelve el ganador de la semana anterior (mayor puntaje neto, desempate por likes).
  Future<ContestEntry?> getPreviousWeekWinner([DateTime? now]) async {
    final prevWeek = previousWeekIdFor(now);
    final entries = await getEntries(prevWeek);
    if (entries.isEmpty) return null;
    entries.sort((a, b) {
      final byNet = b.netScore.compareTo(a.netScore);
      if (byNet != 0) return byNet;
      return b.likes.compareTo(a.likes);
    });
    return entries.first;
  }

  Future<bool> markPrizeClaimed(String weekId, String petId) async {
    if (_firestore != null) {
      final ref = _firestore!
          .collection('beauty_contests')
          .doc(weekId)
          .collection('entries')
          .doc(petId);
      bool claimedNow = false;
      await _firestore!.runTransaction((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists || snap.data() == null) return;
        if (snap.data()!['prizeClaimed'] == true) return;
        tx.update(ref, {'prizeClaimed': true});
        claimedNow = true;
      });
      return claimedNow;
    } else {
      final entry = _mockEntries[weekId]?[petId];
      if (entry == null || entry.prizeClaimed) return false;
      _mockEntries[weekId]![petId] = ContestEntry(
        petId: entry.petId,
        petName: entry.petName,
        owners: entry.owners,
        spriteBase64: entry.spriteBase64,
        likes: entry.likes,
        dislikes: entry.dislikes,
        prizeClaimed: true,
      );
      return true;
    }
  }
}
