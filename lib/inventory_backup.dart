import 'dart:convert';
import 'features/household/household_models.dart';
import 'pantry_item.dart';

/// A readable export. [skipped] counts entries that were not valid batches.
typedef ImportedInventory =
    ({List<PantryItem> items, List<Home> homes, int skipped});

/// A failure whose message is written for the person importing the file.
class BackupException extends FormatException {
  const BackupException(super.message);
}

class InventoryBackup {
  InventoryBackup._();
  static const formatVersion = 2;
  static String fileName([DateTime? now]) =>
      'pantrylens-inventory-${(now ?? DateTime.now()).toIso8601String().substring(0, 10)}.json';

  /// [homes] keeps property names and locations readable on another device;
  /// version 2 readers that do not know the key ignore it.
  static String encode(
    List<PantryItem> items, {
    List<Home> homes = const [],
    DateTime? now,
  }) => const JsonEncoder.withIndent('  ').convert({
    'app': 'PantryLens',
    'version': formatVersion,
    'exportedAt': (now ?? DateTime.now()).toIso8601String(),
    'homes': [
      for (final home in homes)
        if (items.any((item) => item.homeId == home.id)) home.toMap(),
    ],
    'items': [for (final item in items) item.toMap()..remove('id')],
  });
  static List<PantryItem> decode(String source) => parse(source).items;
  static ImportedInventory parse(String source) {
    final decoded = jsonDecode(source);
    if (decoded is Map &&
        decoded['version'] is num &&
        decoded['version'] > formatVersion) {
      throw const BackupException(
        'This export needs a newer PantryLens version. Update the app and try again.',
      );
    }
    final entries = decoded is Map ? decoded['items'] : decoded;
    if (entries is! List)
      throw const FormatException('Not a PantryLens inventory export.');
    final batches = <String, PantryItem>{};
    var skipped = 0;
    for (final entry in entries) {
      try {
        if (entry is! Map) {
          skipped++;
          continue;
        }
        final map = Map<String, Object?>.from(entry)..remove('id');
        final item = PantryItem.fromMap(map);
        item.validate();
        batches[item.batchKey] = item;
      } catch (_) {
        // Malformed entries are skipped and counted; no partial DB writes.
        skipped++;
      }
    }
    if (batches.isEmpty && entries.isNotEmpty)
      throw const FormatException('The export holds no valid pantry batches.');
    return (
      items: batches.values.toList(),
      homes: decoded is Map ? _homes(decoded['homes']) : const [],
      skipped: skipped,
    );
  }

  static List<Home> _homes(Object? source) {
    final homes = <Home>[];
    if (source is! List) return homes;
    for (final entry in source) {
      try {
        final home = Home.fromMap(Map<String, Object?>.from(entry as Map));
        if (home.id.isNotEmpty &&
            home.name.trim().isNotEmpty &&
            home.locations.isNotEmpty) {
          homes.add(home);
        }
      } catch (_) {
        // Home details are optional; the batches themselves still import.
      }
    }
    return homes;
  }
}
