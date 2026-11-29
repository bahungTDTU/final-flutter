import '../domain/note.dart';

/// The note data that only exists on this device until the server accepts it.
typedef LocalEdits = ({
  List<Note> notes,
  List<Map<String, dynamic>> pending,
  Map<String, dynamic> drafts,
  Map<String, dynamic> conflicts,
  Map<String, dynamic> recoveries,
});

Map<String, dynamic>? _lastEdit(LocalEdits edits, String id) => edits.pending
    .where((op) => op['note_id'] == id && op['kind'] == 'upsert')
    .lastOrNull;

/// The note became password protected: move unsent text into recovery and show
/// only the locked placeholder.
LocalEdits archiveLocked(
  LocalEdits edits,
  Note locked, {
  required String Function() newId,
}) {
  final id = locked.id;
  final localNote = edits.notes
      .where((n) => n.id == id && !n.locked)
      .firstOrNull;
  final draft = edits.drafts[id] as Map?;
  final lastEdit = _lastEdit(edits, id);
  return (
    recoveries: draft == null && lastEdit == null
        ? edits.recoveries
        : {
            ...edits.recoveries,
            newId(): {
              'source_id': id,
              'title':
                  draft?['title'] ??
                  lastEdit?['title'] ??
                  localNote?.title ??
                  '',
              'content':
                  draft?['content'] ??
                  lastEdit?['content'] ??
                  localNote?.content ??
                  '',
              'saved_at': DateTime.now().toUtc().toIso8601String(),
            },
          },
    drafts: Map<String, dynamic>.from(edits.drafts)..remove(id),
    pending: edits.pending.where((op) => op['note_id'] != id).toList(),
    conflicts: Map<String, dynamic>.from(edits.conflicts)..remove(id),
    notes: edits.notes.any((n) => n.id == id)
        ? edits.notes.map((n) => n.id == id ? locked : n).toList()
        : [...edits.notes, locked],
  );
}

/// Access was lost or reduced: keep only the user's unsent edit in recovery.
/// [remote] is the read-only version to show, or null to remove the note.
LocalEdits archiveAccessLoss(
  LocalEdits edits,
  String id, {
  required String reason,
  required String Function() newId,
  Note? remote,
}) {
  final draft = edits.drafts[id] as Map?;
  final edit = _lastEdit(edits, id);
  return (
    recoveries: draft == null && edit == null
        ? edits.recoveries
        : {
            ...edits.recoveries,
            newId(): {
              'source_id': id,
              'title': draft?['title'] ?? edit?['title'] ?? '',
              'content': draft?['content'] ?? edit?['content'] ?? '',
              'reason': reason,
              'saved_at': DateTime.now().toUtc().toIso8601String(),
            },
          },
    drafts: Map<String, dynamic>.from(edits.drafts)..remove(id),
    pending: edits.pending.where((op) => op['note_id'] != id).toList(),
    conflicts: Map<String, dynamic>.from(edits.conflicts)..remove(id),
    notes: remote == null
        ? edits.notes.where((n) => n.id != id).toList()
        : edits.notes.any((n) => n.id == id)
        ? edits.notes.map((n) => n.id == id ? remote : n).toList()
        : [...edits.notes, remote],
  );
}
