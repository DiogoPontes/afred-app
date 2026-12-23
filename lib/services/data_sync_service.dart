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
    'alfred_shopping_products', 'alfred_shopping_list',
    'alfred_shopping_saved', 'alfred_shopping_tombstones',
    'alfred_routine_actions', 'alfred_routine_items',
  ];
  final List<StreamSubscription<BoxEvent>> _subscriptions = [];

  /// Busca os dados remotos em páginas e faz uma mesclagem conservadora.
  ///
  /// Política de segurança:
  /// - nunca limpa uma box;
  /// - nunca substitui uma chave que já existe localmente;
  /// - inclui somente registros remotos cuja chave ainda não existe no Hive.
  ///
  /// Conflitos devem ser resolvidos por uma rotina explícita de reconciliação,
  /// comparando conteúdo e origem. Isso evita que uma hidratação apague dados
  /// locais ou sobrescreva silenciosamente uma versão recuperada.
  Future<void> hydrateFromSupabase() async {
    final stopwatch = Stopwatch()..start();
    debugPrint('Sync: iniciando mesclagem conservadora dos dados...');
    final client = SupabaseService.client;
    final session = client.auth.currentSession;
    final userId = client.auth.currentUser?.id;
    if (userId == null || session == null) {
      debugPrint('Sync: sessão/usuário indisponível; hidratação ignorada.');
      return;
    }

    const pageSize = 1000;
    var offset = 0;
    final rows = <dynamic>[];
    try {
      while (true) {
        final page = await client.from('alfred_records')
            .select('box_name, hive_key, key_type, data')
            .eq('user_id', userId)
            .order('box_name')
            .order('hive_key')
            .range(offset, offset + pageSize - 1);
        rows.addAll(page);
        if (page.length < pageSize) break;
        offset += pageSize;
      }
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
      if (target == null) {
        debugPrint('Sync: box remota não monitorada ignorada: $boxName');
        continue;
      }
      try {
        target[_parseKey(rawRow['hive_key'], rawRow['key_type'])] =
            rawRow['data'];
      } catch (e) {
        debugPrint('Sync: registro ignorado em "$boxName": $e');
      }
    }

    var inserted = 0;
    var preserved = 0;
    for (final boxName in boxNames) {
      // Module keys are positional and currently differ between local and cloud.
      // Do not merge them until a stable module ID migration is implemented.
      if (boxName == 'alfred_modules') {
        debugPrint('Sync: alfred_modules ignorada; requer reconciliação de índices.');
        continue;
      }
      try {
        final box = Hive.box(boxName);
        final values = grouped[boxName]!;
        for (final entry in values.entries) {
          if (box.containsKey(entry.key)) {
            // Local wins on collision until the user explicitly reconciles it.
            preserved++;
            continue;
          }
          await box.put(entry.key, entry.value);
          inserted++;
        }
      } catch (e, stackTrace) {
        debugPrint('Sync: erro ao mesclar box "$boxName": $e');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    stopwatch.stop();
    debugPrint(
      'Sync: mesclagem concluída em ${stopwatch.elapsedMilliseconds} ms; '
      '${rows.length} registro(s) remoto(s), $inserted incluído(s), '
      '$preserved conflito(s) local(is) preservado(s).',
    );
  }


  /// Importa apenas registros Hive cuja chave ainda não existe na conta remota.
  ///
  /// A operação é ativada exclusivamente por ALFRED_CLOUD_RECOVERY_IMPORT.
  /// Usa upsert com ignoreDuplicates para nunca substituir um registro remoto
  /// já existente, mesmo se houver corrida entre a leitura e a gravação.
  /// alfred_modules fica fora por usar chaves posicionais.
  Future<int> importLocalRecordsMissingFromSupabase() async {
    final client = SupabaseService.client;
    final session = client.auth.currentSession;
    final userId = client.auth.currentUser?.id;
    if (userId == null || session == null) {
      debugPrint('RecoveryImport: sessão indisponível; importação cancelada.');
      return 0;
    }

    const pageSize = 1000;
    var offset = 0;
    final remoteKeys = <String>{};
    final remoteActivityIds = <String>{};
    try {
      while (true) {
        final page = await client.from('alfred_records')
            .select('box_name,hive_key,data')
            .eq('user_id', userId)
            .order('box_name')
            .order('hive_key')
            .range(offset, offset + pageSize - 1);
        for (final row in page) {
          remoteKeys.add('${row['box_name']}|${row['hive_key']}');
          if (row['box_name'] == 'activities' && row['data'] is Map) {
            final activityId = (row['data'] as Map)['id']?.toString();
            if (activityId != null && activityId.isNotEmpty) {
              remoteActivityIds.add(activityId);
            }
          }
        }
        if (page.length < pageSize) break;
        offset += pageSize;
      }
    } catch (e, stackTrace) {
      debugPrint('RecoveryImport: não foi possível consultar as chaves remotas: $e');
      debugPrintStack(stackTrace: stackTrace);
      return 0;
    }

    final pending = <Map<String, dynamic>>[];
    for (final boxName in boxNames) {
      if (boxName == 'alfred_modules') continue;
      try {
        final box = Hive.box(boxName);
        for (final key in box.keys) {
          final hiveKey = key.toString();
          if (remoteKeys.contains('$boxName|$hiveKey')) continue;

          // A caixa activities teve cinco registros com o mesmo conteúdo lógico
          // e IDs internos iguais, mas chaves Hive diferentes entre local e nuvem.
          // Não cria duplicatas: só importa uma atividade realmente nova.
          final localValue = box.get(key);
          if (boxName == 'activities' && localValue is Map) {
            final activityId = localValue['id']?.toString();
            if (activityId != null && remoteActivityIds.contains(activityId)) {
              continue;
            }
          }

          pending.add({
            'box_name': boxName,
            'hive_key': hiveKey,
            'key_type': _keyType(key),
            'data': _sanitize(localValue),
            'user_id': userId,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          });
        }
      } catch (e, stackTrace) {
        debugPrint('RecoveryImport: falha ao ler box "$boxName": $e');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    var attempted = 0;
    try {
      for (var i = 0; i < pending.length; i += 100) {
        final end = (i + 100 < pending.length) ? i + 100 : pending.length;
        final batch = pending.sublist(i, end);
        await client.from('alfred_records').upsert(
          batch,
          onConflict: 'box_name,hive_key,user_id',
          ignoreDuplicates: true,
        );
        attempted += batch.length;
      }
    } catch (e, stackTrace) {
      debugPrint('RecoveryImport: falha durante importação em lote: $e');
      debugPrintStack(stackTrace: stackTrace);
      debugPrint('RecoveryImport: $attempted candidato(s) processado(s) antes da falha.');
      return attempted;
    }

    debugPrint(
      'RecoveryImport: concluído. $attempted registro(s) local(is) sem chave '
      'remota enviados em modo insert-only; nenhum registro remoto existente '
      'foi sobrescrito. alfred_modules permaneceu protegida.',
    );
    return attempted;
  }

  void startWatching() {
    if (_subscriptions.isNotEmpty) return;
    for (final boxName in boxNames) {
      // Reordering modules deletes/recreates positional keys. Mirroring these
      // events can race and overwrite a different module at the same index.
      if (boxName == 'alfred_modules') continue;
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