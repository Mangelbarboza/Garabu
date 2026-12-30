import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/home_widget_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/offline_sync_service.dart';
import '../../../core/services/p2p_game_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../../core/widgets/notebook_background.dart';
import '../../../core/widgets/garabu_image.dart';
import '../../../main.dart';
import '../../auth/data/auth_repository.dart';
import '../../canvas/presentation/background_canvas_screen.dart';
import '../../canvas/presentation/body_canvas_screen.dart';
import '../../canvas/presentation/clothes_canvas_screen.dart';
import '../../canvas/presentation/fruit_canvas_screen.dart';
import '../../canvas/presentation/widget_note_canvas_screen.dart';
import '../../canvas/presentation/widgets/eye_widget.dart';
import '../../daily_question/domain/daily_question_bank.dart';
import '../../daily_question/presentation/daily_question_bottom_sheet.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../mailbox/data/mailbox_repository.dart';
import '../../mailbox/domain/letter_model.dart';
import '../../minigames/widgets/garabu_minigame_widgets.dart';
import '../../minigames/widgets/p2p_game_shell.dart';
import '../../park/presentation/park_screen.dart';
import '../../pet/data/pet_repository.dart';
import '../../pet/domain/pet_model.dart';
import '../../settings/data/notification_settings_provider.dart';
import 'widgets/closet_bottom_sheet.dart';
import 'widgets/feed_bottom_sheet.dart';
import 'widgets/game_center_bottom_sheet.dart';
import 'widgets/language_bottom_sheet.dart';
import 'widgets/mailbox_bottom_sheet.dart';
import 'widgets/pet_vital_bars.dart';
import 'widgets/shop_bottom_sheet.dart';
import '../../settings/presentation/settings_bottom_sheet.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final CoupleModel couple;

  const DashboardScreen({
    super.key,
    required this.couple,
  });

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with TickerProviderStateMixin {
  // Animación de respiración suave y flotación
  late AnimationController _animController;
  late Animation<double> _bounceAnimation;

  // Animación de Squash & Stretch para masticar / saltito
  late AnimationController _squashController;
  late Animation<double> _scaleXAnimation;
  late Animation<double> _scaleYAnimation;

  // Animación continua y fluida de ronroneo al acariciar (purr)
  late AnimationController _purrController;
  late Animation<double> _purrScaleAnimation;
  late Animation<double> _purrRotateAnimation;

  // Controlador único de parpadeo sincronizado simultáneo
  late AnimationController _blinkController;
  Timer? _blinkTimer;

  // Estados interactivos
  bool _isPetHappy = false;
  String? _speechBubbleText;
  Timer? _happyResetTimer;
  Timer? _happyStopTimer;
  final ValueNotifier<List<_SketchParticleData>> _particlesNotifier =
      ValueNotifier<List<_SketchParticleData>>([]);
  final Random _random = Random();
  int _lastParticleTime = 0;
  int _lastPettedDbTime = 0;

  // Desplegable de estadísticas en móviles
  bool _showStatsDrawer = false;
  bool _showPantryOverlay = false;

  // Alimentación interactiva (pegado al cursor / táctil + arrastre directo desde alacena)
  FruitInfo? _heldFruit;
  PetModel? _dragTargetPet;
  bool _isGlobalDragRouteAttached = false;
  int? _activeFoodDragPointerId;
  DateTime? _foodDragStartedAt;
  Offset _pointerPosition = Offset.zero;
  bool _isFeedingMouthHovered = false;
  bool _isChewing = false;
  final GlobalKey _petContainerKey = GlobalKey();
  final GlobalKey _dashboardStackKey = GlobalKey();
  final GlobalKey _widgetAvatarCaptureKey = GlobalKey();
  String? _lastWidgetAvatarSig;
  bool _isCapturingWidgetAvatar = false;

  // Edición directa 1:1 de prendas sobre la mascota real
  GarmentItem? _editingGarment;
  double _editOffsetX = 0.0;
  double _editOffsetY = 0.0;
  double _editScale = 1.0;
  double _editRotation = 0.0;
  Offset _editStartOffset = Offset.zero;
  Offset _editStartFocal = Offset.zero;
  double _editStartScale = 1.0;
  double _editStartRotation = 0.0;
  bool _isSavingGarmentEdit = false;

  // Notificaciones minimalistas in-app y seguimiento de eventos de pareja
  StreamSubscription<InAppPetNotification>? _inAppNotifSub;
  StreamSubscription<String>? _widgetActionSub;
  bool _openingWidgetAction = false;
  InAppPetNotification? _activeBannerNotif;
  Timer? _bannerDismissTimer;
  Timer? _vitalRefreshTimer;
  String? _lastVitalScheduleSig;
  bool _hasNotifiedSleepyInSession = false;
  bool _hasNotifiedRestedInSession = false;
  bool _hasLoadedInitialLetters = false;
  Set<String> _knownLetterIds = {};
  CoupleModel? _previousCoupleSnapshot;
  bool _hasRedirectedOutOfRoom = false;
  bool _hasTriggeredCustodyAutoResolve = false;
  bool _shownInitialCustodyAlert = false;

  final List<String> _cutePurrMessages = [
    '¡Ronroneos de felicidad!',
    '¡Qué ricas caricias!',
    '¡Te quiero mucho!',
    '¡Qué cosquillas tan suaves!',
  ];

  @override
  void initState() {
    super.initState();

    // 1. Respiración suave
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    _bounceAnimation = Tween<double>(begin: 0.0, end: -6.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );

    // 2. Squash & Stretch para comer
    _squashController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );

    _scaleXAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.12).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.12, end: 0.95).chain(CurveTween(curve: Curves.easeInOut)), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 0.95, end: 1.0).chain(CurveTween(curve: Curves.easeOut)), weight: 25),
    ]).animate(_squashController);

    _scaleYAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.88).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 0.88, end: 1.05).chain(CurveTween(curve: Curves.easeInOut)), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.05, end: 1.0).chain(CurveTween(curve: Curves.easeOut)), weight: 25),
    ]).animate(_squashController);

    // 3. Ronroneo continuo y fluido al acariciar (sin tirones)
    _purrController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );

    _purrScaleAnimation = Tween<double>(begin: 1.0, end: 1.035).animate(
      CurvedAnimation(parent: _purrController, curve: Curves.easeInOut),
    );

    _purrRotateAnimation = Tween<double>(begin: -0.015, end: 0.015).animate(
      CurvedAnimation(parent: _purrController, curve: Curves.easeInOut),
    );

    // 4. Parpadeo sincronizado simultáneo
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 130),
    );
    _scheduleSimultaneousBlink();

    // Refresco local periódico (0 lecturas/escrituras a Firestore) para ver bajar/subir vitales en vivo
    _vitalRefreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });

    // 5. Verificar racha diaria, notificaciones, señal única de sesión y recompensas offline
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          ref
              .read(lobbyRepositoryProvider)
              .verifyAndUpdateDailyStreak(widget.couple.id)
              .catchError((_) {}),
        );
        unawaited(_syncOfflineRewardsIfNeeded().catchError((_) {}));
        final notifService = ref.read(notificationServiceProvider);
        notifService.initialize();
        _inAppNotifSub?.cancel();
        _inAppNotifSub = notifService.inAppNotifications.listen((n) {
          if (!mounted) return;
          setState(() => _activeBannerNotif = n);
          _bannerDismissTimer?.cancel();
          _bannerDismissTimer = Timer(const Duration(seconds: 4), () {
            if (mounted) setState(() => _activeBannerNotif = null);
          });
        });

        final user = ref.read(currentUserProvider);
        if (user != null) {
          unawaited(
            ref
                .read(lobbyRepositoryProvider)
                .markSessionOpened(
                  coupleId: widget.couple.id,
                  userId: user.id,
                )
                .catchError((_) {}),
          );
        }

        // Escuchar toques desde el Widget de Android ("draw_note" o "view_note")
        _widgetActionSub?.cancel();
        _widgetActionSub = HomeWidgetService.widgetActions.listen(_handleWidgetAction);
        HomeWidgetService.consumePendingWidgetAction().then((pending) {
          if (pending != null && mounted) {
            _handleWidgetAction(pending);
          }
        });
      }
    });
  }

  Future<void> _handleWidgetAction(String action) async {
    if (!mounted || _openingWidgetAction) return;
    final liveCouple =
        ref.read(currentCoupleProvider(widget.couple.id)).value ?? widget.couple;
    final activePetId = liveCouple.resolvedActivePetId;
    final livePet = activePetId != null
        ? ref.read(currentPetProvider(activePetId)).value
        : null;
    final myUid = ref.read(currentUserProvider)?.id ?? liveCouple.user1Id;

    _openingWidgetAction = true;
    try {
      if (action == 'view_note') {
        final received = liveCouple.receivedWidgetNoteFor(myUid);
        if (received != null) {
          await _showReceivedNoteFullscreen(liveCouple, livePet, received);
          return;
        }
      }
      // 'draw_note' (o 'view_note' si no hay nota vigente) -> abre el lienzo directo
      if (mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => WidgetNoteCanvasScreen(
              couple: liveCouple,
              pet: livePet,
            ),
          ),
        );
      }
    } finally {
      _openingWidgetAction = false;
    }
  }

  Future<void> _showReceivedNoteFullscreen(
    CoupleModel couple,
    PetModel? pet,
    Map<String, dynamic> note,
  ) async {
    final s = ref.read(appStringsProvider);
    final imageUrl = (note['imageDataUrl'] as String?) ?? '';
    final author = (note['senderName'] as String?) ?? '';
    final caption = (note['caption'] as String?) ?? '';

    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: const BorderSide(color: GarabuTheme.warmSand, width: 1.6),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(Icons.draw_rounded, size: 18, color: GarabuTheme.primaryBrown),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      author.isNotEmpty
                          ? s.tr('Notita de $author', 'Note from $author')
                          : s.tr('Notita recibida', 'Received Note'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20, color: GarabuTheme.textSecondary),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AspectRatio(
                aspectRatio: 1.0,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GarabuTheme.warmSand, width: 1.4),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: GarabuImage(imageUrl: imageUrl, fit: BoxFit.contain),
                ),
              ),
              if (caption.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  caption,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => WidgetNoteCanvasScreen(
                          couple: couple,
                          pet: pet,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.brush_rounded, size: 17),
                  label: Text(s.tr('Enviar una', 'Send one')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scheduleWidgetFullAvatarCapture(PetModel pet, CoupleModel couple) {
    if (!HomeWidgetService.isSupported || _isCapturingWidgetAvatar) return;

    final equipped = pet.resolvedEquippedGarmentIds;
    final clothesSig = equipped.map((id) {
      final match = pet.closet.where((g) => g.id == id);
      if (match.isEmpty) return id;
      final g = match.first;
      return '${g.id}:${g.offsetX.toStringAsFixed(2)},${g.offsetY.toStringAsFixed(2)},'
          '${g.scale.toStringAsFixed(2)},${g.rotation.toStringAsFixed(2)},${g.imageUrl.length}';
    }).join(';');
    final emotion = _resolvePetEmotion(pet);
    final visualSig =
        '${pet.id}|${pet.bodyImageUrl.length}|${emotion.name}|${pet.isSleeping}|$clothesSig';

    if (visualSig == _lastWidgetAvatarSig) return;
    _lastWidgetAvatarSig = visualSig;
    _isCapturingWidgetAvatar = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 280), () async {
        try {
          if (!mounted) return;
          final boundary = _widgetAvatarCaptureKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
          if (boundary == null) {
            _lastWidgetAvatarSig = null;
            return;
          }
          final image = await boundary.toImage(pixelRatio: 1.5);
          final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          if (!mounted) return;
          if (byteData != null) {
            final pngBytes = byteData.buffer.asUint8List();
            await HomeWidgetService.syncPetWidget(
              pet: pet,
              couple: couple,
              currentUserId: ref.read(currentUserProvider)?.id,
              renderedAvatarBytes: pngBytes,
              force: true,
            );
          }
        } catch (_) {
          _lastWidgetAvatarSig = null;
        } finally {
          _isCapturingWidgetAvatar = false;
        }
      });
    });
  }

  void _maybeSyncVitalNotifications(PetModel pet) {
    final settings = ref.read(notificationSettingsProvider);
    final sig =
        '${pet.lastFedAt?.toIso8601String()}|${pet.lastWateredAt?.toIso8601String()}|${pet.lastSleptAt?.toIso8601String()}|${pet.sleepStartedAt?.toIso8601String()}|${pet.lastPettedAt?.toIso8601String()}|${pet.hungerValue.toStringAsFixed(2)}|${pet.thirstValue.toStringAsFixed(2)}|${pet.energyValue.toStringAsFixed(2)}|${pet.happinessValue.toStringAsFixed(2)}|${pet.isSleeping}|${settings.hungerEnabled}|${settings.thirstEnabled}|${settings.sleepEnabled}|${settings.boredomEnabled}';
    if (sig != _lastVitalScheduleSig) {
      _lastVitalScheduleSig = sig;
      ref.read(notificationServiceProvider).syncPetVitalNotifications(
            pet: pet,
            settings: settings,
          );
    }

    // Avisos in-app sutiles cuando ya durmió suficiente o se está cayendo de sueño
    if (settings.sleepEnabled) {
      if (pet.isFullyRested && !_hasNotifiedRestedInSession) {
        _hasNotifiedRestedInSession = true;
        _hasNotifiedSleepyInSession = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(notificationServiceProvider).showImmediateNotification(
                title: pet.name,
                body: '¡Ya dormí suficiente! Enciende la luz',
                petImageUrl: pet.bodyImageUrl,
              );
        });
      } else if (pet.isFallingAsleep && !_hasNotifiedSleepyInSession) {
        _hasNotifiedSleepyInSession = true;
        _hasNotifiedRestedInSession = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(notificationServiceProvider).showImmediateNotification(
                title: pet.name,
                body: 'Me estoy cayendo de sueño... apágale la luz',
                petImageUrl: pet.bodyImageUrl,
              );
        });
      } else if (!pet.isSleeping && pet.energy > 0.30) {
        _hasNotifiedSleepyInSession = false;
        _hasNotifiedRestedInSession = false;
      }
    }
  }

  void _handleCoupleUpdatesForNotifications(CoupleModel? prev, CoupleModel? next, PetModel? pet) {
    if (next == null) return;
    final myUid = ref.read(currentUserProvider)?.id;
    if (myUid == null) {
      _previousCoupleSnapshot = next;
      return;
    }

    final notif = ref.read(notificationServiceProvider);
    final isUser1 = myUid == next.user1Id;
    final partnerName = isUser1 ? (next.user2Name ?? 'Tu pareja') : next.user1Name;
    final petName = pet?.name ?? 'Garabu';
    final petImg = pet?.bodyImageUrl;

    // 1. Verificar pérdida de acceso incluso en el primer snapshot (separación/custodia/visita vencida)
    if (!next.hasAccessForUser(myUid) && !_hasRedirectedOutOfRoom && mounted) {
      _hasRedirectedOutOfRoom = true;
      unawaited(HomeWidgetService.clearPetWidget());
      ref.read(authRepositoryProvider).clearUserCoupleId(myUid);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Tu vínculo o visita con $petName ha finalizado.'),
            backgroundColor: GarabuTheme.primaryBrown,
          ),
        );
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AppRouter()),
          (_) => false,
        );
      });
      _previousCoupleSnapshot = next;
      return;
    }

    // 2. Resolución automática de custodia si venció el plazo de 72h / 48h
    if (next.isCustodyDeadlineExpired() && !_hasTriggeredCustodyAutoResolve) {
      _hasTriggeredCustodyAutoResolve = true;
      ref.read(lobbyRepositoryProvider).resolveCustodyAutomatically(next.id);
    }

    // 3. Notificación inmediata de Custodia INCLUSO al abrir la app (prev == null)
    final nextCustodyEarly = next.activeCustodyRequest;
    if (prev == null) {
      if (nextCustodyEarly != null && !_shownInitialCustodyAlert) {
        final st = nextCustodyEarly['status'] as String?;
        if (st == 'pending' && nextCustodyEarly['requesterId'] != myUid) {
          _shownInitialCustodyAlert = true;
          final reqName = (nextCustodyEarly['requesterName'] as String?) ?? partnerName;
          notif.showImmediateNotification(
            title: 'Solicitud de custodia',
            body: '$reqName abrió una solicitud por $petName. Toca Ajustes para responder.',
            petImageUrl: petImg,
          );
        } else if (st == 'disputed' && nextCustodyEarly['rejectedBy'] != myUid) {
          _shownInitialCustodyAlert = true;
          notif.showImmediateNotification(
            title: 'Custodia en disputa',
            body: '$partnerName también quiere conservar a $petName. Revisa Ajustes.',
            petImageUrl: petImg,
          );
        }
      }
      _previousCoupleSnapshot = next;
      return;
    }

    final settings = ref.read(notificationSettingsProvider);

    if (settings.coupleGamesEnabled) {
      final prevP = prev.activePinturillo;
      final nextP = next.activePinturillo;
      if (nextP != null &&
          nextP['status'] == 'waiting_guess' &&
          nextP['artistId'] != myUid &&
          nextP['timestamp'] != prevP?['timestamp']) {
        notif.showImmediateNotification(
          title: petName,
          body: '$partnerName te envió un dibujo en Dibuja y Adivina',
          petImageUrl: petImg,
        );
      }

      final prevT = prev.activeTrivia;
      final nextT = next.activeTrivia;
      if (nextT != null && nextT != prevT) {
        final nextRound = nextT['roundId'];
        final prevRound = prevT?['roundId'];
        final initiator = nextT['initiatorId'];
        if (nextRound != prevRound && initiator != myUid) {
          notif.showImmediateNotification(
            title: petName,
            body: '$partnerName te retó en Trivia de Pareja',
            petImageUrl: petImg,
          );
        }
      }

      final prevTtt = prev.activeTicTacToe;
      final nextTtt = next.activeTicTacToe;
      if (nextTtt != null &&
          nextTtt['updatedAt'] != prevTtt?['updatedAt'] &&
          nextTtt['lastMovedBy'] != myUid &&
          nextTtt['lastMovedBy'] != null) {
        final msg = nextTtt['status'] == 'playing'
            ? '$partnerName jugó — es tu turno en Tic-Tac-Toe'
            : '$partnerName terminó la ronda de Tic-Tac-Toe';
        notif.showImmediateNotification(
          title: petName,
          body: msg,
          petImageUrl: petImg,
        );
      }

      final prevP2P = prev.activeP2PGame;
      final nextP2P = next.activeP2PGame;
      if (nextP2P != null &&
          nextP2P['status'] == 'waiting_peer' &&
          nextP2P['hostId'] != myUid &&
          nextP2P['sessionId'] != prevP2P?['sessionId']) {
        final gTitle = p2pGameDisplayTitle((nextP2P['gameKey'] as String?) ?? '');
        notif.showImmediateNotification(
          title: petName,
          body: '$partnerName te invita a jugar $gTitle en vivo',
          petImageUrl: petImg,
        );
      }
    }

    if (settings.partnerActivityEnabled) {
      final prevSeen = isUser1 ? prev.user2LastSeen : prev.user1LastSeen;
      final nextSeen = isUser1 ? next.user2LastSeen : next.user1LastSeen;
      if (nextSeen != null && (prevSeen == null || nextSeen.isAfter(prevSeen))) {
        notif.showImmediateNotification(
          title: petName,
          body: '$partnerName está en línea cuidando a $petName',
          petImageUrl: petImg,
        );
      }
    }

    // Notificación de nueva Notita Dibujada para el Widget
    final prevNote = prev.widgetNote;
    final nextNote = next.widgetNote;
    final nextNoteTs = nextNote?['lastUpdatedAt'] ?? nextNote?['updatedAt'];
    final prevNoteTs = prevNote?['lastUpdatedAt'] ?? prevNote?['updatedAt'];
    final nextSenderId = nextNote?['lastSenderId'] ?? nextNote?['senderId'];
    if (settings.lettersEnabled &&
        nextNote != null &&
        nextNoteTs != null &&
        nextNoteTs != prevNoteTs &&
        nextSenderId != myUid) {
      notif.showImmediateNotification(
        title: petName,
        body: '$partnerName dejó una notita dibujada en tu widget',
        petImageUrl: petImg,
      );
    }

    // Notificación de Pregunta Diaria respondida por la pareja
    final prevDq = prev.dailyQuestion;
    final nextDq = next.dailyQuestion;
    final partnerUid = isUser1 ? next.user2Id : next.user1Id;
    if (settings.coupleGamesEnabled &&
        partnerUid != null &&
        nextDq != null &&
        nextDq['date'] == dailyQuestionDateKey()) {
      final prevAns = prevDq?['answers'] is Map ? (prevDq!['answers'] as Map) : const {};
      final nextAns = nextDq['answers'] is Map ? (nextDq['answers'] as Map) : const {};
      final partnerJustAnswered =
          nextAns.containsKey(partnerUid) &&
          (!prevAns.containsKey(partnerUid) || prevDq?['date'] != nextDq['date']);
      if (partnerJustAnswered) {
        final iAlreadyAnswered = nextAns.containsKey(myUid);
        notif.showImmediateNotification(
          title: petName,
          body: iAlreadyAnswered
              ? '$partnerName respondió la pregunta de hoy — ya pueden ver sus respuestas'
              : '$partnerName respondió la pregunta de hoy — responde para destaparla',
          petImageUrl: petImg,
        );
      }
    }

    // Notificaciones de Custodia en vivo (apertura o rechazo mientras está abierta la app)
    final prevCustody = prev.activeCustodyRequest;
    final nextCustody = next.activeCustodyRequest;
    if (nextCustody != null) {
      final nextStatus = nextCustody['status'] as String?;
      final prevStatus = prevCustody?['status'] as String?;
      if (nextStatus == 'pending' &&
          prevStatus != 'pending' &&
          nextCustody['requesterId'] != myUid) {
        _shownInitialCustodyAlert = true;
        final reqName = (nextCustody['requesterName'] as String?) ?? partnerName;
        notif.showImmediateNotification(
          title: 'Solicitud de custodia',
          body: '$reqName abrió una solicitud por $petName. Revisa Ajustes.',
          petImageUrl: petImg,
        );
      } else if (nextStatus == 'disputed' &&
          prevStatus != 'disputed' &&
          nextCustody['rejectedBy'] != myUid) {
        _shownInitialCustodyAlert = true;
        notif.showImmediateNotification(
          title: 'Custodia en disputa',
          body: '$partnerName también quiere conservar a $petName. Tienen 48 h en Ajustes.',
          petImageUrl: petImg,
        );
      }
    }

    _previousCoupleSnapshot = next;
  }

  Future<void> _syncOfflineRewardsIfNeeded() async {
    final syncedCoins = await ref.read(offlineSyncServiceProvider).syncPendingRewards(
          petRepo: ref.read(petRepositoryProvider),
          lobbyRepo: ref.read(lobbyRepositoryProvider),
        );
    if (syncedCoins > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('¡Conexión recuperada! Se sincronizaron +$syncedCoins monedas ganadas sin conexión.'),
          backgroundColor: const Color(0xFF2E7D32),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _triggerInteraction() {
    final user = ref.read(currentUserProvider);
    if (user != null) {
      unawaited(
        ref
            .read(lobbyRepositoryProvider)
            .recordUserInteraction(
              coupleId: widget.couple.id,
              userId: user.id,
            )
            .catchError((_) {}),
      );
    }
  }

  void _scheduleSimultaneousBlink() {
    _blinkTimer?.cancel();
    final delayMs = 3200 + _random.nextInt(2400);
    _blinkTimer = Timer(Duration(milliseconds: delayMs), () async {
      if (!mounted) return;
      if (!_isPetHappy) {
        await _blinkController.forward();
        if (mounted) {
          await _blinkController.reverse();
        }
      }
      if (mounted) {
        _scheduleSimultaneousBlink();
      }
    });
  }

  @override
  void dispose() {
    _detachGlobalFoodDragRoute();
    _animController.dispose();
    _squashController.dispose();
    _purrController.dispose();
    _blinkController.dispose();
    _particlesNotifier.dispose();
    _blinkTimer?.cancel();
    _happyResetTimer?.cancel();
    _happyStopTimer?.cancel();
    _inAppNotifSub?.cancel();
    _widgetActionSub?.cancel();
    _bannerDismissTimer?.cancel();
    _vitalRefreshTimer?.cancel();
    super.dispose();
  }

  void _spawnSketchParticle(Offset origin) {
    const colors = [
      Color(0xFFE57373), // Rosa rojizo suave
      Color(0xFFF06292), // Rosa pastel
      Color(0xFFFBC02D), // Dorado estrella
      Color(0xFFFFB74D), // Ámbar cálido
    ];

    final isHeart = _random.nextBool();
    final particle = _SketchParticleData(
      key: UniqueKey(),
      startOffset: origin + Offset(_random.nextDouble() * 30 - 15, _random.nextDouble() * 16 - 8),
      type: isHeart ? _ParticleType.heart : _ParticleType.star,
      driftX: _random.nextDouble() * 40 - 20,
      color: colors[_random.nextInt(colors.length)],
    );

    final current = List<_SketchParticleData>.from(_particlesNotifier.value);
    current.add(particle);
    if (current.length > 12) {
      current.removeAt(0);
    }
    _particlesNotifier.value = current;
  }

  void _onPetStroke(PetModel pet, Offset localPosition) {
    if (pet.isSleeping) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    ref.read(audioServiceProvider).playPet();

    // Generar partículas fluidas cada 140ms
    if (now - _lastParticleTime > 140) {
      _lastParticleTime = now;
      _spawnSketchParticle(localPosition);
    }

    // Iniciar oscilación fluida de ronroneo si no está activa
    if (!_purrController.isAnimating) {
      _purrController.repeat(reverse: true);
    }

    _happyStopTimer?.cancel();
    if (!_isPetHappy) {
      String phrase;
      if (pet.customPhrases.isNotEmpty && _random.nextDouble() < 0.6) {
        phrase = pet.customPhrases[_random.nextInt(pet.customPhrases.length)];
      } else {
        phrase = _cutePurrMessages[_random.nextInt(_cutePurrMessages.length)];
      }
      setState(() {
        _isPetHappy = true;
        _speechBubbleText = phrase;
      });
    }

    // Detener suavemente cuando el usuario suelta el dedo
    _happyStopTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted) {
        _purrController.animateTo(0.0, duration: const Duration(milliseconds: 180));

        // Actualizar Firestore SOLO al finalizar la sesión de caricias (debounce 12s)
        final strokeDoneNow = DateTime.now().millisecondsSinceEpoch;
        if (strokeDoneNow - _lastPettedDbTime > 12000) {
          _lastPettedDbTime = strokeDoneNow;
          ref.read(petRepositoryProvider).petAnimal(petId: pet.id, currentPet: pet);
          _triggerInteraction();
        }

        _happyResetTimer?.cancel();
        _happyResetTimer = Timer(const Duration(milliseconds: 1200), () {
          if (mounted) {
            setState(() {
              _isPetHappy = false;
              _speechBubbleText = null;
            });
          }
        });
      }
    });
  }

  void _showSleepingLockDialog(PetModel pet) {
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).playTap();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.nightlight_round, color: Color(0xFF5C6BC0)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr('${pet.name} está durmiendo', '${pet.name} is sleeping'),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          s.tr(
            'Despiértalo encendiendo la luz para poder interactuar o jugar.',
            'Turn on the light to wake it up before playing or interacting.',
          ),
          style: const TextStyle(
            fontSize: 13.5,
            color: GarabuTheme.textSecondary,
            height: 1.38,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.close, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              _toggleLight(pet);
            },
            icon: const Icon(Icons.lightbulb_rounded, size: 17),
            label: Text(s.tr('Despertar', 'Wake up')),
            style: ElevatedButton.styleFrom(
              backgroundColor: GarabuTheme.primaryBrown,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  void _onFruitFed(PetModel pet, FruitInfo fruit) {
    if (pet.isSleeping && !fruit.isEnergyPotion) {
      _showSleepingLockDialog(pet);
      return;
    }
    // Al seleccionar una fruta de la mochila, se queda pegada al cursor/toque para dársela en la boca
    final renderBox = _petContainerKey.currentContext?.findRenderObject() as RenderBox?;
    Offset center = const Offset(200, 300);
    if (renderBox != null) {
      center = renderBox.localToGlobal(renderBox.size.bottomCenter(Offset.zero) - const Offset(0, 40));
    }
    _holdFruit(fruit, center);
  }

  void _holdFruit(FruitInfo fruit, Offset initialPosition) {
    final s = ref.read(appStringsProvider);
    setState(() {
      _heldFruit = fruit;
      _pointerPosition = initialPosition;
      _isFeedingMouthHovered = false;
      _speechBubbleText = fruit.isEnergyPotion
          ? s.tr('¡Qué energía!', 'Energy boost!')
          : s.tr(
              '¡Mmm, qué rica ${fruit.name.toLowerCase()}!',
              'Yum, ${fruit.nameEn.toLowerCase()}!',
            );
    });
  }

  void _checkMouthHover(Offset globalPos, PetModel pet) {
    final renderBox = _petContainerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      final localPos = renderBox.globalToLocal(globalPos);
      final size = renderBox.size;
      final mouthPos = Offset(
        pet.eyesConfig.resolvedMouth.x * size.width,
        pet.eyesConfig.resolvedMouth.y * size.height,
      );
      final distance = (localPos - mouthPos).distance;
      final isHovering = distance < 70.0;
      if (isHovering != _isFeedingMouthHovered) {
        setState(() {
          _isFeedingMouthHovered = isHovering;
        });
      }
    }
  }

  bool _isPetTooTired(PetModel pet) => pet.energyAt(DateTime.now()) <= 0.055;

  void _showTooTiredDialog(PetModel pet, {required bool forPark}) {
    final s = ref.read(appStringsProvider);
    ref.read(audioServiceProvider).playTap();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: GarabuTheme.paperWhite,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.bedtime_rounded, color: Color(0xFF5C6BC0)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.tr('${pet.name} está muy cansado', '${pet.name} is too tired'),
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          forPark
              ? s.tr(
                  'Energía baja (≤ 5%). Déjalo dormir o usa una Poción de Energía.',
                  'Low energy (≤ 5%). Let it sleep or use an Energy Potion.',
                )
              : s.tr(
                  'Energía baja (≤ 5%). Déjalo dormir o usa una Poción de Energía.',
                  'Low energy (≤ 5%). Let it sleep or use an Energy Potion.',
                ),
          style: const TextStyle(
            fontSize: 13.5,
            color: GarabuTheme.textSecondary,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.close, style: const TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              ShopBottomSheet.show(
                context: context,
                pet: pet,
                initialTab: 0,
                initialFoodCategory: FoodCategory.potions,
              );
            },
            icon: const Icon(Icons.bolt_rounded, size: 17),
            label: Text(s.tr('Ir a Pociones', 'Go to Potions')),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF1565C0),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  Offset _globalToDashboardStack(Offset globalPos) {
    final box = _dashboardStackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return globalPos;
    return box.globalToLocal(globalPos);
  }

  void _onFruitDragStart(PetModel pet, FruitInfo fruit, Offset globalPosition, int pointerId) {
    if (pet.isSleeping && !fruit.isEnergyPotion) {
      setState(() => _showPantryOverlay = false);
      _showSleepingLockDialog(pet);
      return;
    }
    _dragTargetPet = pet;
    _activeFoodDragPointerId = pointerId;
    _foodDragStartedAt = DateTime.now();
    _showPantryOverlay = false;
    _holdFruit(fruit, globalPosition);
    _checkMouthHover(globalPosition, pet);
    _attachGlobalFoodDragRoute();
  }

  void _attachGlobalFoodDragRoute() {
    if (_isGlobalDragRouteAttached) return;
    _isGlobalDragRouteAttached = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handleGlobalFoodDragEvent);
  }

  void _detachGlobalFoodDragRoute() {
    if (!_isGlobalDragRouteAttached) return;
    _isGlobalDragRouteAttached = false;
    _activeFoodDragPointerId = null;
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_handleGlobalFoodDragEvent);
  }

  void _handleGlobalFoodDragEvent(PointerEvent event) {
    if (!mounted || _heldFruit == null) {
      _detachGlobalFoodDragRoute();
      return;
    }
    if (_activeFoodDragPointerId != null && event.pointer != _activeFoodDragPointerId) {
      return;
    }
    final pet = _dragTargetPet;
    if (event is PointerMoveEvent) {
      setState(() => _pointerPosition = event.position);
      if (pet != null) {
        _checkMouthHover(event.position, pet);
      }
    } else if (event is PointerCancelEvent) {
      // Al cerrar el modal de la alacena, Flutter emite un cancel sintético en el mismo frame:
      // lo ignoramos para que el dedo siga arrastrando la fruta hasta la boca en 1 solo gesto!
      if (_foodDragStartedAt != null &&
          DateTime.now().difference(_foodDragStartedAt!).inMilliseconds < 400) {
        return;
      }
      _detachGlobalFoodDragRoute();
      if (mounted) {
        setState(() {
          _heldFruit = null;
          _isFeedingMouthHovered = false;
          _speechBubbleText = null;
        });
      }
    } else if (event is PointerUpEvent) {
      _detachGlobalFoodDragRoute();
      if (pet != null) {
        final fed = _checkFeedHit(event.position, pet);
        if (!fed && mounted) {
          setState(() {
            _heldFruit = null;
            _isFeedingMouthHovered = false;
            _speechBubbleText = null;
          });
        }
      }
    }
  }

  bool _checkFeedHit(Offset globalPos, PetModel pet) {
    if (_heldFruit == null) return false;
    final renderBox = _petContainerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox != null) {
      final localPos = renderBox.globalToLocal(globalPos);
      final size = renderBox.size;
      if (localPos.dx >= -25 &&
          localPos.dx <= size.width + 25 &&
          localPos.dy >= -25 &&
          localPos.dy <= size.height + 25) {
        _feedPetDirectly(pet, _heldFruit!);
        return true;
      }
    }
    return false;
  }

  void _feedPetDirectly(PetModel pet, FruitInfo fruit) async {
    if (pet.isSleeping && !fruit.isEnergyPotion) {
      if (mounted) {
        setState(() {
          _heldFruit = null;
          _isFeedingMouthHovered = false;
          _speechBubbleText = null;
        });
        _showSleepingLockDialog(pet);
      }
      return;
    }
    final petRepo = ref.read(petRepositoryProvider);
    final fedOk = await petRepo.feedPet(petId: pet.id, fruitKey: fruit.key, currentPet: pet);
    if (!mounted) return;
    if (!fedOk) {
      setState(() {
        _heldFruit = null;
        _isFeedingMouthHovered = false;
        _speechBubbleText = null;
      });
      return;
    }
    ref.read(audioServiceProvider).playEat();
    if (_heldFruit != null || _isFeedingMouthHovered) {
      setState(() {
        _heldFruit = null;
        _isFeedingMouthHovered = false;
      });
    }

    final s = ref.read(appStringsProvider);
    String fedPhrase;
    if (pet.customPhrases.isNotEmpty && _random.nextDouble() < 0.5) {
      fedPhrase = pet.customPhrases[_random.nextInt(pet.customPhrases.length)];
    } else if (fruit.isDrink) {
      fedPhrase = s.tr('¡Glup glup! ¡Qué frescura!', 'Gulp gulp! So refreshing!');
    } else {
      fedPhrase = s.tr('¡Ñam! ¡Crunch crunch!', 'Yum! Crunch crunch!');
    }

    setState(() {
      _isChewing = true;
      _isPetHappy = true;
      _speechBubbleText = fedPhrase;
    });

    // Masticar con 2 rebotes
    for (int i = 0; i < 2; i++) {
      if (!mounted) break;
      await _squashController.forward(from: 0.0);
    }

    if (!mounted) return;
    setState(() {
      _isChewing = false;
    });

    _triggerInteraction();
    _spawnSketchParticle(const Offset(160, 160));
    _happyResetTimer?.cancel();
    _happyResetTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() {
          _isPetHappy = false;
          _speechBubbleText = null;
        });
      }
    });
  }

  void _onWaterGiven(PetModel pet) async {
    if (pet.isSleeping) {
      _showSleepingLockDialog(pet);
      return;
    }
    ref.read(audioServiceProvider).playEat();
    final petRepo = ref.read(petRepositoryProvider);
    await petRepo.waterPet(petId: pet.id, currentPet: pet);
    if (!mounted) return;
    _triggerInteraction();

    final s = ref.read(appStringsProvider);
    setState(() {
      _isPetHappy = true;
      _speechBubbleText = s.tr('¡Glup glup! Bien hidratado', 'Gulp gulp! Hydrated!');
    });

    _spawnSketchParticle(const Offset(160, 160));
    _happyResetTimer?.cancel();
    _happyResetTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        setState(() {
          _isPetHappy = false;
          _speechBubbleText = null;
        });
      }
    });
  }

  void _toggleLight(PetModel pet) async {
    final petRepo = ref.read(petRepositoryProvider);
    final willSleep = !pet.isSleeping;
    final audio = ref.read(audioServiceProvider);
    audio.playTap();
    audio.setSleepingDuck(willSleep);
    await petRepo.toggleSleep(petId: pet.id, isSleeping: willSleep, currentPet: pet);
    if (!mounted) return;
    _triggerInteraction();

    final s = ref.read(appStringsProvider);
    setState(() {
      _speechBubbleText = willSleep
          ? s.tr('Zzz... Buenas noches', 'Zzz... Good night')
          : s.tr('¡Buenos días!', 'Good morning!');
    });

    _happyResetTimer?.cancel();
    _happyResetTimer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _speechBubbleText = null);
    });
  }

  PetEmotion _resolvePetEmotion(PetModel pet) {
    if (pet.isSleeping) return PetEmotion.sleeping;
    if (_isChewing || _isFeedingMouthHovered) return PetEmotion.eating;
    if (pet.isSick) return PetEmotion.sad;
    if (_isPetHappy) return PetEmotion.happy;
    if (pet.hunger < 0.15) return PetEmotion.hungry;
    if (pet.thirst < 0.15) return PetEmotion.thirsty;
    if (pet.happiness < 0.15 || pet.energy < 0.15) return PetEmotion.sad;
    return PetEmotion.neutral;
  }

  Offset _calculateLookDirection(Size canvasSize) {
    if (_heldFruit == null) return Offset.zero;
    final renderBox = _petContainerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return Offset.zero;
    final localPos = renderBox.globalToLocal(_pointerPosition);
    final petCenterX = canvasSize.width * 0.5;
    final petCenterY = canvasSize.height * 0.45;
    final dx = ((localPos.dx - petCenterX) / (canvasSize.width * 0.35)).clamp(-1.0, 1.0);
    final dy = ((localPos.dy - petCenterY) / (canvasSize.height * 0.35)).clamp(-1.0, 1.0);
    return Offset(dx, dy);
  }

  Widget _buildPetMouth(PetModel pet, Size canvasSize, PetEmotion emotion) {
    final mouthPoint = pet.eyesConfig.resolvedMouth;
    final mouthX = mouthPoint.x * canvasSize.width;
    final mouthY = mouthPoint.y * canvasSize.height;

    return Positioned(
      left: mouthX - 16,
      top: mouthY - 8,
      child: MouthWidget(
        size: 32,
        isOpen: _isFeedingMouthHovered || _isChewing,
        isChewing: _isChewing,
        emotion: emotion,
      ),
    );
  }

  List<Widget> _buildEquippedGarments(PetModel pet, Size canvasSize) {
    final equippedIds = pet.resolvedEquippedGarmentIds;
    if (equippedIds.isEmpty && _editingGarment == null) {
      if (pet.clothesImageUrl != null && pet.clothesImageUrl!.isNotEmpty) {
        return [
          GarabuImage(
            imageUrl: pet.clothesImageUrl,
            width: canvasSize.width,
            height: canvasSize.height,
            fit: BoxFit.contain,
          ),
        ];
      }
      return const [];
    }

    final widgets = <Widget>[];
    bool renderedEditingGarment = false;

    for (final id in equippedIds) {
      final garment = pet.closet.cast<GarmentItem?>().firstWhere(
        (g) => g?.id == id,
        orElse: () => null,
      );
      if (garment != null && garment.imageUrl.isNotEmpty) {
        final isEditingThis = _editingGarment?.id == garment.id;
        if (isEditingThis) renderedEditingGarment = true;
        final dx = isEditingThis ? _editOffsetX : garment.offsetX;
        final dy = isEditingThis ? _editOffsetY : garment.offsetY;
        final rot = isEditingThis ? _editRotation : garment.rotation;
        final sc = isEditingThis ? _editScale : garment.scale;

        widgets.add(
          Transform.translate(
            offset: Offset(dx, dy),
            child: Transform.rotate(
              angle: rot,
              child: Transform.scale(
                scale: sc,
                child: GarabuImage(
                  imageUrl: garment.imageUrl,
                  width: canvasSize.width,
                  height: canvasSize.height,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        );
      }
    }

    if (_editingGarment != null &&
        !renderedEditingGarment &&
        _editingGarment!.imageUrl.isNotEmpty) {
      widgets.add(
        Transform.translate(
          offset: Offset(_editOffsetX, _editOffsetY),
          child: Transform.rotate(
            angle: _editRotation,
            child: Transform.scale(
              scale: _editScale,
              child: GarabuImage(
                imageUrl: _editingGarment!.imageUrl,
                width: canvasSize.width,
                height: canvasSize.height,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  void _startEditingGarment(GarmentItem garment) {
    setState(() {
      _heldFruit = null;
      _showStatsDrawer = false;
      _editingGarment = garment;
      _editOffsetX = garment.offsetX;
      _editOffsetY = garment.offsetY;
      _editScale = garment.scale;
      _editRotation = garment.rotation;
    });
  }

  Future<void> _saveEditingGarment(PetModel pet) async {
    final target = _editingGarment;
    if (target == null || _isSavingGarmentEdit) return;
    setState(() => _isSavingGarmentEdit = true);
    try {
      await ref.read(petRepositoryProvider).updateGarmentTransform(
            petId: pet.id,
            garmentId: target.id,
            offsetX: _editOffsetX,
            offsetY: _editOffsetY,
            scale: _editScale,
            rotation: _editRotation,
          );
      if (mounted) {
        setState(() {
          _editingGarment = null;
          _isSavingGarmentEdit = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSavingGarmentEdit = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al guardar ajuste: $e')),
        );
      }
    }
  }

  Future<void> _confirmDeleteEditingGarment(PetModel pet) async {
    final target = _editingGarment;
    if (target == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Eliminar prenda',
          style: TextStyle(fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
        ),
        content: Text('¿Seguro que deseas eliminar "${target.name}" del clóset?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: GarabuTheme.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD32F2F),
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(petRepositoryProvider).deleteGarment(
            petId: pet.id,
            garmentId: target.id,
          );
      if (mounted) {
        setState(() => _editingGarment = null);
      }
    }
  }

  bool get _isContestHighlightDay {
    final now = DateTime.now();
    // Lunes (nueva temática desde 7 AM) o Domingo (cierre de votaciones hasta 7 PM)
    if (now.weekday == DateTime.monday && now.hour >= 7) return true;
    if (now.weekday == DateTime.sunday && now.hour < 19) return true;
    return false;
  }

  Widget _buildParkChip(PetModel pet, CoupleModel couple) {
    final s = ref.watch(appStringsProvider);
    final showContestDot = _isContestHighlightDay;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        if (pet.isSleeping) {
          _showSleepingLockDialog(pet);
          return;
        }
        if (_isPetTooTired(pet)) {
          _showTooTiredDialog(pet, forPark: true);
          return;
        }
        ref.read(audioServiceProvider).playTap();
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ParkScreen(pet: pet, couple: couple),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F5E9),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF81C784), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF2E7D32).withValues(alpha: 0.10),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.park_rounded, color: Color(0xFF2E7D32), size: 15),
            const SizedBox(width: 4),
            Text(
              s.park,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1B5E20),
              ),
            ),
            if (showContestDot) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.auto_awesome_rounded,
                size: 12,
                color: Color(0xFFF57C00),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Botón ultraminimalista (solo ícono, sin texto largo) junto al Parque
  /// para abrir la Pregunta Diaria con revelación oculta.
  Widget _buildDailyQuestionChip(PetModel pet, CoupleModel couple) {
    final s = ref.watch(appStringsProvider);
    final isSoloLocked = couple.isSoloMode && !couple.hasActiveGuestVisit();
    final myUid = ref.watch(currentUserProvider)?.id ?? couple.user1Id;
    final partnerUid = myUid == couple.user1Id ? couple.user2Id : couple.user1Id;
    final today = dailyQuestionDateKey();
    final dq = couple.dailyQuestion;
    final isToday = dq != null && dq['date'] == today;
    final answers = (isToday && dq['answers'] is Map)
        ? Map<String, dynamic>.from(dq['answers'] as Map)
        : const <String, dynamic>{};

    final iAnswered = answers.containsKey(myUid);
    final partnerAnswered = partnerUid != null && answers.containsKey(partnerUid);
    final completed = isSoloLocked ? true : (iAnswered && partnerAnswered);
    final partnerWaitingMe = !isSoloLocked && !iAnswered && partnerAnswered;

    return Tooltip(
      message: s.tr('Pregunta de hoy', 'Today\'s question'),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          ref.read(audioServiceProvider).playTap();
          if (isSoloLocked) {
            showDialog(
              context: context,
              barrierDismissible: true,
              builder: (_) => Dialog(
                backgroundColor: GarabuTheme.paperWhite,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                  side: const BorderSide(color: GarabuTheme.warmSand, width: 1.4),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 26,
                        color: GarabuTheme.primaryBrown,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        s.tr(
                          'Sección de preguntas solamente disponible para parejas. Consigue una pareja o amigo con quien jugar para poder ingresar a esta sección.',
                          'Questions section is only available for couples. Find a partner or friend to play with to unlock this section.',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: GarabuTheme.deepEspresso,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
            return;
          }
          DailyQuestionBottomSheet.show(
            context: context,
            couple: couple,
            pet: pet,
          );
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
              decoration: BoxDecoration(
                color: isSoloLocked
                    ? const Color(0xFFF3EFE9)
                    : (partnerWaitingMe
                        ? const Color(0xFFFFF3E0)
                        : (completed ? const Color(0xFFF3EFE9) : GarabuTheme.paperWhite)),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: partnerWaitingMe
                      ? GarabuTheme.primaryBrown
                      : GarabuTheme.warmSand,
                  width: partnerWaitingMe ? 1.4 : 1.1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: GarabuTheme.deepEspresso.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Icon(
                isSoloLocked
                    ? Icons.lock_outline_rounded
                    : (completed
                        ? Icons.forum_outlined
                        : (partnerWaitingMe
                            ? Icons.mark_chat_unread_rounded
                            : Icons.contact_support_rounded)),
                size: 16,
                color: (isSoloLocked || completed)
                    ? GarabuTheme.textSecondary
                    : GarabuTheme.primaryBrown,
              ),
            ),
            if (!completed && !isSoloLocked)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: partnerWaitingMe
                        ? const Color(0xFFE53935)
                        : const Color(0xFFFF9800),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCoinsChip(PetModel pet) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => ShopBottomSheet.show(context: context, pet: pet),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8E1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFFD54F), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFFA000).withValues(alpha: 0.12),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.monetization_on_rounded, color: Color(0xFFFFA000), size: 15),
            const SizedBox(width: 4),
            Text(
              '${pet.coins}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.deepEspresso,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGarmentEditDock(PetModel pet, CoupleModel couple) {
    final garment = _editingGarment!;
    final degrees = (_editRotation * 180 / pi).round();

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: GarabuTheme.primaryBrown.withValues(alpha: 0.55), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.open_with_rounded, size: 17, color: GarabuTheme.primaryBrown),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Arrastra "${garment.name}" sobre ${pet.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Redibujar prenda',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.brush_rounded, size: 18, color: GarabuTheme.primaryBrown),
                onPressed: () {
                  final target = garment;
                  setState(() => _editingGarment = null);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ClothesCanvasScreen(
                        couple: couple,
                        pet: pet,
                        editingGarmentId: target.id,
                        initialGarmentName: target.name,
                      ),
                    ),
                  );
                },
              ),
              IconButton(
                tooltip: 'Centrar',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.restart_alt_rounded, size: 19, color: GarabuTheme.textSecondary),
                onPressed: () => setState(() {
                  _editOffsetX = 0.0;
                  _editOffsetY = 0.0;
                  _editScale = 1.0;
                  _editRotation = 0.0;
                }),
              ),
              IconButton(
                tooltip: 'Eliminar prenda',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Color(0xFFD32F2F)),
                onPressed: () => _confirmDeleteEditingGarment(pet),
              ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.zoom_in_rounded, size: 16, color: GarabuTheme.textSecondary),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  ),
                  child: Slider(
                    value: _editScale.clamp(0.25, 2.5),
                    min: 0.25,
                    max: 2.5,
                    activeColor: GarabuTheme.primaryBrown,
                    inactiveColor: GarabuTheme.warmSand.withValues(alpha: 0.45),
                    onChanged: (v) => setState(() => _editScale = v),
                  ),
                ),
              ),
              SizedBox(
                width: 38,
                child: Text(
                  '${_editScale.toStringAsFixed(1)}x',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.rotate_right_rounded, size: 16, color: GarabuTheme.textSecondary),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  ),
                  child: Slider(
                    value: _editRotation.clamp(-pi, pi),
                    min: -pi,
                    max: pi,
                    activeColor: GarabuTheme.primaryBrown,
                    inactiveColor: GarabuTheme.warmSand.withValues(alpha: 0.45),
                    onChanged: (v) => setState(() => _editRotation = v),
                  ),
                ),
              ),
              SizedBox(
                width: 34,
                child: Text(
                  '$degrees°',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSavingGarmentEdit
                      ? null
                      : () => setState(() => _editingGarment = null),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GarabuTheme.textSecondary,
                    side: const BorderSide(color: GarabuTheme.warmSand),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: const Text('Cancelar', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isSavingGarmentEdit ? null : () => _saveEditingGarment(pet),
                  icon: _isSavingGarmentEdit
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Aceptar', style: TextStyle(fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCoupleStreakHearts(CoupleModel couple, PetModel? pet) {
    final hasU1 = couple.hasUser1InteractedToday();
    final hasU2 = couple.hasUser2InteractedToday();

    // Color de la racha (fuego naranja si activa, azul hielo si congelada)
    final streakColor = couple.isStreakFrozen
        ? const Color(0xFF0288D1)
        : const Color(0xFFFF7043);

    return InkWell(
      onTap: () => _showStreakDetailsDialog(context, couple, pet),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildPersonHeart(
              name: couple.user1Name,
              hasInteracted: hasU1,
              streakColor: streakColor,
            ),
            if (!couple.isSoloMode) ...[
              const SizedBox(width: 8),
              _buildPersonHeart(
                name: couple.user2Name ?? 'Pareja',
                hasInteracted: hasU2,
                streakColor: streakColor,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPersonHeart({
    required String name,
    required bool hasInteracted,
    required Color streakColor,
  }) {
    return Tooltip(
      message: '$name: ${hasInteracted ? "Interactuó hoy" : "Falta interactuar hoy"}',
      child: Icon(
        hasInteracted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: 16,
        color: hasInteracted ? streakColor : const Color(0xFFBDBDBD),
      ),
    );
  }

  String _formatSpanishBirthDate(DateTime dt) {
    const months = [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
      'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    final local = dt.toLocal();
    final hour12 = local.hour == 0 ? 12 : (local.hour > 12 ? local.hour - 12 : local.hour);
    final amPm = local.hour >= 12 ? 'p. m.' : 'a. m.';
    final minStr = local.minute.toString().padLeft(2, '0');
    return '${local.day} de ${months[local.month - 1]} de ${local.year} · $hour12:$minStr $amPm';
  }

  void _showBirthCertificateDialog(
    BuildContext context,
    CoupleModel couple,
    PetModel pet,
  ) {
    final now = DateTime.now();
    final ageDays = max(0, now.difference(pet.createdAt).inDays);
    final ageLabel = ageDays == 0
        ? 'Recién nacido (hoy)'
        : (ageDays == 1 ? '1 día de vida' : '$ageDays días de vida');
    final parentsText = couple.isSoloMode
        ? couple.user1Name
        : '${couple.user1Name} y ${couple.user2Name ?? "Pareja"}';
    final originLabel = couple.isSoloOrigin
        ? 'Mascota personal (origen individual)'
        : 'Creado en pareja';
    final shortId = pet.id.length > 8 ? pet.id.substring(0, 8).toUpperCase() : pet.id.toUpperCase();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 400),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF8EE),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: GarabuTheme.primaryBrown, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Encabezado oficial vintage
                Row(
                  children: [
                    const Icon(Icons.workspace_premium_rounded, color: GarabuTheme.primaryBrown, size: 22),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ACTA DE NACIMIENTO',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.4,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          Text(
                            'Registro Oficial de Garabu',
                            style: TextStyle(fontSize: 11, color: GarabuTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, color: GarabuTheme.textSecondary),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(color: GarabuTheme.warmSand, thickness: 1.2, height: 18),

                // Retrato oficial del Garabu con su ropa equipada
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GarabuTheme.warmSand, width: 1.5),
                  ),
                  child: GarabuPetAvatar(
                    pet: pet,
                    size: 112,
                    emotion: PetEmotion.happy,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  pet.name,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
                Text(
                  ageLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: GarabuTheme.primaryBrown,
                  ),
                ),
                const SizedBox(height: 14),

                // Campos del acta
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.8)),
                  ),
                  child: Column(
                    children: [
                      _buildCertRow(Icons.cake_outlined, 'Fecha de nacimiento', _formatSpanishBirthDate(pet.createdAt)),
                      const Divider(height: 14, color: GarabuTheme.warmSand),
                      _buildCertRow(Icons.favorite_outline_rounded, 'Cuidadores', parentsText),
                      const Divider(height: 14, color: GarabuTheme.warmSand),
                      _buildCertRow(Icons.auto_awesome_outlined, 'Origen', originLabel),
                      const Divider(height: 14, color: GarabuTheme.warmSand),
                      _buildCertRow(Icons.star_outline_rounded, 'Nivel y EXP', 'Nivel ${pet.level} · ${pet.experience}/${pet.maxExperienceForLevel} EXP'),
                      const Divider(height: 14, color: GarabuTheme.warmSand),
                      _buildCertRow(Icons.local_fire_department_outlined, 'Racha actual', '${couple.streak} ${couple.streak == 1 ? "día" : "días"}'),
                      const Divider(height: 14, color: GarabuTheme.warmSand),
                      _buildCertRow(Icons.checkroom_outlined, 'Colección', '${pet.closet.length} prendas · ${pet.drawnFruits.length} comidas dibujadas'),
                      const Divider(height: 14, color: GarabuTheme.warmSand),
                      _buildCertRow(
                        Icons.volunteer_activism_outlined,
                        'Historial de cuidado',
                        couple.isSoloMode
                            ? '${couple.user1Name}: ${couple.user1CareScore} pts'
                            : '${couple.user1Name}: ${couple.user1CareScore} pts · ${couple.user2Name ?? "Pareja"}: ${couple.user2CareScore} pts',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Sello inferior de ejemplar único
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.verified_rounded, size: 15, color: GarabuTheme.primaryBrown.withValues(alpha: 0.75)),
                    const SizedBox(width: 6),
                    Text(
                      'GARABU ÚNICO · REGISTRO #$shortId',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: GarabuTheme.primaryBrown.withValues(alpha: 0.8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCertRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: GarabuTheme.primaryBrown),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: GarabuTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showStreakDetailsDialog(BuildContext context, CoupleModel couple, PetModel? pet) {
    final hasU1 = couple.hasUser1InteractedToday();
    final hasU2 = couple.hasUser2InteractedToday();
    final bothDone = couple.hasBothInteractedToday();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(
              couple.isStreakFrozen
                  ? Icons.ac_unit_rounded
                  : Icons.local_fire_department_rounded,
              color: couple.isStreakFrozen
                  ? const Color(0xFF0288D1)
                  : const Color(0xFFFF7043),
              size: 26,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                couple.isStreakFrozen
                    ? 'Racha Congelada (${couple.streak} días)'
                    : 'Racha de ${couple.streak} días',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                  color: GarabuTheme.deepEspresso,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              couple.isSoloMode
                  ? (bothDone
                      ? '¡Excelente! Hoy ya cuidaste de tu Garabu y tu racha sigue ardiendo.'
                      : 'Interactúa con tu Garabu cada día para mantener viva tu racha.')
                  : (bothDone
                      ? '¡Excelente! Ambos han interactuado con Garabu hoy y la racha se mantendrá ardiendo con fuerza.'
                      : 'Para mantener la racha viva y evitar que se enfríe, ambos miembros de la pareja deben interactuar con la mascota cada día.'),
              style: const TextStyle(
                fontSize: 13.5,
                color: GarabuTheme.deepEspresso,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 14),

            // Estado de Usuario 1
            _buildPartnerStreakStatusTile(
              name: couple.user1Name,
              hasInteracted: hasU1,
            ),
            if (!couple.isSoloMode) ...[
              const SizedBox(height: 8),
              _buildPartnerStreakStatusTile(
                name: couple.user2Name ?? 'Pareja',
                hasInteracted: hasU2,
              ),
            ],

            if (couple.isStreakFrozen) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F5FE),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF81D4FA)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: Color(0xFF0288D1), size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'La racha se enfrió porque faltó una interacción diaria. ¡Puedes descongelarla gratis!',
                        style: TextStyle(fontSize: 12, color: Color(0xFF01579B)),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (pet != null) ...[
              const SizedBox(height: 14),
              _buildStreakMilestonesSection(ctx, couple, pet),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _showBirthCertificateDialog(context, couple, pet);
                  },
                  icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                  label: Text(
                    ref.read(appStringsProvider).tr('Acta de Nacimiento', 'Birth Certificate'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: GarabuTheme.primaryBrown,
                    side: const BorderSide(color: GarabuTheme.primaryBrown, width: 1.3),
                    backgroundColor: const Color(0xFFFDF8EE),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (couple.isStreakFrozen)
            ElevatedButton(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.of(ctx).pop();
                await ref.read(lobbyRepositoryProvider).restoreFrozenStreak(couple.id);
                if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('¡Racha descongelada con éxito! A seguir cuidando de Garabu'),
                      backgroundColor: Color(0xFFFF7043),
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF7043),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Descongelar Gratis', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cerrar', style: TextStyle(color: GarabuTheme.primaryBrown)),
          ),
        ],
      ),
    );
  }

  Widget _buildStreakMilestonesSection(
    BuildContext dialogCtx,
    CoupleModel couple,
    PetModel pet,
  ) {
    final s = ref.read(appStringsProvider);
    final milestones = <({int day, int coins, String label})>[
      (day: 3, coins: 120, label: s.tr('Día 3 · +120 monedas', 'Day 3 · +120 coins')),
      (day: 7, coins: 250, label: s.tr('Día 7 · +250 monedas', 'Day 7 · +250 coins')),
      (
        day: 14,
        coins: 500,
        label: s.tr('Día 14 · +500 y +2 clóset', 'Day 14 · +500 & +2 closet'),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBF2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GarabuTheme.warmSand),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.tr('Hitos de Racha', 'Streak Milestones'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: GarabuTheme.primaryBrown,
            ),
          ),
          const SizedBox(height: 6),
          for (final m in milestones)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Icon(
                    couple.claimedStreakMilestones.contains(m.day)
                        ? Icons.check_circle_rounded
                        : (couple.streak >= m.day
                            ? Icons.card_giftcard_rounded
                            : Icons.lock_outline_rounded),
                    size: 16,
                    color: couple.claimedStreakMilestones.contains(m.day)
                        ? const Color(0xFF2E7D32)
                        : (couple.streak >= m.day
                            ? const Color(0xFFE65100)
                            : GarabuTheme.textSecondary),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      m.label,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  if (couple.claimedStreakMilestones.contains(m.day))
                    Text(
                      s.tr('Listo', 'Done'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2E7D32),
                      ),
                    )
                  else if (couple.streak >= m.day)
                    InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.of(dialogCtx).pop();
                        final ok = await ref
                            .read(lobbyRepositoryProvider)
                            .claimStreakMilestone(
                              coupleId: couple.id,
                              milestoneDay: m.day,
                            );
                        if (ok) {
                          await ref.read(petRepositoryProvider).addCoins(
                                petId: pet.id,
                                amount: m.coins,
                              );
                          ref.read(audioServiceProvider).playWin();
                          if (mounted) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  s.tr(
                                    '¡Hito de ${m.day} días reclamado! +${m.coins} monedas',
                                    'Day ${m.day} milestone claimed! +${m.coins} coins',
                                  ),
                                ),
                                backgroundColor: const Color(0xFF2E7D32),
                              ),
                            );
                          }
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE65100),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          s.tr('Reclamar', 'Claim'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  else
                    Text(
                      '${couple.streak}/${m.day}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: GarabuTheme.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPartnerStreakStatusTile({
    required String name,
    required bool hasInteracted,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: hasInteracted
            ? const Color(0xFFFFF3E0)
            : GarabuTheme.warmSand.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hasInteracted
              ? const Color(0xFFFFB74D)
              : GarabuTheme.warmSand.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasInteracted ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 18,
            color: hasInteracted ? const Color(0xFFFF7043) : const Color(0xFF9E9E9E),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              name,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: GarabuTheme.deepEspresso,
              ),
            ),
          ),
          Text(
            hasInteracted ? 'Completado hoy 🔥' : 'Falta interactuar ⏳',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: hasInteracted ? const Color(0xFFE65100) : const Color(0xFF757575),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Escuchar reconexión de red para sincronizar monedas ganadas sin internet
    ref.listen<AsyncValue<bool>>(connectivityStatusProvider, (prev, next) {
      if (next.value == true && prev?.value == false) {
        _syncOfflineRewardsIfNeeded();
      }
    });

    final coupleAsync = ref.watch(currentCoupleProvider(widget.couple.id));
    final currentCouple = coupleAsync.value ?? widget.couple;
    final myUidForGate = ref.watch(currentUserProvider)?.id;
    // Verificar expiración por reloj de visita 24h o pérdida de acceso en cada rebuild (no solo en snapshots)
    if (myUidForGate != null &&
        !currentCouple.hasAccessForUser(myUidForGate) &&
        !_hasRedirectedOutOfRoom) {
      _hasRedirectedOutOfRoom = true;
      unawaited(HomeWidgetService.clearPetWidget());
      ref.read(authRepositoryProvider).clearUserCoupleId(myUidForGate);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AppRouter()),
          (_) => false,
        );
      });
    }
    final activePetId = currentCouple.resolvedActivePetId;

    if (activePetId == null) {
      return Scaffold(
        backgroundColor: GarabuTheme.background,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: GarabuTheme.primaryBrown),
              const SizedBox(height: 16),
              const Text('Buscando mascota...'),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () async {
                  final uid = ref.read(currentUserProvider)?.id;
                  if (uid != null) {
                    await ref.read(authRepositoryProvider).clearUserCoupleId(uid);
                  }
                  if (context.mounted) {
                    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const AppRouter()),
                      (_) => false,
                    );
                  }
                },
                child: const Text('Volver al inicio'),
              ),
            ],
          ),
        ),
      );
    }

    final petAsync = ref.watch(currentPetProvider(activePetId));
    final lettersAsync = ref.watch(lettersProvider(currentCouple.id));

    // Escuchar eventos de pareja (juegos y actividad) para disparar notificaciones
    ref.listen<AsyncValue<CoupleModel?>>(currentCoupleProvider(widget.couple.id), (prev, next) {
      _handleCoupleUpdatesForNotifications(
        _previousCoupleSnapshot ?? prev?.value,
        next.value,
        petAsync.value,
      );
    });

    // Escuchar nuevas cartas enviadas por la pareja
    ref.listen<AsyncValue<List<LetterModel>>>(lettersProvider(currentCouple.id), (prev, next) {
      final list = next.value;
      if (list == null) return;
      final myUid = ref.read(currentUserProvider)?.id;
      if (!_hasLoadedInitialLetters) {
        _hasLoadedInitialLetters = true;
        _knownLetterIds = list.map((l) => l.id).toSet();
        return;
      }
      final settings = ref.read(notificationSettingsProvider);
      for (final letter in list) {
        if (!_knownLetterIds.contains(letter.id)) {
          _knownLetterIds.add(letter.id);
          if (settings.lettersEnabled && letter.senderId != myUid) {
            ref.read(notificationServiceProvider).showImmediateNotification(
                  title: petAsync.value?.name ?? 'Garabu',
                  body: '${letter.senderName} te envió una carta nueva',
                  petImageUrl: petAsync.value?.bodyImageUrl,
                );
          }
        }
      }
    });

    if (petAsync.value != null) {
      final livePet = petAsync.value!;
      _maybeSyncVitalNotifications(livePet);
      HomeWidgetService.syncPetWidget(
        pet: livePet,
        couple: currentCouple,
        currentUserId: ref.read(currentUserProvider)?.id,
      );
      _scheduleWidgetFullAvatarCapture(livePet, currentCouple);
    }

    final unreadLettersCount = lettersAsync.value
            ?.where((l) => !l.isRead && l.senderId != ref.read(currentUserProvider)?.id)
            .length ??
        0;
    final myCurrentUid = ref.watch(currentUserProvider)?.id ?? currentCouple.user1Id;
    final waitingP2PGameKey = P2PGameSession.findPartnerWaitingGameKey(
      activeP2P: currentCouple.activeP2PGame,
      myUserId: myCurrentUid,
    );
    final isMyTttTurnNow = currentCouple.activeTicTacToe != null &&
        currentCouple.activeTicTacToe!['status'] == 'playing' &&
        currentCouple.activeTicTacToe!['turnUserId'] == myCurrentUid;
    final hasGameInviteAlert = waitingP2PGameKey != null || isMyTttTurnNow;
    final custodyReq = currentCouple.activeCustodyRequest;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: SafeArea(
        child: petAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(color: GarabuTheme.primaryBrown),
          ),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (pet) {
            if (pet == null) {
              return const Center(child: Text('Mascota no encontrada'));
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final isWideScreen = constraints.maxWidth >= 760;
                final availableHeight = constraints.maxHeight - 160.0;
                final availableWidth = isWideScreen
                    ? (constraints.maxWidth - 280.0)
                    : (constraints.maxWidth - 32.0);

                final petBoxDimension = min(availableHeight, availableWidth).clamp(240.0, 420.0);
                final canvasSize = Size(petBoxDimension, petBoxDimension);

                final petEmotion = _resolvePetEmotion(pet);

                // Widget de la mascota interactiva
                final petContainerWidget = DragTarget<FruitInfo>(
                  onWillAcceptWithDetails: (details) {
                    setState(() => _isFeedingMouthHovered = true);
                    return true;
                  },
                  onLeave: (_) {
                    setState(() => _isFeedingMouthHovered = false);
                  },
                  onAcceptWithDetails: (details) {
                    _feedPetDirectly(pet, details.data);
                  },
                  builder: (context, candidateData, rejectedData) {
                    return GestureDetector(
                      onTapDown: _editingGarment != null
                          ? null
                          : (details) {
                              if (_heldFruit != null) {
                                _feedPetDirectly(pet, _heldFruit!);
                              } else {
                                _onPetStroke(pet, details.localPosition);
                              }
                            },
                      onScaleStart: _editingGarment == null
                          ? null
                          : (details) {
                              _editStartOffset = Offset(_editOffsetX, _editOffsetY);
                              _editStartFocal = details.localFocalPoint;
                              _editStartScale = _editScale;
                              _editStartRotation = _editRotation;
                            },
                      onScaleUpdate: _editingGarment == null
                          ? (details) => _onPetStroke(pet, details.localFocalPoint)
                          : (details) {
                              final delta = details.localFocalPoint - _editStartFocal;
                              final limit = canvasSize.width * 0.75;
                              setState(() {
                                _editOffsetX =
                                    (_editStartOffset.dx + delta.dx).clamp(-limit, limit);
                                _editOffsetY =
                                    (_editStartOffset.dy + delta.dy).clamp(-limit, limit);
                                if (details.pointerCount >= 2) {
                                  _editScale =
                                      (_editStartScale * details.scale).clamp(0.25, 2.5);
                                  _editRotation =
                                      (_editStartRotation + details.rotation).clamp(-pi, pi);
                                }
                              });
                            },
                      child: Container(
                        key: _petContainerKey,
                        width: canvasSize.width,
                        height: canvasSize.height,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: (_isFeedingMouthHovered || _editingGarment != null)
                                ? GarabuTheme.primaryBrown
                                : GarabuTheme.warmSand,
                            width: (_isFeedingMouthHovered || _editingGarment != null) ? 2.8 : 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _isFeedingMouthHovered
                                  ? GarabuTheme.primaryBrown.withValues(alpha: 0.25)
                                  : Colors.black.withValues(alpha: 0.06),
                              blurRadius: _isFeedingMouthHovered ? 24 : 16,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
                            // 1. Fondo estático (NO se mueve con la respiración/ronroneo del muñeco)
                            if (pet.resolvedBackgroundUrl != null && pet.resolvedBackgroundUrl!.isNotEmpty)
                              GarabuImage(
                                imageUrl: pet.resolvedBackgroundUrl,
                                width: canvasSize.width,
                                height: canvasSize.height,
                                fit: BoxFit.cover,
                              )
                            else
                              const NotebookBackground(),

                            // 2. Capa animada exclusiva para el muñeco y su ropita anclada
                            AnimatedBuilder(
                              animation: Listenable.merge([
                                _bounceAnimation,
                                _squashController,
                                _purrController,
                              ]),
                              builder: (context, child) {
                                final isStill = pet.isSleeping || _editingGarment != null;
                                final bounce = isStill ? 0.0 : _bounceAnimation.value;
                                final purrScale = isStill ? 1.0 : _purrScaleAnimation.value;
                                final purrRot = isStill ? 0.0 : _purrRotateAnimation.value;
                                final squashX = isStill ? 1.0 : _scaleXAnimation.value;
                                final squashY = isStill ? 1.0 : _scaleYAnimation.value;

                                return Transform.translate(
                                  offset: Offset(0, bounce),
                                  child: Transform.rotate(
                                    angle: purrRot,
                                    alignment: Alignment.bottomCenter,
                                    child: Transform.scale(
                                      scaleX: squashX * purrScale,
                                      scaleY: squashY * purrScale,
                                      alignment: Alignment.bottomCenter,
                                      child: child,
                                    ),
                                  ),
                                );
                              },
                              child: Stack(
                                children: [
                                  // Silueta / Cuerpo de la mascota
                                  GarabuImage(
                                    imageUrl: pet.bodyImageUrl,
                                    width: canvasSize.width,
                                    height: canvasSize.height,
                                    fit: BoxFit.contain,
                                  ),

                                  // Ojos sincronizados simultáneos
                                  AnimatedBuilder(
                                    animation: _blinkController,
                                    builder: (context, _) {
                                      final double progress = pet.isSleeping ? 1.0 : _blinkController.value;
                                      final lookDir = _calculateLookDirection(canvasSize);
                                      return Stack(
                                        children: [
                                          StaticEyeOverlay(
                                            position: pet.eyesConfig.leftEye,
                                            canvasSize: canvasSize,
                                            color: Color(pet.eyesConfig.color),
                                            hasEyelashes: pet.eyesConfig.hasEyelashes,
                                            isLeft: true,
                                            blinkProgress: progress,
                                            isHappy: _isPetHappy,
                                            emotion: petEmotion,
                                            lookDirection: lookDir,
                                          ),
                                          StaticEyeOverlay(
                                            position: pet.eyesConfig.rightEye,
                                            canvasSize: canvasSize,
                                            color: Color(pet.eyesConfig.color),
                                            hasEyelashes: pet.eyesConfig.hasEyelashes,
                                            isLeft: false,
                                            blinkProgress: progress,
                                            isHappy: _isPetHappy,
                                            emotion: petEmotion,
                                            lookDirection: lookDir,
                                          ),
                                        ],
                                      );
                                    },
                                  ),

                                  // Boca interactiva anclada
                                  _buildPetMouth(pet, canvasSize, petEmotion),

                                  // Prendas activas del Clóset (hasta 5 prendas con sus offsets y transformaciones)
                                  ..._buildEquippedGarments(pet, canvasSize),
                                ],
                              ),
                            ),

                            // Modo Noche (Luz apagada): Cubre y oscurece todo el cuarto y la mascota armónicamente
                            if (pet.isSleeping)
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: const Color(0xC70B1020),
                                      borderRadius: BorderRadius.circular(24),
                                    ),
                                  ),
                                ),
                              ),

                            // 4. Partículas de caricias aisladas en ValueListenableBuilder
                            ValueListenableBuilder<List<_SketchParticleData>>(
                              valueListenable: _particlesNotifier,
                              builder: (context, particles, _) {
                                return Stack(
                                  children: particles.map((p) => _SketchParticleWidget(
                                    key: p.key,
                                    particle: p,
                                    onDismissed: () {
                                      final current = List<_SketchParticleData>.from(_particlesNotifier.value)
                                        ..removeWhere((item) => item.key == p.key);
                                      _particlesNotifier.value = current;
                                    },
                                  )).toList(),
                                );
                              },
                            ),

                            // 5. Globo de diálogo, aviso de sueño/descanso completo o Zzz si duerme
                            if (_speechBubbleText != null || pet.isSleeping || pet.isFallingAsleep)
                              Positioned(
                                top: 12,
                                left: 16,
                                right: 16,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: pet.isFullyRested
                                          ? const Color(0xFFFFF8E1)
                                          : (pet.isSleeping
                                              ? const Color(0xFF1E2638)
                                              : Colors.white.withValues(alpha: 0.95)),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: pet.isFullyRested
                                            ? const Color(0xFFFFA000)
                                            : (pet.isSleeping
                                                ? const Color(0xFF5C6BC0)
                                                : GarabuTheme.primaryBrown),
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.08),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      pet.isFullyRested
                                          ? '¡Ya dormí suficiente! Enciende la luz'
                                          : (pet.isSleeping
                                              ? 'Zzz... ${pet.energyPercent}%'
                                              : (_speechBubbleText ?? 'Me estoy cayendo de sueño...')),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: pet.isFullyRested
                                            ? const Color(0xFFE65100)
                                            : (pet.isSleeping
                                                ? const Color(0xFFC5CAE9)
                                                : GarabuTheme.deepEspresso),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );

                return MouseRegion(
                  onHover: (event) {
                    if (_heldFruit != null) {
                      setState(() => _pointerPosition = event.position);
                      _checkMouthHover(event.position, pet);
                    }
                  },
                  child: Listener(
                    behavior: HitTestBehavior.translucent,
                    onPointerDown: (event) {
                      if (_heldFruit != null) {
                        setState(() => _pointerPosition = event.position);
                        _checkMouthHover(event.position, pet);
                      }
                    },
                    onPointerMove: (event) {
                      if (_heldFruit != null) {
                        setState(() => _pointerPosition = event.position);
                        _checkMouthHover(event.position, pet);
                      }
                    },
                    onPointerUp: (event) {
                      if (_heldFruit != null) {
                        _checkFeedHit(event.position, pet);
                      }
                    },
                    child: Stack(
                      key: _dashboardStackKey,
                      children: [
                        // Capturador ligero del Garabu completo (cuerpo + rostro + ropa) para el Widget de Android
                        if (HomeWidgetService.isSupported)
                          Positioned(
                            left: 0,
                            top: 0,
                            child: IgnorePointer(
                              child: Opacity(
                                opacity: 0.005,
                                child: RepaintBoundary(
                                  key: _widgetAvatarCaptureKey,
                                  child: SizedBox(
                                    width: 144,
                                    height: 144,
                                    child: GarabuPetAvatar(
                                      pet: pet,
                                      size: 144,
                                      emotion: petEmotion,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Contenido Principal Nativo (Sin scroll de página web en móvil)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
                          child: Column(
                            children: [
                              // 1. Barra Superior Nativa (Racha, Nombre de mascota, Lenguaje, Modo Noche, Editar Cuerpo, Salir)
                              Row(
                                children: [
                                  // Racha de Pareja: Llama superior + Corazones individuales abajo
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Chip de Llama y Racha
                                      GestureDetector(
                                        onTap: () => _showStreakDetailsDialog(context, currentCouple, pet),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: currentCouple.isStreakFrozen
                                                ? const Color(0xFFE1F5FE)
                                                : Colors.white,
                                            borderRadius: BorderRadius.circular(16),
                                            border: Border.all(
                                              color: currentCouple.isStreakFrozen
                                                  ? const Color(0xFF0288D1)
                                                  : (currentCouple.hasBothInteractedToday()
                                                      ? const Color(0xFFFF7043)
                                                      : GarabuTheme.warmSand),
                                              width: currentCouple.isStreakFrozen || currentCouple.hasBothInteractedToday() ? 1.6 : 1.0,
                                            ),
                                            boxShadow: [
                                              if (currentCouple.hasBothInteractedToday() && !currentCouple.isStreakFrozen)
                                                BoxShadow(
                                                  color: const Color(0xFFFF7043).withValues(alpha: 0.18),
                                                  blurRadius: 6,
                                                  offset: const Offset(0, 2),
                                                ),
                                            ],
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                currentCouple.isStreakFrozen
                                                    ? Icons.ac_unit_rounded
                                                    : Icons.local_fire_department_rounded,
                                                color: currentCouple.isStreakFrozen
                                                    ? const Color(0xFF0288D1)
                                                    : const Color(0xFFFF7043),
                                                size: 17,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                '${currentCouple.streak}',
                                                style: TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: currentCouple.isStreakFrozen
                                                      ? const Color(0xFF0277BD)
                                                      : GarabuTheme.deepEspresso,
                                                ),
                                              ),
                                              if (currentCouple.isStreakFrozen) ...[
                                                const SizedBox(width: 3),
                                                const Icon(
                                                  Icons.touch_app_rounded,
                                                  color: Color(0xFF0288D1),
                                                  size: 13,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 3),

                                      // Corazones de racha (1 en modo solo, 2 en pareja)
                                      _buildCoupleStreakHearts(currentCouple, pet),
                                    ],
                                  ),
                                  const SizedBox(width: 8),

                                  // Nombre de la Mascota (+ etiqueta sutil de Visita 24h si aplica)
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          pet.name,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: GarabuTheme.deepEspresso,
                                            letterSpacing: -0.3,
                                          ),
                                        ),
                                        if (currentCouple.isGuestVisitor(ref.read(currentUserProvider)?.id))
                                          Container(
                                            margin: const EdgeInsets.only(top: 2),
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE1F5FE),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: const Color(0xFF81D4FA)),
                                            ),
                                            child: Text(
                                              'Visita · ${currentCouple.guestVisitRemaining()?.inHours ?? 0}h',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF0277BD),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),

                                  // Botón de Enseñar Lenguaje
                                  IconButton(
                                    tooltip: 'Enseñar frases a ${pet.name}',
                                    icon: const Icon(
                                      Icons.record_voice_over_rounded,
                                      color: GarabuTheme.primaryBrown,
                                      size: 22,
                                    ),
                                    onPressed: () => LanguageBottomSheet.show(context, pet),
                                  ),

                                  // Botón de Apagar / Encender la luz
                                  IconButton(
                                    tooltip: pet.isSleeping ? 'Encender la luz' : 'Apagar la luz (Dormir)',
                                    icon: Icon(
                                      pet.isSleeping ? Icons.lightbulb : Icons.lightbulb_outline_rounded,
                                      color: pet.isSleeping ? const Color(0xFFFFD54F) : GarabuTheme.primaryBrown,
                                      size: 22,
                                    ),
                                    onPressed: () => _toggleLight(pet),
                                  ),

                                  // Botón para editar la forma del cuerpo y carita (oculto para visitas 24h)
                                  if (!currentCouple.isGuestVisitor(ref.read(currentUserProvider)?.id))
                                    IconButton(
                                      tooltip: 'Editar cuerpo de ${pet.name}',
                                      icon: const Icon(
                                        Icons.edit_note_rounded,
                                        color: GarabuTheme.primaryBrown,
                                        size: 24,
                                      ),
                                      onPressed: () {
                                        Navigator.of(context).push(
                                          MaterialPageRoute(
                                            builder: (_) => BodyCanvasScreen(
                                              couple: currentCouple,
                                              petName: pet.name,
                                              existingPet: pet,
                                            ),
                                          ),
                                        );
                                      },
                                    ),

                                  // Botón de Ajustes (con punto de alerta si hay solicitud de custodia activa)
                                  Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      IconButton(
                                        tooltip: 'Ajustes',
                                        icon: const Icon(Icons.settings_rounded, color: GarabuTheme.primaryBrown, size: 22),
                                        onPressed: () => SettingsBottomSheet.show(
                                          context: context,
                                          couple: currentCouple,
                                          pet: pet,
                                        ),
                                      ),
                                      if (currentCouple.activeCustodyRequest != null)
                                        Positioned(
                                          right: 8,
                                          top: 8,
                                          child: Container(
                                            width: 10,
                                            height: 10,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE65100),
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white, width: 1.5),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),

                              // Barras de estadísticas compactas + Monedas visibles en móvil
                              const SizedBox(height: 6),
                              if (!isWideScreen)
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    _buildCoinsChip(pet),
                                    _buildParkChip(pet, currentCouple),
                                    _buildDailyQuestionChip(pet, currentCouple),
                                    PetVitalBars(pet: pet, isCompact: true),
                                    InkWell(
                                      onTap: () => setState(() => _showStatsDrawer = !_showStatsDrawer),
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.8),
                                          shape: BoxShape.circle,
                                          border: Border.all(color: GarabuTheme.warmSand),
                                        ),
                                        child: Icon(
                                          _showStatsDrawer ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                                          size: 16,
                                          color: GarabuTheme.primaryBrown,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                // Banner persistente de Solicitud de Custodia (imposible de pasar por alto)
                                if (custodyReq != null) ...[
                                  const SizedBox(height: 6),
                                  Builder(
                                    builder: (_) {
                                      final s = ref.watch(appStringsProvider);
                                      final isDisputed = custodyReq['status'] == 'disputed';
                                      final iRequested = custodyReq['requesterId'] == myCurrentUid;
                                      final reqName = (custodyReq['requesterName'] as String?) ??
                                          (myCurrentUid == currentCouple.user1Id
                                              ? (currentCouple.user2Name ?? s.tr('Tu pareja', 'Your partner'))
                                              : currentCouple.user1Name);
                                      final bannerMsg = isDisputed
                                          ? s.tr('Custodia en disputa · toca para revisar',
                                              'Custody disputed · tap to review')
                                          : (iRequested
                                              ? s.tr('Solicitud de custodia enviada · toca para ver',
                                                  'Custody request sent · tap to view')
                                              : s.tr('$reqName solicitó la custodia · toca para responder',
                                                  '$reqName requested custody · tap to reply'));
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () => SettingsBottomSheet.show(
                                          context: context,
                                          couple: currentCouple,
                                          pet: pet,
                                        ),
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFEBEE),
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(
                                              color: const Color(0xFFD32F2F),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.gavel_rounded,
                                                  size: 17, color: Color(0xFFD32F2F)),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  bannerMsg,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFFB71C1C),
                                                  ),
                                                ),
                                              ),
                                              const Icon(Icons.chevron_right_rounded,
                                                  size: 18, color: Color(0xFFD32F2F)),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],

                                // Banner en vivo cuando tu pareja te espera en una partida P2P
                                if (waitingP2PGameKey != null) ...[
                                  const SizedBox(height: 6),
                                  Builder(
                                    builder: (_) {
                                      final s = ref.watch(appStringsProvider);
                                      final hostName =
                                          (currentCouple.activeP2PGame?['hostName'] as String?) ??
                                              (myCurrentUid == currentCouple.user1Id
                                                  ? (currentCouple.user2Name ?? s.tr('Tu pareja', 'Your partner'))
                                                  : currentCouple.user1Name);
                                      final gameName = p2pGameDisplayTitle(
                                        waitingP2PGameKey,
                                        isEn: s.isEn,
                                      );
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () {
                                          if (pet.isSleeping) {
                                            _showSleepingLockDialog(pet);
                                            return;
                                          }
                                          if (_isPetTooTired(pet)) {
                                            _showTooTiredDialog(pet, forPark: false);
                                            return;
                                          }
                                          final screen = buildCoupleGameScreenByKey(
                                            waitingP2PGameKey,
                                            pet,
                                            currentCouple,
                                          );
                                          if (screen != null) {
                                            ref.read(audioServiceProvider).playTap();
                                            P2PLaunchBridge.setNextMode(
                                              waitingP2PGameKey,
                                              P2PPlayMode.online,
                                            );
                                            Navigator.of(context).push(
                                              MaterialPageRoute(builder: (_) => screen),
                                            );
                                          }
                                        },
                                        child: Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE8F5E9),
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(
                                              color: const Color(0xFF2E7D32),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.sports_esports_rounded,
                                                  size: 17, color: Color(0xFF2E7D32)),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  s.tr(
                                                    '$hostName te espera en $gameName',
                                                    '$hostName is waiting in $gameName',
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF1B5E20),
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                    horizontal: 9, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF2E7D32),
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  s.tr('Unirse', 'Join'),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],

                                // 2. Área Central del Héroe
                              Expanded(
                                child: Center(
                                  child: isWideScreen
                                      ? Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            petContainerWidget,
                                            const SizedBox(width: 28),
                                            Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    _buildCoinsChip(pet),
                                                    const SizedBox(width: 8),
                                                    _buildParkChip(pet, currentCouple),
                                                    const SizedBox(width: 6),
                                                    _buildDailyQuestionChip(pet, currentCouple),
                                                  ],
                                                ),
                                                const SizedBox(height: 10),
                                                PetVitalBars(pet: pet),
                                              ],
                                            ),
                                          ],
                                        )
                                      : petContainerWidget,
                                ),
                              ),

                              // 3. Dock Flotante de Acciones Inferior (o barra directa de edición de prenda)
                              if (_editingGarment != null)
                                _buildGarmentEditDock(pet, currentCouple)
                              else
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.95),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(color: GarabuTheme.warmSand.withValues(alpha: 0.8)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.05),
                                      blurRadius: 10,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    // 1. Alimentar / Mochila (overlay in-stack para arrastre en 1 solo gesto)
                                    _buildDockButton(
                                      icon: Icons.restaurant_rounded,
                                      label: ref.watch(appStringsProvider).food,
                                      badgeText: '${pet.foodInventory.values.fold(0, (a, b) => a + b)}',
                                      onTap: () {
                                        if (pet.isSleeping) {
                                          _showSleepingLockDialog(pet);
                                          return;
                                        }
                                        setState(() => _showPantryOverlay = true);
                                      },
                                    ),

                                    // 2. Tienda de Alimentos
                                    _buildDockButton(
                                      icon: Icons.storefront_rounded,
                                      label: ref.watch(appStringsProvider).shop,
                                      onTap: () => ShopBottomSheet.show(
                                        context: context,
                                        pet: pet,
                                        maxClosetSlots: kMaxClosetSlots +
                                            (currentCouple.claimedStreakMilestones.contains(14) ? 2 : 0),
                                      ),
                                    ),

                                    // 3. Clóset
                                    _buildDockButton(
                                      icon: Icons.checkroom_rounded,
                                      label: ref.watch(appStringsProvider).closet,
                                      badgeText:
                                          '${pet.closet.length}/${kMaxClosetSlots + (currentCouple.claimedStreakMilestones.contains(14) ? 2 : 0)}',
                                      onTap: () => ClosetBottomSheet.show(
                                        context,
                                        currentCouple,
                                        pet,
                                        onEditGarmentPosition: _startEditingGarment,
                                      ),
                                    ),

                                    // 4. Buzón de cartas
                                    _buildDockButton(
                                      icon: Icons.mail_outline_rounded,
                                      label: ref.watch(appStringsProvider).mailbox,
                                      badgeText: unreadLettersCount > 0 ? '$unreadLettersCount' : null,
                                      badgeColor: const Color(0xFFE53935),
                                      onTap: () => MailboxBottomSheet.show(
                                        context,
                                        currentCouple,
                                        pet: pet,
                                      ),
                                    ),

                                    // 5. Fondos
                                    _buildDockButton(
                                      icon: Icons.wallpaper_rounded,
                                      label: ref.watch(appStringsProvider).background,
                                      onTap: () => Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => BackgroundCanvasScreen(pet: pet),
                                        ),
                                      ),
                                    ),

                                    // 6. Minijuegos en pareja
                                    _buildDockButton(
                                      icon: Icons.sports_esports_rounded,
                                      label: ref.watch(appStringsProvider).games,
                                      badgeText: hasGameInviteAlert ? '!' : null,
                                      badgeColor: const Color(0xFF2E7D32),
                                      onTap: () {
                                        if (pet.isSleeping) {
                                          _showSleepingLockDialog(pet);
                                          return;
                                        }
                                        if (_isPetTooTired(pet)) {
                                          _showTooTiredDialog(pet, forPark: false);
                                          return;
                                        }
                                        GameCenterBottomSheet.show(context, pet, currentCouple);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Desplegable de estadísticas detalladas en móvil si está abierto
                        if (!isWideScreen && _showStatsDrawer)
                          Positioned(
                            top: 80,
                            left: 20,
                            right: 20,
                            child: Center(
                              child: Material(
                                elevation: 8,
                                borderRadius: BorderRadius.circular(20),
                                child: PetVitalBars(pet: pet),
                              ),
                            ),
                          ),

                        // Notificación minimalista flotante con la imagen del personaje
                        if (_activeBannerNotif != null && _heldFruit == null)
                          Positioned(
                            top: 10,
                            left: 16,
                            right: 16,
                            child: SafeArea(
                              child: GestureDetector(
                                onTap: () => setState(() => _activeBannerNotif = null),
                                child: Material(
                                  elevation: 6,
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white.withValues(alpha: 0.96),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: GarabuTheme.primaryBrown.withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 34,
                                          height: 34,
                                          padding: const EdgeInsets.all(2),
                                          decoration: BoxDecoration(
                                            color: GarabuTheme.paperWhite,
                                            shape: BoxShape.circle,
                                            border: Border.all(color: GarabuTheme.warmSand),
                                          ),
                                          child: _activeBannerNotif!.petImageUrl != null
                                              ? GarabuImage(
                                                  imageUrl: _activeBannerNotif!.petImageUrl,
                                                  fit: BoxFit.contain,
                                                )
                                              : const Icon(
                                                  Icons.notifications_rounded,
                                                  size: 18,
                                                  color: GarabuTheme.primaryBrown,
                                                ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _activeBannerNotif!.body,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: GarabuTheme.deepEspresso,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Barra flotante de guía al sostener comida
                        if (_heldFruit != null)
                          Positioned(
                            top: 12,
                            left: 16,
                            right: 16,
                            child: SafeArea(
                              child: Material(
                                elevation: 6,
                                borderRadius: BorderRadius.circular(20),
                                color: GarabuTheme.paperWhite,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: _heldFruit!.color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          ref.watch(appStringsProvider).tr(
                                            'Lleva ${_heldFruit!.name.toLowerCase()} a la boca de ${pet.name}',
                                            'Drag ${_heldFruit!.nameEn.toLowerCase()} to ${pet.name}\'s mouth',
                                          ),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: GarabuTheme.deepEspresso,
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Cancelar',
                                        icon: const Icon(Icons.close_rounded, size: 20, color: GarabuTheme.textSecondary),
                                        onPressed: () {
                                          setState(() {
                                            _heldFruit = null;
                                            _isFeedingMouthHovered = false;
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Alacena embebida en el Stack (permite arrastrar directo desde el cajoncito sin soltar el dedo)
                        if (_showPantryOverlay && _heldFruit == null)
                          Positioned.fill(
                            child: Stack(
                              children: [
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => setState(() => _showPantryOverlay = false),
                                  child: Container(
                                    color: Colors.black.withValues(alpha: 0.34),
                                  ),
                                ),
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FeedBottomSheet(
                                    pet: pet,
                                    embeddedInStack: true,
                                    onClose: () => setState(() => _showPantryOverlay = false),
                                    onOpenShop: () => ShopBottomSheet.show(context: context, pet: pet),
                                    onFruitFed: (fruit) => _onFruitFed(pet, fruit),
                                    onFruitDragStart: (fruit, pos, pointerId) =>
                                        _onFruitDragStart(pet, fruit, pos, pointerId),
                                    onWaterGiven: () => _onWaterGiven(pet),
                                  ),
                                ),
                              ],
                            ),
                          ),

                        // Fruta o poción que se queda pegada EXACTAMENTE bajo el dedo o cursor
                        if (_heldFruit != null)
                          Builder(
                            builder: (_) {
                              final localPos = _globalToDashboardStack(_pointerPosition);
                              return Positioned(
                                left: localPos.dx - 32,
                                top: localPos.dy - 32,
                                child: IgnorePointer(
                                  child: Material(
                                    color: Colors.transparent,
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: _heldFruit!.color.withValues(alpha: 0.35),
                                            blurRadius: 16,
                                            spreadRadius: 2,
                                          ),
                                        ],
                                      ),
                                      child: _heldFruit!.isEnergyPotion
                                          ? const EnergyPotionDoodleWidget(size: 62)
                                          : (pet.drawnFruits[_heldFruit!.key] != null
                                              ? GarabuImage(
                                                  imageUrl: pet.drawnFruits[_heldFruit!.key]!,
                                                  width: 64,
                                                  height: 64,
                                                  fit: BoxFit.contain,
                                                )
                                              : Container(
                                                  decoration: BoxDecoration(
                                                    color: _heldFruit!.color,
                                                    shape: BoxShape.circle,
                                                  ),
                                                )),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildDockButton({
    required IconData icon,
    required String label,
    String? badgeText,
    Color? badgeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, color: GarabuTheme.primaryBrown, size: 22),
                if (badgeText != null && badgeText != '0')
                  Positioned(
                    right: -10,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: badgeColor ?? GarabuTheme.primaryBrown,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: GarabuTheme.deepEspresso,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _ParticleType { heart, star }

class _SketchParticleData {
  final Key key;
  final Offset startOffset;
  final _ParticleType type;
  final double driftX;
  final Color color;

  _SketchParticleData({
    required this.key,
    required this.startOffset,
    required this.type,
    required this.driftX,
    required this.color,
  });
}

class _SketchParticleWidget extends StatefulWidget {
  final _SketchParticleData particle;
  final VoidCallback onDismissed;

  const _SketchParticleWidget({
    super.key,
    required this.particle,
    required this.onDismissed,
  });

  @override
  State<_SketchParticleWidget> createState() => _SketchParticleWidgetState();
}

class _SketchParticleWidgetState extends State<_SketchParticleWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _translateYAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );

    _fadeAnimation = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.55, 1.0, curve: Curves.easeOut)),
    );

    _translateYAnimation = Tween<double>(begin: 0.0, end: -65.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOut),
    );

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.4, end: 1.1).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 1.1, end: 0.9).chain(CurveTween(curve: Curves.easeInOut)), weight: 60),
    ]).animate(_controller);

    _controller.forward().then((_) {
      if (mounted) {
        widget.onDismissed();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = _controller.value;
        final currentX = widget.particle.startOffset.dx + (widget.particle.driftX * progress);
        final currentY = widget.particle.startOffset.dy + _translateYAnimation.value;

        return Positioned(
          left: currentX,
          top: currentY,
          child: Opacity(
            opacity: _fadeAnimation.value.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: _scaleAnimation.value,
              child: SizedBox(
                width: 22,
                height: 22,
                child: CustomPaint(
                  painter: widget.particle.type == _ParticleType.heart
                      ? _SketchHeartPainter(color: widget.particle.color)
                      : _SketchStarPainter(color: widget.particle.color),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SketchHeartPainter extends CustomPainter {
  final Color color;
  const _SketchHeartPainter({this.color = const Color(0xFFE57373)});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final w = size.width;
    final h = size.height;

    path.moveTo(w * 0.5, h * 0.85);
    path.cubicTo(w * 0.1, h * 0.55, 0, h * 0.3, w * 0.25, h * 0.12);
    path.cubicTo(w * 0.42, 0, w * 0.5, h * 0.25, w * 0.5, h * 0.25);
    path.cubicTo(w * 0.5, h * 0.25, w * 0.58, 0, w * 0.75, h * 0.12);
    path.cubicTo(w, h * 0.3, w * 0.9, h * 0.55, w * 0.5, h * 0.85);

    canvas.drawPath(path, paint);

    final sketchPaint = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    final sketchPath = Path();
    sketchPath.moveTo(w * 0.48, h * 0.8);
    sketchPath.cubicTo(w * 0.14, h * 0.5, w * 0.06, h * 0.26, w * 0.26, h * 0.16);
    canvas.drawPath(sketchPath, sketchPaint);
  }

  @override
  bool shouldRepaint(covariant _SketchHeartPainter oldDelegate) => false;
}

class _SketchStarPainter extends CustomPainter {
  final Color color;
  const _SketchStarPainter({this.color = const Color(0xFFFBC02D)});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = size.width / 2;

    final path = Path();
    path.moveTo(cx, cy - r);
    path.quadraticBezierTo(cx, cy, cx + r, cy);
    path.quadraticBezierTo(cx, cy, cx, cy + r);
    path.quadraticBezierTo(cx, cy, cx - r, cy);
    path.quadraticBezierTo(cx, cy, cx, cy - r);
    canvas.drawPath(path, paint);

    final dotPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 1.8, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _SketchStarPainter oldDelegate) => false;
}
