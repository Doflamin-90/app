import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/artwork.dart';
import '../models/layer_note.dart';
import 'local_backup_storage.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static const String _dbFileName = 'art_revision_tutorial_v3.db';

  static Database? _database;
  bool _initialized = false;
  bool _useFallback = false;

  int _nextArtworkId = 1;
  int _nextNoteId = 1;
  final List<Artwork> _memArtworks = [];
  final List<LayerNote> _memNotes = [];
  final Map<int, Map<String, String>> _memLayerStrokes = {};
  final Set<int> _memCompletedSteps = {};

  DatabaseHelper._init();

  Future<void> initPlatformStorage() async {
    if (_initialized) return;
    _initialized = true;

    if (kIsWeb) {
      _useFallback = true;
      await _loadFallbackBackup();
      debugPrint('DatabaseHelper: 웹 환경 감지 -> 로컬 백업 저장소 사용');
      return;
    }

    try {
      _database = await _initDB(_dbFileName);
      _useFallback = false;
    } catch (e) {
      _useFallback = true;
      await _loadFallbackBackup();
      debugPrint(
        'DatabaseHelper: SQLite 드라이버 미지원/초기화 실패($e) -> 로컬 백업 저장소 사용',
      );
    }
  }

  Future<Database?> _getReadyDatabase() async {
    await initPlatformStorage();
    if (_useFallback) return null;
    final db = _database ??= await _initDB(_dbFileName);
    await _ensureTables(db);
    return db;
  }

  Future<Database> get database async {
    final db = await _getReadyDatabase();
    if (db == null) {
      throw StateError('SQLite 데이터베이스를 사용할 수 없는 플랫폼입니다.');
    }
    return db;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
      onOpen: _onOpen,
    );
  }

  Future<void> _ensureTables(Database db) async {
    await db.execute('PRAGMA foreign_keys = OFF');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS artworks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS layer_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        artworkId INTEGER NOT NULL,
        layerType TEXT NOT NULL,
        imagePath TEXT NOT NULL,
        noteText TEXT NOT NULL,
        createdAt TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tutorial_progress (
        step INTEGER PRIMARY KEY,
        completed INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS layer_strokes (
        artworkId INTEGER NOT NULL,
        layerType TEXT NOT NULL,
        strokesJson TEXT NOT NULL,
        PRIMARY KEY (artworkId, layerType)
      )
    ''');
  }

  Future<void> _createDB(Database db, int version) async {
    await _ensureTables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    await _ensureTables(db);
  }

  Future<void> _onOpen(Database db) async {
    await _ensureTables(db);
  }

  Future<void> _loadFallbackBackup() async {
    final raw = await readLocalBackupJson();
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _nextArtworkId = (data['nextArtworkId'] as num?)?.toInt() ?? 1;
      _nextNoteId = (data['nextNoteId'] as num?)?.toInt() ?? 1;

      _memArtworks
        ..clear()
        ..addAll(
          (data['artworks'] as List<dynamic>? ?? [])
              .map((e) => Artwork.fromMap(e as Map<String, dynamic>)),
        );

      _memNotes
        ..clear()
        ..addAll(
          (data['notes'] as List<dynamic>? ?? [])
              .map((e) => LayerNote.fromMap(e as Map<String, dynamic>)),
        );

      _memLayerStrokes.clear();
      final rawStrokes = data['layerStrokes'] as Map<String, dynamic>? ?? {};
      for (final entry in rawStrokes.entries) {
        final artworkId = int.tryParse(entry.key);
        if (artworkId == null) continue;
        final layerMap = (entry.value as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, v as String),
        );
        _memLayerStrokes[artworkId] = layerMap;
      }

      _memCompletedSteps
        ..clear()
        ..addAll(
          (data['completedSteps'] as List<dynamic>? ?? [])
              .map((e) => (e as num).toInt()),
        );
    } catch (e) {
      debugPrint('DatabaseHelper: 로컬 백업 JSON 복원 오류: $e');
    }
  }

  Future<void> _saveFallbackBackup() async {
    final payload = {
      'nextArtworkId': _nextArtworkId,
      'nextNoteId': _nextNoteId,
      'artworks': _memArtworks.map((a) => a.toMap()).toList(),
      'notes': _memNotes.map((n) => n.toMap()).toList(),
      'layerStrokes': _memLayerStrokes.map(
        (k, v) => MapEntry(k.toString(), v),
      ),
      'completedSteps': _memCompletedSteps.toList(),
    };
    await writeLocalBackupJson(jsonEncode(payload));
  }

  Future<int> insertArtwork(Artwork artwork) async {
    final db = await _getReadyDatabase();
    if (db == null) {
      final newId = _nextArtworkId++;
      _memArtworks.add(
        Artwork(
          id: newId,
          title: artwork.title,
          createdAt: artwork.createdAt,
        ),
      );
      await _saveFallbackBackup();
      return newId;
    }

    return await db.insert('artworks', {
      'title': artwork.title,
      'createdAt': artwork.createdAt,
    });
  }

  Future<List<Artwork>> getArtworks() async {
    final db = await _getReadyDatabase();
    if (db == null) {
      return _memArtworks.reversed.toList();
    }

    final result = await db.query('artworks', orderBy: 'id DESC');
    return result.map((json) => Artwork.fromMap(json)).toList();
  }

  Future<int> insertLayerNote(LayerNote note) async {
    final db = await _getReadyDatabase();
    if (db == null) {
      final newId = _nextNoteId++;
      _memNotes.add(
        LayerNote(
          id: newId,
          artworkId: note.artworkId,
          layerType: note.layerType,
          imagePath: note.imagePath,
          noteText: note.noteText,
          createdAt: note.createdAt,
        ),
      );
      await _saveFallbackBackup();
      return newId;
    }

    return await db.insert('layer_notes', {
      'artworkId': note.artworkId,
      'layerType': note.layerType,
      'imagePath': note.imagePath,
      'noteText': note.noteText,
      'createdAt': note.createdAt,
    });
  }

  Future<List<LayerNote>> getLayerNotes(int artworkId) async {
    final db = await _getReadyDatabase();
    if (db == null) {
      final filtered =
          _memNotes.where((n) => n.artworkId == artworkId).toList();
      filtered.sort((a, b) => (b.id ?? 0).compareTo(a.id ?? 0));
      return filtered;
    }

    final result = await db.query(
      'layer_notes',
      where: 'artworkId = ?',
      whereArgs: [artworkId],
      orderBy: 'id DESC',
    );
    return result.map((json) => LayerNote.fromMap(json)).toList();
  }

  Future<void> saveLayerStrokes(
    int artworkId,
    String layerType,
    String strokesJson,
  ) async {
    final db = await _getReadyDatabase();
    if (db == null) {
      _memLayerStrokes.putIfAbsent(artworkId, () => {});
      _memLayerStrokes[artworkId]![layerType] = strokesJson;
      await _saveFallbackBackup();
      return;
    }

    await db.insert(
      'layer_strokes',
      {
        'artworkId': artworkId,
        'layerType': layerType,
        'strokesJson': strokesJson,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, String>> getAllLayerStrokes(int artworkId) async {
    final db = await _getReadyDatabase();
    if (db == null) {
      return Map<String, String>.from(_memLayerStrokes[artworkId] ?? {});
    }

    final result = await db.query(
      'layer_strokes',
      where: 'artworkId = ?',
      whereArgs: [artworkId],
    );
    final Map<String, String> map = {};
    for (final row in result) {
      map[row['layerType'] as String] = row['strokesJson'] as String;
    }
    return map;
  }

  Future<void> completeTutorialStep(int step) async {
    final db = await _getReadyDatabase();
    if (db == null) {
      _memCompletedSteps.add(step);
      await _saveFallbackBackup();
      return;
    }

    await db.insert(
      'tutorial_progress',
      {'step': step, 'completed': 1},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<int>> getCompletedTutorialSteps() async {
    final db = await _getReadyDatabase();
    if (db == null) {
      return _memCompletedSteps.toList()..sort();
    }

    final result = await db.query(
      'tutorial_progress',
      where: 'completed = 1',
    );
    return result.map((row) => row['step'] as int).toList();
  }

  Future<void> resetTutorialProgress() async {
    final db = await _getReadyDatabase();
    if (db == null) {
      _memCompletedSteps.clear();
      await _saveFallbackBackup();
      return;
    }

    await db.delete('tutorial_progress');
  }
}
