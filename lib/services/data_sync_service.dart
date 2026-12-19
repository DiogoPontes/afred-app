import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'supabase_service.dart';

class DataSyncService {
  static const List<String> boxNames = [
    'alfred_box', 'alfred_sessions', 'alfred_modules',
    'alfred_finance_categories', 'cards', 'activities', 'activity_logs',
    'workout_plans', 'workout_exercises', 'workout_sessions',
    'alfred_reading_books', 'alfred_reading_activities', 'alfred_detect_rules',
    'meal_types', 'alfred_study_types', 'alfred_study_activities',
    'alfred_study_schedules', 'alfred_study_disciplines', 'investments',
    'investment_categories', 'finance_events', 'finance_invoice_payments',
    'alfred_routine_actions', 'alfred_routine_items',
  ];
  final List<StreamSubscription<BoxEvent>> _subscriptions = [];

  /// Hidrata os boxes em paralelo, mantendo o limite de linhas por box.
  /// Cada box só é limpo depois que sua consulta remota termina com sucesso.
  Future<void> hydrateFromSupabase() async {
    final stopwatch = Stopwatch()..start();
    debugPrint('Sync: iniciando hidratação dos dados...');
    final client = SupabaseService.client;
    final session = client.auth.currentSession;
    final userId = client.auth.currentUser?.id;
    if (userId == null || session == null) {
      debugPrint('Sync: sessão/usuário indisponível; hidratação ignorada.');
      return;
    }

    // Antes, cada consulta era aguardada uma após a outra. Agora as consultas
    // independentes são executadas em paralelo, sem uma consulta geral extra.
    final results = await Future.wait(boxNames.map((boxName) async {
      try {
        final rows = await client.from('alfred_records')
            .select('hive_key, key_type, data')
            .eq('box_name', boxName)
            .eq('user_id', userId);
        return MapEntry<String, List<dynamic>>(boxName, rows);
      } catch (e, stackTrace) {
        debugPrint('Sync: erro ao consultar box "$boxName": $e');
        debugPrintStack(stackTrace: stackTrace);
        return null;
      }
    }));

    var totalRecords = 0;
    var successfulBoxes = 0;
    for (final result in results) {
      if (result == null) continue; // preserva o box se a consulta falhou.
      final boxName = result.key;
      final rows = result.value;
      try {
        final values = <dynamic, dynamic>{};
        for (final rawRow in rows) {
          if (rawRow is! Map) continue;
          try {
            final key = _parseKey(rawRow['hive_key'], rawRow['key_type']);
            values[key] = rawRow['data'];
          } catch (e) {
            debugPrint('Sync: registro ignorado em "$boxName": $e');
          }
        }
        final box = Hive.box(boxName);
        await box.clear();
        if (values.isNotEmpty) await box.putAll(values);
        totalRecords += rows.length;
        successfulBoxes++;
      } catch (e, stackTrace) {
        debugPrint('Sync: erro ao atualizar box "$boxName": $e');
        debugPrintStack(stackTrace: stackTrace);
      }
    }
    stopwatch.stop();
    debugPrint('Sync: hidratação concluída em ${stopwatch.elapsedMilliseconds} ms; $successfulBoxes/${boxNames.length} boxes; $totalRecords registro(s).');
  }

  void startWatching() {
    if (_subscriptions.isNotEmpty) return;
    for (final boxName in boxNames) {
      final Box box = Hive.box(boxName);
      _subscriptions.add(box.watch().listen((BoxEvent event) {
        _mirrorEvent(boxName, event);
      }));
    }
    debugPrint('Sync: espelhamento ativo (${boxNames.length} box(es) monitorados).');
  }

  Future<void> _mirrorEvent(String boxName, BoxEvent event) async {
    final client = SupabaseService.client;
    final userId = SupabaseService.currentUserId;
    if (userId == null) return;
    try {
      if (event.deleted) {
        await client.from('alfred_records').delete()
            .eq('box_name', boxName)
            .eq('hive_key', event.key.toString())
            .eq('user_id', userId);
        return;
      }
      await client.from('alfred_records').upsert({
        'box_name': boxName,
        'hive_key': event.key.toString(),
        'key_type': _keyType(event.key),
        'data': _sanitize(event.value),
        'user_id': userId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'box_name,hive_key,user_id');
    } catch (e) {
      debugPrint('Sync: erro ao espelhar "$boxName/${event.key}": $e');
    }
  }

  dynamic _parseKey(dynamic rawKey, dynamic keyType) {
    final type = keyType?.toString() ?? 'string';
    if (type == 'int') return int.parse(rawKey.toString());
    if (type == 'double') return double.parse(rawKey.toString());
    return rawKey.toString();
  }
  String _keyType(dynamic key) {
    if (key is int) return 'int';
    if (key is double) return 'double';
    return 'string';
  }
  dynamic _sanitize(dynamic value) {
    return jsonDecode(jsonEncode(value, toEncodable: (dynamic object) {
      if (object is DateTime) return object.toIso8601String();
      return object.toString();
    }));
  }
}