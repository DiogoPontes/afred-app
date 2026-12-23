import 'dart:convert';

/// Compara um snapshot Hive local com uma exportação agrupada do Supabase.
///
/// Este serviço é deliberadamente somente leitura: não importa, atualiza ou
/// exclui registros e não depende de uma conexão com o Supabase.
class RecoveryAuditService {
  static const String protectedBox = 'alfred_modules';

  static RecoveryAuditReport compare({
    required String localJson,
    required String remoteJson,
  }) {
    final localRoot = _decodeObject(localJson, 'exportação local');
    if (localRoot['format'] != 'alfred_recovery_audit_v1') {
      throw const FormatException('Formato da exportação local não reconhecido.');
    }

    final localBoxes = _readLocalBoxes(localRoot['boxes']);
    final remoteBoxes = _readRemoteBoxes(jsonDecode(remoteJson));

    final names = <String>{...localBoxes.keys, ...remoteBoxes.keys}.toList()
      ..sort();

    final reports = <RecoveryBoxReport>[];
    for (final name in names) {
      final local = localBoxes[name] ?? <String, RecoveryRecord>{};
      final remote = remoteBoxes[name] ?? <String, RecoveryRecord>{};
      final localOnly = <RecoveryRecord>[];
      final remoteOnly = <RecoveryRecord>[];
      final identical = <RecoveryRecord>[];
      final conflicts = <RecoveryConflict>[];
      final sameDataDifferentKey = <RecoveryKeyMismatch>[];

      for (final entry in local.entries) {
        final remoteRecord = remote[entry.key];
        if (remoteRecord == null) {
          localOnly.add(entry.value);
        } else if (_canonicalJson(entry.value.data) ==
            _canonicalJson(remoteRecord.data)) {
          identical.add(entry.value);
        } else {
          conflicts.add(RecoveryConflict(
            local: entry.value,
            remote: remoteRecord,
          ));
        }
      }

      for (final entry in remote.entries) {
        if (!local.containsKey(entry.key)) {
          remoteOnly.add(entry.value);
        }
      }

      // Mesmo conteúdo sob chaves diferentes não deve ser tratado como
      // candidato automático de inserção. Pareamento um a um evita duplicar
      // o mesmo registro quando houver conteúdos repetidos.
      final unmatchedRemote = [...remoteOnly];
      final unmatchedLocal = <RecoveryRecord>[];
      for (final localRecord in localOnly) {
        final matchIndex = unmatchedRemote.indexWhere(
          (remoteRecord) =>
              _canonicalJson(localRecord.data) ==
              _canonicalJson(remoteRecord.data),
        );
        if (matchIndex < 0) {
          unmatchedLocal.add(localRecord);
        } else {
          sameDataDifferentKey.add(RecoveryKeyMismatch(
            local: localRecord,
            remote: unmatchedRemote.removeAt(matchIndex),
          ));
        }
      }
      localOnly
        ..clear()
        ..addAll(unmatchedLocal);
      remoteOnly
        ..clear()
        ..addAll(unmatchedRemote);

      reports.add(RecoveryBoxReport(
        boxName: name,
        localCount: local.length,
        remoteCount: remote.length,
        identical: identical,
        localOnly: localOnly,
        remoteOnly: remoteOnly,
        conflicts: conflicts,
        sameDataDifferentKey: sameDataDifferentKey,
        isProtected: name == protectedBox,
      ));
    }

    return RecoveryAuditReport(
      boxes: reports,
      localExportedAt: localRoot['exported_at']?.toString(),
    );
  }

  static Map<String, dynamic> _decodeObject(String source, String label) {
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw FormatException('$label deve ser um objeto JSON.');
    }
    return Map<String, dynamic>.from(decoded);
  }

  static Map<String, Map<String, RecoveryRecord>> _readLocalBoxes(
    dynamic rawBoxes,
  ) {
    if (rawBoxes is! List) {
      throw const FormatException('A exportação local não contém a lista boxes.');
    }
    final result = <String, Map<String, RecoveryRecord>>{};
    for (final rawBox in rawBoxes) {
      if (rawBox is! Map) continue;
      final name = rawBox['box_name']?.toString();
      if (name == null || name.isEmpty) continue;
      final records = rawBox['records'];
      result[name] = _readRecords(records, name, 'hive_key');
    }
    return result;
  }

  static Map<String, Map<String, RecoveryRecord>> _readRemoteBoxes(
    dynamic rawRoot,
  ) {
    if (rawRoot is! List) {
      throw const FormatException(
        'A exportação remota deve ser uma lista JSON agrupada por box_name.',
      );
    }
    final result = <String, Map<String, RecoveryRecord>>{};
    for (final rawBox in rawRoot) {
      if (rawBox is! Map) continue;
      final name = rawBox['box_name']?.toString();
      if (name == null || name.isEmpty) continue;
      result[name] = _readRecords(rawBox['registros'], name, 'hive_key');
    }
    return result;
  }

  static Map<String, RecoveryRecord> _readRecords(
    dynamic rawRecords,
    String boxName,
    String keyField,
  ) {
    final result = <String, RecoveryRecord>{};
    if (rawRecords is! List) return result;
    for (final raw in rawRecords) {
      if (raw is! Map) continue;
      final rawKey = raw[keyField];
      if (rawKey == null) continue;
      final keyType = _normalizeKeyType(raw['key_type']);
      final identity = '$keyType:${rawKey.toString()}';
      final record = RecoveryRecord(
        boxName: boxName,
        hiveKey: rawKey.toString(),
        keyType: keyType,
        data: raw['data'],
      );
      if (result.containsKey(identity)) {
        throw FormatException(
          'Chave duplicada na caixa "$boxName": ${rawKey.toString()}',
        );
      }
      result[identity] = record;
    }
    return result;
  }

  static String _normalizeKeyType(dynamic value) {
    switch (value?.toString().toLowerCase()) {
      case 'int':
      case 'integer':
        return 'int';
      case 'double':
        return 'double';
      default:
        return 'string';
    }
  }

  static String _canonicalJson(dynamic value) {
    dynamic sort(dynamic input) {
      if (input is Map) {
        final keys = input.keys.map((key) => key.toString()).toList()..sort();
        return <String, dynamic>{
          for (final key in keys) key: sort(input[key]),
        };
      }
      if (input is List) return input.map(sort).toList();
      return input;
    }

    return jsonEncode(sort(value));
  }
}

class RecoveryRecord {
  const RecoveryRecord({
    required this.boxName,
    required this.hiveKey,
    required this.keyType,
    required this.data,
  });

  final String boxName;
  final String hiveKey;
  final String keyType;
  final dynamic data;
}

class RecoveryKeyMismatch {
  const RecoveryKeyMismatch({required this.local, required this.remote});

  final RecoveryRecord local;
  final RecoveryRecord remote;
}

class RecoveryConflict {
  const RecoveryConflict({required this.local, required this.remote});

  final RecoveryRecord local;
  final RecoveryRecord remote;
}

class RecoveryBoxReport {
  const RecoveryBoxReport({
    required this.boxName,
    required this.localCount,
    required this.remoteCount,
    required this.identical,
    required this.localOnly,
    required this.remoteOnly,
    required this.conflicts,
    required this.sameDataDifferentKey,
    required this.isProtected,
  });

  final String boxName;
  final int localCount;
  final int remoteCount;
  final List<RecoveryRecord> identical;
  final List<RecoveryRecord> localOnly;
  final List<RecoveryRecord> remoteOnly;
  final List<RecoveryConflict> conflicts;
  final List<RecoveryKeyMismatch> sameDataDifferentKey;
  final bool isProtected;

  /// Candidatos locais que podem ser avaliados numa etapa posterior.
  /// Esta propriedade não executa nem autoriza qualquer gravação.
  List<RecoveryRecord> get proposedLocalInsertions =>
      isProtected ? const [] : localOnly;
}

class RecoveryAuditReport {
  const RecoveryAuditReport({
    required this.boxes,
    required this.localExportedAt,
  });

  final List<RecoveryBoxReport> boxes;
  final String? localExportedAt;

  int get identicalCount =>
      boxes.fold(0, (sum, box) => sum + box.identical.length);
  int get localOnlyCount =>
      boxes.fold(0, (sum, box) => sum + box.localOnly.length);
  int get remoteOnlyCount =>
      boxes.fold(0, (sum, box) => sum + box.remoteOnly.length);
  int get conflictCount =>
      boxes.fold(0, (sum, box) => sum + box.conflicts.length);
  int get sameDataDifferentKeyCount => boxes.fold(
      0, (sum, box) => sum + box.sameDataDifferentKey.length);
  int get proposedInsertionCount =>
      boxes.fold(0, (sum, box) => sum + box.proposedLocalInsertions.length);

  Map<String, dynamic> toJson() => {
        'mode': 'dry_run_only',
        'local_exported_at': localExportedAt,
        'summary': {
          'identical': identicalCount,
          'local_only': localOnlyCount,
          'remote_only': remoteOnlyCount,
          'conflicts': conflictCount,
          'same_data_different_key': sameDataDifferentKeyCount,
          'proposed_local_insertions': proposedInsertionCount,
        },
        'boxes': [
          for (final box in boxes)
            {
              'box_name': box.boxName,
              'local_count': box.localCount,
              'remote_count': box.remoteCount,
              'identical': box.identical.length,
              'local_only': box.localOnly.length,
              'remote_only': box.remoteOnly.length,
              'conflicts': box.conflicts.length,
              'same_data_different_key': box.sameDataDifferentKey.length,
              'protected': box.isProtected,
              'proposed_insertions': box.proposedLocalInsertions.length,
              'local_only_records': [
                for (final record in box.localOnly)
                  {
                    'hive_key': record.hiveKey,
                    'key_type': record.keyType,
                    'data': record.data,
                  }
              ],
              'remote_only_records': [
                for (final record in box.remoteOnly)
                  {
                    'hive_key': record.hiveKey,
                    'key_type': record.keyType,
                    'data': record.data,
                  }
              ],
              'same_data_different_key_records': [
                for (final mismatch in box.sameDataDifferentKey)
                  {
                    'local_hive_key': mismatch.local.hiveKey,
                    'remote_hive_key': mismatch.remote.hiveKey,
                    'key_type': mismatch.local.keyType,
                    'data': mismatch.local.data,
                  }
              ],
              'conflict_records': [
                for (final conflict in box.conflicts)
                  {
                    'hive_key': conflict.local.hiveKey,
                    'key_type': conflict.local.keyType,
                    'local_data': conflict.local.data,
                    'remote_data': conflict.remote.data,
                  }
              ],
            }
        ],
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}
