import 'dart:convert';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';
import '../../features/lobby/domain/couple_model.dart';
import '../../features/pet/domain/pet_model.dart';

class HomeWidgetService {
  static const MethodChannel _channel = MethodChannel('com.garabu.app/widget');
  static String? _lastSyncedSig;
  static Uint8List? _lastRenderedAvatarBytes;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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

  /// Sincroniza el estado actual de Garabu (incluyendo retrato completo con rostro y ropa)
  /// con el widget de pantalla de inicio en Android.
  static Future<void> syncPetWidget({
    required PetModel pet,
    required CoupleModel couple,
    Uint8List? renderedAvatarBytes,
    bool force = false,
  }) async {
    if (!isSupported) return;

    if (renderedAvatarBytes != null && renderedAvatarBytes.isNotEmpty) {
      _lastRenderedAvatarBytes = renderedAvatarBytes;
    }

    final streakLitDate =
        (!couple.isStreakFrozen && couple.hasBothInteractedToday()) ? _todayIsoDate() : '';
    final avatarBytes = _lastRenderedAvatarBytes ?? _decodeBodyPng(pet.bodyImageUrl);
    final hasComposite = _lastRenderedAvatarBytes != null ? 1 : 0;

    final noteMap = couple.widgetNote;
    final noteUrl = noteMap?['imageDataUrl'] as String?;
    final noteAuthor = (noteMap?['senderName'] as String?) ?? '';
    final noteCaption = (noteMap?['caption'] as String?) ?? '';
    final noteUpdatedAt = (noteMap?['updatedAt'] as String?) ?? '';
    final noteBytes = (noteUrl != null && noteUrl.isNotEmpty) ? _decodeBodyPng(noteUrl) : null;

    final sig =
        '${pet.id}|${pet.name}|${couple.streak}|$streakLitDate|${couple.isStreakFrozen}|'
        '${pet.hungerPercent}|${pet.thirstPercent}|${pet.energyPercent}|${pet.happinessPercent}|'
        '${pet.isSleeping}|$hasComposite|${avatarBytes?.length ?? 0}|$noteUpdatedAt|${noteBytes?.length ?? 0}';
    if (!force && sig == _lastSyncedSig) return;
    _lastSyncedSig = sig;

    try {
      await _channel.invokeMethod<bool>('updateWidget', {
        'petName': pet.name,
        'streak': couple.streak,
        'streakLitDate': streakLitDate,
        'isStreakFrozen': couple.isStreakFrozen,
        'hunger': pet.hungerPercent,
        'thirst': pet.thirstPercent,
        'energy': pet.energyPercent,
        'happiness': pet.happinessPercent,
        'isSleeping': pet.isSleeping,
        'imageBytes': avatarBytes,
        'noteImageBytes': noteBytes,
        'noteAuthor': noteAuthor,
        'noteCaption': noteCaption,
        'clearNote': noteBytes == null,
      });
    } catch (_) {}
  }

  /// Solicita al launcher de Android fijar el widget de Garabu directamente en la pantalla de inicio.
  static Future<bool> requestPinWidget({
    PetModel? pet,
    CoupleModel? couple,
  }) async {
    if (!isSupported) return false;
    if (pet != null && couple != null) {
      await syncPetWidget(pet: pet, couple: couple, force: true);
    }
    try {
      final ok = await _channel.invokeMethod<bool>('requestPinWidget');
      return ok == true;
    } catch (_) {
      return false;
    }
  }
}
