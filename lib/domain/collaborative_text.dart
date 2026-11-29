import 'package:dart_quill_delta/dart_quill_delta.dart';

import 'note.dart';
import 'note_document.dart';

Map<String, dynamic> editBase(Note note) => {
  'revision': note.revision,
  'title': note.title,
  'content': note.content,
};

Map<String, dynamic>? mergeEdit(Map base, Map local, Note remote) {
  final title = mergeNoteText(
    base['title'] as String,
    local['title'] as String,
    remote.title,
  );
  final content = mergeNoteText(
    base['content'] as String,
    local['content'] as String,
    remote.content,
    rich: true,
  );
  return title == null || content == null
      ? null
      : {'title': title, 'content': content};
}

Iterable<(int, int)> _deletions(Delta delta) sync* {
  var offset = 0;
  for (final op in delta.toList()) {
    if (op.isInsert) continue;
    final end = offset + op.length!;
    if (op.isDelete) yield (offset, end);
    offset = end;
  }
}

bool _overlappingRewrite(Delta a, Delta b) {
  if (!a.toList().any((op) => op.isInsert) &&
      !b.toList().any((op) => op.isInsert)) {
    return false;
  }
  final left = _deletions(a).iterator, right = _deletions(b).iterator;
  var l = left.moveNext(), r = right.moveNext();
  while (l && r) {
    if (left.current.$2 <= right.current.$1) {
      l = left.moveNext();
    } else if (right.current.$2 <= left.current.$1) {
      r = right.moveNext();
    } else {
      return true;
    }
  }
  return false;
}

/// Transform edits from the same snapshot. Already accepted inserts take
/// precedence at the same position; formatting is part of the body delta.
String? mergeNoteText(
  String base,
  String local,
  String remote, {
  bool rich = false,
}) {
  if (local == base || local == remote) return remote;
  if (remote == base) return local;
  Delta document(String text) => rich
      ? Delta.fromJson(editableDocumentDelta(text))
      : (Delta()..insert(text));
  final original = document(base), incoming = document(remote);
  final peer = original.diff(incoming, cleanupSemantic: false);
  final mine = original.diff(document(local), cleanupSemantic: false);
  if (_overlappingRewrite(peer, mine)) return null;
  final merged = incoming.compose(peer.transform(mine, true));
  return rich
      ? storeDocumentDelta(merged.toJson())
      : merged.toList().map((op) => op.data as String).join();
}
