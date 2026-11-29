import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:note_together/data/api.dart';
import 'package:note_together/data/protected_note_vault.dart';
import 'package:note_together/domain/collaborative_text.dart';
import 'package:note_together/domain/note.dart';
import 'package:note_together/domain/note_document.dart';
import 'package:note_together/state/app_controller.dart';
import 'package:note_together/state/protected_reader.dart';

import 'support.dart';

final shared = Note.fromJson({
  'id': 'n',
  'role': 'editor',
  'title': 'Plan',
  'content': 'Middle',
  'revision': 1,
});
http.Response reply(Object value, [int status = 200]) =>
    http.Response(jsonEncode(value), status);

void main() {
  test('Concurrent rich formatting, Unicode text and same-position inserts survive', () {
    final rich = storeDocumentDelta([
      {
        'insert': 'middle',
        'attributes': {'bold': true},
      },
      {'insert': '\n'},
    ]);
    final merged = mergeNoteText('middle', rich, '🌱 middle', rich: true)!;
    expect(plainNoteContent(merged), '🌱 middle');
    expect(
      storedDocumentDelta(merged)!.any(
        (op) => op['insert'] == 'middle' && op['attributes']['bold'] == true,
      ),
      true,
    );
    expect(mergeNoteText('X', 'aX', 'bX'), 'baX');
    expect(
      mergeNoteText('original', 'local replacement', 'peer rewrite'),
      isNull,
    );
  });

  test('A rejected shared outbox chain rebases onto the peer with new IDs and preserves later typing', () async {
    final gate = Completer<void>();
    final attempts = <Map>[];
    var remote = {...shared.toJson(), 'revision': 2, 'content': 'Peer Middle'};
    final c =
        AppController(
            Api(
              'http://test',
              client: MockClient((r) async {
                if (r.url.path == '/me') {
                  await gate.future;
                  return reply({'id': 'A'});
                }
                if (r.url.path == '/notes') return reply([remote]);
                final op = jsonDecode(r.body) as Map;
                expect(op.containsKey('live_base'), false);
                attempts.add(op);
                if (op['base_revision'] != remote['revision']) {
                  return reply({
                    'detail': {'remote': remote},
                  }, 409);
                }
                remote = {
                  ...remote,
                  'title': op['title'],
                  'content': op['content'],
                  'revision': (remote['revision'] as int) + 1,
                };
                return reply({'revision': remote['revision']});
              }),
            ),
            MemoryStore(),
          )
          ..user = {'id': 'A'}
          ..token = 'A'
          ..notes = [shared];
    await c.save(
      'n',
      'Plan',
      'Middle one',
      baseRevision: 1,
      liveBase: editBase(shared),
    );
    await c.save(
      'n',
      'Plan',
      'Middle one two',
      baseRevision: 2,
      liveBase: editBase(c.notes.single),
    );
    await c.draft(
      'n',
      'Plan',
      'Middle one two three',
      baseRevision: 3,
      liveBase: editBase(c.notes.single),
    );
    gate.complete();
    for (var i = 0; i < 100 && (c.syncing || c.pending.isNotEmpty); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(attempts.map((a) => a['base_revision']), [1, 2, 3]);
    expect(attempts.map((a) => a['op_id']).toSet().length, 3);
    expect(remote['content'], 'Peer Middle one two');
    expect(c.drafts['n']['content'], 'Peer Middle one two three');
    expect(c.drafts['n']['base_revision'], 4);
    expect(c.conflicts, isEmpty);
    c.dispose();
  });

  test('Foreground reader renews beyond its initial expiry, tolerates an interruption, and locks on background', () async {
    final remote = {
      ...shared.toJson(),
      'locked': true,
      'protection_version': 1,
    };
    var renewals = 0, revokes = 0;
    final c =
        AppController(
            Api(
              'http://test',
              client: MockClient((r) async {
                if (r.url.path.endsWith('/unlock')) {
                  expect(jsonDecode(r.body)['foreground_session'], true);
                  return reply({
                    'expires_in': 2,
                    'renew_after': 1,
                    'note': remote,
                  });
                }
                if (r.url.path.endsWith('/keep-open')) {
                  renewals++;
                  return reply({'expires_in': 2, 'renew_after': 1});
                }
                if (r.url.path.endsWith('/lock')) revokes++;
                return reply(remote);
              }),
            ),
            MemoryStore(),
          )
          ..user = {'id': 'A'}
          ..token = 'A'
          ..notes = [Note.fromListingJson(remote)];
    final reader = ProtectedReader(
      c,
      'n',
      vault: ProtectedNoteVault('A', 'n', workFactor: 10),
    );
    await reader.unlock('local-password');
    c.online = false;
    reader.accountChanged();
    expect(reader.note, isNotNull);
    expect(reader.serverGate, false);
    c.online = true;
    reader.accountChanged();
    await Future<void>.delayed(const Duration(milliseconds: 2400));
    expect(renewals, greaterThanOrEqualTo(3));
    expect(reader.serverGate, true);
    c.setForeground(false);
    expect(reader.note, isNull);
    await Future<void>.delayed(Duration.zero);
    expect(revokes, 1);
    reader.dispose();
    c.dispose();
  });

  test('Protected concurrent edits converge after CAS rejection and stay inside the vault', () async {
    var remote = {...shared.toJson(), 'locked': true, 'protection_version': 1};
    final c =
        AppController(
            Api(
              'http://test',
              client: MockClient((r) async {
                if (r.url.path.endsWith('/unlock')) {
                  return reply({'expires_in': 300, 'note': remote});
                }
                if (r.url.path == '/sync') {
                  final op = jsonDecode(r.body);
                  if (op['base_revision'] != remote['revision']) {
                    return reply({
                      'detail': {'remote': remote},
                    }, 409);
                  }
                  remote = {
                    ...remote,
                    'content': op['content'],
                    'revision': (remote['revision'] as int) + 1,
                  };
                  return reply({'revision': remote['revision']});
                }
                if (r.url.path == '/me') return reply({'id': 'A'});
                if (r.url.path == '/notes') {
                  return reply([Note.fromJson(remote).toListingJson()]);
                }
                return reply(remote);
              }),
            ),
            MemoryStore(),
          )
          ..user = {'id': 'A'}
          ..token = 'A'
          ..notes = [Note.fromListingJson(remote)];
    final reader = ProtectedReader(
      c,
      'n',
      vault: ProtectedNoteVault('A', 'n', workFactor: 10),
    );
    await reader.unlock('local-password');
    await reader.edit('Plan', 'Middle suffix');
    remote = {...remote, 'content': 'Prefix Middle', 'revision': 2};
    await reader.flush();
    for (
      var i = 0;
      i < 100 && (reader.dirty || reader.saving || c.syncing);
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(remote['content'], 'Prefix Middle suffix');
    expect(reader.note!.content, remote['content']);
    expect(c.notes.single.content, isEmpty);
    expect(c.drafts, isEmpty);
    expect(c.pending, isEmpty);
    reader.dispose();
    c.dispose();
  });
}
