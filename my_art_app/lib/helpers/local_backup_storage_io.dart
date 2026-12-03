import 'dart:io';

File _backupFile() {
  final baseDir = Platform.environment['LOCALAPPDATA'] ??
      Platform.environment['HOME'] ??
      Directory.systemTemp.path;
  final dir = Directory('$baseDir${Platform.pathSeparator}my_art_app');
  if (!dir.existsSync()) {
    dir.createSync(recursive: true);
  }
  return File(
    '${dir.path}${Platform.pathSeparator}art_revision_tutorial_v3_backup.json',
  );
}

Future<String?> readLocalBackupJson() async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return null;
  try {
    final file = _backupFile();
    if (!await file.exists()) return null;
    return await file.readAsString();
  } catch (_) {
    return null;
  }
}

Future<void> writeLocalBackupJson(String jsonStr) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return;
  try {
    final file = _backupFile();
    await file.writeAsString(jsonStr);
  } catch (_) {}
}
