import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/data/auth_repository.dart';
import '../canvas/presentation/widgets/drawing_canvas.dart';
import '../../core/services/audio_service.dart';
import '../../core/theme/garabu_theme.dart';
import '../../core/widgets/notebook_background.dart';
import '../lobby/data/lobby_repository.dart';
import '../lobby/domain/couple_model.dart';
import '../pet/data/pet_repository.dart';
import '../pet/domain/pet_model.dart';

class PinturilloWord {
  final String word;
  final String category;
  final String difficulty;

  const PinturilloWord({
    required this.word,
    required this.category,
    required this.difficulty,
  });
}

class DrawnStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  DrawnStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });
}

class DibujaAdivinaScreen extends ConsumerStatefulWidget {
  final PetModel pet;
  final CoupleModel? couple;

  const DibujaAdivinaScreen({
    super.key,
    required this.pet,
    this.couple,
  });

  @override
  ConsumerState<DibujaAdivinaScreen> createState() => _DibujaAdivinaScreenState();
}

class _DibujaAdivinaScreenState extends ConsumerState<DibujaAdivinaScreen> {
  final Random _random = Random();
  final TextEditingController _guessController = TextEditingController();

  static const List<PinturilloWord> wordPool = [
    PinturilloWord(word: 'GATO', category: 'Animales', difficulty: 'Facil'),
    PinturilloWord(word: 'PERRO', category: 'Animales', difficulty: 'Facil'),
    PinturilloWord(word: 'SOL', category: 'Naturaleza', difficulty: 'Facil'),
    PinturilloWord(word: 'LUNA', category: 'Naturaleza', difficulty: 'Facil'),
    PinturilloWord(word: 'CASA', category: 'Objetos', difficulty: 'Facil'),
    PinturilloWord(word: 'PIZZA', category: 'Comida', difficulty: 'Facil'),
    PinturilloWord(word: 'MANZANA', category: 'Comida', difficulty: 'Facil'),
    PinturilloWord(word: 'CORAZON', category: 'Simbolos', difficulty: 'Facil'),
    PinturilloWord(word: 'ESTRELLA', category: 'Simbolos', difficulty: 'Facil'),
    PinturilloWord(word: 'FLOR', category: 'Naturaleza', difficulty: 'Facil'),
    PinturilloWord(word: 'BARCO', category: 'Vehiculos', difficulty: 'Medio'),
    PinturilloWord(word: 'AVION', category: 'Vehiculos', difficulty: 'Medio'),
    PinturilloWord(word: 'RELOJ', category: 'Objetos', difficulty: 'Medio'),
    PinturilloWord(word: 'GUITARRA', category: 'Musica', difficulty: 'Medio'),
    PinturilloWord(word: 'SOMBRERO', category: 'Moda', difficulty: 'Medio'),
    PinturilloWord(word: 'ZAPATO', category: 'Moda', difficulty: 'Medio'),
    PinturilloWord(word: 'PASTEL', category: 'Comida', difficulty: 'Medio'),
    PinturilloWord(word: 'HELADO', category: 'Comida', difficulty: 'Medio'),
    PinturilloWord(word: 'MARIPOSA', category: 'Animales', difficulty: 'Medio'),
    PinturilloWord(word: 'CASTILLO', category: 'Lugares', difficulty: 'Dificil'),
  ];

  // Estado del dibujante
  bool _isDrawingMode = true;
  String _currentWord = 'PIZZA';
  Color _selectedColor = const Color(0xFF2C2420);
  final double _strokeWidth = 4.0;
  final List<DrawnStroke> _strokes = [];
  DrawnStroke? _activeStroke;
  Offset? _smoothedPoint;
  int _stabilizerLevel = 0;
  double _zoomScale = 1.0;
  Offset _panOffset = Offset.zero;
  final Map<int, Offset> _activePointers = {};
  bool _isPinching = false;
  double _pinchStartDistance = 1.0;
  Offset _pinchStartFocal = Offset.zero;
  double _pinchStartScale = 1.0;
  Offset _pinchStartPan = Offset.zero;
  int _drawTimeLeft = 60;
  Timer? _drawTimer;

  // Estado del adivinador
  final List<String> _guessAttempts = [];
  bool _hasGuessedCorrectly = false;
  late final GameMusicHandle _music;

  @override
  void initState() {
    super.initState();
    _music = GameMusicHandle.start(ref, GameMusicMode.chill);
    _initGameMode();
  }

  void _initGameMode() {
    final couple = widget.couple;
    final currentUserId = ref.read(currentUserProvider)?.id ?? couple?.user1Id ?? 'user_1';
    final activeP = couple?.activePinturillo;

    if (activeP != null &&
        activeP['status'] == 'waiting_guess' &&
        activeP['artistId'] != currentUserId) {
      // Si la pareja dejó un dibujo pendiente para que yo adivine
      _isDrawingMode = false;
      _currentWord = activeP['word'] ?? 'SOL';
    } else {
      // Modo dibujar: escoger palabra
      _isDrawingMode = true;
      _pickRandomWord();
      _startDrawTimer();
    }
  }

  void _pickRandomWord() {
    final randomWord = wordPool[_random.nextInt(wordPool.length)];
    setState(() {
      _currentWord = randomWord.word;
      _strokes.clear();
      _drawTimeLeft = 60;
    });
  }

  void _startDrawTimer() {
    _drawTimer?.cancel();
    _drawTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_drawTimeLeft > 0) {
        setState(() => _drawTimeLeft--);
      } else {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _drawTimer?.cancel();
    _guessController.dispose();
    _music.dispose();
    super.dispose();
  }

  Future<void> _sendDrawingToPartner() async {
    if (widget.couple == null) return;
    final currentUserId = ref.read(currentUserProvider)?.id ?? widget.couple!.user1Id;
    final currentUserName = currentUserId == widget.couple!.user1Id
        ? widget.couple!.user1Name
        : (widget.couple!.user2Name ?? 'Pareja');

    // Serializar trazos como datos de dibujo
    final strokesData = _strokes.map((s) {
      return {
        'points': s.points.map((p) => {'x': p.dx, 'y': p.dy}).toList(),
        'color': s.color.toARGB32(),
        'width': s.strokeWidth,
      };
    }).toList();

    final nowIso = DateTime.now().toIso8601String();
    final pinturilloData = {
      'drawingId': 'pinturillo_${DateTime.now().millisecondsSinceEpoch}',
      'artistId': currentUserId,
      'artistName': currentUserName,
      'word': _currentWord,
      'strokes': strokesData,
      'status': 'waiting_guess',
      'createdAt': nowIso,
      'timestamp': nowIso,
    };

    await ref.read(lobbyRepositoryProvider).updateActivePinturillo(
          coupleId: widget.couple!.id,
          pinturilloData: pinturilloData,
        );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Dibujo enviado a tu pareja. Podra adivinarlo al entrar al juego.'),
        duration: Duration(seconds: 3),
      ),
    );

    Navigator.of(context).pop();
  }

  void _onCheckGuess(String targetWord) async {
    if (_hasGuessedCorrectly) return;
    final text = _guessController.text.trim().toUpperCase();
    if (text.isEmpty) return;

    _guessController.clear();
    setState(() {
      _guessAttempts.add(text);
    });

    if (text == targetWord.toUpperCase()) {
      setState(() => _hasGuessedCorrectly = true);

      // Recompensas atómicas al adivinar (sin posibilidad de doble cobro)
      final petRepo = ref.read(petRepositoryProvider);
      await petRepo.awardPrizeCoins(petId: widget.pet.id, coinsDelta: 25, expDelta: 50);
      await petRepo.petAnimal(petId: widget.pet.id);

      if (widget.couple != null) {
        final currentUserId = ref.read(currentUserProvider)?.id ?? widget.couple!.user1Id;
        final lobbyRepo = ref.read(lobbyRepositoryProvider);
        await lobbyRepo.recordGameScore(
              coupleId: widget.couple!.id,
              gameKey: 'dibuja_adivina',
              userId: currentUserId,
              score: 50,
              incrementBy: 1,
            );

        // Actualizar estado de pinturillo usando el snapshot más reciente
        final latestCouple =
            ref.read(currentCoupleProvider(widget.couple!.id)).value ?? widget.couple;
        final updatedData = Map<String, dynamic>.from(latestCouple?.activePinturillo ?? {});
        updatedData['status'] = 'guessed';
        await lobbyRepo.updateActivePinturillo(
              coupleId: widget.couple!.id,
              pinturilloData: updatedData,
            );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final coupleAsync = widget.couple != null
        ? ref.watch(currentCoupleProvider(widget.couple!.id))
        : null;
    final currentCouple = coupleAsync?.value ?? widget.couple;
    final activeP = currentCouple?.activePinturillo;
    final currentUserId = ref.read(currentUserProvider)?.id ?? currentCouple?.user1Id ?? 'user_1';

    final hasPendingToGuess = activeP != null &&
        activeP['status'] == 'waiting_guess' &&
        activeP['artistId'] != currentUserId;

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: NotebookBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Barra superior
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: GarabuTheme.deepEspresso),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Dibuja y Adivina',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: GarabuTheme.deepEspresso,
                            ),
                          ),
                          Text(
                            _isDrawingMode ? 'Dibuja la palabra secreta' : 'Adivina que dibujo tu pareja',
                            style: const TextStyle(fontSize: 11, color: GarabuTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    // Selector rapido de modo (Dibujar o Adivinar)
                    Container(
                      decoration: BoxDecoration(
                        color: GarabuTheme.paperWhite,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: GarabuTheme.warmSand),
                      ),
                      child: Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _isDrawingMode = true),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              color: _isDrawingMode ? GarabuTheme.primaryBrown.withValues(alpha: 0.15) : Colors.transparent,
                              child: Text(
                                'Dibujar',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _isDrawingMode ? GarabuTheme.primaryBrown : GarabuTheme.textSecondary,
                                ),
                              ),
                            ),
                          ),
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() => _isDrawingMode = false),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                              color: !_isDrawingMode ? GarabuTheme.primaryBrown.withValues(alpha: 0.15) : Colors.transparent,
                              child: Text(
                                'Adivinar',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: !_isDrawingMode ? GarabuTheme.primaryBrown : GarabuTheme.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Contenido principal
              Expanded(
                child: _isDrawingMode
                    ? _buildArtistView()
                    : _buildGuesserView(activeP, hasPendingToGuess),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- VISTA DIBUJANTE ---
  Widget _buildArtistView() {
    return Column(
      children: [
        // Palabra asignada y temporizador
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: GarabuTheme.paperWhite,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: GarabuTheme.primaryBrown, width: 1.5),
                ),
                child: Text(
                  'Palabra: $_currentWord',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _pickRandomWord,
                icon: const Icon(Icons.refresh_rounded, size: 16, color: GarabuTheme.textSecondary),
                label: const Text('Cambiar palabra', style: TextStyle(fontSize: 11, color: GarabuTheme.textSecondary)),
              ),
            ],
          ),
        ),

        // Lienzo de dibujo interactivo
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final canvasW = constraints.maxWidth;
                  final canvasH = constraints.maxHeight;
                  final matrix = Matrix4.identity()
                    ..translateByDouble(_panOffset.dx, _panOffset.dy, 0.0, 1.0)
                    ..scaleByDouble(_zoomScale, _zoomScale, 1.0, 1.0);
                  Offset toCanvas(Offset screen) =>
                      MatrixUtils.transformPoint(Matrix4.inverted(matrix), screen);
                  Offset clampPan(Offset pan, double scale) {
                    if (scale <= 1.001) return Offset.zero;
                    return Offset(
                      pan.dx.clamp(canvasW * (1 - scale), 0.0),
                      pan.dy.clamp(canvasH * (1 - scale), 0.0),
                    );
                  }

                  return Stack(
                    children: [
                      Positioned.fill(
                        child: Listener(
                          behavior: HitTestBehavior.opaque,
                          onPointerDown: (event) {
                            _activePointers[event.pointer] = event.localPosition;
                            if (_activePointers.length == 2) {
                              if (_activeStroke != null && _activeStroke!.points.length < 5) {
                                _strokes.remove(_activeStroke);
                              }
                              _activeStroke = null;
                              _smoothedPoint = null;
                              _isPinching = true;
                              final pts = _activePointers.values.toList();
                              _pinchStartFocal = (pts[0] + pts[1]) / 2;
                              _pinchStartDistance = max((pts[0] - pts[1]).distance, 1.0);
                              _pinchStartScale = _zoomScale;
                              _pinchStartPan = _panOffset;
                              return;
                            }
                            if (_activePointers.length > 1) return;
                            final canvasPos = toCanvas(event.localPosition);
                            setState(() {
                              _smoothedPoint = canvasPos;
                              _activeStroke = DrawnStroke(
                                points: [canvasPos],
                                color: _selectedColor,
                                strokeWidth: _strokeWidth,
                              );
                              _strokes.add(_activeStroke!);
                            });
                          },
                          onPointerMove: (event) {
                            if (!_activePointers.containsKey(event.pointer)) return;
                            _activePointers[event.pointer] = event.localPosition;
                            if (_isPinching && _activePointers.length >= 2) {
                              final pts = _activePointers.values.toList();
                              final currFocal = (pts[0] + pts[1]) / 2;
                              final currDist = max((pts[0] - pts[1]).distance, 1.0);
                              final newScale =
                                  (_pinchStartScale * (currDist / _pinchStartDistance))
                                      .clamp(1.0, 4.0);
                              final focalCanvas =
                                  (_pinchStartFocal - _pinchStartPan) / _pinchStartScale;
                              setState(() {
                                _zoomScale = newScale;
                                _panOffset =
                                    clampPan(currFocal - focalCanvas * newScale, newScale);
                              });
                              return;
                            }
                            if (_isPinching || _activeStroke == null) return;
                            final rawPos = toCanvas(event.localPosition);
                            final next = stabilizeStrokePoint(
                              previous: _smoothedPoint ?? _activeStroke!.points.last,
                              target: rawPos,
                              level: _stabilizerLevel,
                            );
                            _smoothedPoint = next;
                            if ((next - _activeStroke!.points.last).distance >= 1.2) {
                              setState(() => _activeStroke!.points.add(next));
                            }
                          },
                          onPointerUp: (event) {
                            _activePointers.remove(event.pointer);
                            if (_activePointers.isEmpty) {
                              _activeStroke = null;
                              _smoothedPoint = null;
                              _isPinching = false;
                            }
                          },
                          onPointerCancel: (event) {
                            _activePointers.remove(event.pointer);
                            if (_activePointers.isEmpty) {
                              _activeStroke = null;
                              _smoothedPoint = null;
                              _isPinching = false;
                            }
                          },
                          child: Transform(
                            transform: matrix,
                            child: CustomPaint(
                              painter: _PinturilloPainter(strokes: _strokes),
                              size: Size(canvasW, canvasH),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: GarabuTheme.warmSand),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: _zoomScale > 1.0
                                    ? () => setState(() {
                                          _zoomScale = (_zoomScale / 1.35).clamp(1.0, 4.0);
                                          _panOffset = clampPan(_panOffset, _zoomScale);
                                        })
                                    : null,
                                child: const Padding(
                                  padding: EdgeInsets.all(3),
                                  child: Icon(Icons.remove_rounded, size: 15),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => setState(() {
                                  _zoomScale = 1.0;
                                  _panOffset = Offset.zero;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  child: Text(
                                    '${_zoomScale.toStringAsFixed(1)}x',
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: GarabuTheme.deepEspresso,
                                    ),
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: _zoomScale < 4.0
                                    ? () => setState(() {
                                          _zoomScale = (_zoomScale * 1.35).clamp(1.0, 4.0);
                                          _panOffset = clampPan(_panOffset, _zoomScale);
                                        })
                                    : null,
                                child: const Padding(
                                  padding: EdgeInsets.all(3),
                                  child: Icon(Icons.add_rounded, size: 15),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),

        // Barra de herramientas: colores, grosor y borrador
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Colores
              Row(
                children: [
                  const Color(0xFF2C2420),
                  const Color(0xFFE53935),
                  const Color(0xFF1E88E5),
                  const Color(0xFF43A047),
                  const Color(0xFFFB8C00),
                  const Color(0xFF8E24AA),
                ].map((c) {
                  final isSelected = _selectedColor == c;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = c),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? Colors.white : Colors.transparent,
                          width: 2.5,
                        ),
                        boxShadow: isSelected
                            ? [BoxShadow(color: c.withValues(alpha: 0.5), blurRadius: 4)]
                            : null,
                      ),
                    ),
                  );
                }).toList(),
              ),

              // Botones de asistente, deshacer y limpiar
              Row(
                children: [
                  GestureDetector(
                    onTap: () => setState(() {
                      _stabilizerLevel = _stabilizerLevel > 0 ? 0 : 2;
                    }),
                    onLongPress: () => setState(() {
                      _stabilizerLevel = (_stabilizerLevel + 1) % 4;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: _stabilizerLevel > 0
                            ? GarabuTheme.primaryBrown.withValues(alpha: 0.15)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: _stabilizerLevel > 0
                              ? GarabuTheme.primaryBrown
                              : GarabuTheme.warmSand,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_fix_high_rounded,
                            size: 16,
                            color: _stabilizerLevel > 0
                                ? GarabuTheme.primaryBrown
                                : GarabuTheme.textSecondary,
                          ),
                          if (_stabilizerLevel > 0) ...[
                            const SizedBox(width: 2),
                            Text(
                              '$_stabilizerLevel',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: GarabuTheme.primaryBrown,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.undo_rounded, size: 20),
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.removeLast()),
                    tooltip: 'Deshacer trazo',
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_sweep_rounded, size: 20),
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.clear()),
                    tooltip: 'Limpiar lienzo',
                  ),
                ],
              ),
            ],
          ),
        ),

        // Boton de envio
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _strokes.isEmpty ? null : _sendDrawingToPartner,
              icon: const Icon(Icons.send_rounded, size: 18),
              label: const Text('Enviar Dibujo a Pareja', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: GarabuTheme.primaryBrown,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // --- VISTA ADIVINADOR ---
  Widget _buildGuesserView(Map<String, dynamic>? activeP, bool hasPending) {
    // Si hay un dibujo guardado de la pareja, renderizar sus trazos
    List<DrawnStroke> remoteStrokes = [];
    String targetWord = _currentWord;
    String artistName = 'Tu pareja';

    if (activeP != null && activeP['strokes'] is List) {
      targetWord = activeP['word'] ?? _currentWord;
      artistName = activeP['artistName'] ?? 'Tu pareja';
      final list = activeP['strokes'] as List<dynamic>;
      for (final s in list) {
        final rawPts = (s['points'] as List<dynamic>?) ?? [];
        final pts = rawPts.map((p) => Offset((p['x'] as num).toDouble(), (p['y'] as num).toDouble())).toList();
        final cVal = (s['color'] as num?)?.toInt() ?? 0xFF2C2420;
        final wVal = (s['width'] as num?)?.toDouble() ?? 4.0;
        remoteStrokes.add(DrawnStroke(points: pts, color: Color(cVal), strokeWidth: wVal));
      }
    } else {
      remoteStrokes = _strokes;
    }

    // Pista con letras ocultas (ej: P _ Z Z _)
    final maskedHint = targetWord.split('').map((char) {
      if (_hasGuessedCorrectly) return char;
      return '_';
    }).join(' ');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        children: [
          // Titulo de estado
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: GarabuTheme.paperWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: GarabuTheme.warmSand),
            ),
            child: Row(
              children: [
                const Icon(Icons.palette_rounded, size: 18, color: GarabuTheme.primaryBrown),
                const SizedBox(width: 8),
                Text(
                  'Dibujado por: $artistName',
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: GarabuTheme.deepEspresso),
                ),
                const Spacer(),
                Text(
                  '${targetWord.length} letras',
                  style: const TextStyle(fontSize: 12, color: GarabuTheme.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Lienzo con el dibujo recibido
          Container(
            width: double.infinity,
            height: 260,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: GarabuTheme.primaryBrown, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: remoteStrokes.isEmpty
                ? const Center(
                    child: Text(
                      'No hay dibujo activo todavia.\nElige Dibujar arriba o dile a tu pareja que te envie uno.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: GarabuTheme.textSecondary),
                    ),
                  )
                : CustomPaint(
                    painter: _PinturilloPainter(strokes: remoteStrokes),
                    size: const Size(double.infinity, 260),
                  ),
          ),
          const SizedBox(height: 14),

          // Pista de letras
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: _hasGuessedCorrectly ? const Color(0xFFE8F5E9) : GarabuTheme.paperWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _hasGuessedCorrectly ? const Color(0xFF43A047) : GarabuTheme.warmSand,
                width: 1.5,
              ),
            ),
            child: Text(
              _hasGuessedCorrectly ? 'CORRECTO: $targetWord' : maskedHint,
              style: TextStyle(
                fontSize: 20,
                letterSpacing: 4,
                fontWeight: FontWeight.bold,
                color: _hasGuessedCorrectly ? const Color(0xFF2E7D32) : GarabuTheme.deepEspresso,
              ),
            ),
          ),
          const SizedBox(height: 14),

          if (_hasGuessedCorrectly) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_rounded, color: Color(0xFF2E7D32), size: 22),
                  SizedBox(width: 8),
                  Text(
                    '¡Adivinaste la palabra! +25 Monedas y +50 EXP',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF2E7D32)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  setState(() {
                    _hasGuessedCorrectly = false;
                    _guessAttempts.clear();
                    _isDrawingMode = true;
                    _pickRandomWord();
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: GarabuTheme.primaryBrown,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: const Text('Ahora me toca Dibujar', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ] else ...[
            // Entrada de texto para adivinar
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _guessController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: 'Escribe tu respuesta...',
                      hintStyle: const TextStyle(fontSize: 13, color: GarabuTheme.textSecondary),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      filled: true,
                      fillColor: GarabuTheme.paperWhite,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: GarabuTheme.warmSand),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: GarabuTheme.warmSand),
                      ),
                    ),
                    onSubmitted: (_) => _onCheckGuess(targetWord),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => _onCheckGuess(targetWord),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: GarabuTheme.primaryBrown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  ),
                  child: const Text('Adivinar', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PinturilloPainter extends CustomPainter {
  final List<DrawnStroke> strokes;

  _PinturilloPainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (stroke.points.isEmpty) continue;
      if (stroke.points.length == 1) {
        canvas.drawCircle(stroke.points.first, stroke.strokeWidth / 2, paint..style = PaintingStyle.fill);
        continue;
      }

      final path = Path();
      path.moveTo(stroke.points.first.dx, stroke.points.first.dy);
      for (int i = 1; i < stroke.points.length; i++) {
        path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PinturilloPainter oldDelegate) => true;
}
