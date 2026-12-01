import 'dart:io';
import 'dart:ui';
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
}

class DrawingCanvas extends StatefulWidget {
  final String? imagePath;
  final Color selectedColor;
  final double brushSize;
  final double opacity;
  final bool isEraser;
  final List<Stroke> strokes;
  final VoidCallback onStrokeCompleted;
  final int? tutorialStep;

  const DrawingCanvas({
    super.key,
    this.imagePath,
    required this.selectedColor,
    required this.brushSize,
    required this.opacity,
    required this.isEraser,
    required this.strokes,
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
    final strayCenter = Offset(cx + size.width * 0.24 + 22, cy - size.height * 0.16);
    if ((pos - strayCenter).distance < 48) {
      setState(() => _strayLineErased = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        color: const Color(0xFFFAFAFA),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
            return GestureDetector(
              onPanStart: (details) {
                final paintColor = widget.isEraser
                    ? const Color(0xFFFAFAFA)
                    : widget.selectedColor.withValues(alpha: widget.opacity);
                setState(() {
                  _currentStroke = Stroke(
                    points: [details.localPosition],
                    color: paintColor,
                    strokeWidth: widget.brushSize,
                    isEraser: widget.isEraser,
                  );
                  widget.strokes.add(_currentStroke!);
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
                  if (widget.imagePath != null &&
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
                  CustomPaint(
                    painter: _CanvasPainter(strokes: widget.strokes),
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

class _CleanTutorialPainter extends CustomPainter {
  final int step;
  final bool strayLineErased;

  _CleanTutorialPainter({
    required this.step,
    required this.strayLineErased,
  });

  void _drawDashedPath(Canvas canvas, Path path, Paint paint,
      {double dash = 8.0, double space = 6.0}) {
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
      // STEP 1: 깔끔한 S자 곡선 트레이싱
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

      // 연한 실선 가이드 + 점선 중심선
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
      // STEP 2: 굵기 비교 직선 3줄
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
      // STEP 3: 불투명도 명암 단계 3단 카드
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
        tp.paint(canvas, Offset(rrect.left + 14, rrect.center.dy - tp.height / 2));
      }
    } else if (step == 3) {
      // STEP 4: 깔끔한 사각 프레임 + 지워야 할 삐져나온 오차선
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
        tp.paint(canvas, Offset(eraseZone.center.dx - tp.width / 2, eraseZone.top - 16));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CleanTutorialPainter oldDelegate) {
    return oldDelegate.step != step || oldDelegate.strayLineErased != strayLineErased;
  }
}

class _CanvasPainter extends CustomPainter {
  final List<Stroke> strokes;

  _CanvasPainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = stroke.color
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
        final path = Path()..moveTo(stroke.points.first.dx, stroke.points.first.dy);
        for (int i = 1; i < stroke.points.length; i++) {
          path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}