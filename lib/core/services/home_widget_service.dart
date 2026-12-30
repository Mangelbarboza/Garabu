import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';
import '../../features/lobby/domain/couple_model.dart';
import '../../features/pet/domain/pet_model.dart';

class HomeWidgetService {
  static const MethodChannel _channel = MethodChannel('com.garabu.app/widget');
  static String? _lastSyncedSig;
  static Uint8List? _lastRenderedAvatarBytes;
  static bool _listenerInitialized = false;
  static final StreamController<String> _actionController =
      StreamController<String>.broadcast();

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Flujo en vivo de acciones tocadas desde el Widget de Android ('draw_note' | 'view_note').
  static Stream<String> get widgetActions {
    _ensureListener();
    return _actionController.stream;
  }

  static void _ensureListener() {
    if (_listenerInitialized || !isSupported) return;
    _listenerInitialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWidgetAction') {
        final action = call.arguments as String?;
        if (action != null && action.isNotEmpty) {
          _actionController.add(action);
        }
      }
    });
  }

  /// Consume una acción pendiente cuando la app se abrió en frío desde el Widget.
  static Future<String?> consumePendingWidgetAction() async {
    if (!isSupported) return null;
    _ensureListener();
    try {
      final action = await _channel.invokeMethod<String>('consumePendingWidgetAction');
      if (action != null && action.isNotEmpty) return action;
    } catch (_) {}
    return null;
  }

  static String _todayIsoDate([DateTime? now]) {
    final t = now ?? DateTime.now();
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  static Uint8List? _decodeBodyPng(String url) {
    if (!url.contains('base64,')) return null;
    try {
      final clean = url.split('base64,').last.replaceAll(RegExp(r'\s+'), '');
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  /// Sincroniza el widget de pantalla de inicio en Android:
  /// muestra únicamente la notita RECIBIDA (vigente <24h) + mini barritas de estado.
  static Future<void> syncPetWidget({
    required PetModel pet,
    required CoupleModel couple,
    String? currentUserId,
    Uint8List? renderedAvatarBytes,
    bool force = false,
  }) async {
    if (!isSupported) return;
    _ensureListener();

    if (renderedAvatarBytes != null && renderedAvatarBytes.isNotEmpty) {
      _lastRenderedAvatarBytes = renderedAvatarBytes;
    }

    final streakLitDate =
        (!couple.isStreakFrozen && couple.hasBothInteractedToday()) ? _todayIsoDate() : '';
    final avatarBytes = _lastRenderedAvatarBytes ?? _decodeBodyPng(pet.bodyImageUrl);
    final hasComposite = _lastRenderedAvatarBytes != null ? 1 : 0;

    final receivedNote = couple.receivedWidgetNoteFor(currentUserId ?? couple.user1Id);
    final noteUrl = receivedNote?['imageDataUrl'] as String?;
    final noteAuthor = (receivedNote?['senderName'] as String?) ?? '';
    final noteCaption = (receivedNote?['caption'] as String?) ?? '';
    final noteUpdatedAt = (receivedNote?['updatedAt'] as String?) ?? '';
    final noteExpiresRaw = receivedNote?['expiresAt'] as String?;
    final noteExpiresAtMs = noteExpiresRaw != null
        ? (DateTime.tryParse(noteExpiresRaw)?.millisecondsSinceEpoch ?? 0)
        : 0;
    final noteBytes = (noteUrl != null && noteUrl.isNotEmpty) ? _decodeBodyPng(noteUrl) : null;

    final sig =
        '${pet.id}|${pet.name}|${couple.streak}|$streakLitDate|${couple.isStreakFrozen}|'
        '${pet.hungerPercent}|${pet.thirstPercent}|${pet.energyPercent}|${pet.happinessPercent}|'
        '${pet.isSleeping}|$hasComposite|${avatarBytes?.length ?? 0}|$noteUpdatedAt|$noteExpiresAtMs|${noteBytes?.length ?? 0}';
    if (!force && sig == _lastSyncedSig) return;
    _lastSyncedSig = sig;

    final uid = currentUserId ?? couple.user1Id;
    final dq = couple.dailyQuestion;
    final dqAnswers = dq?['answers'] as Map<String, dynamic>?;
    final lastDqDate = (dq != null && dqAnswers != null && dqAnswers.keys.any((k) => k != uid))
        ? ((dq['date'] as String?) ?? '')
        : '';
    final lastCustodyAt = (couple.activeCustodyRequest?['requestedAt'] as String?) ?? '';

    try {
      await _channel.invokeMethod<bool>('updateWidget', {
        'petId': pet.id,
        'coupleId': couple.id,
        'userId': uid,
        'petName': pet.name,
        'streak': couple.streak,
        'streakLitDate': streakLitDate,
        'isStreakFrozen': couple.isStreakFrozen,
        'hunger': pet.hungerPercent,
        'thirst': pet.thirstPercent,
        'energy': pet.energyPercent,
        'happiness': pet.happinessPercent,
        'hungerBase': pet.hungerValue,
        'thirstBase': pet.thirstValue,
        'energyBase': pet.energyValue,
        'happinessBase': pet.happinessValue,
        'lastFedAtMs': (pet.lastFedAt ?? pet.createdAt).millisecondsSinceEpoch,
        'lastWateredAtMs': (pet.lastWateredAt ?? pet.createdAt).millisecondsSinceEpoch,
        'lastPettedAtMs': (pet.lastPettedAt ?? pet.createdAt).millisecondsSinceEpoch,
        'sleepStartedAtMs': pet.sleepStartedAt?.millisecondsSinceEpoch ?? 0,
        'lastSleptAtMs': (pet.lastSleptAt ?? pet.createdAt).millisecondsSinceEpoch,
        'isSleeping': pet.isSleeping,
        'imageBytes': avatarBytes,
        'noteImageBytes': noteBytes,
        'noteAuthor': noteAuthor,
        'noteCaption': noteCaption,
        'noteExpiresAtMs': noteExpiresAtMs,
        'clearNote': noteBytes == null,
        'lastSeenNoteAt': noteUpdatedAt,
        'lastSeenLetterId': '',
        'lastSeenDqDate': lastDqDate,
        'lastSeenCustodyAt': lastCustodyAt,
      });
    } catch (_) {}
  }

  /// Limpia por completo el widget de pantalla de inicio (al separarse, ceder custodia o cerrar sesión).
  static Future<void> clearPetWidget() async {
    _lastSyncedSig = null;
    _lastRenderedAvatarBytes = null;
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>('clearWidget');
    } catch (_) {}
  }

  /// Solicita al launcher de Android fijar el widget de Garabu directamente en la pantalla de inicio.
  static Future<bool> requestPinWidget({
    PetModel? pet,
    CoupleModel? couple,
    String? currentUserId,
  }) async {
    if (!isSupported) return false;
    if (pet != null && couple != null) {
      await syncPetWidget(
        pet: pet,
        couple: couple,
        currentUserId: currentUserId,
        force: true,
      );
    }
    try {
      final ok = await _channel.invokeMethod<bool>('requestPinWidget');
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}
