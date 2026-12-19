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

  /// Busca os dados do usuário em uma única consulta ao Supabase.
  /// Os boxes só são limpos depois de a consulta remota concluir com sucesso.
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

    List<dynamic> rows;
    try {
      // Substitui 1 consulta redundante + 24 consultas sequenciais por uma só.
      rows = await client
          .from('alfred_records')
          .select('box_name, hive_key, key_type, data')
          .eq('user_id', userId);
      debugPrint('Sync: ${rows.length} registro(s) recebidos do Supabase.');
    } catch (e, stackTrace) {
      debugPrint('Sync: falha ao buscar dados remotos: $e');
      debugPrintStack(stackTrace: stackTrace);
      return;
    }

    final grouped = <String, Map<dynamic, dynamic>>{
      for (final name in boxNames) name: <dynamic, dynamic>{},
    };
    for (final rawRow in rows) {
      if (rawRow is! Map) continue;
      final boxName = rawRow['box_name']?.toString();
      final target = grouped[boxName];
      if (target == null) continue;
      try {
        final key = _parseKey(rawRow['hive_key'], rawRow['key_type']);
        target[key] = rawRow['data'];
      } catch (e) {
        debugPrint('Sync: registro ignorado em "$boxName": $e');
      }
    }

    for (final boxName in boxNames) {
      try {
        final box = Hive.box(boxName);
        await box.clear();
        final values = grouped[boxName]!;
        if (values.isNotEmpty) await box.putAll(values);
      } catch (e, stackTrace) {
        debugPrint('Sync: erro ao atualizar box "$boxName": $e');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    stopwatch.stop();
    debugPrint('Sync: hidratação concluída em ${stopwatch.elapsedMilliseconds} ms (${rows.length} registro(s), 1 consulta remota).');
  }

  /// Espelha qualquer alteração nas caixas Hive para o Supabase.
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