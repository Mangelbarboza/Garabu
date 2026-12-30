import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../../features/pet/domain/pet_model.dart';
import '../../features/settings/data/notification_settings_provider.dart';
import '../utils/image_utils.dart';

class InAppPetNotification {
  final String title;
  final String body;
  final String? petImageUrl;
  final DateTime timestamp;

  const InAppPetNotification({
    required this.title,
    required this.body,
    this.petImageUrl,
    required this.timestamp,
  });
}

/// Calcula los momentos estimados en los que cada necesidad vital llegará a umbral bajo
/// (o cuando el Garabu ya habrá dormido suficiente al 100%).
Map<String, DateTime?> computeVitalReminderTimes(PetModel pet, {DateTime? now}) {
  final refNow = now ?? DateTime.now();

  DateTime computeDropTime({
    required double currentLevel,
    required double threshold,
    required double fullDecayHours,
    required Duration fallbackMin,
  }) {
    if (currentLevel <= threshold) {
      return refNow.add(fallbackMin);
    }
    final hoursLeft = (currentLevel - threshold) * fullDecayHours;
    final mins = (hoursLeft * 60).round().clamp(5, 24 * 60);
    return refNow.add(Duration(minutes: mins));
  }

  final currentHunger = pet.hungerAt(refNow);
  final currentThirst = pet.thirstAt(refNow);
  final currentEnergy = pet.energyAt(refNow);
  final currentHappiness = pet.happinessAt(refNow);

  final hungerAt = computeDropTime(
    currentLevel: currentHunger,
    threshold: 0.25,
    fullDecayHours: PetModel.kHungerFullDecayHours,
    fallbackMin: const Duration(minutes: 15),
  );

  final thirstAt = computeDropTime(
    currentLevel: currentThirst,
    threshold: 0.25,
    fullDecayHours: PetModel.kThirstFullDecayHours,
    fallbackMin: const Duration(minutes: 18),
  );

  // Energía:
  // - Despierto -> avisa cuando cae al 20% ("se está cayendo de sueño")
  // - Dormido -> 'sleep' es null y 'wakeUp' programa el aviso justo al llegar a 100% ("ya durmió suficiente")
  DateTime? sleepAt;
  DateTime? wakeUpAt;
  if (!pet.isSleeping) {
    sleepAt = computeDropTime(
      currentLevel: currentEnergy,
      threshold: 0.20,
      fullDecayHours: PetModel.kAwakeFullDecayHours,
      fallbackMin: const Duration(minutes: 20),
    );
  } else if (currentEnergy < 0.99) {
    final hoursToFull = (1.0 - currentEnergy) * PetModel.kSleepFullRechargeHours;
    final minsToFull = (hoursToFull * 60).round().clamp(1, 12 * 60);
    wakeUpAt = refNow.add(Duration(minutes: minsToFull));
  }

  final boredomAt = computeDropTime(
    currentLevel: currentHappiness,
    threshold: 0.25,
    fullDecayHours: PetModel.kHappinessFullDecayHours,
    fallbackMin: const Duration(minutes: 25),
  );

  return {
    'hunger': hungerAt,
    'thirst': thirstAt,
    'sleep': sleepAt,
    'wakeUp': wakeUpAt,
    'boredom': boredomAt,
  };
}

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

class NotificationService {
  static const int _idHunger = 101;
  static const int _idThirst = 102;
  static const int _idSleep = 103;
  static const int _idBoredom = 104;
  static const int _idWakeUp = 105;
  static const int _idPartnerBase = 200;

  static const String _channelId = 'garabu_care_chime_v1';
  static const String _channelName = 'Cuidado y Pareja de Garabu';
  static const String _channelDesc =
      'Avisos suaves de las necesidades de tu mascota y actividad de tu pareja.';

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final StreamController<InAppPetNotification> _inAppController =
      StreamController<InAppPetNotification>.broadcast();

  bool _initialized = false;
  int _partnerNotifCounter = 0;

  Stream<InAppPetNotification> get inAppNotifications => _inAppController.stream;

  bool get _supportsLocalNativeNotifications =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    if (!_supportsLocalNativeNotifications) return;

    try {
      tzdata.initializeTimeZones();
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);
      await _plugin.initialize(initSettings);

      final androidPlugin =
          _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();

      // Crear canal con sonido suave personalizado (res/raw/garabu_chime.wav)
      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.defaultImportance,
        sound: RawResourceAndroidNotificationSound('garabu_chime'),
        playSound: true,
      );
      await androidPlugin?.createNotificationChannel(channel);
    } catch (e) {
      debugPrint('Error inicializando notificaciones locales: $e');
    }
  }

  /// Reduce el PNG de la mascota a una miniatura ligera (<= 96px) para evitar
  /// TransactionTooLargeException dentro del Intent de alarmas programadas en Android.
  Uint8List? _shrinkNotifThumbnail(Uint8List? raw) {
    if (raw == null || raw.isEmpty) return null;
    if (raw.length <= 14000) return raw;
    try {
      final decoded = img.decodeImage(raw);
      if (decoded == null) return null;
      final resized = img.copyResize(decoded, width: 96, height: 96, maintainAspect: true);
      final encoded = Uint8List.fromList(img.encodePng(resized, level: 6));
      return encoded.length <= 24000 ? encoded : null;
    } catch (_) {
      return null;
    }
  }

  AndroidNotificationDetails _buildAndroidDetails({
    required Uint8List? petBytes,
    required String body,
  }) {
    final safeBytes = _shrinkNotifThumbnail(petBytes);
    final ByteArrayAndroidBitmap? largeIcon =
        safeBytes != null ? ByteArrayAndroidBitmap(safeBytes) : null;

    return AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      sound: const RawResourceAndroidNotificationSound('garabu_chime'),
      playSound: true,
      largeIcon: largeIcon,
      styleInformation: BigTextStyleInformation(body),
    );
  }

  /// Programa o cancela las notificaciones locales de vitales de la mascota.
  Future<void> syncPetVitalNotifications({
    required PetModel pet,
    required NotificationSettings settings,
  }) async {
    if (!_supportsLocalNativeNotifications) return;
    await initialize();

    final times = computeVitalReminderTimes(pet);
    final petBytes = decodeDataUri(pet.bodyImageUrl);

    await _scheduleOrCancel(
      id: _idHunger,
      enabled: settings.hungerEnabled,
      when: times['hunger'],
      title: pet.name,
      body: 'Tiene hambre, dale una fruta',
      petBytes: petBytes,
    );

    await _scheduleOrCancel(
      id: _idThirst,
      enabled: settings.thirstEnabled,
      when: times['thirst'],
      title: pet.name,
      body: 'Tiene sed, necesita agua fresca',
      petBytes: petBytes,
    );

    await _scheduleOrCancel(
      id: _idSleep,
      enabled: settings.sleepEnabled && !pet.isSleeping,
      when: times['sleep'],
      title: pet.name,
      body: 'Se está cayendo de sueño, apágale la luz para descansar',
      petBytes: petBytes,
    );

    await _scheduleOrCancel(
      id: _idWakeUp,
      enabled: settings.sleepEnabled && pet.isSleeping,
      when: times['wakeUp'],
      title: pet.name,
      body: '¡Ya durmió suficiente! Enciéndele la luz para empezar el día',
      petBytes: petBytes,
    );

    await _scheduleOrCancel(
      id: _idBoredom,
      enabled: settings.boredomEnabled,
      when: times['boredom'],
      title: pet.name,
      body: 'Está aburrido y busca un poco de cariño',
      petBytes: petBytes,
    );
  }

  Future<void> _scheduleOrCancel({
    required int id,
    required bool enabled,
    required DateTime? when,
    required String title,
    required String body,
    required Uint8List? petBytes,
  }) async {
    try {
      await _plugin.cancel(id);
      if (!enabled || when == null) return;

      final scheduled = tz.TZDateTime.from(when, tz.local);
      final now = tz.TZDateTime.now(tz.local);
      if (!scheduled.isAfter(now)) return;

      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduled,
        NotificationDetails(
          android: _buildAndroidDetails(petBytes: petBytes, body: body),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      debugPrint('Error programando notificación $id: $e');
    }
  }

  /// Dispara una notificación minimalista inmediata (nativa en Android + banner in-app).
  Future<void> showImmediateNotification({
    required String title,
    required String body,
    String? petImageUrl,
  }) async {
    _inAppController.add(
      InAppPetNotification(
        title: title,
        body: body,
        petImageUrl: petImageUrl,
        timestamp: DateTime.now(),
      ),
    );

    if (!_supportsLocalNativeNotifications) return;
    await initialize();

    try {
      final petBytes = petImageUrl != null ? decodeDataUri(petImageUrl) : null;
      _partnerNotifCounter = (_partnerNotifCounter + 1) % 50;
      await _plugin.show(
        _idPartnerBase + _partnerNotifCounter,
        title,
        body,
        NotificationDetails(
          android: _buildAndroidDetails(petBytes: petBytes, body: body),
        ),
      );
    } catch (e) {
      debugPrint('Error mostrando notificación inmediata: $e');
    }
  }
}
