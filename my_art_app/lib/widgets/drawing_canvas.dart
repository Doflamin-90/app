import 'dart:io';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class Stroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;
  final bool isEraser;

  Stroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.isEraser = false,
  });

  Map<String, dynamic> toJson() => {
        'points': points.map((p) => {'dx': p.dx, 'dy': p.dy}).toList(),
        'color': color.toARGB32(),
        'strokeWidth': strokeWidth,
        'isEraser': isEraser,
      };

  factory Stroke.fromJson(Map<String, dynamic> json) {
    final rawPoints = (json['points'] as List<dynamic>? ?? []);
    return Stroke(
      points: rawPoints
          .map((p) => Offset(
                (p['dx'] as num).toDouble(),
                (p['dy'] as num).toDouble(),
              ))
          .toList(),
      color: Color(json['color'] as int),
      strokeWidth: (json['strokeWidth'] as num).toDouble(),
      isEraser: (json['isEraser'] as bool?) ?? false,
    );
  }
}

class DrawingCanvas extends StatefulWidget {
  final String? imagePath;
  final Color selectedColor;
  final double brushSize;
  final double opacity;
  final bool isEraser;
  final Map<String, List<Stroke>> layerStrokes;
  final String activeLayerType;
  final VoidCallback onStrokeCompleted;
  final int? tutorialStep;

  const DrawingCanvas({
    super.key,
    this.imagePath,
    required this.selectedColor,
    required this.brushSize,
    required this.opacity,
    required this.isEraser,
    required this.layerStrokes,
    required this.activeLayerType,
    required this.onStrokeCompleted,
    this.tutorialStep,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  Stroke? _currentStroke;
  bool _strayLineErased = false;

  @override
  void didUpdateWidget(covariant DrawingCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tutorialStep != widget.tutorialStep) {
      _strayLineErased = false;
    }
  }

  void _checkEraseStrayLine(Offset pos, Size size) {
    if (widget.tutorialStep != 3 || !widget.isEraser || _strayLineErased) return;
    final cx = size.width / 2;
    final cy = size.height / 2;
    final strayCenter =
        Offset(cx + size.width * 0.24 + 22, cy - size.height * 0.16);
    if ((pos - strayCenter).distance < 52) {
      setState(() => _strayLineErased = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeStrokes = widget.layerStrokes[widget.activeLayerType]!;

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: const Color(0xFFFAFAFA),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final canvasSize =
                Size(constraints.maxWidth, constraints.maxHeight);
            return GestureDetector(
              onPanStart: (details) {
                final paintColor = widget.isEraser
                    ? Colors.transparent
                    : widget.selectedColor.withValues(alpha: widget.opacity);
                setState(() {
                  _currentStroke = Stroke(
                    points: [details.localPosition],
                    color: paintColor,
                    strokeWidth: widget.brushSize,
                    isEraser: widget.isEraser,
                  );
                  activeStrokes.add(_currentStroke!);
                });
                _checkEraseStrayLine(details.localPosition, canvasSize);
              },
              onPanUpdate: (details) {
                if (_currentStroke == null) return;
                setState(() {
                  _currentStroke!.points.add(details.localPosition);
                });
                _checkEraseStrayLine(details.localPosition, canvasSize);
              },
              onPanEnd: (_) {
                _currentStroke = null;
                widget.onStrokeCompleted();
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (!kIsWeb &&
                      widget.imagePath != null &&
                      widget.imagePath!.isNotEmpty &&
                      File(widget.imagePath!).existsSync())
                    Image.file(
                      File(widget.imagePath!),
                      fit: BoxFit.contain,
                    ),
                  if (widget.tutorialStep != null)
                    CustomPaint(
                      painter: _CleanTutorialPainter(
                        step: widget.tutorialStep!,
                        strayLineErased: _strayLineErased,
                      ),
                    ),
                  // 스케치 → 선화 → 채색 레이어가 자연스럽게 겹쳐 보이도록 렌더링
                  CustomPaint(
                    painter: _LayeredCanvasPainter(
                      layerStrokes: widget.layerStrokes,
                      activeLayerType: widget.activeLayerType,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _LayeredCanvasPainter extends CustomPainter {
  final Map<String, List<Stroke>> layerStrokes;
  final String activeLayerType;

  _LayeredCanvasPainter({
    required this.layerStrokes,
    required this.activeLayerType,
  });

  void _paintSingleLayer(Canvas canvas, Size size, List<Stroke> strokes,
      {double layerOpacity = 1.0}) {
    if (strokes.isEmpty) return;

    // saveLayer를 사용해 지우개(BlendMode.clear)가 아래 레이어를 뚫지 않고 현재 레이어만 지우도록 분리
    canvas.saveLayer(
      Offset.zero & size,
      Paint()..color = Colors.white.withValues(alpha: layerOpacity),
    );

    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = stroke.isEraser ? Colors.transparent : stroke.color
        ..blendMode = stroke.isEraser ? BlendMode.clear : BlendMode.srcOver
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (stroke.points.length == 1) {
        canvas.drawCircle(
          stroke.points.first,
          stroke.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        final path = Path()
          ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
        for (int i = 1; i < stroke.points.length; i++) {
          path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }

    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sketch = layerStrokes['1. 스케치'] ?? const [];
    final lineart = layerStrokes['2. 선화'] ?? const [];
    final color = layerStrokes['3. 채색'] ?? const [];

    if (activeLayerType == '1. 스케치') {
      // 스케치 작업 중: 선화·채색이 이미 있다면 은은하게 위에 비춰 보임
      _paintSingleLayer(canvas, size, color, layerOpacity: 0.35);
      _paintSingleLayer(canvas, size, lineart, layerOpacity: 0.35);
      _paintSingleLayer(canvas, size, sketch, layerOpacity: 1.0);
    } else if (activeLayerType == '2. 선화') {
      // 선화 작업 중: 스케치가 반투명 밑그림(35%)으로 깔리고 그 위에 선화를 땀
      _paintSingleLayer(canvas, size, color, layerOpacity: 0.35);
      _paintSingleLayer(canvas, size, sketch, layerOpacity: 0.35);
      _paintSingleLayer(canvas, size, lineart, layerOpacity: 1.0);
    } else {
      // 채색 작업 중: 채색 위에 스케치(은은함)와 선화(100%)가 덮여 일러스트처럼 완성됨
      _paintSingleLayer(canvas, size, color, layerOpacity: 1.0);
      _paintSingleLayer(canvas, size, sketch, layerOpacity: 0.25);
      _paintSingleLayer(canvas, size, lineart, layerOpacity: 1.0);
    }
  }

  @override
  bool shouldRepaint(covariant _LayeredCanvasPainter oldDelegate) => true;
}

class _CleanTutorialPainter extends CustomPainter {
  final int step;
  final bool strayLineErased;

  _CleanTutorialPainter({
    required this.step,
    required this.strayLineErased,
  });

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    double dash = 8.0,
    double space = 6.0,
  }) {
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final double nextDistance = distance + dash;
        canvas.drawPath(
          metric.extractPath(distance, nextDistance.clamp(0.0, metric.length)),
          paint,
        );
        distance = nextDistance + space;
      }
    }
  }

  void _drawEndpointDot(Canvas canvas, Offset pos, Color color, String label) {
    canvas.drawCircle(pos, 7, Paint()..color = color.withValues(alpha: 0.2));
    canvas.drawCircle(pos, 4, Paint()..color = color);

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - 20));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    if (step == 0) {
      final start = Offset(size.width * 0.22, size.height * 0.28);
      final end = Offset(size.width * 0.78, size.height * 0.72);

      final curvePath = Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(
          size.width * 0.76,
          size.height * 0.22,
          size.width * 0.24,
          size.height * 0.78,
          end.dx,
          end.dy,
        );

      canvas.drawPath(
        curvePath,
        Paint()
          ..color = Colors.redAccent.withValues(alpha: 0.12)
          ..strokeWidth = 12.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );

      _drawDashedPath(
        canvas,
        curvePath,
        Paint()
          ..color = Colors.redAccent.withValues(alpha: 0.55)
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );

      _drawEndpointDot(canvas, start, Colors.redAccent, 'START');
      _drawEndpointDot(canvas, end, Colors.blueGrey, 'END');
    } else if (step == 1) {
      final leftX = size.width * 0.2;
      final rightX = size.width * 0.8;
      final yOffsets = [size.height * 0.30, cy, size.height * 0.70];
      final guideWidths = [15.0, 20.0, 26.0];
      final labels = ['15px', '20px', '26px'];

      for (int i = 0; i < 3; i++) {
        final y = yOffsets[i];
        canvas.drawLine(
          Offset(leftX, y),
          Offset(rightX, y),
          Paint()
            ..color = const Color(0xFF2196F3).withValues(alpha: 0.12)
            ..strokeWidth = guideWidths[i]
            ..strokeCap = StrokeCap.round,
        );
        _drawDashedPath(
          canvas,
          Path()
            ..moveTo(leftX, y)
            ..lineTo(rightX, y),
          Paint()
            ..color = const Color(0xFF2196F3).withValues(alpha: 0.5)
            ..strokeWidth = 1.8
            ..style = PaintingStyle.stroke,
        );

        final tp = TextPainter(
          text: TextSpan(
            text: labels[i],
            style: TextStyle(
              color: Colors.blueGrey.withValues(alpha: 0.75),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(leftX, y - guideWidths[i] / 2 - 15));
      }
    } else if (step == 2) {
      final cardW = size.width * 0.62;
      final cardH = size.height * 0.15;
      final titles = ['1회 덧칠 (연한 밑그림)', '2회 덧칠 (중간 명암)', '3회 덧칠 (진한 그림자)'];
      final alphas = [0.08, 0.16, 0.26];

      for (int i = 0; i < 3; i++) {
        final top = size.height * (0.22 + i * 0.21);
        final rrect = RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - cardW / 2, top, cardW, cardH),
          const Radius.circular(10),
        );

        canvas.drawRRect(
          rrect,
          Paint()..color = Colors.indigo.withValues(alpha: alphas[i]),
        );
        _drawDashedPath(
          canvas,
          Path()..addRRect(rrect),
          Paint()
            ..color = Colors.indigo.withValues(alpha: 0.35)
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke,
          dash: 6,
          space: 5,
        );

        final tp = TextPainter(
          text: TextSpan(
            text: titles[i],
            style: TextStyle(
              color: Colors.indigo.withValues(alpha: 0.75),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
            canvas, Offset(rrect.left + 14, rrect.center.dy - tp.height / 2));
      }
    } else if (step == 3) {
      final frame = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, cy),
          width: size.width * 0.48,
          height: size.height * 0.36,
        ),
        const Radius.circular(12),
      );
      canvas.drawRRect(
        frame,
        Paint()
          ..color = Colors.blueGrey.withValues(alpha: 0.55)
          ..strokeWidth = 2.5
          ..style = PaintingStyle.stroke,
      );

      if (!strayLineErased) {
        final p1 = Offset(frame.right - 6, frame.top + 22);
        final p2 = Offset(frame.right + 46, frame.top - 20);
        canvas.drawLine(
          p1,
          p2,
          Paint()
            ..color = Colors.redAccent.withValues(alpha: 0.8)
            ..strokeWidth = 4.0
            ..strokeCap = StrokeCap.round,
        );

        final eraseZone = Rect.fromCenter(
          center: Offset(frame.right + 22, frame.top),
          width: 68,
          height: 58,
        );
        _drawDashedPath(
          canvas,
          Path()..addOval(eraseZone),
          Paint()
            ..color = Colors.orange.withValues(alpha: 0.85)
            ..strokeWidth = 1.8
            ..style = PaintingStyle.stroke,
          dash: 5,
          space: 4,
        );

        final tp = TextPainter(
          text: const TextSpan(
            text: '지우개로 문지르기',
            style: TextStyle(
              color: Colors.deepOrange,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas,
            Offset(eraseZone.center.dx - tp.width / 2, eraseZone.top - 16));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CleanTutorialPainter oldDelegate) {
    return oldDelegate.step != step ||
        oldDelegate.strayLineErased != strayLineErased;
  }
}