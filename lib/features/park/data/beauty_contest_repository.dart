import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const int kWeeklyContestPrizeCoins = 5000;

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

/// Configuración administrable en vivo desde la Consola Admin (`admin_config/contest`).
class ContestAdminConfig {
  final String mode; // 'auto' | 'force_open' | 'force_closed'
  final String? overrideContestId;
  final String? overrideThemeId;
  final String? customThemeTitle;
  final String? nextThemeId;
  final int prizeCoins;

  const ContestAdminConfig({
    this.mode = 'auto',
    this.overrideContestId,
    this.overrideThemeId,
    this.customThemeTitle,
    this.nextThemeId,
    this.prizeCoins = kWeeklyContestPrizeCoins,
  });

  factory ContestAdminConfig.fromMap(Map<String, dynamic> map) {
    return ContestAdminConfig(
      mode: (map['mode'] as String?) ?? 'auto',
      overrideContestId: map['overrideContestId'] as String?,
      overrideThemeId: map['overrideThemeId'] as String?,
      customThemeTitle: map['customThemeTitle'] as String?,
      nextThemeId: map['nextThemeId'] as String?,
      prizeCoins: (map['prizeCoins'] as num?)?.toInt() ?? kWeeklyContestPrizeCoins,
    );
  }

  Map<String, dynamic> toMap() => {
        'mode': mode,
        'overrideContestId': overrideContestId,
        'overrideThemeId': overrideThemeId,
        'customThemeTitle': customThemeTitle,
        'nextThemeId': nextThemeId,
        'prizeCoins': prizeCoins,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      };
}

class ContestScheduleStatus {
  final bool isOpen;
  final Duration remaining;
  final DateTime nextTransitionAt;

  const ContestScheduleStatus({
    required this.isOpen,
    required this.remaining,
    required this.nextTransitionAt,
  });
}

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
  static ContestAdminConfig _mockAdminConfig = const ContestAdminConfig();

  BeautyContestRepository()
      : _firestore = Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null;

  /// Hora oficial global del concurso (UTC-6 fija) para que todos los países
  /// abran, cierren y cobren en el mismo instante sin desfases ni trucos de zona horaria.
  static DateTime _contestClock([DateTime? now]) {
    final utc = (now ?? DateTime.now()).toUtc();
    return utc.subtract(const Duration(hours: 6));
  }

  /// Fecha del lunes de esa semana en formato `YYYY-MM-DD`:
  /// nunca se parte a mitad de semana en Año Nuevo (ej. 28 dic -> 3 ene comparten `2026-12-28`).
  static String weekIdFor([DateTime? now]) {
    final d = _contestClock(now);
    final monday = DateTime.utc(d.year, d.month, d.day - (d.weekday - DateTime.monday));
    return '${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
  }

  static String previousWeekIdFor([DateTime? now]) {
    final prev = (now ?? DateTime.now()).toUtc().subtract(const Duration(days: 7));
    return weekIdFor(prev);
  }

  static WeeklyContestTheme themeForWeek([DateTime? now, String? overrideThemeId]) {
    if (overrideThemeId != null && overrideThemeId.isNotEmpty) {
      for (final t in kWeeklyContestThemes) {
        if (t.id == overrideThemeId) return t;
      }
    }
    final d = _contestClock(now);
    final monday = DateTime.utc(d.year, d.month, d.day - (d.weekday - DateTime.monday));
    final weekOrdinal = monday.millisecondsSinceEpoch ~/ (7 * 86400 * 1000);
    final idx = weekOrdinal.abs() % kWeeklyContestThemes.length;
    return kWeeklyContestThemes[idx];
  }

  /// Calendario semanal oficial (en hora fija UTC-6):
  /// - Abierto: Lunes 7:00 AM -> Domingo 7:00 PM (19:00)
  /// - Pausa / Cierre: Domingo 7:00 PM -> Lunes 7:00 AM
  static ContestScheduleStatus computeScheduleStatus({
    DateTime? now,
    ContestAdminConfig config = const ContestAdminConfig(),
  }) {
    final t = _contestClock(now);
    final daysSinceMonday = t.weekday - DateTime.monday;
    final mondayOpen = DateTime.utc(t.year, t.month, t.day - daysSinceMonday, 7, 0);
    final sundayClose = mondayOpen.add(const Duration(days: 6, hours: 12)); // Domingo 19:00
    final nextMondayOpen = mondayOpen.add(const Duration(days: 7)); // Próximo lunes 07:00

    bool autoOpen;
    DateTime nextTransition;
    if (t.isBefore(mondayOpen)) {
      autoOpen = false;
      nextTransition = mondayOpen;
    } else if (t.isBefore(sundayClose)) {
      autoOpen = true;
      nextTransition = sundayClose;
    } else {
      autoOpen = false;
      nextTransition = nextMondayOpen;
    }

    final isOpen = config.mode == 'force_open'
        ? true
        : (config.mode == 'force_closed' ? false : autoOpen);
    final rem = nextTransition.difference(t);
    return ContestScheduleStatus(
      isOpen: isOpen,
      remaining: rem.isNegative ? Duration.zero : rem,
      nextTransitionAt: nextTransition.add(const Duration(hours: 6)).toLocal(),
    );
  }

  static String formatCountdown(Duration d) {
    final totalSecs = max(0, d.inSeconds);
    final days = totalSecs ~/ 86400;
    final hours = (totalSecs % 86400) ~/ 3600;
    final mins = (totalSecs % 3600) ~/ 60;
    final secs = totalSecs % 60;
    if (days > 0) {
      return '${days}d ${hours}h ${mins}m';
    }
    return '${hours.toString().padLeft(2, '0')}:'
        '${mins.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  Future<ContestAdminConfig> getAdminConfig() async {
    if (_firestore != null) {
      try {
        final doc = await _firestore!.collection('admin_config').doc('contest').get();
        if (doc.exists && doc.data() != null) {
          return ContestAdminConfig.fromMap(doc.data()!);
        }
      } catch (_) {}
      return const ContestAdminConfig();
    }
    return _mockAdminConfig;
  }

  Future<void> saveAdminConfig(ContestAdminConfig config) async {
    if (_firestore != null) {
      await _firestore!
          .collection('admin_config')
          .doc('contest')
          .set(config.toMap(), SetOptions(merge: true));
    } else {
      _mockAdminConfig = config;
    }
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
      await _firestore!.runTransaction((tx) async {
        final existing = await tx.get(ref);
        if (existing.exists) {
          tx.update(ref, {
            'petName': petName,
            'owners': owners,
            'spriteBase64': spriteBase64,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
          });
        } else {
          tx.set(ref, {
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
      });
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

  /// Calcula todos los ganadores del concurso aplicando desempate limpio:
  /// 1) Más likes primero.
  /// 2) En empate de likes, menos dislikes (mayor puntuación neta).
  /// 3) Si 2 o más empatan en AMBOS (likes y dislikes), todos son co-ganadores y cada uno cobra el premio.
  static List<ContestEntry> computeWinners(List<ContestEntry> entries) {
    if (entries.isEmpty) return const [];
    final sorted = List<ContestEntry>.from(entries)
      ..sort((a, b) {
        final byLikes = b.likes.compareTo(a.likes);
        if (byLikes != 0) return byLikes;
        final byDislikes = a.dislikes.compareTo(b.dislikes);
        if (byDislikes != 0) return byDislikes;
        return a.petId.compareTo(b.petId);
      });
    final top = sorted.first;
    return sorted
        .where((e) => e.likes == top.likes && e.dislikes == top.dislikes)
        .toList();
  }

  Future<List<ContestEntry>> getPreviousWeekWinners([DateTime? now]) async {
    final prevWeek = previousWeekIdFor(now);
    final entries = await getEntries(prevWeek);
    return computeWinners(entries);
  }

  Future<ContestEntry?> getPreviousWeekWinner([DateTime? now]) async {
    final winners = await getPreviousWeekWinners(now);
    return winners.isNotEmpty ? winners.first : null;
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
