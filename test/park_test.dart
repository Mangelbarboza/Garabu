import 'package:flutter_test/flutter_test.dart';
import 'package:garabu/features/park/data/park_socket_service.dart';
import 'package:garabu/features/park/domain/park_pet.dart';

void main() {
  group('Parquecito Comunal Tests', () {
    test('ParkPet camina saltando hacia el destino y se detiene al llegar', () {
      final now = DateTime.now();
      final pet = ParkPet(
        id: 'pet_1',
        name: 'Saguate',
        owners: 'Angel y Nicole',
        level: 4,
        streak: 10,
        isMe: true,
        x: 0.2,
        y: 0.5,
      );

      expect(pet.isMoving, false);
      expect(pet.hopOffsetY, 0.0);

      pet.setDestination(0.7, 0.5);
      expect(pet.isMoving, true);

      pet.step(0.1, now);
      expect(pet.x, greaterThan(0.2));
      expect(pet.facingLeft, false);
      expect(pet.hopOffsetY, lessThan(0.0)); // Saltando hacia arriba

      // Simular pasos hasta llegar al destino
      for (int i = 0; i < 40; i++) {
        pet.step(0.1, now);
      }
      expect(pet.x, closeTo(0.7, 0.01));
      expect(pet.isMoving, false);
      expect(pet.hopOffsetY, 0.0);
    });

    test('ParkPet muestra globo de chat estilo Club Penguin y expira automáticamente', () {
      final t0 = DateTime(2026, 12, 12, 17, 30, 0);
      final pet = ParkPet(
        id: 'pet_2',
        name: 'Michi',
        owners: 'Sofi',
        level: 2,
        streak: 3,
        x: 0.5,
        y: 0.5,
      );

      pet.showChat('¡Hola parque!', now: t0);
      expect(pet.chatText, '¡Hola parque!');

      // A los 3s sigue visible
      pet.step(0.016, t0.add(const Duration(seconds: 3)));
      expect(pet.chatText, '¡Hola parque!');

      // Después de 6s desaparece
      pet.step(0.016, t0.add(const Duration(seconds: 6)));
      expect(pet.chatText, isNull);
    });

    test('Mensajes de despertar del servidor son amigables y en español', () {
      expect(buildParkWakeupMessage(40), contains('puertas'));
      expect(buildParkWakeupMessage(25), contains('pasto'));
      expect(buildParkWakeupMessage(15), contains('fuente'));
      expect(buildParkWakeupMessage(5), contains('casi'));
      expect(buildParkWakeupMessage(0), contains('toques'));
    });

    test('parkWebSocketUriFromHttp convierte https a wss y http a ws', () {
      expect(
        parkWebSocketUriFromHttp('https://garabu-park.onrender.com').toString(),
        'wss://garabu-park.onrender.com/',
      );
      expect(
        parkWebSocketUriFromHttp('http://127.0.0.1:8080').toString(),
        'ws://127.0.0.1:8080/',
      );
    });
  });
}
