import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'core/l10n/app_strings.dart';
import 'core/services/audio_service.dart';
import 'core/theme/garabu_theme.dart';
import 'core/widgets/garabu_chaos_overlay.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/auth_screen.dart';
import 'features/canvas/presentation/body_canvas_screen.dart';
import 'features/canvas/presentation/clothes_canvas_screen.dart';
import 'features/canvas/presentation/pet_naming_dialog.dart';
import 'features/dashboard/presentation/dashboard_screen.dart';
import 'features/lobby/data/lobby_repository.dart';
import 'features/lobby/presentation/lobby_screen.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Bloquea orientación vertical y activa pantalla completa inmersiva en móvil
  if (!kIsWeb) {
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } catch (e) {
      debugPrint('Error configurando orientación/pantalla completa: $e');
    }
  }

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (_) {}
    if (kIsWeb) {
      await FirebaseAuth.instance.setPersistence(Persistence.LOCAL);
    }
  } catch (e) {
    debugPrint('Error al inicializar Firebase: $e');
  }

  runApp(
    const ProviderScope(
      child: GarabuApp(),
    ),
  );
}

class GarabuApp extends ConsumerStatefulWidget {
  const GarabuApp({super.key});

  @override
  ConsumerState<GarabuApp> createState() => _GarabuAppState();
}

class _GarabuAppState extends ConsumerState<GarabuApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(audioServiceProvider).ensureBgmStarted();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResumed = state == AppLifecycleState.resumed;
    ref.read(audioServiceProvider).onAppLifecycleChanged(isResumed);
    if (isResumed && !kIsWeb) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        ref.read(audioServiceProvider).ensureBgmStarted();
      },
      child: MaterialApp(
        title: 'Garabu',
        debugShowCheckedModeBanner: false,
        locale: s.locale,
        theme: GarabuTheme.lightTheme,
        builder: (context, child) {
          if (child == null) return const SizedBox.shrink();
          final wrappedChild = GarabuChaosOverlay(child: child);
          final media = MediaQuery.of(context);
          final size = media.size;
          final bool needsPortraitFrame =
              size.width > size.height || size.width > 500;
          if (!needsPortraitFrame) {
            return wrappedChild;
          }
          final double targetWidth =
              (size.height * 0.48).clamp(360.0, 440.0).clamp(0.0, size.width);
          final double targetHeight = size.height;
          return ColoredBox(
            color: const Color(0xFFEDE4D8),
            child: Center(
              child: Container(
                width: targetWidth,
                height: targetHeight,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: GarabuTheme.background,
                  boxShadow: [
                    BoxShadow(
                      color: GarabuTheme.deepEspresso.withValues(alpha: 0.16),
                      blurRadius: 28,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: MediaQuery(
                  data: media.copyWith(size: Size(targetWidth, targetHeight)),
                  child: wrappedChild,
                ),
              ),
            ),
          );
        },
        home: const AppRouter(),
      ),
    );
  }
}

class AppRouter extends ConsumerWidget {
  const AppRouter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    return authState.when(
      loading: () => const Scaffold(
        backgroundColor: GarabuTheme.background,
        body: Center(
          child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
        ),
      ),
      error: (e, _) => Scaffold(
        body: Center(child: Text('Error de autenticación: $e')),
      ),
      data: (user) {
        if (user == null) {
          return const AuthScreen();
        }

        // Si el usuario no tiene pareja vinculada, va directo al Lobby
        if (user.coupleId == null) {
          return const LobbyScreen();
        }

        // Si tiene un coupleId, escuchamos el estado de la pareja
        final coupleAsync = ref.watch(currentCoupleProvider(user.coupleId!));
        return coupleAsync.when(
          loading: () => const Scaffold(
            backgroundColor: GarabuTheme.background,
            body: Center(
              child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
            ),
          ),
          error: (e, _) => const LobbyScreen(),
          data: (couple) {
            if (couple == null) {
              return const LobbyScreen();
            }
            if (couple.status == 'waiting_partner') {
              return LobbyScreen(initialWaitingCouple: couple);
            }

            // Si el usuario perdió acceso (custodia transferida, desvinculado o visita de 24h expirada)
            if (!couple.hasAccessForUser(user.id)) {
              Future.microtask(() {
                ref.read(authRepositoryProvider).clearUserCoupleId(user.id);
              });
              return const LobbyScreen();
            }

            if (couple.status == 'drawing_body') {
              if (user.id == couple.user1Id) {
                return PetNamingDialog(couple: couple);
              } else {
                return ClothesCanvasScreen(couple: couple);
              }
            }

            if (couple.status == 'drawing_clothes') {
              if (couple.isSoloMode && user.id == couple.user1Id) {
                return ClothesCanvasScreen(couple: couple);
              }
              if (user.id == couple.user2Id) {
                return ClothesCanvasScreen(couple: couple);
              } else {
                // El creador ya guardó el cuerpo; mostrar pantalla de espera en vez de duplicar mascota
                return BodyCanvasScreen(
                  couple: couple,
                  petName: 'tu Garabu',
                  startWaitingForClothes: true,
                );
              }
            }

            // Cuando la mascota ya está lista, se muestra el Dashboard
            return DashboardScreen(couple: couple);
          },
        );
      },
    );
  }
}
