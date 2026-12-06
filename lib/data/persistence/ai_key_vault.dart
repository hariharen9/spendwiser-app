import 'package:hive/hive.dart';

/// Device-local storage for the user's BYOK AI API key.
///
/// The API key is intentionally kept out of Firestore user documents and
/// exported JSON backups so credentials never leave the device.
abstract final class AiKeyVault {
  static const _storageKey = 'localAiApiKey';
  static String _memoryFallback = '';

  static Box<String>? get _box {
    try {
      if (Hive.isBoxOpen('settings')) return Hive.box<String>('settings');
    } catch (_) {}
    return null;
  }

  static String read() {
    final box = _box;
    if (box == null) return _memoryFallback;
    return box.get(_storageKey) ?? '';
  }

  static Future<void> write(String apiKey) async {
    final trimmed = apiKey.trim();
    _memoryFallback = trimmed;
    final box = _box;
    if (box == null) return;
    if (trimmed.isEmpty) {
      await box.delete(_storageKey);
    } else {
      await box.put(_storageKey, trimmed);
    }
  }

  /// Migrates a legacy key from pre-vault settings/Firestore if the local vault
  /// is currently empty.
  static Future<String> migrateIfEmpty(String legacyKey) async {
    final existing = read();
    if (existing.isNotEmpty) return existing;
    final trimmed = legacyKey.trim();
    if (trimmed.isEmpty) return '';
    await write(trimmed);
    return trimmed;
  }
}
