import 'package:uuid/uuid.dart';

import '../data/api.dart';
import '../domain/note.dart';

/// The account's labels: what is shown, what the server holds and which edits
/// are still queued or in conflict. Persistence is left to the caller.
class LabelCatalogue {
  List<String> labels = [];
  Map<String, Map<String, dynamic>> catalogue = {}, remote = {};
  List<Map<String, dynamic>> pending = [];
  Map<String, dynamic> conflicts = {};

  String name(String id, [Note? note]) =>
      catalogue[id]?['name'] as String? ?? note?.labelNames[id] ?? id;

  List<String> visibleIds(Note note) =>
      note.labels.where((id) => catalogue[id]?['deleted'] != true).toList();

  bool exists(String value, [String? except]) => labels.any(
    (id) =>
        id != except && name(id).toLowerCase() == value.trim().toLowerCase(),
  );

  String? validate(String value, [String? except]) {
    final trimmed = value.trim();
    if (trimmed.isEmpty ||
        trimmed.runes.length > 60 ||
        RegExp(r'[\x00-\x1f\x7f]').hasMatch(trimmed)) {
      return 'Dùng 1–60 ký tự cho tên nhãn';
    }
    if (exists(trimmed, except)) return 'Nhãn này đã tồn tại';
    return null;
  }

  void reset() {
    labels = [];
    catalogue = {};
    remote = {};
    pending = [];
    conflicts = {};
  }

  void restore(Map cached) {
    Map<String, Map<String, dynamic>> records(Object? value) =>
        (value as Map? ?? {}).map(
          (key, value) =>
              MapEntry(key as String, Map<String, dynamic>.from(value as Map)),
        );
    labels = (cached['labels'] as List? ?? []).cast<String>();
    catalogue = records(cached['label_catalogue']);
    remote = records(cached['remote_labels']);
    pending = (cached['pending_labels'] as List? ?? [])
        .map((op) => Map<String, dynamic>.from(op as Map))
        .toList();
    conflicts = Map<String, dynamic>.from(
      cached['label_conflicts'] as Map? ?? {},
    );
  }

  /// A detached copy, safe to write after later in-memory edits.
  Map<String, dynamic> toCache() => {
    'labels': List<String>.from(labels),
    'label_catalogue': catalogue.map(
      (key, value) => MapEntry(key, Map<String, dynamic>.from(value)),
    ),
    'remote_labels': remote.map(
      (key, value) => MapEntry(key, Map<String, dynamic>.from(value)),
    ),
    'pending_labels': pending
        .map((op) => Map<String, dynamic>.from(op))
        .toList(),
    'label_conflicts': Map<String, dynamic>.from(conflicts),
  };

  /// Turns name-based labels from the first cache format into identified ones.
  List<Note> migrate(List<Note> notes, String userId, Uuid uuid) {
    final names = {
      ...labels,
      ...notes
          .where((n) => n.role == 'owner' && !n.locked)
          .expand((n) => n.labels),
    };
    final mapping = <String, String>{};
    for (final value in names.where((value) => value.trim().isNotEmpty)) {
      final id =
          'legacy_${uuid.v5(Namespace.url.value, '$userId\u0000${value.trim()}').replaceAll('-', '')}';
      mapping[value] = id;
      catalogue[id] = {
        'id': id,
        'name': value.trim(),
        'revision': 1,
        'deleted': false,
      };
      pending.add({
        'op_id': uuid.v4(),
        'label_id': id,
        'base_revision': 0,
        'kind': 'upsert',
        'name': value.trim(),
      });
    }
    // v1 note operations remain byte-for-byte unchanged for idempotent replay.
    return notes
        .map(
          (note) => note.role != 'owner' || note.locked
              ? note
              : Note.fromJson({
                  ...note.toJson(),
                  'labels': note.labels
                      .map((value) => mapping[value] ?? value)
                      .toList(),
                }),
        )
        .toList();
  }

  void rebuild() {
    labels =
        catalogue.entries
            .where((e) => e.value['deleted'] != true)
            .map((e) => e.key)
            .toList()
          ..sort((a, b) => name(a).compareTo(name(b)));
  }

  /// Queues an add, rename or delete made by the user.
  void change(String id, String kind, String value, String Function() newId) {
    var revision = catalogue[id]?['revision'] as int? ?? 0;
    if (conflicts.containsKey(id)) {
      // Explicit new user edit retires the conflicted immutable operation.
      revision = remote[id]?['revision'] as int? ?? 0;
      pending = pending.where((op) => op['label_id'] != id).toList();
      conflicts.remove(id);
    }
    pending = [
      ...pending,
      {
        'op_id': newId(),
        'label_id': id,
        'base_revision': revision,
        'kind': kind,
        'name': value.trim(),
      },
    ];
    catalogue[id] = {
      'id': id,
      'name': value.trim(),
      'revision': revision + 1,
      'deleted': kind == 'delete',
    };
    rebuild();
  }

  /// Sends queued operations, then replaces the catalogue with the server copy
  /// while keeping the effect of operations that are still pending.
  Future<void> synchronize(
    Api api,
    String token, {
    required bool Function() active,
    required Future<void> Function() persist,
  }) async {
    for (final op in List<Map<String, dynamic>>.from(pending)) {
      final id = op['label_id'] as String;
      if (!active()) return;
      if (conflicts.containsKey(id) ||
          !pending.any((p) => p['op_id'] == op['op_id'])) {
        continue;
      }
      try {
        await api.call('POST', '/labels/sync', token: token, body: op);
        if (!active()) return;
        pending = pending.where((p) => p['op_id'] != op['op_id']).toList();
        await persist();
      } on ApiException catch (e) {
        if (!active()) return;
        if ([404, 409, 422].contains(e.status)) {
          conflicts[id] = {'status': e.status, 'detail': e.detail};
          await persist();
        } else {
          rethrow;
        }
      }
    }
    final rows = await api.call('GET', '/labels', token: token) as List;
    if (!active()) return;
    remote = {
      for (final row in rows)
        row['id'] as String: Map<String, dynamic>.from(row as Map),
    };
    catalogue = remote.map(
      (key, value) => MapEntry(key, Map<String, dynamic>.from(value)),
    );
    for (final op in pending) {
      final id = op['label_id'] as String;
      catalogue[id] = {
        'id': id,
        'name': op['name'] ?? catalogue[id]?['name'] ?? '',
        'revision': (op['base_revision'] as int) + 1,
        'deleted': op['kind'] == 'delete',
      };
    }
    rebuild();
  }

  /// Returns an undo action for a change that may fail to persist.
  void Function() checkpoint() {
    final previousPending = pending;
    final previousCatalogue = Map<String, Map<String, dynamic>>.from(catalogue);
    final previousConflicts = Map<String, dynamic>.from(conflicts);
    return () {
      pending = previousPending;
      catalogue = previousCatalogue;
      conflicts = previousConflicts;
      rebuild();
    };
  }

  /// Gives up the local version of a conflicted label. Queued note edits that
  /// referenced a label unknown to the server are rewritten and returned.
  ({List<Map<String, dynamic>> operations, List<Note> notes}) useRemote(
    String id,
    List<Map<String, dynamic>> operations,
    List<Note> notes,
    String Function() newId,
  ) {
    if (remote[id] == null) {
      final detail = (conflicts[id] as Map?)?['detail'];
      final duplicate = detail is Map ? detail['duplicate'] as Map? : null;
      final replacement = duplicate?['id'] as String?;
      final target = remote[replacement];
      final nextId = target?['deleted'] == false ? replacement : null;
      final affected = operations
          .where((op) => (op['labels'] as List? ?? []).contains(id))
          .map((op) => op['note_id'] as String)
          .toSet();
      for (final noteId in affected) {
        final group = operations
            .where((op) => op['note_id'] == noteId)
            .toList();
        final latest = Map<String, dynamic>.from(group.last);
        latest['op_id'] = newId();
        latest['base_revision'] = group.first['base_revision'];
        latest['labels_format'] = 'ids';
        latest['labels'] = (latest['labels'] as List? ?? [])
            .cast<String>()
            .map((value) => value == id ? nextId : value)
            .whereType<String>()
            .toSet()
            .toList();
        operations = [
          ...operations.where((op) => op['note_id'] != noteId),
          latest,
        ];
        notes = notes
            .map(
              (note) => note.id != noteId
                  ? note
                  : Note.fromJson({
                      ...note.toJson(),
                      'labels': latest['labels'],
                      'revision': (latest['base_revision'] as int) + 1,
                    }),
            )
            .toList();
      }
    }
    pending = pending.where((op) => op['label_id'] != id).toList();
    conflicts.remove(id);
    if (remote[id] == null) {
      catalogue.remove(id);
    } else {
      catalogue[id] = Map<String, dynamic>.from(remote[id]!);
    }
    rebuild();
    return (operations: operations, notes: notes);
  }
}
