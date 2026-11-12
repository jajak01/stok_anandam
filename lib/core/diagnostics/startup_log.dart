import 'dart:io';

import 'package:flutter/foundation.dart';

/// Log startup sederhana yang ditulis ke file agar bisa dibaca di PC pengguna
/// (release build tidak punya console).
///
/// Lokasi: %LOCALAPPDATA%\Movva\startup.log
/// Dipakai untuk mendiagnosa layar blank di PC lama.
class StartupLog {
  StartupLog._();

  static File? _file;
  static String? _path;

  static String? get path => _path;

  static void init() {
    if (kIsWeb) return;
    try {
      final base = Platform.environment['LOCALAPPDATA'] ??
          Platform.environment['TEMP'] ??
          Directory.systemTemp.path;
      final dir = Directory('$base${Platform.pathSeparator}Movva');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      _file = File('${dir.path}${Platform.pathSeparator}startup.log');
      _path = _file!.path;
      _file!.writeAsStringSync('', flush: true);
      log('=== Movva startup ===');
      log('time=${DateTime.now().toIso8601String()}');
      log('exe=${Platform.resolvedExecutable}');
      log('os=${Platform.operatingSystem} ${Platform.operatingSystemVersion}');
      log('cpus=${Platform.numberOfProcessors}');
      log('locale=${Platform.localeName}');
    } catch (e) {
      debugPrint('[StartupLog] init failed: $e');
    }
  }

  static void log(String message) {
    final line = '[${DateTime.now().toIso8601String()}] $message';
    debugPrint(line);
    try {
      _file?.writeAsStringSync('$line\n', mode: FileMode.append, flush: true);
    } catch (_) {
      // Jangan pernah mengganggu startup hanya karena gagal menulis log.
    }
  }
}
