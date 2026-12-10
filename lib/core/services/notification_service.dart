import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// Calcula los momentos estimados en los que cada necesidad vital llegará a umbral bajo.
Map<String, DateTime?> computeVitalReminderTimes(PetModel pet, {DateTime? now}) {
  final refNow = now ?? DateTime.now();

  // Hambre decae de 1.0 a 0.0 en 8h -> umbral 25% a las 6h desde lastFedAt
  final hungerBase = pet.lastFedAt ?? pet.createdAt;
  final hungerAt = hungerBase.add(const Duration(hours: 6));

  // Sed decae de 1.0 a 0.0 en 6h -> umbral 25% a las 4h 30m desde lastWateredAt
  final thirstBase = pet.lastWateredAt ?? pet.createdAt;
  final thirstAt = thirstBase.add(const Duration(hours: 4, minutes: 30));

  // Energía: si está dormido no se programa aviso de sueño; si está despierto decae en 22h
  DateTime? sleepAt;
  if (!pet.isSleeping) {
    final wakeTime = pet.lastSleptAt ?? pet.createdAt;
    final hoursUntilTired = ((pet.energyValue - 0.20) * 22.0).clamp(0.5, 22.0);
    sleepAt = wakeTime.add(Duration(minutes: (hoursUntilTired * 60).round()));
  }

  // Aburrimiento / cariño: mínimo 60 minutos desde la última caricia para no ser invasivo
  final petBase = pet.lastPettedAt ?? pet.createdAt;
  final boredomAt = petBase.add(const Duration(hours: 2));

  return {
    'hunger': hungerAt.isAfter(refNow) ? hungerAt : refNow.add(const Duration(minutes: 20)),
    'thirst': thirstAt.isAfter(refNow) ? thirstAt : refNow.add(const Duration(minutes: 25)),
    'sleep': sleepAt == null
        ? null
        : (sleepAt.isAfter(refNow) ? sleepAt : refNow.add(const Duration(minutes: 30))),
    'boredom': boredomAt.isAfter(refNow) ? boredomAt : refNow.add(const Duration(minutes: 45)),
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

  AndroidNotificationDetails _buildAndroidDetails({
    required Uint8List? petBytes,
    required String body,
  }) {
    final ByteArrayAndroidBitmap? largeIcon =
        petBytes != null ? ByteArrayAndroidBitmap(petBytes) : null;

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
      body: 'Tiene sueño, apágale la luz para descansar',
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
