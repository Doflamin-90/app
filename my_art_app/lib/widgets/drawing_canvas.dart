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
  final VoidCallback onStrokeCompleted; // 손을 뗐을 때(선 1획 완성 시)만 호출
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

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        color: Colors.white,
        child: GestureDetector(
          onPanStart: (details) {
            final paintColor = widget.isEraser
                ? Colors.white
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
          },
          onPanUpdate: (details) {
            if (_currentStroke == null) return;
            setState(() {
              _currentStroke!.points.add(details.localPosition);
            });
          },
          onPanEnd: (_) {
            _currentStroke = null;
            // 손가락/펜을 떼서 한 획을 다 그렸을 때만 미션 판정 호출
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
                  painter: _CharacterTutorialPainter(step: widget.tutorialStep!),
                ),
              CustomPaint(
                painter: _CanvasPainter(strokes: widget.strokes),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CharacterTutorialPainter extends CustomPainter {
  final int step;

  _CharacterTutorialPainter({required this.step});

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0.0;
      const double dashWidth = 7.0;
      const double dashSpace = 5.0;
      while (distance < metric.length) {
        final double nextDistance = distance + dashWidth;
        canvas.drawPath(
          metric.extractPath(distance, nextDistance.clamp(0.0, metric.length)),
          paint,
        );
        distance = nextDistance + dashSpace;
      }
    }
  }

  // 캐릭터 얼굴 & 앞머리 기초 도안 생성
  Path _buildCharacterFacePath(Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.48;
    final w = size.width * 0.34;
    final h = size.height * 0.26;

    final path = Path();
    // 턱선 & 양볼 윤곽
    path.moveTo(cx - w, cy - h * 0.2);
    path.quadraticBezierTo(cx - w * 0.95, cy + h * 0.65, cx, cy + h);
    path.quadraticBezierTo(cx + w * 0.95, cy + h * 0.65, cx + w, cy - h * 0.2);

    // 앞머리 실루엣
    path.moveTo(cx - w * 1.05, cy - h * 0.15);
    path.quadraticBezierTo(cx - w * 0.8, cy - h * 1.15, cx, cy - h * 1.1);
    path.quadraticBezierTo(cx + w * 0.8, cy - h * 1.15, cx + w * 1.05, cy - h * 0.15);

    // 앞머리 갈래
    path.moveTo(cx - w * 0.55, cy - h * 0.75);
    path.quadraticBezierTo(cx - w * 0.35, cy - h * 0.2, cx - w * 0.2, cy - h * 0.1);
    path.quadraticBezierTo(cx - w * 0.05, cy - h * 0.45, cx + w * 0.1, cy - h * 0.12);
    path.quadraticBezierTo(cx + w * 0.35, cy - h * 0.35, cx + w * 0.55, cy - h * 0.75);

    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.48;
    final w = size.width * 0.34;
    final h = size.height * 0.26;

    final guidePaint = Paint()
      ..color = Colors.indigo.withValues(alpha: 0.35)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final facePath = _buildCharacterFacePath(size);

    if (step == 0) {
      // STEP 1: 캐릭터 얼굴 윤곽선 따라 그리기
      _drawDashedPath(canvas, facePath, guidePaint);
    } else if (step == 1) {
      // STEP 2: 굵은 브러시로 외곽 실루엣 강조하기
      canvas.drawPath(facePath, guidePaint..color = Colors.grey.withValues(alpha: 0.25));
      final outerPath = Path()
        ..moveTo(cx - w * 1.15, cy - h * 0.15)
        ..quadraticBezierTo(cx - w * 0.9, cy - h * 1.28, cx, cy - h * 1.22)
        ..quadraticBezierTo(cx + w * 0.9, cy - h * 1.28, cx + w * 1.15, cy - h * 0.15);
      _drawDashedPath(canvas, outerPath, guidePaint..color = Colors.blue.withValues(alpha: 0.45)..strokeWidth = 3.0);
    } else if (step == 2) {
      // STEP 3: 불투명도 낮춰 볼 터치 & 그림자 명암 넣기
      canvas.drawPath(facePath, guidePaint..color = Colors.grey.withValues(alpha: 0.3));
      final shadowPaint = Paint()
        ..color = Colors.pinkAccent.withValues(alpha: 0.22)
        ..style = PaintingStyle.fill;
      canvas.drawOval(Rect.fromCenter(center: Offset(cx - w * 0.48, cy + h * 0.22), width: 38, height: 22), shadowPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx + w * 0.48, cy + h * 0.22), width: 38, height: 22), shadowPaint);
    } else if (step == 3) {
      // STEP 4: 깔끔한 얼굴선 + 바깥으로 삐져나온 오차선
      canvas.drawPath(facePath, guidePaint..color = Colors.grey.withValues(alpha: 0.35));
      final strayPaint = Paint()
        ..color = Colors.redAccent.withValues(alpha: 0.6)
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx + w * 0.65, cy + h * 0.35), Offset(cx + w * 1.25, cy + h * 0.65), strayPaint);
      canvas.drawLine(Offset(cx - w * 0.65, cy + h * 0.35), Offset(cx - w * 1.25, cy + h * 0.65), strayPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CharacterTutorialPainter oldDelegate) {
    return oldDelegate.step != step;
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
        canvas.drawCircle(stroke.points.first, stroke.strokeWidth / 2, paint..style = PaintingStyle.fill);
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