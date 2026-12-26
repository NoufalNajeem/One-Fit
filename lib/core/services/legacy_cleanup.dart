import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../storage/fit_storage.dart';

/// Smart chat (an on-device Qwen3 model, v1.0.35 to v1.0.37) was removed.
/// Phones that downloaded it still hold a ~586 MB file in the app's
/// documents folder; this deletes it once after the update.
abstract final class LegacyCleanup {
  /// Model files the old feature saved: the LiteRT-LM model and partial
  /// downloads of it.
  @visibleForTesting
  static bool isLegacyModel(String fileName) {
    final n = fileName.toLowerCase();
    return n.endsWith('.litertlm') || n.startsWith('qwen3-0.6b');
  }

  static Future<void> run() async {
    if (kIsWeb) return;
    try {
      if (FitStorage.loadLegacyModelCleaned()) return;
      final dir = await getApplicationDocumentsDirectory();
      await for (final entry in dir.list()) {
        final name = entry.uri.pathSegments.lastWhere(
          (s) => s.isNotEmpty,
          orElse: () => '',
        );
        if (entry is File && isLegacyModel(name)) await entry.delete();
      }
      await FitStorage.saveLegacyModelCleaned();
    } catch (_) {
      // No documents folder (tests, desktop) or a locked file: try next time.
    }
  }
}
