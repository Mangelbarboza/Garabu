import 'dart:convert';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/services.dart';
import '../../features/lobby/domain/couple_model.dart';
import '../../features/pet/domain/pet_model.dart';

class HomeWidgetService {
  static const MethodChannel _channel = MethodChannel('com.garabu.app/widget');
  static String? _lastSyncedSig;

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Uint8List? _decodeBodyPng(String url) {
    if (!url.contains('base64,')) return null;
    try {
      final clean = url.split('base64,').last.replaceAll(RegExp(r'\s+'), '');
      return base64Decode(clean);
    } catch (_) {
      return null;
    }
  }

  /// Sincroniza el estado actual de Garabu con el widget de pantalla de inicio en Android.
  static Future<void> syncPetWidget({
    required PetModel pet,
    required CoupleModel couple,
    bool force = false,
  }) async {
    if (!isSupported) return;
    final sig =
        '${pet.id}|${pet.name}|${couple.streak}|${pet.hungerPercent}|${pet.thirstPercent}|${pet.energyPercent}|${pet.happinessPercent}|${pet.isSleeping}|${pet.bodyImageUrl.length}';
    if (!force && sig == _lastSyncedSig) return;
    _lastSyncedSig = sig;

    try {
      await _channel.invokeMethod<bool>('updateWidget', {
        'petName': pet.name,
        'streak': couple.streak,
        'hunger': pet.hungerPercent,
        'thirst': pet.thirstPercent,
        'energy': pet.energyPercent,
        'happiness': pet.happinessPercent,
        'isSleeping': pet.isSleeping,
        'imageBytes': _decodeBodyPng(pet.bodyImageUrl),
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
