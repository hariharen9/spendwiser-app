import 'dart:convert';

import 'package:hive/hive.dart';

/// Device-local learned mapping from merchant name to user-preferred category.
///
/// Updated when the user confirms or edits a transaction category so future
/// bank SMS alerts and captures adapt to personal habits.
abstract final class MerchantCategoryMemory {
  static const _storageKey = 'merchantCategoryMemory';
  static final Map<String, String> _memoryFallback = {};

  static Box<String>? get _box {
    try {
      if (Hive.isBoxOpen('settings')) return Hive.box<String>('settings');
    } catch (_) {}
    return null;
  }

  static String _normalize(String merchant) =>
      merchant.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static Map<String, String> _readMap() {
    final box = _box;
    if (box == null) return Map<String, String>.from(_memoryFallback);
    final raw = box.get(_storageKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {}
    return {};
  }

  static Future<void> _writeMap(Map<String, String> map) async {
    final box = _box;
    if (box == null) {
      _memoryFallback
        ..clear()
        ..addAll(map);
      return;
    }
    await box.put(_storageKey, jsonEncode(map));
  }

  /// Returns a learned category for [merchant], or `null` if none recorded.
  static String? lookup(String merchant) {
    final key = _normalize(merchant);
    if (key.isEmpty) return null;
    final map = _readMap();
    final exact = map[key];
    if (exact != null && exact.isNotEmpty) return exact;
    for (final entry in map.entries) {
      if (key.contains(entry.key) || entry.key.contains(key)) {
        return entry.value;
      }
    }
    return null;
  }

  /// Records [category] as the preferred category for [merchant].
  static Future<void> learn(String merchant, String category) async {
    final key = _normalize(merchant);
    final cat = category.trim();
    if (key.isEmpty ||
        cat.isEmpty ||
        cat == 'Income' ||
        cat == 'Transfer' ||
        cat == 'Other') {
      return;
    }
    final map = _readMap();
    if (map[key] == cat) return;
    map[key] = cat;
    await _writeMap(map);
  }

  static Future<void> clear() async {
    _memoryFallback.clear();
    final box = _box;
    if (box != null) await box.delete(_storageKey);
  }
}
