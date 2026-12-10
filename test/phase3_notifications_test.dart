import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/core/services/notification_service.dart';
import 'package:garabu/features/pet/domain/pet_model.dart';
import 'package:garabu/features/settings/data/audio_settings_provider.dart';
import 'package:garabu/features/settings/data/notification_settings_provider.dart';

void main() {
  group('Fase 3 — Notificaciones y Preferencias', () {
    test('NotificationSettings serializa y deserializa todos los toggles', () {
      const settings = NotificationSettings(
        hungerEnabled: true,
        thirstEnabled: false,
        sleepEnabled: true,
        boredomEnabled: false,
        lettersEnabled: true,
        coupleGamesEnabled: false,
        partnerActivityEnabled: true,
      );

      final decoded = NotificationSettings.fromMap(settings.toMap());
      expect(decoded.hungerEnabled, true);
      expect(decoded.thirstEnabled, false);
      expect(decoded.sleepEnabled, true);
      expect(decoded.boredomEnabled, false);
      expect(decoded.lettersEnabled, true);
      expect(decoded.coupleGamesEnabled, false);
      expect(decoded.partnerActivityEnabled, true);
    });

    test('computeVitalReminderTimes calcula tiempos futuros y omite sueño si ya duerme', () {
      final now = DateTime(2026, 12, 10, 10, 0);
      final awakePet = PetModel(
        id: 'p1',
        coupleId: 'c1',
        name: 'Garabu',
        bodyImageUrl: '',
        eyesConfig: const EyesConfig(
          leftEye: RelativePoint(x: 0.4, y: 0.4),
          rightEye: RelativePoint(x: 0.6, y: 0.4),
        ),
        isSleeping: false,
        energyValue: 1.0,
        lastFedAt: now,
        lastWateredAt: now,
        lastSleptAt: now,
        lastPettedAt: now,
        createdAt: now,
        updatedAt: now,
      );

      final awakeTimes = computeVitalReminderTimes(awakePet, now: now);
      expect(awakeTimes['hunger']!.isAfter(now), true);
      expect(awakeTimes['thirst']!.isAfter(now), true);
      expect(awakeTimes['sleep']!.isAfter(now), true);
      expect(awakeTimes['boredom']!.isAfter(now), true);

      final sleepingPet = awakePet.copyWith(isSleeping: true, energyValue: 0.40, sleepStartedAt: now);
      final sleepingTimes = computeVitalReminderTimes(sleepingPet, now: now);
      expect(sleepingTimes['sleep'], isNull);
      expect(sleepingTimes['wakeUp'], isNotNull);
      expect(sleepingTimes['wakeUp']!.isAfter(now), true);
    });

    test('AudioSettingsState serializa volumenes, mute y vibracion sutil', () {
      const state = AudioSettingsState(
        musicVolume: 0.5,
        soundVolume: 0.75,
        isMusicMuted: false,
        isSoundMuted: true,
        hapticsEnabled: false,
      );
      final decoded = AudioSettingsState.fromMap(state.toMap());
      expect(decoded.musicVolume, 0.5);
      expect(decoded.soundVolume, 0.75);
      expect(decoded.effectiveMusicVolume, 0.5);
      expect(decoded.effectiveSoundVolume, 0.0);
      expect(decoded.hapticsEnabled, false);
    });
  });
}
