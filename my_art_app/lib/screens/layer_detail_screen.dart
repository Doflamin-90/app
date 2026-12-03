import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../helpers/database_helper.dart';
import '../models/layer_note.dart';
import '../widgets/drawing_canvas.dart';

class LayerDetailScreen extends StatefulWidget {
  final int artworkId;
  final String artworkTitle;
  final bool isTutorialMode;

  const LayerDetailScreen({
    super.key,
    required this.artworkId,
    required this.artworkTitle,
    this.isTutorialMode = false,
  });

  @override
  State<LayerDetailScreen> createState() => _LayerDetailScreenState();
}

class _LayerDetailScreenState extends State<LayerDetailScreen> {
  int _selectedLayerIndex = 0;
  final List<String> _layerTypes = ['1. 스케치', '2. 선화', '3. 채색'];

  final Map<String, List<Stroke>> _layerStrokes = {
    '1. 스케치': [],
    '2. 선화': [],
    '3. 채색': [],
  };
  final Map<String, String> _layerImages = {};
  List<LayerNote> _layerNotes = [];

  Color _selectedColor = Colors.black;
  double _brushSize = 10.0;
  double _opacity = 1.0;
  bool _isEraser = false;
  bool _showCoachMark = false;

  int _tutorialStep = 0;
  bool _stepPassed = false;
  bool _tutorialAllDone = false;
  bool _hasErasedInStep3 = false;

  final List<String> _stepTitles = [
    'STEP 1 / 4 · 브러시 색상 & 점선 곡선 그리기',
    'STEP 2 / 4 · 브러시 굵기 & 점선 직선 긋기',
    'STEP 3 / 4 · 불투명도 조절 & 명암 겹치기',
    'STEP 4 / 4 · 지우개 정리 & 선화 레이어 전환',
  ];

  final List<String> _stepInstructions = [
    '좌측에서 [빨간색]을 고른 뒤 START에서 END까지 점선 곡선을 따라 그려보세요.',
    '좌측 위 슬라이더로 굵기를 [15 px 이상]으로 키우고 3줄의 점선 직선을 따라 그으세요.',
    '좌측 아래 슬라이더로 불투명도를 [50 % 이하]로 낮춰 점선 박스 안을 연하게 덧칠하세요.',
    '상단 [지우개]로 삐져나온 빨간 선을 지운 뒤, 오른쪽 [2. 선화] 탭을 눌러주세요.',
  ];

  final List<String> _stepTips = [
    '수정 포인트를 표시하거나 밑그림 선을 구분할 때 팔레트 색상을 변경합니다.',
    '굵기(px)를 키우면 굵은 외곽선이나 직선 스트로크를 시원하게 그을 수 있습니다.',
    '불투명도(%)를 낮추면 같은 색을 여러 번 겹쳐 칠해 자연스러운 명암 단계를 만듭니다.',
    '삐져나온 선을 지우개로 다듬은 뒤 다음 레이어 탭으로 넘어가면 깔끔하게 작업할 수 있습니다.',
  ];

  final List<String> _quickMemoPresets = [
    '곡선 연습: 빨간색 브러시로 러프 윤곽선 분리하기',
    '직선 연습: 15px 이상 굵은 펜으로 외곽선 잡기',
    '명암 연습: 불투명도 30~40%로 여러 번 겹쳐 음영 넣기',
    '레이어 연습: 지우개로 정리 후 [2. 선화] 탭에서 깔끔히 따기',
  ];

  final ImagePicker _picker = ImagePicker();

  final List<Color> _paletteColors = [
    Colors.black,
    Colors.redAccent,
    Colors.blueAccent,
    Colors.green,
    Colors.orange,
    Colors.purpleAccent,
  ];

  @override
  void initState() {
    super.initState();
    _loadNotes();
    _loadSavedStrokes();
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.redAccent,
        content: Text(message),
      ),
    );
  }

  Future<void> _loadNotes({bool rethrowOnError = false}) async {
    try {
      final notes =
          await DatabaseHelper.instance.getLayerNotes(widget.artworkId);
      if (!mounted) return;
      setState(() {
        _layerNotes = notes;
        for (final note in notes) {
          if (note.imagePath.isNotEmpty) {
            _layerImages[note.layerType] = note.imagePath;
          }
        }
      });
    } catch (e, st) {
      debugPrint('메모 불러오기 오류: $e\n$st');
      if (rethrowOnError) rethrow;
      _showErrorSnackBar('메모를 불러오지 못했습니다: $e');
    }
  }

  Future<void> _loadSavedStrokes() async {
    try {
      final savedMap =
          await DatabaseHelper.instance.getAllLayerStrokes(widget.artworkId);
      if (!mounted || savedMap.isEmpty) return;
      setState(() {
        for (final layerType in _layerTypes) {
          final jsonStr = savedMap[layerType];
          if (jsonStr != null && jsonStr.isNotEmpty) {
            final decoded = jsonDecode(jsonStr) as List<dynamic>;
            _layerStrokes[layerType] = decoded
                .map((e) => Stroke.fromJson(e as Map<String, dynamic>))
                .toList();
          }
        }
      });
    } catch (e, st) {
      debugPrint('레이어 그림 불러오기 오류: $e\n$st');
      _showErrorSnackBar('저장된 그림을 불러오지 못했습니다: $e');
    }
  }

  Future<void> _saveAllLayersToDb() async {
    try {
      for (final layerType in _layerTypes) {
        final strokes = _layerStrokes[layerType] ?? [];
        final jsonStr = jsonEncode(strokes.map((s) => s.toJson()).toList());
        await DatabaseHelper.instance
            .saveLayerStrokes(widget.artworkId, layerType, jsonStr);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF2E7D32),
          content: Text('스케치 · 선화 · 채색 모든 레이어 그림이 저장되었습니다.'),
        ),
      );
    } catch (e, st) {
      debugPrint('레이어 그림 저장 오류: $e\n$st');
      _showErrorSnackBar('그림 저장에 실패했습니다: $e');
    }
  }

  void _checkTutorialCondition({bool isLayerTap = false}) {
    if (!widget.isTutorialMode || _tutorialAllDone || _stepPassed) return;

    final currentStrokes = _layerStrokes[_layerTypes[_selectedLayerIndex]]!;
    final hasEnoughDrawing =
        currentStrokes.isNotEmpty && currentStrokes.last.points.length >= 12;

    if (_tutorialStep == 3 &&
        !isLayerTap &&
        _isEraser &&
        currentStrokes.isNotEmpty &&
        currentStrokes.last.isEraser &&
        currentStrokes.last.points.length >= 3) {
      _hasErasedInStep3 = true;
    }

    bool passed = false;
    if (_tutorialStep == 0 &&
        !isLayerTap &&
        !_isEraser &&
        _selectedColor == Colors.redAccent &&
        hasEnoughDrawing) {
      passed = true;
    } else if (_tutorialStep == 1 &&
        !isLayerTap &&
        !_isEraser &&
        _brushSize >= 15.0 &&
        hasEnoughDrawing) {
      passed = true;
    } else if (_tutorialStep == 2 &&
        !isLayerTap &&
        !_isEraser &&
        _opacity <= 0.5 &&
        hasEnoughDrawing) {
      passed = true;
    } else if (_tutorialStep == 3 &&
        _isEraser &&
        _hasErasedInStep3 &&
        _selectedLayerIndex == 1) {
      passed = true;
    }

    if (passed) {
      final completedAll =
          _tutorialStep == _stepTitles.length - 1 && !_tutorialAllDone;
      DatabaseHelper.instance.completeTutorialStep(_tutorialStep + 1);
      setState(() {
        _stepPassed = true;
        if (_tutorialStep == _stepTitles.length - 1) {
          _tutorialAllDone = true;
        }
      });
      if (completedAll) {
        _showTutorialCompleteDialog();
      }
    }
  }

  void _showTutorialCompleteDialog() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF2B2B2B),
          title: const Row(
            children: [
              Icon(Icons.celebration, color: Colors.amberAccent, size: 24),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '튜토리얼 완료!',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: const Text(
            '모든 기초 드로잉 도구를 마스터했습니다!\n배운 내용을 메모에 남기거나 자유롭게 그림을 그려보세요.',
            style: TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                _openNotesSheet();
              },
              child: const Text(
                '학습 메모 남기기',
                style: TextStyle(color: Colors.amberAccent),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text(
                '계속 그리기',
                style: TextStyle(color: Colors.white70),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2196F3),
              ),
              onPressed: () {
                Navigator.pop(dialogContext);
                if (mounted) {
                  Navigator.pop(context);
                }
              },
              child: const Text(
                '홈으로',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );
  }

  void _goToTutorialStep(int targetStep) {
    if (targetStep < 0 || targetStep >= _stepTitles.length) return;
    setState(() {
      _layerStrokes[_layerTypes[_selectedLayerIndex]]!.clear();
      _tutorialStep = targetStep;
      _stepPassed = false;
      _tutorialAllDone = false;
      _hasErasedInStep3 = false;
    });
  }

  void _goToNextTutorialStep() {
    if (_tutorialStep < _stepTitles.length - 1) {
      _goToTutorialStep(_tutorialStep + 1);
    } else if (!_tutorialAllDone) {
      setState(() => _tutorialAllDone = true);
      _showTutorialCompleteDialog();
    }
  }

  Future<void> _pickImage() async {
    try {
      final XFile? picked =
          await _picker.pickImage(source: ImageSource.gallery);
      if (picked != null && mounted) {
        setState(() {
          _layerImages[_layerTypes[_selectedLayerIndex]] = picked.path;
        });
      }
    } catch (_) {}
  }

  void _undoStroke() {
    final currentStrokes = _layerStrokes[_layerTypes[_selectedLayerIndex]]!;
    if (currentStrokes.isNotEmpty) {
      setState(() => currentStrokes.removeLast());
    }
  }

  void _clearCanvas() {
    setState(() => _layerStrokes[_layerTypes[_selectedLayerIndex]]!.clear());
  }

  void _openNotesSheet() {
    final currentType = _layerTypes[_selectedLayerIndex];
    final controller = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF2B2B2B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      builder: (sheetContext) {
        String? sheetError;
        return StatefulBuilder(
          builder: (sheetBuilderContext, setSheetState) {
            final currentNotes =
                _layerNotes.where((n) => n.layerType == currentType).toList();
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom:
                    MediaQuery.of(sheetBuilderContext).viewInsets.bottom + 16,
              ),
              child: SizedBox(
                height: 340,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '$currentType 도구 학습 & 복기 메모',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.bold),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white54),
                          onPressed: () => Navigator.pop(sheetContext),
                        ),
                      ],
                    ),
                    if (widget.isTutorialMode) ...[
                      InkWell(
                        onTap: () {
                          controller.text = _quickMemoPresets[_tutorialStep];
                        },
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFF1565C0).withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: const Color(0xFF2196F3)
                                    .withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            '+ 추천 메모 채우기: "${_quickMemoPresets[_tutorialStep]}"',
                            style: const TextStyle(
                                color: Colors.lightBlueAccent, fontSize: 11.5),
                          ),
                        ),
                      ),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: controller,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 13),
                            decoration: const InputDecoration(
                              hintText: '배운 도구 팁이나 그림 피드백 기록',
                              hintStyle: TextStyle(
                                  color: Colors.white38, fontSize: 12),
                              isDense: true,
                              enabledBorder: OutlineInputBorder(
                                  borderSide:
                                      BorderSide(color: Colors.white24)),
                              focusedBorder: OutlineInputBorder(
                                  borderSide:
                                      BorderSide(color: Color(0xFF2196F3))),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2196F3)),
                          onPressed: () async {
                            final text = controller.text.trim();
                            if (text.isEmpty) return;
                            final newNote = LayerNote(
                              artworkId: widget.artworkId,
                              layerType: currentType,
                              imagePath: _layerImages[currentType] ?? '',
                              noteText: text,
                              createdAt:
                                  DateTime.now().toString().split(' ')[0],
                            );
                            try {
                              await DatabaseHelper.instance
                                  .insertLayerNote(newNote);
                              await _loadNotes(rethrowOnError: true);
                              controller.clear();
                              sheetError = null;
                              if (sheetBuilderContext.mounted) {
                                setSheetState(() {});
                              }
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    backgroundColor: Color(0xFF2E7D32),
                                    content: Text('메모가 저장되었습니다.'),
                                  ),
                                );
                              }
                            } catch (e, st) {
                              debugPrint('메모 저장 오류: $e\n$st');
                              _showErrorSnackBar('메모 저장에 실패했습니다: $e');
                              if (!sheetBuilderContext.mounted) return;
                              setSheetState(() {
                                sheetError = '메모 저장에 실패했습니다: $e';
                              });
                            }
                          },
                          child: const Text('기록',
                              style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                    if (sheetError != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        sheetError!,
                        style: const TextStyle(
                            color: Colors.redAccent, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Expanded(
                      child: currentNotes.isEmpty
                          ? const Center(
                              child: Text(
                                '기록된 학습 메모가 없습니다.',
                                style: TextStyle(
                                    color: Colors.white38, fontSize: 12),
                              ),
                            )
                          : ListView.builder(
                              itemCount: currentNotes.length,
                              itemBuilder: (_, idx) {
                                final item = currentNotes[idx];
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1F1F1F),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '• ${item.noteText}',
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 13),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentType = _layerTypes[_selectedLayerIndex];
    final currentImagePath = _layerImages[currentType];
    final showTutorialHighlight =
        widget.isTutorialMode && !_tutorialAllDone && !_stepPassed;

    return Scaffold(
      backgroundColor: const Color(0xFF1E1E1E),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2D2D2D),
        elevation: 0,
        toolbarHeight: 44,
        title: Text(
          widget.artworkTitle,
          style: const TextStyle(color: Colors.white, fontSize: 15),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_photo_alternate_outlined,
                color: Colors.white),
            tooltip: '밑그림 불러오기',
            onPressed: _pickImage,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.white70),
            tooltip: '현재 레이어 비우기',
            onPressed: _clearCanvas,
          ),
        ],
      ),
      body: Stack(
        children: [
          Column(
            children: [
              if (widget.isTutorialMode)
                Container(
                  width: double.infinity,
                  color: _tutorialAllDone
                      ? const Color(0xFF1B5E20)
                      : (_stepPassed
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFF1565C0)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _tutorialAllDone
                                  ? '튜토리얼 완료!'
                                  : (_stepPassed
                                      ? '${_stepTitles[_tutorialStep]} (완료!)'
                                      : _stepTitles[_tutorialStep]),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _tutorialAllDone
                                  ? '모든 도구 사용법을 익혔습니다. 자유롭게 그림을 그려보세요!'
                                  : (_stepPassed
                                      ? '잘 그리셨습니다! 메모를 남기거나 [다음 단계]를 눌러주세요.'
                                      : _stepInstructions[_tutorialStep]),
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      if (_stepPassed && !_tutorialAllDone)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: const Color(0xFF1B5E20),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                            ),
                            onPressed: _goToNextTutorialStep,
                            child: const Text('다음 단계 ▶',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ),
                      _buildStepNavButton(
                        icon: Icons.chevron_left,
                        tooltip: '이전 단계',
                        onPressed: _tutorialStep > 0
                            ? () => _goToTutorialStep(_tutorialStep - 1)
                            : null,
                      ),
                      _buildStepNavButton(
                        icon: Icons.chevron_right,
                        tooltip: '다음 단계',
                        onPressed: _tutorialStep < _stepTitles.length - 1
                            ? () => _goToTutorialStep(_tutorialStep + 1)
                            : null,
                      ),
                    ],
                  ),
                ),
              Container(
                color: const Color(0xFF2D2D2D),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    _buildTopToolBtn(
                      icon: Icons.brush,
                      selected: !_isEraser,
                      onTap: () => setState(() => _isEraser = false),
                    ),
                    const SizedBox(width: 4),
                    _buildTopToolBtn(
                      icon: Icons.cleaning_services,
                      selected: _isEraser,
                      isHighlighted:
                          showTutorialHighlight && _tutorialStep == 3,
                      onTap: () => setState(() => _isEraser = true),
                    ),
                    const Spacer(),
                    Row(
                      children: List.generate(_layerTypes.length, (index) {
                        final isSelected = _selectedLayerIndex == index;
                        final isHighlighted = showTutorialHighlight &&
                            _tutorialStep == 3 &&
                            index == 1;
                        return GestureDetector(
                          onTap: () {
                            setState(() => _selectedLayerIndex = index);
                            _checkTutorialCondition(isLayerTap: true);
                          },
                          child: Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF2196F3)
                                  : const Color(0xFF1F1F1F),
                              borderRadius: BorderRadius.circular(4),
                              border: isHighlighted
                                  ? Border.all(
                                      color: Colors.amberAccent, width: 2)
                                  : null,
                              boxShadow:
                                  _tutorialHighlightShadow(isHighlighted),
                            ),
                            child: Text(
                              _layerTypes[index],
                              style: TextStyle(
                                color:
                                    isSelected ? Colors.white : Colors.white60,
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      color: const Color(0xFF262626),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        children: [
                          _buildBrushPreview(),
                          const Divider(color: Colors.white12, height: 14),
                          ..._paletteColors.map((color) {
                            final isSelected =
                                !_isEraser && _selectedColor == color;
                            final isHighlighted = showTutorialHighlight &&
                                _tutorialStep == 0 &&
                                color == Colors.redAccent;
                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _isEraser = false;
                                  _selectedColor = color;
                                });
                              },
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 4),
                                width: 22,
                                height: 22,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isHighlighted
                                        ? Colors.amberAccent
                                        : (isSelected
                                            ? Colors.white
                                            : Colors.white24),
                                    width:
                                        (isHighlighted || isSelected) ? 2.5 : 1,
                                  ),
                                  boxShadow:
                                      _tutorialHighlightShadow(isHighlighted),
                                ),
                              ),
                            );
                          }),
                          const Divider(color: Colors.white12, height: 16),
                          _buildVerticalSliderSection(
                            label: '${_brushSize.toInt()} px',
                            value: _brushSize,
                            min: 2,
                            max: 30,
                            isHighlighted:
                                showTutorialHighlight && _tutorialStep == 1,
                            onChanged: (val) =>
                                setState(() => _brushSize = val),
                          ),
                          _buildVerticalSliderSection(
                            label: '${(_opacity * 100).toInt()} %',
                            value: _opacity,
                            min: 0.1,
                            max: 1.0,
                            isHighlighted:
                                showTutorialHighlight && _tutorialStep == 2,
                            onChanged: (val) => setState(() => _opacity = val),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Container(
                        color: const Color(0xFF141414),
                        padding: const EdgeInsets.all(8),
                        child: DrawingCanvas(
                          imagePath: currentImagePath,
                          selectedColor: _selectedColor,
                          brushSize: _brushSize,
                          opacity: _opacity,
                          isEraser: _isEraser,
                          layerStrokes: _layerStrokes,
                          activeLayerType: currentType,
                          tutorialStep:
                              (widget.isTutorialMode && !_tutorialAllDone)
                                  ? _tutorialStep
                                  : null,
                          onStrokeCompleted: () {
                            setState(() {});
                            _checkTutorialCondition();
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 52,
                color: const Color(0xFF2D2D2D),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.undo, color: Colors.white),
                      tooltip: '실행 취소',
                      onPressed: _undoStroke,
                    ),
                    IconButton(
                      icon: const Icon(Icons.help_outline,
                          color: Colors.white, size: 26),
                      tooltip: '도구 활용 팁',
                      onPressed: () => setState(() => _showCoachMark = true),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2196F3),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: _saveAllLayersToDb,
                      child: const Text('저장',
                          style: TextStyle(color: Colors.white, fontSize: 13)),
                    ),
                    TextButton.icon(
                      onPressed: _openNotesSheet,
                      icon: const Icon(Icons.edit_note, color: Colors.white),
                      label: Text(
                        '메모 (${_layerNotes.where((n) => n.layerType == currentType).length})',
                        style:
                            const TextStyle(color: Colors.white, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_showCoachMark)
            GestureDetector(
              onTap: () => setState(() => _showCoachMark = false),
              child: Container(
                color: const Color(0xD91E3A5F),
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.isTutorialMode ? '현재 단계 툴 팁' : '드로잉 도구 사용 가이드',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      widget.isTutorialMode
                          ? '• ${_stepTips[_tutorialStep]}\n\n• 미션 조건에 맞게 도구를 설정한 뒤 선을 길게 그리면 배너가 초록색으로 바뀌며 [다음 단계 ▶] 버튼이 나타납니다.'
                          : '• 좌측 색상 & 굵기(px): 선화용 얇은 펜부터 채색용 굵은 브러시까지 조절합니다.\n'
                              '• 불투명도(%): 30% 정도로 낮추면 밑그림 러프를 연하게 겹쳐 그릴 수 있습니다.\n'
                              '• 상단 레이어 탭: 스케치 → 선화 → 채색 순으로 겹쳐 그리며 하단 [저장] 버튼으로 영구 보관하세요.',
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14, height: 1.6),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      '화면을 터치하면 캔버스로 돌아갑니다.',
                      style: TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStepNavButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      icon: Icon(icon, size: 20),
      color: Colors.white,
      disabledColor: Colors.white38,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      onPressed: onPressed,
    );
  }

  List<BoxShadow>? _tutorialHighlightShadow(bool isHighlighted) {
    if (!isHighlighted) return null;
    return [
      BoxShadow(
        color: Colors.amberAccent.withValues(alpha: 0.65),
        blurRadius: 8,
        spreadRadius: 1,
      ),
    ];
  }

  Widget _buildBrushPreview() {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF3A3A3A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white24),
      ),
      child: Container(
        width: _brushSize.clamp(2.0, 30.0),
        height: _brushSize.clamp(2.0, 30.0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _isEraser
              ? Colors.white
              : _selectedColor.withValues(alpha: _opacity),
        ),
      ),
    );
  }

  Widget _buildVerticalSliderSection({
    required String label,
    required double value,
    required double min,
    required double max,
    required bool isHighlighted,
    required ValueChanged<double> onChanged,
  }) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        padding: const EdgeInsets.only(top: 4),
        decoration: isHighlighted
            ? BoxDecoration(
                color: const Color(0xFF262626),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amberAccent, width: 2),
                boxShadow: _tutorialHighlightShadow(true),
              )
            : null,
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
            Expanded(
              child: RotatedBox(
                quarterTurns: 3,
                child: Slider(
                  value: value,
                  min: min,
                  max: max,
                  activeColor: const Color(0xFF2196F3),
                  inactiveColor: Colors.white24,
                  onChanged: onChanged,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopToolBtn({
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    bool isHighlighted = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF4A4A4A)
              : (isHighlighted ? const Color(0xFF2D2D2D) : Colors.transparent),
          borderRadius: BorderRadius.circular(4),
          border: isHighlighted
              ? Border.all(color: Colors.amberAccent, width: 2)
              : null,
          boxShadow: _tutorialHighlightShadow(isHighlighted),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}