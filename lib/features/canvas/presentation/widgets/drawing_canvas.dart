import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../../../core/theme/garabu_theme.dart';
import '../../../../core/utils/flood_fill.dart';

enum CanvasTool { pencil, bucket, eyedropper, shape }

enum CanvasShapeType { square, triangle, hexagon, circle }

const List<double> kPencilStrokeWidths = [2.0, 4.0, 8.0, 14.0, 24.0];

sealed class CanvasElement {
  const CanvasElement();
}

class DrawnLine extends CanvasElement {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;
  final int stabilizerLevel;

  DrawnLine({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.stabilizerLevel = 0,
  });
}

class DrawnShape extends CanvasElement {
  final CanvasShapeType type;
  final Offset center;
  final double radius;
  final double rotation; // radianes
  final Color color;
  final double strokeWidth;
  final bool isFilled;

  const DrawnShape({
    required this.type,
    required this.center,
    required this.radius,
    this.rotation = 0.0,
    required this.color,
    required this.strokeWidth,
    this.isFilled = false,
  });

  DrawnShape copyWith({
    CanvasShapeType? type,
    Offset? center,
    double? radius,
    double? rotation,
    Color? color,
    double? strokeWidth,
    bool? isFilled,
  }) {
    return DrawnShape(
      type: type ?? this.type,
      center: center ?? this.center,
      radius: radius ?? this.radius,
      rotation: rotation ?? this.rotation,
      color: color ?? this.color,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      isFilled: isFilled ?? this.isFilled,
    );
  }
}

/// Construye un Path vectorial puro (nítido, sin pixelación) para la figura indicada.
Path buildVectorShapePath(
  CanvasShapeType type,
  Offset center,
  double radius,
  double rotation,
) {
  final path = Path();
  switch (type) {
    case CanvasShapeType.circle:
      path.addOval(Rect.fromCircle(center: center, radius: radius));
      return path;
    case CanvasShapeType.square:
      return _regularPolygonPath(center, radius, 4, rotation + math.pi / 4);
    case CanvasShapeType.triangle:
      return _regularPolygonPath(center, radius, 3, rotation - math.pi / 2);
    case CanvasShapeType.hexagon:
      return _regularPolygonPath(center, radius, 6, rotation - math.pi / 2);
  }
}

Path _regularPolygonPath(Offset center, double radius, int sides, double startAngle) {
  final path = Path();
  for (int i = 0; i < sides; i++) {
    final angle = startAngle + (2 * math.pi * i / sides);
    final pt = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );
    if (i == 0) {
      path.moveTo(pt.dx, pt.dy);
    } else {
      path.lineTo(pt.dx, pt.dy);
    }
  }
  path.close();
  return path;
}

/// Aplica suavizado exponencial a un punto nuevo según el nivel de asistente (0..3).
Offset stabilizeStrokePoint({
  required Offset previous,
  required Offset target,
  required int level,
}) {
  if (level <= 0) return target;
  final alpha = switch (level) {
    1 => 0.55,
    2 => 0.34,
    _ => 0.18,
  };
  return Offset.lerp(previous, target, alpha)!;
}

/// Dibuja un trazo o punto (soporta puntos de un solo toque y curvas Bézier suaves).
void paintDrawnLine(Canvas canvas, DrawnLine line) {
  if (line.points.isEmpty) return;

  if (line.points.length == 1) {
    final dotPaint = Paint()
      ..color = line.color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(line.points.first, math.max(line.strokeWidth / 2, 1.0), dotPaint);
    return;
  }

  final paint = Paint()
    ..color = line.color
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = line.strokeWidth
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;

  if (line.points.length == 2) {
    canvas.drawLine(line.points[0], line.points[1], paint);
    return;
  }

  final path = Path()..moveTo(line.points.first.dx, line.points.first.dy);
  for (int i = 1; i < line.points.length - 1; i++) {
    final p0 = line.points[i];
    final p1 = line.points[i + 1];
    final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
    path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
  }
  path.lineTo(line.points.last.dx, line.points.last.dy);
  canvas.drawPath(path, paint);
}

/// Dibuja una figura geométrica como trazo o relleno vectorial puro.
void paintDrawnShape(Canvas canvas, DrawnShape shape) {
  final path = buildVectorShapePath(shape.type, shape.center, shape.radius, shape.rotation);
  if (shape.isFilled) {
    final fillPaint = Paint()
      ..color = shape.color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(path, fillPaint);
  } else {
    final strokePaint = Paint()
      ..color = shape.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = shape.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(path, strokePaint);
  }
}

class DrawingCanvas extends StatefulWidget {
  final Size canvasSize;
  final Widget? backgroundWidget;
  final Widget? overlayWidget;
  final Uint8List? initialImageBytes;
  final VoidCallback? onDrawingStarted;
  final void Function(Color color)? onColorPicked;
  final void Function(DrawingCanvasController controller)? onControllerReady;
  final bool enableZoom;

  const DrawingCanvas({
    super.key,
    required this.canvasSize,
    this.backgroundWidget,
    this.overlayWidget,
    this.initialImageBytes,
    this.onDrawingStarted,
    this.onColorPicked,
    this.onControllerReady,
    this.enableZoom = true,
  });

  @override
  State<DrawingCanvas> createState() => DrawingCanvasState();
}

class DrawingCanvasController {
  final DrawingCanvasState _state;
  DrawingCanvasController(this._state);

  void setTool(CanvasTool tool) => _state.setTool(tool);
  void setColor(Color color) => _state.setColor(color);
  void setStrokeWidth(double width) => _state.setStrokeWidth(width);
  void setBucketPower(BucketPower power) => _state.setBucketPower(power);
  void setStabilizerLevel(int level) => _state.setStabilizerLevel(level);
  void setShapeFilled(bool filled) => _state.setShapeFilled(filled);
  void spawnShape(CanvasShapeType type, {bool? isFilled}) =>
      _state.spawnShape(type, isFilled: isFilled);
  void commitPendingShape() => _state.commitPendingShape();
  void cancelPendingShape() => _state.cancelPendingShape();
  void zoomIn() => _state.zoomBy(1.35);
  void zoomOut() => _state.zoomBy(1 / 1.35);
  void resetZoom() => _state.resetZoom();
  void undo() => _state.undo();
  void redo() => _state.redo();
  void clear() => _state.clear();
  bool get canUndo => _state.canUndo;
  bool get canRedo => _state.canRedo;
  Future<void> loadRasterImage(Uint8List pngBytes) => _state.loadRasterImage(pngBytes);

  Color get currentColor => _state.currentColor;
  double get currentStrokeWidth => _state.currentStrokeWidth;
  CanvasTool get currentTool => _state.currentTool;
  BucketPower get bucketPower => _state.bucketPower;
  int get stabilizerLevel => _state.stabilizerLevel;
  bool get shapeFilled => _state.shapeFilled;
  double get zoomScale => _state.zoomScale;
  bool get hasPendingShape => _state.hasPendingShape;

  Future<Uint8List?> exportTransparentPng() => _state.exportTransparentPng();
}

class DrawingCanvasState extends State<DrawingCanvas> {
  final GlobalKey _repaintBoundaryKey = GlobalKey();

  CanvasTool _currentTool = CanvasTool.pencil;
  Color _currentColor = const Color(0xFF2C2420);
  double _currentStrokeWidth = 4.0;
  BucketPower _bucketPower = BucketPower.medium;
  int _stabilizerLevel = 0; // 0 = apagado, 1..3 = asistencia progresiva
  bool _shapeFilled = false;

  // Zoom y paneo (coordenadas lógicas preservadas -> tamaño de trazo constante)
  double _zoomScale = 1.0;
  Offset _panOffset = Offset.zero;
  static const double _minZoom = 1.0;
  static const double _maxZoom = 5.0;

  // Estado multitáctil para pellizco + paneo con 2 dedos
  final Map<int, Offset> _activePointers = {};
  bool _isPinching = false;
  double _pinchStartDistance = 1.0;
  Offset _pinchStartFocal = Offset.zero;
  double _pinchStartScale = 1.0;
  Offset _pinchStartPan = Offset.zero;
  DateTime? _activeStrokeStartedAt;

  // Elementos vectoriales en orden cronológico (trazos y figuras)
  final List<CanvasElement> _elements = [];
  DrawnLine? _activeLine;
  Offset? _smoothedPoint;

  // Figura interactiva pendiente de fijar
  DrawnShape? _pendingShape;
  double _shapeScaleStartRadius = 40.0;
  double _shapeScaleStartRotation = 0.0;
  Offset _shapeScaleStartCenter = Offset.zero;
  Offset _shapeScaleStartFocal = Offset.zero;

  // Capa ráster generada por balde o imagen previa
  ui.Image? _rasterLayer;
  final List<_CanvasHistorySnapshot> _undoStack = [];
  final List<_CanvasHistorySnapshot> _redoStack = [];
  static const int _maxHistory = 40;

  bool get canUndo => _pendingShape != null || _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void _pushUndoSnapshot() {
    _undoStack.add(_CanvasHistorySnapshot(
      elements: List<CanvasElement>.from(_elements),
      rasterLayer: _rasterLayer,
    ));
    if (_undoStack.length > _maxHistory) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  Color get currentColor => _currentColor;
  double get currentStrokeWidth => _currentStrokeWidth;
  CanvasTool get currentTool => _currentTool;
  BucketPower get bucketPower => _bucketPower;
  int get stabilizerLevel => _stabilizerLevel;
  bool get shapeFilled => _shapeFilled;
  double get zoomScale => _zoomScale;
  bool get hasPendingShape => _pendingShape != null;

  Matrix4 get _transformMatrix => Matrix4.identity()
    ..translateByDouble(_panOffset.dx, _panOffset.dy, 0.0, 1.0)
    ..scaleByDouble(_zoomScale, _zoomScale, 1.0, 1.0);

  Offset _screenToCanvas(Offset screenPos) {
    final inverse = Matrix4.inverted(_transformMatrix);
    return MatrixUtils.transformPoint(inverse, screenPos);
  }

  Offset _canvasToScreen(Offset canvasPos) {
    return MatrixUtils.transformPoint(_transformMatrix, canvasPos);
  }

  Offset _clampPan(Offset pan, double scale) {
    if (scale <= 1.001) return Offset.zero;
    final w = widget.canvasSize.width;
    final h = widget.canvasSize.height;
    final minX = w * (1.0 - scale);
    final minY = h * (1.0 - scale);
    return Offset(
      pan.dx.clamp(minX, 0.0),
      pan.dy.clamp(minY, 0.0),
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialImageBytes != null) {
      loadRasterImage(widget.initialImageBytes!);
    }
    widget.onControllerReady?.call(DrawingCanvasController(this));
  }

  Future<void> loadRasterImage(Uint8List pngBytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        pngBytes,
        targetWidth: widget.canvasSize.width.toInt(),
        targetHeight: widget.canvasSize.height.toInt(),
      );
      final frameInfo = await codec.getNextFrame();
      if (mounted) {
        setState(() {
          _undoStack.clear();
          _redoStack.clear();
          _elements.clear();
          _pendingShape = null;
          _rasterLayer = frameInfo.image;
        });
      }
    } catch (e) {
      debugPrint('Error al cargar imagen en DrawingCanvas: $e');
    }
  }

  void setTool(CanvasTool tool) {
    setState(() {
      if (tool != CanvasTool.shape && _pendingShape != null) {
        _pushUndoSnapshot();
        _elements.add(_pendingShape!);
        _pendingShape = null;
      }
      _currentTool = tool;
    });
  }

  void setColor(Color color) {
    setState(() {
      _currentColor = color;
      if (_pendingShape != null) {
        _pendingShape = _pendingShape!.copyWith(color: color);
      }
    });
  }

  void setStrokeWidth(double width) {
    setState(() {
      _currentStrokeWidth = width;
      if (_pendingShape != null) {
        _pendingShape = _pendingShape!.copyWith(strokeWidth: width);
      }
    });
  }

  void setBucketPower(BucketPower power) {
    setState(() {
      _bucketPower = power;
    });
  }

  void setStabilizerLevel(int level) {
    setState(() {
      _stabilizerLevel = level.clamp(0, 3);
    });
  }

  void setShapeFilled(bool filled) {
    setState(() {
      _shapeFilled = filled;
      if (_pendingShape != null) {
        _pendingShape = _pendingShape!.copyWith(isFilled: filled);
      }
    });
  }

  void spawnShape(CanvasShapeType type, {bool? isFilled}) {
    widget.onDrawingStarted?.call();
    setState(() {
      if (_pendingShape != null) {
        _elements.add(_pendingShape!);
      }
      if (isFilled != null) {
        _shapeFilled = isFilled;
      }
      _currentTool = CanvasTool.shape;
      final viewportCenter = Offset(
        widget.canvasSize.width / 2,
        widget.canvasSize.height / 2,
      );
      final canvasCenter = _screenToCanvas(viewportCenter);
      final minDim = math.min(widget.canvasSize.width, widget.canvasSize.height);
      final radius = (minDim * 0.22 / _zoomScale).clamp(16.0, minDim * 0.36);

      _pendingShape = DrawnShape(
        type: type,
        center: canvasCenter,
        radius: radius,
        rotation: 0.0,
        color: _currentColor,
        strokeWidth: _currentStrokeWidth,
        isFilled: _shapeFilled,
      );
    });
  }

  void commitPendingShape() {
    if (_pendingShape == null) return;
    setState(() {
      _pushUndoSnapshot();
      _elements.add(_pendingShape!);
      _pendingShape = null;
    });
  }

  void cancelPendingShape() {
    if (_pendingShape == null) return;
    setState(() {
      _pendingShape = null;
    });
  }

  void zoomBy(double factor, {Offset? focalScreenPoint}) {
    if (!widget.enableZoom) return;
    final focal = focalScreenPoint ??
        Offset(widget.canvasSize.width / 2, widget.canvasSize.height / 2);
    final newScale = (_zoomScale * factor).clamp(_minZoom, _maxZoom);
    final focalCanvas = (focal - _panOffset) / _zoomScale;
    final newPan = _clampPan(focal - focalCanvas * newScale, newScale);
    setState(() {
      _zoomScale = newScale;
      _panOffset = newPan;
    });
  }

  void resetZoom() {
    setState(() {
      _zoomScale = 1.0;
      _panOffset = Offset.zero;
    });
  }

  void undo() {
    setState(() {
      if (_pendingShape != null) {
        _pendingShape = null;
      } else if (_undoStack.isNotEmpty) {
        _redoStack.add(_CanvasHistorySnapshot(
          elements: List<CanvasElement>.from(_elements),
          rasterLayer: _rasterLayer,
        ));
        final prev = _undoStack.removeLast();
        _elements
          ..clear()
          ..addAll(prev.elements);
        _rasterLayer = prev.rasterLayer;
      }
    });
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _pendingShape = null;
      _undoStack.add(_CanvasHistorySnapshot(
        elements: List<CanvasElement>.from(_elements),
        rasterLayer: _rasterLayer,
      ));
      final next = _redoStack.removeLast();
      _elements
        ..clear()
        ..addAll(next.elements);
      _rasterLayer = next.rasterLayer;
    });
  }

  void clear() {
    if (_elements.isEmpty && _rasterLayer == null && _pendingShape == null) return;
    setState(() {
      _pushUndoSnapshot();
      _elements.clear();
      _activeLine = null;
      _pendingShape = null;
      _rasterLayer = null;
    });
  }

  void _paintAllElements(Canvas canvas) {
    if (_rasterLayer != null) {
      canvas.drawImage(_rasterLayer!, Offset.zero, Paint());
    }
    for (final el in _elements) {
      if (el is DrawnLine) {
        paintDrawnLine(canvas, el);
      } else if (el is DrawnShape) {
        paintDrawnShape(canvas, el);
      }
    }
  }

  /// Muestrea el color REAL de cualquier punto visible en el lienzo (incluyendo fondo,
  /// cuerpo subyacente de la mascota al dibujar ropa, trazos y figuras).
  Future<void> _handleEyedropperTap(Offset screenTapPos) async {
    final w = widget.canvasSize.width.toInt();
    final h = widget.canvasSize.height.toInt();
    if (w <= 0 || h <= 0) return;

    Color? pickedColor;

    // 1. Intentar captura real de pantalla vía RepaintBoundary (lee cuerpo + fondo + trazos)
    try {
      final boundary =
          _repaintBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null && !boundary.debugNeedsPaint) {
        final img = await boundary.toImage(pixelRatio: 1.0);
        final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (byteData != null) {
          final x = screenTapPos.dx.round().clamp(0, img.width - 1);
          final y = screenTapPos.dy.round().clamp(0, img.height - 1);
          final offset = (y * img.width + x) * 4;
          final r = byteData.getUint8(offset);
          final g = byteData.getUint8(offset + 1);
          final b = byteData.getUint8(offset + 2);
          final a = byteData.getUint8(offset + 3);
          if (a >= 10) {
            pickedColor = Color.fromARGB(255, r, g, b);
          }
        }
        img.dispose();
      }
    } catch (e) {
      debugPrint('Fallback de gotero: $e');
    }

    // 2. Fallback offscreen si RepaintBoundary no estaba listo
    if (pickedColor == null) {
      final canvasPos = _screenToCanvas(screenTapPos);
      final x = canvasPos.dx.round().clamp(0, w - 1);
      final y = canvasPos.dy.round().clamp(0, h - 1);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
      _paintAllElements(canvas);
      final picture = recorder.endRecording();
      final img = await picture.toImage(w, h);
      final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (byteData != null) {
        final offset = (y * w + x) * 4;
        final r = byteData.getUint8(offset);
        final g = byteData.getUint8(offset + 1);
        final b = byteData.getUint8(offset + 2);
        final a = byteData.getUint8(offset + 3);
        if (a >= 15) {
          pickedColor = Color.fromARGB(255, r, g, b);
        }
      }
      img.dispose();
    }

    if (pickedColor == null || !mounted) return;

    setState(() {
      _currentColor = pickedColor!;
      _currentTool = CanvasTool.pencil;
    });
    widget.onColorPicked?.call(pickedColor);
  }

  Future<void> _handleFloodFillTap(Offset canvasTapPos) async {
    final w = widget.canvasSize.width.toInt();
    final h = widget.canvasSize.height.toInt();
    if (w <= 0 || h <= 0) return;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
    _paintAllElements(canvas);

    final picture = recorder.endRecording();
    final img = await picture.toImage(w, h);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) return;

    final pixels = byteData.buffer.asUint32List();

    final a = (_currentColor.a * 255.0).round().clamp(0, 255);
    final r = (_currentColor.r * 255.0).round().clamp(0, 255);
    final g = (_currentColor.g * 255.0).round().clamp(0, 255);
    final b = (_currentColor.b * 255.0).round().clamp(0, 255);
    final fillRgba = (a << 24) | (b << 16) | (g << 8) | r;

    final filled = FloodFillUtil.floodFill(
      pixels: pixels,
      width: w,
      height: h,
      startX: canvasTapPos.dx.toInt().clamp(0, w - 1),
      startY: canvasTapPos.dy.toInt().clamp(0, h - 1),
      fillColor: fillRgba,
      power: _bucketPower,
    );

    if (filled) {
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        byteData.buffer.asUint8List(),
        w,
        h,
        ui.PixelFormat.rgba8888,
        (ui.Image decoded) => completer.complete(decoded),
      );
      final newImage = await completer.future;

      if (mounted) {
        setState(() {
          _pushUndoSnapshot();
          _rasterLayer = newImage;
          _elements.clear();
        });
      }
    }
  }

  Future<Uint8List?> exportTransparentPng() async {
    // Si hay una figura pendiente de colocar, confirmarla antes de exportar
    if (_pendingShape != null) {
      _elements.add(_pendingShape!);
      _pendingShape = null;
    }

    final w = widget.canvasSize.width.toInt();
    final h = widget.canvasSize.height.toInt();
    if (w <= 0 || h <= 0) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));

    // Sin fondo para asegurar 100% de transparencia en el PNG exportado
    _paintAllElements(canvas);

    final picture = recorder.endRecording();
    final img = await picture.toImage(w, h);
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  void _onPointerDown(PointerDownEvent event) {
    _activePointers[event.pointer] = event.localPosition;

    // 2 dedos -> activar pellizco para zoom y desplazamiento
    if (widget.enableZoom && _activePointers.length == 2) {
      // Cancelar trazo accidental recién iniciado al colocar el segundo dedo
      if (_activeLine != null &&
          _activeStrokeStartedAt != null &&
          DateTime.now().difference(_activeStrokeStartedAt!).inMilliseconds < 280 &&
          _activeLine!.points.length < 6) {
        final removed = _elements.remove(_activeLine);
        if (removed && _undoStack.isNotEmpty) {
          _undoStack.removeLast();
        }
      }
      _activeLine = null;
      _smoothedPoint = null;
      _isPinching = true;

      final pts = _activePointers.values.toList();
      _pinchStartFocal = (pts[0] + pts[1]) / 2;
      _pinchStartDistance = math.max((pts[0] - pts[1]).distance, 1.0);
      _pinchStartScale = _zoomScale;
      _pinchStartPan = _panOffset;
      return;
    }

    if (_activePointers.length > 1 || _pendingShape != null) return;

    final canvasPos = _screenToCanvas(event.localPosition);
    widget.onDrawingStarted?.call();

    if (_currentTool == CanvasTool.pencil) {
      setState(() {
        _pushUndoSnapshot();
        _activeStrokeStartedAt = DateTime.now();
        _smoothedPoint = canvasPos;
        _activeLine = DrawnLine(
          points: [canvasPos],
          color: _currentColor,
          strokeWidth: _currentStrokeWidth,
          stabilizerLevel: _stabilizerLevel,
        );
        _elements.add(_activeLine!);
      });
    } else if (_currentTool == CanvasTool.bucket) {
      _handleFloodFillTap(canvasPos);
    } else if (_currentTool == CanvasTool.eyedropper) {
      _handleEyedropperTap(event.localPosition);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_activePointers.containsKey(event.pointer)) return;
    _activePointers[event.pointer] = event.localPosition;

    if (_isPinching && _activePointers.length >= 2) {
      final pts = _activePointers.values.toList();
      final currFocal = (pts[0] + pts[1]) / 2;
      final currDist = math.max((pts[0] - pts[1]).distance, 1.0);
      final newScale =
          (_pinchStartScale * (currDist / _pinchStartDistance)).clamp(_minZoom, _maxZoom);
      final focalCanvas = (_pinchStartFocal - _pinchStartPan) / _pinchStartScale;
      final newPan = _clampPan(currFocal - focalCanvas * newScale, newScale);
      setState(() {
        _zoomScale = newScale;
        _panOffset = newPan;
      });
      return;
    }

    if (_isPinching || _pendingShape != null) return;

    if (_currentTool == CanvasTool.pencil && _activeLine != null) {
      final rawCanvasPos = _screenToCanvas(event.localPosition);
      final prev = _smoothedPoint ?? _activeLine!.points.last;
      final next = stabilizeStrokePoint(
        previous: prev,
        target: rawCanvasPos,
        level: _stabilizerLevel,
      );
      _smoothedPoint = next;

      final minStep = switch (_stabilizerLevel) {
        0 => 0.5,
        1 => 1.4,
        2 => 2.0,
        _ => 2.6,
      };
      if ((next - _activeLine!.points.last).distance >= minStep) {
        setState(() {
          _activeLine!.points.add(next);
        });
      }
    }
  }

  void _onPointerUpOrCancel(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isEmpty) {
      if (_activeLine != null && _stabilizerLevel > 0 && _activeLine!.points.length >= 2) {
        final finalPos = _screenToCanvas(event.localPosition);
        final catchUp = Offset.lerp(_activeLine!.points.last, finalPos, 0.55)!;
        if ((catchUp - _activeLine!.points.last).distance >= 1.0) {
          setState(() {
            _activeLine!.points.add(catchUp);
          });
        }
      }
      _activeLine = null;
      _smoothedPoint = null;
      _activeStrokeStartedAt = null;
      _isPinching = false;
    }
  }

  Widget _buildPendingShapeControls() {
    final shape = _pendingShape!;
    final centerScreen = _canvasToScreen(shape.center);
    final radiusScreen = shape.radius * _zoomScale;

    // Posición del tirador de esquina (escala + rotación con 1 dedo o mouse)
    final handleAngle = shape.rotation + math.pi / 4;
    final handleOffset = Offset(
      centerScreen.dx + radiusScreen * math.cos(handleAngle),
      centerScreen.dy + radiusScreen * math.sin(handleAngle),
    );

    return Positioned.fill(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Capa interactiva para arrastrar, escalar y girar con 1 o 2 dedos
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: (details) {
              _shapeScaleStartRadius = shape.radius;
              _shapeScaleStartRotation = shape.rotation;
              _shapeScaleStartCenter = shape.center;
              _shapeScaleStartFocal = details.localFocalPoint;
            },
            onScaleUpdate: (details) {
              final deltaScreen = details.localFocalPoint - _shapeScaleStartFocal;
              final newCenter = _shapeScaleStartCenter + (deltaScreen / _zoomScale);
              final clampedCenter = Offset(
                newCenter.dx.clamp(0.0, widget.canvasSize.width),
                newCenter.dy.clamp(0.0, widget.canvasSize.height),
              );
              final newRadius = details.pointerCount >= 2
                  ? (_shapeScaleStartRadius * details.scale)
                      .clamp(10.0, widget.canvasSize.width * 0.65)
                  : shape.radius;
              final newRot = details.pointerCount >= 2
                  ? _shapeScaleStartRotation + details.rotation
                  : shape.rotation;
              setState(() {
                _pendingShape = shape.copyWith(
                  center: clampedCenter,
                  radius: newRadius,
                  rotation: newRot,
                );
              });
            },
            child: CustomPaint(
              size: widget.canvasSize,
              painter: _PendingShapeGuidePainter(
                centerScreen: centerScreen,
                radiusScreen: radiusScreen,
                rotation: shape.rotation,
              ),
            ),
          ),

          // Tirador circular en esquina para agrandar/achicar y girar fácilmente con 1 dedo
          Positioned(
            left: handleOffset.dx - 14,
            top: handleOffset.dy - 14,
            child: GestureDetector(
              onPanUpdate: (details) {
                final touchPos = _canvasToScreen(shape.center) +
                    (handleOffset - _canvasToScreen(shape.center)) +
                    details.delta;
                final vec = touchPos - centerScreen;
                final newRadius =
                    (vec.distance / _zoomScale).clamp(12.0, widget.canvasSize.width * 0.65);
                final newRotation = vec.direction - math.pi / 4;
                setState(() {
                  _pendingShape = shape.copyWith(
                    radius: newRadius,
                    rotation: newRotation,
                  );
                });
              },
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: GarabuTheme.primaryBrown,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.open_with_rounded,
                  size: 14,
                  color: Colors.white,
                ),
              ),
            ),
          ),

          // Barra minimalista inferior para alternar relleno/trazo y fijar sin avisos
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: GarabuTheme.warmSand),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => setShapeFilled(!shape.isFilled),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                shape.isFilled
                                    ? Icons.circle_rounded
                                    : Icons.circle_outlined,
                                size: 16,
                                color: GarabuTheme.primaryBrown,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                shape.isFilled ? 'Rellena' : 'Trazo',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: GarabuTheme.deepEspresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: cancelPendingShape,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEBEE),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Color(0xFFD32F2F),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: commitPendingShape,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: GarabuTheme.primaryBrown,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_rounded, size: 16, color: Colors.white),
                              SizedBox(width: 4),
                              Text(
                                'Poner',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomControls() {
    return Positioned(
      top: 8,
      right: 8,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GarabuTheme.warmSand),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 6,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _zoomScale > _minZoom ? () => zoomBy(1 / 1.35) : null,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.remove_rounded,
                  size: 16,
                  color: _zoomScale > _minZoom
                      ? GarabuTheme.deepEspresso
                      : GarabuTheme.warmSand,
                ),
              ),
            ),
            GestureDetector(
              onTap: resetZoom,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${_zoomScale.toStringAsFixed(1)}x',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: GarabuTheme.deepEspresso,
                  ),
                ),
              ),
            ),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _zoomScale < _maxZoom ? () => zoomBy(1.35) : null,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.add_rounded,
                  size: 16,
                  color: _zoomScale < _maxZoom
                      ? GarabuTheme.deepEspresso
                      : GarabuTheme.warmSand,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.canvasSize.width,
      height: widget.canvasSize.height,
      child: ClipRect(
        child: Stack(
          children: [
            // Contenido transformado (zoom + paneo) envuelto en RepaintBoundary para Gotero exacto
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onPointerDown,
                onPointerMove: _onPointerMove,
                onPointerUp: _onPointerUpOrCancel,
                onPointerCancel: _onPointerUpOrCancel,
                onPointerSignal: (signal) {
                  if (widget.enableZoom && signal is PointerScrollEvent) {
                    final factor = signal.scrollDelta.dy < 0 ? 1.15 : (1 / 1.15);
                    zoomBy(factor, focalScreenPoint: signal.localPosition);
                  }
                },
                child: RepaintBoundary(
                  key: _repaintBoundaryKey,
                  child: Transform(
                    transform: _transformMatrix,
                    child: Stack(
                      children: [
                        if (widget.backgroundWidget != null)
                          Positioned.fill(child: widget.backgroundWidget!),
                        Positioned.fill(
                          child: CustomPaint(
                            size: widget.canvasSize,
                            painter: _CanvasPainter(
                              elements: _elements,
                              pendingShape: _pendingShape,
                              rasterLayer: _rasterLayer,
                            ),
                          ),
                        ),
                        if (widget.overlayWidget != null)
                          Positioned.fill(child: widget.overlayWidget!),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Controles interactivos de la figura activa (mover / escalar / rotar)
            if (_pendingShape != null) _buildPendingShapeControls(),

            // Controles compactos de Zoom (+/- y toque para reset 1.0x)
            if (widget.enableZoom) _buildZoomControls(),
          ],
        ),
      ),
    );
  }
}

class _CanvasPainter extends CustomPainter {
  final List<CanvasElement> elements;
  final DrawnShape? pendingShape;
  final ui.Image? rasterLayer;

  _CanvasPainter({
    required this.elements,
    this.pendingShape,
    this.rasterLayer,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (rasterLayer != null) {
      canvas.drawImage(rasterLayer!, Offset.zero, Paint());
    }

    for (final el in elements) {
      if (el is DrawnLine) {
        paintDrawnLine(canvas, el);
      } else if (el is DrawnShape) {
        paintDrawnShape(canvas, el);
      }
    }

    if (pendingShape != null) {
      paintDrawnShape(canvas, pendingShape!);
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}

class _PendingShapeGuidePainter extends CustomPainter {
  final Offset centerScreen;
  final double radiusScreen;
  final double rotation;

  _PendingShapeGuidePainter({
    required this.centerScreen,
    required this.radiusScreen,
    required this.rotation,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(centerScreen.dx, centerScreen.dy);
    canvas.rotate(rotation);

    final guidePaint = Paint()
      ..color = GarabuTheme.primaryBrown.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final rect = Rect.fromCircle(center: Offset.zero, radius: radiusScreen);
    canvas.drawRect(rect, guidePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PendingShapeGuidePainter oldDelegate) => true;
}

class _CanvasHistorySnapshot {
  final List<CanvasElement> elements;
  final ui.Image? rasterLayer;

  const _CanvasHistorySnapshot({
    required this.elements,
    required this.rasterLayer,
  });
}
