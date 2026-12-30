import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/widgets/garabu_image.dart';
import '../../auth/data/auth_repository.dart';
import '../../canvas/presentation/widgets/eye_widget.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../pet/data/pet_repository.dart';
import '../../pet/domain/pet_model.dart';

/// Renderiza al Garabu del usuario con su cuerpo, ojos, boca y ropa equipada a cualquier escala.
/// Mantiene la proporción exacta 1:1 del Dashboard (referencia 340 px) sin ojos gigantes.
class GarabuPetAvatar extends StatelessWidget {
  final PetModel pet;
  final double size;
  final PetEmotion emotion;
  final bool mouthOpen;
  final bool eyesOpen;
  final Offset lookDirection;

  const GarabuPetAvatar({
    super.key,
    required this.pet,
    required this.size,
    this.emotion = PetEmotion.neutral,
    this.mouthOpen = false,
    this.eyesOpen = true,
    this.lookDirection = Offset.zero,
  });

  @override
  Widget build(BuildContext context) {
    final scaleFactor = size / 340.0;
    final eyeSize = StaticEyeOverlay.proportionalEyeSize(Size(size, size));
    final mouthSize = (size * (32.0 / 340.0)).clamp(4.0, 42.0);
    final cheerEyes = !eyesOpen && emotion == PetEmotion.happy;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GarabuImage(
            imageUrl: pet.bodyImageUrl,
            width: size,
            height: size,
            fit: BoxFit.contain,
          ),
          StaticEyeOverlay(
            position: pet.eyesConfig.leftEye,
            canvasSize: Size(size, size),
            color: Color(pet.eyesConfig.color),
            hasEyelashes: pet.eyesConfig.hasEyelashes,
            isLeft: true,
            eyeSize: eyeSize,
            emotion: emotion,
            isHappy: cheerEyes,
            lookDirection: lookDirection,
          ),
          StaticEyeOverlay(
            position: pet.eyesConfig.rightEye,
            canvasSize: Size(size, size),
            color: Color(pet.eyesConfig.color),
            hasEyelashes: pet.eyesConfig.hasEyelashes,
            isLeft: false,
            eyeSize: eyeSize,
            emotion: emotion,
            isHappy: cheerEyes,
            lookDirection: lookDirection,
          ),
          Positioned(
            left: pet.eyesConfig.resolvedMouth.x * size - (mouthSize / 2),
            top: pet.eyesConfig.resolvedMouth.y * size - (mouthSize * 0.28),
            child: MouthWidget(
              size: mouthSize,
              isOpen: mouthOpen,
              emotion: emotion,
            ),
          ),
          for (final id in pet.resolvedEquippedGarmentIds)
            ...pet.closet.where((g) => g.id == id && g.imageUrl.isNotEmpty).map((garment) {
              return Transform.translate(
                offset: Offset(
                  garment.offsetX * scaleFactor,
                  garment.offsetY * scaleFactor,
                ),
                child: Transform.rotate(
                  angle: garment.rotation,
                  child: Transform.scale(
                    scale: garment.scale,
                    child: GarabuImage(
                      imageUrl: garment.imageUrl,
                      width: size,
                      height: size,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Decodifica en memoria todas las frutas dibujadas de la mascota para 60 FPS sin parpadeo.
Map<String, Uint8List> decodePetFruits(PetModel pet) {
  final out = <String, Uint8List>{};
  for (final entry in pet.drawnFruits.entries) {
    if (entry.value.isNotEmpty) {
      final bytes = decodeDataUri(entry.value);
      if (bytes != null) {
        out[entry.key] = bytes;
      }
    }
  }
  return out;
}

/// Muestra una fruta dibujada por la pareja (o respaldo limpio si aún no existe).
class GarabuFruitSprite extends StatelessWidget {
  final String fruitKey;
  final Map<String, Uint8List> decodedFruits;
  final PetModel pet;
  final double size;

  const GarabuFruitSprite({
    super.key,
    required this.fruitKey,
    required this.decodedFruits,
    required this.pet,
    required this.size,
  });

  static Color colorForKey(String key) {
    switch (key) {
      case 'manzana':
        return const Color(0xFFE53935);
      case 'naranja':
        return const Color(0xFFFB8C00);
      case 'pera':
        return const Color(0xFF7CB342);
      case 'pina':
        return const Color(0xFFFDD835);
      case 'banano':
        return const Color(0xFFFBC02D);
      case 'uva':
        return const Color(0xFF8E24AA);
      case 'agua':
        return const Color(0xFF29B6F6);
      default:
        return GarabuTheme.primaryBrown;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = decodedFruits[fruitKey];
    if (bytes != null) {
      return SizedBox(
        width: size,
        height: size,
        child: Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
      );
    }
    final url = pet.drawnFruits[fruitKey];
    if (url != null && url.isNotEmpty) {
      return GarabuImage(imageUrl: url, width: size, height: size, fit: BoxFit.contain);
    }
    final c = colorForKey(fruitKey);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.2),
        shape: BoxShape.circle,
        border: Border.all(color: c, width: 1.8),
      ),
      child: Icon(
        fruitKey == 'agua' ? Icons.water_drop_rounded : Icons.eco_rounded,
        color: c,
        size: size * 0.55,
      ),
    );
  }
}

/// HUD minimalista superior (solo iconos y números, sin ruido de texto).
class MinigameHudBar extends StatelessWidget {
  final VoidCallback onClose;
  final int score;
  final Widget? centerPill;
  final Widget? extraRight;
  final CoupleModel? couple;
  final String gameKey;

  const MinigameHudBar({
    super.key,
    required this.onClose,
    required this.score,
    this.centerPill,
    this.extraRight,
    this.couple,
    required this.gameKey,
  });

  @override
  Widget build(BuildContext context) {
    final u1 = couple?.user1Name ?? '';
    final u2 = couple?.user2Name ?? '';
    final r1 = couple?.gameRecords['${gameKey}_${couple?.user1Id}'] ?? 0;
    final r2 = couple?.gameRecords['${gameKey}_${couple?.user2Id}'] ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.close_rounded, color: GarabuTheme.deepEspresso),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.92),
                ),
                onPressed: onClose,
              ),
              if (centerPill != null) ...[
                const SizedBox(width: 8),
                centerPill!,
              ],
              const Spacer(),
              if (extraRight != null) ...[
                extraRight!,
                const SizedBox(width: 8),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: GarabuTheme.primaryBrown,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded, color: Color(0xFFFFD54F), size: 17),
                    const SizedBox(width: 4),
                    Text(
                      '$score',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (couple != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.88),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GarabuTheme.warmSand),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.emoji_events_rounded, size: 13, color: Color(0xFFFFA000)),
                    const SizedBox(width: 4),
                    Text(
                      '$u1 $r1 · $u2 $r2',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Rebalanceo económico para recompensas de minijuegos solitarios (8 a 25 monedas).
int balanceSoloGameCoins(int rawCoins) {
  if (rawCoins <= 8) return 8;
  if (rawCoins <= 20) return rawCoins;
  return (16 + min(9, ((rawCoins - 20) / 14.0).round())).clamp(8, 25).toInt();
}

/// Envía recompensas offline/online en segundo plano y muestra de inmediato el modal de fin de partida
/// (evita cualquier congelamiento cuando Firestore tarda o está sin red).
Future<void> finishSoloMinigame({
  required BuildContext context,
  required WidgetRef ref,
  required PetModel pet,
  required CoupleModel? couple,
  required String gameKey,
  required int score,
  required int coins,
  required int exp,
  required VoidCallback onReplay,
}) async {
  final balancedCoins = balanceSoloGameCoins(coins);
  final authUser = ref.read(currentUserProvider);
  final userId = authUser?.id ?? couple?.user1Id;
  final s = ref.read(appStringsProvider);

  // Sincronizar recompensas en segundo plano sin bloquear jamás el diálogo de Game Over
  final offlineNotifier = ValueNotifier<bool>(false);
  bool notifierDisposed = false;
  unawaited(
    ref
        .read(offlineSyncServiceProvider)
        .submitSoloGameReward(
          petRepo: ref.read(petRepositoryProvider),
          lobbyRepo: ref.read(lobbyRepositoryProvider),
          reward: PendingSoloReward(
            petId: pet.id,
            coupleId: couple?.id,
            userId: userId,
            gameKey: gameKey,
            score: score,
            coins: balancedCoins,
            exp: exp,
            createdAt: DateTime.now(),
          ),
        )
        .then((savedOffline) {
      if (!notifierDisposed) offlineNotifier.value = savedOffline;
    }).catchError((_) {}),
  );

  if (!context.mounted) {
    notifierDisposed = true;
    offlineNotifier.dispose();
    return;
  }

  final u1 = couple?.user1Name ?? 'P1';
  final u2 = couple?.user2Name ?? 'P2';
  final rec1 = max(
    couple?.gameRecords['${gameKey}_${couple.user1Id}'] ?? 0,
    userId == couple?.user1Id ? score : 0,
  );
  final rec2 = max(
    couple?.gameRecords['${gameKey}_${couple.user2Id}'] ?? 0,
    userId == couple?.user2Id ? score : 0,
  );

  await showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      backgroundColor: GarabuTheme.paperWhite,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      contentPadding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GarabuPetAvatar(pet: pet, size: 70, emotion: PetEmotion.happy),
          const SizedBox(height: 8),
          Text(
            '$score',
            style: const TextStyle(
              fontSize: 44,
              fontWeight: FontWeight.w900,
              color: GarabuTheme.primaryBrown,
              height: 1.0,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFFD54F)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFA000), size: 19),
                const SizedBox(width: 5),
                Text(
                  '+$balancedCoins',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFE65100),
                  ),
                ),
              ],
            ),
          ),
          if (couple != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: GarabuTheme.warmSand),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.emoji_events_rounded, size: 15, color: Color(0xFFFFA000)),
                  const SizedBox(width: 6),
                  Text(
                    couple.isSoloMode ? '$u1 $rec1' : '$u1 $rec1  ·  $u2 $rec2',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: GarabuTheme.deepEspresso,
                    ),
                  ),
                ],
              ),
            ),
          ],
          ValueListenableBuilder<bool>(
            valueListenable: offlineNotifier,
            builder: (_, savedOffline, __) {
              if (!savedOffline) return const SizedBox.shrink();
              return const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Icon(Icons.cloud_queue_rounded, size: 16, color: Color(0xFF0277BD)),
              );
            },
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  Navigator.of(context).pop();
                },
                icon: const Icon(Icons.home_rounded, size: 18, color: GarabuTheme.deepEspresso),
                label: Text(
                  s.tr('Casa', 'Home'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: GarabuTheme.warmSand),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  onReplay();
                },
                icon: const Icon(Icons.replay_rounded, size: 19),
                label: Text(
                  s.tr('Reintentar', 'Retry'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: GarabuTheme.primaryBrown,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  notifierDisposed = true;
  offlineNotifier.dispose();
}
