// lib/services/backup_service.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:hive_flutter/hive_flutter.dart';

class BackupService {
  BackupService._();

  /// Boxes incluídas no backup.
  /// IMPORTANTE: sempre que criar uma box nova no app,
  /// adicione o nome dela nesta lista.
  static const List<String> _boxNames = [
    'alfred_box',
    'alfred_study_types',
    'alfred_study_activities',
    'alfred_study_schedules',
    'alfred_study_disciplines',
    'alfred_reading_books',
    'alfred_reading_activities',
    'activity_logs',
    'meal_types',
    'activities',
    'cards',
    'workout_plans',
    'workout_exercises',
    'workout_sessions',
    'alfred_finance_categories',
    'alfred_shopping_products',
    'alfred_shopping_list',
    'alfred_shopping_saved',
  ];

  // ═══════════════════════════════════════════════════════════════════════
  // Export
  // ═══════════════════════════════════════════════════════════════════════

  static Future<String> exportBackupJson() async {
    final boxes = <String, dynamic>{};

    for (final name in _boxNames) {
      final box = await _openBox(name);

      final entries = <String, dynamic>{};
      for (final key in box.keys) {
        entries[_encodeKey(key)] = box.get(key);
      }

      boxes[name] = entries;
    }

    final payload = <String, dynamic>{
      'version': 2,
      'exportedAt': DateTime.now().toIso8601String(),
      'boxes': boxes,
    };

    return jsonEncode(payload);
  }

  /// Exporta todas as boxes locais para auditoria, sem alterar os dados.
  /// Usado exclusivamente pelo modo de recuperação.
  static Future<String> exportRecoveryAuditJson() async {
    const recoveryBoxNames = [
      'activities', 'activity_logs', 'alfred_box', 'alfred_daily_notes',
      'alfred_detect_rules', 'alfred_finance_categories', 'alfred_modules',
      'alfred_reading_activities', 'alfred_reading_books',
      'alfred_routine_actions', 'alfred_routine_items', 'alfred_sessions',
      'alfred_shopping_list', 'alfred_shopping_products',
      'alfred_shopping_saved', 'alfred_shopping_tombstones',
      'alfred_study_activities', 'alfred_study_disciplines',
      'alfred_study_schedules', 'alfred_study_types', 'cards',
      'finance_events', 'finance_invoice_payments', 'investment_categories',
      'investments', 'meal_types', 'workout_exercises', 'workout_plans',
      'workout_sessions',
    ];

    final exportedBoxes = <Map<String, dynamic>>[];
    for (final name in recoveryBoxNames) {
      final box = await _openBox(name);
      final records = <Map<String, dynamic>>[];
      for (final key in box.keys) {
        records.add({
          'hive_key': key.toString(),
          'key_type': key.runtimeType.toString(),
          'data': _recoverySafeValue(box.get(key)),
        });
      }
      exportedBoxes.add({
        'box_name': name,
        'count': records.length,
        'records': records,
      });
    }

    return const JsonEncoder.withIndent('  ').convert({
      'format': 'alfred_recovery_audit_v1',
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'total_boxes': exportedBoxes.length,
      'total_records': exportedBoxes.fold<int>(
        0, (sum, box) => sum + (box['count'] as int),
      ),
      'boxes': exportedBoxes,
    });
  }

  static dynamic _recoverySafeValue(dynamic value) {
    if (value == null || value is String || value is num || value is bool) {
      return value;
    }
    if (value is DateTime) return value.toIso8601String();
    if (value is Uint8List) {
      return {'__hive_type': 'Uint8List', 'base64': base64Encode(value)};
    }
    if (value is List) {
      return value.map(_recoverySafeValue).toList();
    }
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        if (entry.key is! String) {
          throw FormatException(
            'Chave de mapa não textual em valor Hive: ${entry.key.runtimeType}',
          );
        }
        result[entry.key as String] = _recoverySafeValue(entry.value);
      }
      return result;
    }
    throw FormatException(
      'Tipo Hive não serializável para auditoria: ${value.runtimeType}',
    );
  }

  // ═══════════════════════════════════════════════════════════════════════
  // Restore
  // ═══════════════════════════════════════════════════════════════════════

  static Future<Map<String, int>> restoreFromJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);

    if (decoded is! Map<String, dynamic> ||
        !decoded.containsKey('boxes')) {
      throw const FormatException('Backup inválido.');
    }

    final boxes = decoded['boxes'] as Map<String, dynamic>;

    var boxCount = 0;
    var recordCount = 0;

    for (final name in _boxNames) {
      final rawEntries = boxes[name];
      if (rawEntries == null) continue;

      final entries = (rawEntries as Map).cast<String, dynamic>();
      final box = await _openBox(name);

      await box.clear();

      for (final entry in entries.entries) {
        await box.put(_decodeKey(entry.key), entry.value);
        recordCount++;
      }

      boxCount++;
    }

    debugPrint(
      'Restore concluído: $boxCount box(es) e $recordCount registro(s).',
    );

    return {'boxes': boxCount, 'records': recordCount};
  }

  static Future<void> restoreFromAsset(String path) async {
    final json = await rootBundle.loadString(path);
    await restoreFromJson(json);
  }

  // ═══════════════════════════════════════════════════════════════════════
  // Helpers
  // ═══════════════════════════════════════════════════════════════════════

  static Future<Box> _openBox(String name) async {
    if (Hive.isBoxOpen(name)) return Hive.box(name);
    return Hive.openBox(name);
  }

  /// Codifica a chave junto com o tipo, para restaurar com o tipo correto.
  /// Ex.: chave int 3 → "int|3"; chave String "study_done_5_20260909"
  /// → "String|study_done_5_20260909".
  static String _encodeKey(dynamic key) => '${key.runtimeType}|$key';

  static dynamic _decodeKey(String encoded) {
    final separator = encoded.indexOf('|');

    // Compatibilidade com backups antigos, sem prefixo de tipo.
    if (separator < 0) {
      return int.tryParse(encoded) ?? encoded;
    }

    final type = encoded.substring(0, separator);
    final value = encoded.substring(separator + 1);

    switch (type) {
      case 'int':
        return int.tryParse(value) ?? value;
      case 'double':
        return double.tryParse(value) ?? value;
      default:
        return value;
    }
  }
}