import 'package:flutter_test/flutter_test.dart';
import 'package:note_together/domain/note.dart';
import 'package:note_together/state/label_catalogue.dart';
import 'package:note_together/state/preferences_state.dart';
import 'package:note_together/state/recovery_archive.dart';
import 'package:note_together/state/write_queue.dart';

Note note(String id, {List<String> labels = const [], bool locked = false}) =>
    Note(
      id: id,
      title: 'Title $id',
      content: 'Content $id',
      revision: 1,
      updatedAt: '2026-01-01T00:00:00Z',
      labels: labels,
      locked: locked,
    );

void main() {
  test('Renaming a label changes its name for every note that uses it', () {
    var op = 0;
    final labels = LabelCatalogue()
      ..change('l1', 'upsert', 'Work', () => 'op${op++}');
    final notes = [
      note('a', labels: ['l1']),
      note('b', labels: ['l1']),
    ];
    labels.change('l1', 'upsert', 'Study', () => 'op${op++}');
    for (final n in notes) {
      expect(labels.visibleIds(n).map(labels.name), ['Study']);
    }
    expect(labels.pending.last['base_revision'], 1);
    expect(labels.validate(' study '), isNotNull);
  });

  test('Deleting a label hides it without touching the note', () {
    final labels = LabelCatalogue()
      ..change('l1', 'upsert', 'Work', () => 'op1');
    final tagged = note('a', labels: ['l1']);
    labels.change('l1', 'delete', 'Work', () => 'op2');
    expect(labels.labels, isEmpty);
    expect(labels.visibleIds(tagged), isEmpty);
    expect(tagged.content, 'Content a');
  });

  test('Preferences queue only real changes and survive a server refresh', () {
    final preferences = PreferencesState();
    expect(preferences.queue({'grid': true}, () => 'op1'), isFalse);
    expect(preferences.queue({'grid': false}, () => 'op2'), isTrue);
    preferences.applyServer({'grid': true, 'dark': true});
    expect(preferences.grid, isFalse);
    expect(preferences.dark, isTrue);
    preferences.acknowledge('op2');
    preferences.applyServer({'grid': true});
    expect(preferences.grid, isTrue);
    expect(
      () => preferences.queue({'font_size': 99}, () => 'op3'),
      throwsArgumentError,
    );
  });

  test('Losing access keeps the unsent text and removes the note', () {
    final LocalEdits edits = (
      notes: [note('a')],
      pending: [
        {'note_id': 'a', 'kind': 'upsert', 'title': 'Mine', 'content': 'Draft'},
      ],
      drafts: <String, dynamic>{},
      conflicts: <String, dynamic>{},
      recoveries: <String, dynamic>{},
    );
    final result = archiveAccessLoss(
      edits,
      'a',
      reason: 'revoked',
      newId: () => 'r1',
    );
    expect(result.notes, isEmpty);
    expect(result.pending, isEmpty);
    expect(result.recoveries['r1']['content'], 'Draft');
    expect(result.recoveries['r1']['reason'], 'revoked');
  });

  test('A failed write is reported and does not block later writes', () async {
    final queue = WriteQueue();
    final order = <int>[];
    final first = queue.run(() async => throw StateError('disk full'));
    await expectLater(first, throwsStateError);
    expect(queue.failed, isTrue);
    await queue.run(() async => order.add(2));
    expect(order, [2]);
    expect(queue.failed, isFalse);
  });
}
