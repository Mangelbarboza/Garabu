import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import '../../../core/l10n/app_strings.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/home_widget_service.dart';
import '../../../core/theme/garabu_theme.dart';
import '../../../core/utils/flood_fill.dart';
import '../../auth/data/auth_repository.dart';
import '../../lobby/data/lobby_repository.dart';
import '../../lobby/domain/couple_model.dart';
import '../../pet/domain/pet_model.dart';
import 'widgets/canvas_toolbar.dart';
import 'widgets/drawing_canvas.dart';

/// Estudio minimalista para dibujar una notita rápida estilo post-it
/// y enviarla directo al Widget de la pantalla de inicio de ambos.
class WidgetNoteCanvasScreen extends ConsumerStatefulWidget {
  final CoupleModel couple;
  final PetModel? pet;

  const WidgetNoteCanvasScreen({
    super.key,
    required this.couple,
    this.pet,
  });

  @override
  ConsumerState<WidgetNoteCanvasScreen> createState() =>
      _WidgetNoteCanvasScreenState();
}

class _WidgetNoteCanvasScreenState
    extends ConsumerState<WidgetNoteCanvasScreen> {
  static const List<Color> _paperOptions = [
    Color(0xFFFFFBF2), // Crema Garabu
    Color(0xFFFFF9C4), // Post-it amarillo suave
    Color(0xFFFCE4EC), // Rosa pastel
    Color(0xFFE8F5E9), // Menta suave
    Color(0xFFE3F2FD), // Cielo suave
  ];

  DrawingCanvasController? _canvasController;
  CanvasTool _selectedTool = CanvasTool.pencil;
  Color _selectedColor = const Color(0xFF3E2723);
  double _selectedStrokeWidth = 4.0;
  BucketPower _selectedBucketPower = BucketPower.medium;
  int _stabilizerLevel = 1;
  bool _shapeFilled = false;
  Color _paperColor = const Color(0xFFFFFBF2);
  bool _isSaving = false;

  final TextEditingController _captionController = TextEditingController();

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  /// Combina el trazo transparente sobre el color de papel elegido y optimiza
  /// el tamaño (360×360 PNG) para Firestore y el widget nativo de Android.
  String? _composeNoteDataUrl(Uint8List transparentPngBytes) {
    try {
      final decoded = img.decodePng(transparentPngBytes);
      if (decoded == null) return null;

      final resized = img.copyResize(
        decoded,
        width: 360,
        height: 360,
        interpolation: img.Interpolation.average,
      );

      final bg = img.Image(width: 360, height: 360);
      final r = (_paperColor.r * 255).round();
      final g = (_paperColor.g * 255).round();
      final b = (_paperColor.b * 255).round();
      img.fill(bg, color: img.ColorRgb8(r, g, b));
      img.compositeImage(bg, resized);

      final outBytes = img.encodePng(bg, level: 6);
      return 'data:image/png;base64,${base64Encode(outBytes)}';
    } catch (_) {
      return 'data:image/png;base64,${base64Encode(transparentPngBytes)}';
    }
  }

  Future<void> _sendNote() async {
    if (_canvasController == null || _isSaving) return;
    setState(() => _isSaving = true);

    final s = ref.read(appStringsProvider);
    try {
      final rawBytes = await _canvasController!.exportTransparentPng();
      if (rawBytes == null || rawBytes.isEmpty) {
        throw Exception('empty');
      }

      final dataUrl = _composeNoteDataUrl(rawBytes);
      if (dataUrl == null) throw Exception('encode');

      final user = ref.read(currentUserProvider);
      final senderId = user?.id ?? widget.couple.user1Id;
      final senderName = user?.name ?? widget.couple.user1Name;
      final caption = _captionController.text.trim();

      await ref.read(lobbyRepositoryProvider).saveWidgetNote(
            coupleId: widget.couple.id,
            imageDataUrl: dataUrl,
            senderId: senderId,
            senderName: senderName,
            caption: caption,
            paperColor: _paperColor.toARGB32(),
          );

      // Si está en solitario actualiza de inmediato su widget local; en pareja el receptor la recibe en el suyo
      if (widget.pet != null && widget.couple.isSoloMode) {
        final now = DateTime.now();
        final updatedCouple = widget.couple.copyWith(
          widgetNote: {
            'for_$senderId': {
              'imageDataUrl': dataUrl,
              'caption': caption,
              'paperColor': _paperColor.toARGB32(),
              'senderId': senderId,
              'senderName': senderName,
              'receiverId': senderId,
              'updatedAt': now.toIso8601String(),
              'expiresAt': now.add(const Duration(hours: 24)).toIso8601String(),
            },
          },
        );
        await HomeWidgetService.syncPetWidget(
          pet: widget.pet!,
          couple: updatedCouple,
          currentUserId: senderId,
          force: true,
        );
      }

      ref.read(audioServiceProvider).playWin();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.couple.isSoloMode
                ? s.tr('¡Notita guardada en tu widget por 24h!', 'Note saved to your widget for 24h!')
                : s.tr('¡Notita enviada al widget de tu pareja (24h)!', 'Note sent to your partner\'s widget (24h)!'),
          ),
          backgroundColor: GarabuTheme.primaryBrown,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(s.tr('No se pudo guardar la notita.', 'Could not save the note.')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      backgroundColor: GarabuTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // Header compacto
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: GarabuTheme.deepEspresso,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      s.tr('Notita al Widget', 'Widget Note'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: GarabuTheme.deepEspresso,
                      ),
                    ),
                  ),
                  if (HomeWidgetService.isSupported)
                    IconButton(
                      tooltip: s.addHomeWidget,
                      icon: const Icon(
                        Icons.add_to_home_screen_rounded,
                        color: GarabuTheme.primaryBrown,
                        size: 21,
                      ),
                      onPressed: () async {
                        final pinned = await HomeWidgetService.requestPinWidget(
                          pet: widget.pet,
                          couple: widget.couple,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              pinned
                                  ? s.tr(
                                      'Confirma para fijar el widget en tu pantalla de inicio.',
                                      'Confirm to pin the widget on your home screen.',
                                    )
                                  : s.tr(
                                      'Mantén presionada tu pantalla de inicio → Widgets → Garabu.',
                                      'Long-press your home screen → Widgets → Garabu.',
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                  const SizedBox(width: 4),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _sendNote,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 16),
                    label: Text(s.tr('Enviar', 'Send')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: GarabuTheme.primaryBrown,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Selector rápido de color de papel post-it
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final col in _paperOptions)
                    GestureDetector(
                      onTap: () => setState(() => _paperColor = col),
                      child: Container(
                        width: 24,
                        height: 24,
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(
                          color: col,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _paperColor == col
                                ? GarabuTheme.deepEspresso
                                : GarabuTheme.warmSand,
                            width: _paperColor == col ? 2.2 : 1.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Lienzo cuadrado estilo notita
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final dim = min(
                    constraints.maxWidth - 28,
                    constraints.maxHeight - 16,
                  ).clamp(210.0, 360.0);
                  final canvasSize = Size(dim, dim);
                  return Center(
                    child: Container(
                      width: dim,
                      height: dim,
                      decoration: BoxDecoration(
                        color: _paperColor,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: GarabuTheme.warmSand,
                          width: 1.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: GarabuTheme.deepEspresso.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: DrawingCanvas(
                        canvasSize: canvasSize,
                        backgroundWidget: ColoredBox(color: _paperColor),
                        onControllerReady: (c) {
                          _canvasController = c;
                          c.setColor(_selectedColor);
                          c.setStrokeWidth(_selectedStrokeWidth);
                          c.setStabilizerLevel(_stabilizerLevel);
                        },
                        onColorPicked: (color) {
                          setState(() {
                            _selectedColor = color;
                            _selectedTool = CanvasTool.pencil;
                          });
                        },
                      ),
                    ),
                  );
                },
              ),
            ),

            // Frase corta opcional
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              child: TextField(
                controller: _captionController,
                maxLength: 50,
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  hintText: s.tr('Mensaje corto opcional...', 'Optional short note...'),
                  hintStyle: const TextStyle(
                    fontSize: 12.5,
                    color: GarabuTheme.textSecondary,
                  ),
                  filled: true,
                  fillColor: GarabuTheme.paperWhite,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: GarabuTheme.warmSand),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: GarabuTheme.warmSand),
                  ),
                ),
              ),
            ),

            // Barra de dibujo completa (lápiz, balde, gotero, figuras, estabilizador, deshacer/adelantar)
            CanvasToolbar(
              selectedTool: _selectedTool,
              selectedColor: _selectedColor,
              selectedStrokeWidth: _selectedStrokeWidth,
              selectedBucketPower: _selectedBucketPower,
              stabilizerLevel: _stabilizerLevel,
              shapeFilled: _shapeFilled,
              onToolChanged: (tool) {
                setState(() => _selectedTool = tool);
                _canvasController?.setTool(tool);
              },
              onColorChanged: (color) {
                setState(() => _selectedColor = color);
                _canvasController?.setColor(color);
              },
              onStrokeWidthChanged: (width) {
                setState(() => _selectedStrokeWidth = width);
                _canvasController?.setStrokeWidth(width);
              },
              onBucketPowerChanged: (power) {
                setState(() => _selectedBucketPower = power);
                _canvasController?.setBucketPower(power);
              },
              onStabilizerLevelChanged: (level) {
                setState(() => _stabilizerLevel = level);
                _canvasController?.setStabilizerLevel(level);
              },
              onShapeFilledChanged: (filled) {
                setState(() => _shapeFilled = filled);
                _canvasController?.setShapeFilled(filled);
              },
              onShapeSelected: (shape) {
                setState(() => _selectedTool = CanvasTool.shape);
                _canvasController?.spawnShape(shape, isFilled: _shapeFilled);
              },
              onUndo: () => _canvasController?.undo(),
              onRedo: () => _canvasController?.redo(),
              onClear: () => _canvasController?.clear(),
            ),
          ],
        ),
      ),
    );
  }
}
