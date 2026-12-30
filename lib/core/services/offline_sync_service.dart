import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/canvas/presentation/fruit_canvas_screen.dart';
import '../../features/lobby/data/lobby_repository.dart';
import '../../features/pet/data/pet_repository.dart';
import '../../features/pet/domain/pet_model.dart';

const List<String> kRequiredFruitGameKeys = [
  'banano',
  'manzana',
  'pera',
  'naranja',
  'uva',
  'pina',
];

const List<String> kSuikaOrderedItemKeys = [
  'uva',
  'manzana',
  'pera',
  'naranja',
  'banano',
  'pina',
  'agua',
];

/// Devuelve las frutas que aún no han sido dibujadas por la pareja en el mercado.
List<FruitInfo> getMissingFruitsForGame(PetModel pet, {bool includeWater = false}) {
  final requiredKeys = includeWater
      ? [...kRequiredFruitGameKeys, 'agua']
      : kRequiredFruitGameKeys;
  return kAvailableFruits.where((f) {
    if (!requiredKeys.contains(f.key)) return false;
    final url = pet.drawnFruits[f.key];
    return url == null || url.trim().isEmpty;
  }).toList();
}

class PendingSoloReward {
  final String petId;
  final String? coupleId;
  final String? userId;
  final String gameKey;
  final int score;
  final String? extraRecordKey;
  final int? extraRecordValue;
  final int coins;
  final int exp;
  final DateTime createdAt;

  const PendingSoloReward({
    required this.petId,
    this.coupleId,
    this.userId,
    required this.gameKey,
    required this.score,
    this.extraRecordKey,
    this.extraRecordValue,
    required this.coins,
    required this.exp,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'petId': petId,
        'coupleId': coupleId,
        'userId': userId,
        'gameKey': gameKey,
        'score': score,
        'extraRecordKey': extraRecordKey,
        'extraRecordValue': extraRecordValue,
        'coins': coins,
        'exp': exp,
        'createdAt': createdAt.toIso8601String(),
      };

  factory PendingSoloReward.fromMap(Map<String, dynamic> map) {
    return PendingSoloReward(
      petId: map['petId'] as String? ?? '',
      coupleId: map['coupleId'] as String?,
      userId: map['userId'] as String?,
      gameKey: map['gameKey'] as String? ?? '',
      score: (map['score'] as num?)?.toInt() ?? 0,
      extraRecordKey: map['extraRecordKey'] as String?,
      extraRecordValue: (map['extraRecordValue'] as num?)?.toInt(),
      coins: (map['coins'] as num?)?.toInt() ?? 0,
      exp: (map['exp'] as num?)?.toInt() ?? 0,
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

final offlineSyncServiceProvider = Provider<OfflineSyncService>((ref) {
  return OfflineSyncService();
});

final connectivityStatusProvider = StreamProvider<bool>((ref) {
  final service = ref.watch(offlineSyncServiceProvider);
  return service.onlineStatusStream;
});

class OfflineSyncService {
  static const String _pendingRewardsKey = 'garabu_pending_solo_rewards_v1';

  final Connectivity _connectivity;

  OfflineSyncService({Connectivity? connectivity})
      : _connectivity = connectivity ?? Connectivity();

  bool _isConnectedResult(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  Stream<bool> get onlineStatusStream async* {
    if (kIsWeb) {
      yield true;
      return;
    }
    yield await checkIsOnline();
    try {
      await for (final results in _connectivity.onConnectivityChanged) {
        yield _isConnectedResult(results);
      }
    } catch (_) {
      yield true;
    }
  }

  Future<bool> checkIsOnline() async {
    if (kIsWeb) return true;
    try {
      final results = await _connectivity.checkConnectivity();
      return _isConnectedResult(results);
    } catch (_) {
      // En entorno de tests unitarios sin canal nativo asumimos conexión activa
      return true;
    }
  }

  Future<List<PendingSoloReward>> loadPendingRewards() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingRewardsKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(PendingSoloReward.fromMap)
          .toList();
    } catch (e) {
      debugPrint('Error leyendo recompensas offline: $e');
      return [];
    }
  }

  Future<void> _savePendingRewards(List<PendingSoloReward> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (list.isEmpty) {
        await prefs.remove(_pendingRewardsKey);
      } else {
        await prefs.setString(
          _pendingRewardsKey,
          jsonEncode(list.map((e) => e.toMap()).toList()),
        );
      }
    } catch (e) {
      debugPrint('Error guardando recompensas offline: $e');
    }
  }

  static bool _isSyncing = false;

  Future<void> enqueueReward(PendingSoloReward reward) async {
    final current = await loadPendingRewards();
    current.add(reward);
    await _savePendingRewards(current);
  }

  /// Guarda las recompensas de un minijuego solitario o práctica offline.
  /// Devuelve `true` si se guardó en cola sin conexión, o `false` si se sincronizó al instante.
  Future<bool> submitSoloGameReward({
    required PetRepository petRepo,
    required LobbyRepository lobbyRepo,
    required PendingSoloReward reward,
  }) async {
    final isOnline = await checkIsOnline();
    if (!isOnline) {
      await enqueueReward(reward);
      return true;
    }

    // Paso 1: acreditar monedas + EXP primero (si esto tiene éxito, JAMÁS volver a encolar monedas)
    try {
      await petRepo
          .applyMinigameOutcome(
            petId: reward.petId,
            coinsDelta: reward.coins,
            expDelta: reward.exp,
          )
          .timeout(const Duration(seconds: 6));
    } catch (e) {
      debugPrint('Fallo al acreditar monedas en nube, guardando offline: $e');
      await enqueueReward(reward);
      return true;
    }

    // Paso 2: récords best-effort (si falla, no duplica monedas)
    try {
      if (reward.coupleId != null && reward.userId != null) {
        await lobbyRepo
            .recordGameScore(
              coupleId: reward.coupleId!,
              gameKey: reward.gameKey,
              userId: reward.userId!,
              score: reward.score,
            )
            .timeout(const Duration(seconds: 5));
        if (reward.extraRecordKey != null && reward.extraRecordValue != null) {
          await lobbyRepo
              .recordGameScore(
                coupleId: reward.coupleId!,
                gameKey: reward.extraRecordKey!,
                userId: reward.userId!,
                score: reward.extraRecordValue!,
              )
              .timeout(const Duration(seconds: 5));
        }
      }
    } catch (e) {
      debugPrint('Aviso guardando récord de juego: $e');
    }
    return false;
  }

  /// Sincroniza todas las recompensas pendientes acumuladas sin conexión (protegido con mutex).
  /// Devuelve la cantidad total de monedas sincronizadas.
  Future<int> syncPendingRewards({
    required PetRepository petRepo,
    required LobbyRepository lobbyRepo,
  }) async {
    if (_isSyncing) return 0;
    final isOnline = await checkIsOnline();
    if (!isOnline) return 0;

    _isSyncing = true;
    try {
      final pending = await loadPendingRewards();
      if (pending.isEmpty) return 0;

      int syncedCoins = 0;
      final syncedTimestamps = <String>{};

      for (final reward in pending) {
        try {
          await petRepo
              .applyMinigameOutcome(
                petId: reward.petId,
                coinsDelta: reward.coins,
                expDelta: reward.exp,
              )
              .timeout(const Duration(seconds: 6));
          syncedCoins += reward.coins;
          syncedTimestamps.add(reward.createdAt.toIso8601String());

          // Récords best-effort (ya acreditadas las monedas)
          if (reward.coupleId != null && reward.userId != null) {
            try {
              await lobbyRepo.recordGameScore(
                coupleId: reward.coupleId!,
                gameKey: reward.gameKey,
                userId: reward.userId!,
                score: reward.score,
              );
              if (reward.extraRecordKey != null && reward.extraRecordValue != null) {
                await lobbyRepo.recordGameScore(
                  coupleId: reward.coupleId!,
                  gameKey: reward.extraRecordKey!,
                  userId: reward.userId!,
                  score: reward.extraRecordValue!,
                );
              }
            } catch (_) {}
          }
        } catch (e) {
          debugPrint('No se pudo sincronizar recompensa pendiente: $e');
        }
      }

      // Re-leer la cola actual para no borrar recompensas nuevas encoladas mientras sincronizábamos
      final latestQueue = await loadPendingRewards();
      final remaining = latestQueue
          .where((r) => !syncedTimestamps.contains(r.createdAt.toIso8601String()))
          .toList();
      await _savePendingRewards(remaining);
      return syncedCoins;
    } finally {
      _isSyncing = false;
    }
  }
}
