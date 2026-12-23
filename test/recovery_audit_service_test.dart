import 'package:flutter_test/flutter_test.dart';
import 'package:alfred/services/recovery_audit_service.dart';

void main() {
  group('RecoveryAuditService', () {
    test('classifies identical, local-only, remote-only and conflicts', () {
      const local = '''
      {
        "format": "alfred_recovery_audit_v1",
        "exported_at": "2026-12-23T14:55:14.505Z",
        "boxes": [
          {
            "box_name": "cards",
            "records": [
              {"hive_key": "same", "key_type": "String", "data": {"a": 1, "b": 2}},
              {"hive_key": "local", "key_type": "String", "data": {"value": 1}},
              {"hive_key": "conflict", "key_type": "String", "data": {"value": "local"}}
            ]
          },
          {
            "box_name": "alfred_modules",
            "records": [
              {"hive_key": "0", "key_type": "String", "data": {"name": "Local"}}
            ]
          }
        ]
      }
      ''';

      const remote = '''
      [
        {
          "box_name": "cards",
          "registros": [
            {"hive_key": "same", "key_type": "string", "data": {"b": 2, "a": 1}},
            {"hive_key": "remote", "key_type": "string", "data": {"value": 2}},
            {"hive_key": "conflict", "key_type": "string", "data": {"value": "remote"}}
          ]
        },
        {
          "box_name": "alfred_modules",
          "registros": [
            {"hive_key": "0", "key_type": "string", "data": {"name": "Remote"}}
          ]
        }
      ]
      ''';

      final report = RecoveryAuditService.compare(
        localJson: local,
        remoteJson: remote,
      );

      final cards = report.boxes.singleWhere((box) => box.boxName == 'cards');
      expect(cards.identical, hasLength(1));
      expect(cards.localOnly, hasLength(1));
      expect(cards.remoteOnly, hasLength(1));
      expect(cards.conflicts, hasLength(1));
      expect(cards.proposedLocalInsertions, hasLength(1));

      final modules = report.boxes.singleWhere(
        (box) => box.boxName == 'alfred_modules',
      );
      expect(modules.conflicts, hasLength(1));
      expect(modules.isProtected, isTrue);
      expect(modules.proposedLocalInsertions, isEmpty);

      expect(report.identicalCount, 1);
      expect(report.localOnlyCount, 2);
      expect(report.remoteOnlyCount, 1);
      expect(report.conflictCount, 2);
      expect(report.proposedInsertionCount, 1);
      expect(report.toJson()['mode'], 'dry_run_only');
    });


    test('separates identical data stored under different keys', () {
      const local = '''
      {
        "format": "alfred_recovery_audit_v1",
        "boxes": [{
          "box_name": "activities",
          "records": [
            {"hive_key": "local-key", "key_type": "String", "data": {"id": "run", "name": "Corrida"}}
          ]
        }]
      }
      ''';
      const remote = '''
      [{
        "box_name": "activities",
        "registros": [
          {"hive_key": "remote-key", "key_type": "string", "data": {"name": "Corrida", "id": "run"}}
        ]
      }]
      ''';

      final report = RecoveryAuditService.compare(
        localJson: local,
        remoteJson: remote,
      );
      final activities = report.boxes.single;
      expect(activities.sameDataDifferentKey, hasLength(1));
      expect(activities.localOnly, isEmpty);
      expect(activities.remoteOnly, isEmpty);
      expect(report.proposedInsertionCount, 0);
    });

    test('rejects an unknown local export format', () {
      expect(
        () => RecoveryAuditService.compare(
          localJson: '{"format":"unknown","boxes":[]}',
          remoteJson: '[]',
        ),
        throwsFormatException,
      );
    });

    test('rejects duplicate keys within the same box', () {
      const local = '''
      {
        "format": "alfred_recovery_audit_v1",
        "boxes": [
          {
            "box_name": "cards",
            "records": [
              {"hive_key": "1", "key_type": "String", "data": 1},
              {"hive_key": "1", "key_type": "string", "data": 2}
            ]
          }
        ]
      }
      ''';

      expect(
        () => RecoveryAuditService.compare(
          localJson: local,
          remoteJson: '[]',
        ),
        throwsFormatException,
      );
    });
  });
}
