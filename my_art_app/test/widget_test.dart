import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_art_app/helpers/database_helper.dart';
import 'package:my_art_app/main.dart';
import 'package:my_art_app/models/layer_note.dart';
import 'package:my_art_app/screens/layer_detail_screen.dart';
import 'package:my_art_app/widgets/drawing_canvas.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Art Tool Tutorial'), findsOneWidget);
  });

  test('Stroke JSON round-trip preserves brush and eraser data', () {
    final brushStroke = Stroke(
      points: const [Offset(10.5, 20.0), Offset(30.25, 40.75)],
      color: Colors.redAccent.withValues(alpha: 0.5),
      strokeWidth: 16.0,
      isEraser: false,
    );
    final eraserStroke = Stroke(
      points: const [Offset(5.0, 5.0)],
      color: Colors.transparent,
      strokeWidth: 20.0,
      isEraser: true,
    );

    final restoredBrush = Stroke.fromJson(brushStroke.toJson());
    final restoredEraser = Stroke.fromJson(eraserStroke.toJson());

    expect(restoredBrush.points, brushStroke.points);
    expect(restoredBrush.color.toARGB32(), brushStroke.color.toARGB32());
    expect(restoredBrush.strokeWidth, 16.0);
    expect(restoredBrush.isEraser, false);

    expect(restoredEraser.points, eraserStroke.points);
    expect(restoredEraser.color.toARGB32(), eraserStroke.color.toARGB32());
    expect(restoredEraser.strokeWidth, 20.0);
    expect(restoredEraser.isEraser, true);
  });

  test('LayerNote map round-trip preserves fields', () {
    final note = LayerNote(
      id: 7,
      artworkId: 999,
      layerType: '1. 스케치',
      imagePath: '',
      noteText: '선 굵기 메모',
      createdAt: '2026-12-02',
    );

    final restored = LayerNote.fromMap(note.toMap());
    expect(restored.id, 7);
    expect(restored.artworkId, 999);
    expect(restored.layerType, '1. 스케치');
    expect(restored.noteText, '선 굵기 메모');
    expect(restored.createdAt, '2026-12-02');

    final noteWithoutId = LayerNote(
      artworkId: 1,
      layerType: '2. 선화',
      imagePath: '',
      noteText: 'id 생략 테스트',
      createdAt: '2026-12-02',
    );
    expect(noteWithoutId.toMap().containsKey('id'), isFalse);
  });

  test('DatabaseHelper saves and restores notes and layer strokes in fallback mode', () async {
    await DatabaseHelper.instance.initPlatformStorage();

    await DatabaseHelper.instance.insertLayerNote(
      LayerNote(
        artworkId: 1,
        layerType: '1. 스케치',
        imagePath: '',
        noteText: '샘플 항목 메모',
        createdAt: '2026-12-02',
      ),
    );
    final notes = await DatabaseHelper.instance.getLayerNotes(1);
    expect(notes.any((n) => n.noteText == '샘플 항목 메모'), isTrue);

    final strokes = [
      Stroke(
        points: const [Offset(12, 24), Offset(36, 48)],
        color: Colors.blueAccent,
        strokeWidth: 8.0,
      ),
    ];
    await DatabaseHelper.instance.saveLayerStrokes(
      1,
      '1. 스케치',
      jsonEncode(strokes.map((s) => s.toJson()).toList()),
    );
    final loaded = await DatabaseHelper.instance.getAllLayerStrokes(1);
    expect(loaded['1. 스케치'], isNotNull);
    final decoded = (jsonDecode(loaded['1. 스케치']!) as List<dynamic>)
        .map((e) => Stroke.fromJson(e as Map<String, dynamic>))
        .toList();
    expect(decoded.length, 1);
    expect(decoded.first.points.length, 2);
  });

  testWidgets('LayerDetailScreen saves memo and persists count on re-entry', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LayerDetailScreen(
          artworkId: 999,
          artworkTitle: '테스트 캔버스',
          isTutorialMode: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('메모 (0)'), findsOneWidget);

    await tester.tap(find.text('메모 (0)'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '저장 테스트 메모');
    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();

    expect(find.text('• 저장 테스트 메모'), findsOneWidget);
    expect(find.text('메모 (1)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    // 화면 재진입 시 복원 확인
    await tester.pumpWidget(
      const MaterialApp(
        home: LayerDetailScreen(
          artworkId: 999,
          artworkTitle: '테스트 캔버스 재진입',
          isTutorialMode: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('메모 (1)'), findsOneWidget);
  });
}