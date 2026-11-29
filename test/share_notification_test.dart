import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:note_together/data/api.dart';
import 'package:note_together/domain/note.dart';
import 'package:note_together/state/app_controller.dart';
import 'package:note_together/ui/app.dart';
import 'package:note_together/ui/editor.dart';
import 'package:note_together/ui/share_notification_badge.dart';

import 'support.dart';

Note sharedNote({
  String id = 'shared',
  bool seen = false,
  bool locked = false,
}) => Note(
  id: id,
  title: 'Shared title',
  content: 'Shared body',
  revision: 1,
  updatedAt: '2026-11-29',
  role: 'viewer',
  shareSeen: seen,
  sharedByName: 'Alice',
  locked: locked,
);

http.Response response(Object value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json'},
);

void main() {
  test(
    'Recipient codec defaults old cache to seen and excludes owner state',
    () {
      final note = sharedNote();
      expect(Note.fromJson(note.toJson()).shareSeen, false);
      final old = note.toJson()..remove('share_seen');
      expect(Note.fromListingJson(old).shareSeen, true);
      final owner = Note.fromJson({
        ...old,
        'role': 'owner',
        'share_seen': false,
      });
      expect(owner.shareSeen, isNull);
      expect(owner.toJson().containsKey('share_seen'), false);
      expect(sharedNote(locked: true).toListingJson().keys.toSet(), {
        'id',
        'locked',
        'revision',
        'role',
        'pinned_at',
        'shared',
      });
    },
  );

  test('Optimistic seen is cached offline and retried at sync, role change re-notifies', () async {
    var reachable = false;
    var serverSeen = false;
    var attempts = 0;
    final store = MemoryStore();
    final c =
        AppController(
            Api(
              'http://test',
              client: MockClient((request) async {
                if (request.url.path.endsWith('/shares/seen')) {
                  attempts++;
                  expect(request.headers['authorization'], 'Bearer token-A');
                  if (!reachable) throw http.ClientException('offline');
                  serverSeen = true;
                  return response({'ok': true});
                }
                if (request.url.path == '/me') {
                  return response({'id': 'A', 'preferences': {}});
                }
                if (request.url.path == '/notes') {
                  return response([sharedNote(seen: serverSeen).toJson()]);
                }
                return response({});
              }),
            ),
            store,
          )
          ..user = {'id': 'A'}
          ..token = 'token-A'
          ..notes = [sharedNote(), sharedNote(id: 'old', seen: true)];
    expect(c.unseenSharedCount, 1);
    final marking = c.markShareSeen('shared');
    expect(c.unseenSharedCount, 0);
    await marking;
    expect(attempts, 1);
    final cached = await store.read('account:A');
    expect((cached!['notes'] as List).first['share_seen'], true);
    reachable = true;
    await c.synchronize();
    expect(attempts, 2);
    expect(serverSeen, true);
    expect(c.unseenSharedCount, 0);
    serverSeen = false; // Server accepts a different role after the ACK.
    await c.synchronize();
    expect(c.unseenSharedCount, 1);
    c.dispose();
  });

  test(
    'A tap during an older GET remains seen until its acknowledgement',
    () async {
      final get = Completer<http.Response>();
      final getStarted = Completer<void>();
      final ack = Completer<http.Response>();
      final c =
          AppController(
              Api(
                'http://test',
                client: MockClient((request) async {
                  if (request.url.path == '/me') return response({'id': 'A'});
                  if (request.url.path == '/notes') {
                    getStarted.complete();
                    return get.future;
                  }
                  if (request.url.path.endsWith('/shares/seen')) {
                    return ack.future;
                  }
                  return response({});
                }),
              ),
              MemoryStore(),
            )
            ..user = {'id': 'A'}
            ..token = 'token-A'
            ..notes = [sharedNote()];
      final sync = c.synchronize();
      await getStarted.future;
      final marking = c.markShareSeen('shared');
      get.complete(response([sharedNote().toJson()]));
      await sync;
      expect(c.unseenSharedCount, 0);
      ack.complete(response({'ok': true}));
      await marking;
      expect(c.unseenSharedCount, 0);
      c.dispose();
    },
  );

  test(
    'Logout discards retry state and a late ACK cannot affect the next account',
    () async {
      final ack = Completer<http.Response>();
      final started = Completer<void>();
      final c =
          AppController(
              Api(
                'http://test',
                client: MockClient((request) async {
                  if (request.url.path.endsWith('/shares/seen')) {
                    started.complete();
                    return ack.future;
                  }
                  return response({});
                }),
              ),
              MemoryStore(),
            )
            ..user = {'id': 'A'}
            ..token = 'token-A'
            ..notes = [sharedNote()];
      final marking = c.markShareSeen('shared');
      await started.future;
      await c.logout();
      c.user = {'id': 'B'};
      c.token = 'token-B';
      c.notes = [sharedNote()];
      ack.complete(response({'ok': true}));
      await marking;
      expect(c.unseenSharedCount, 1);
      c.dispose();
    },
  );

  test(
    'Locked ACK remains optimistic if notification refresh is offline',
    () async {
      var failNotifications = false;
      final c =
          AppController(
              Api(
                'http://test',
                client: MockClient((request) async {
                  if (request.url.path == '/me') return response({'id': 'A'});
                  if (request.url.path == '/notes') {
                    return response([sharedNote(locked: true).toListingJson()]);
                  }
                  if (request.url.path == '/me/share-notifications') {
                    if (failNotifications) {
                      throw http.ClientException('offline');
                    }
                    return response([
                      {'note_id': 'shared', 'share_seen': false},
                    ]);
                  }
                  return response({'ok': true});
                }),
              ),
              MemoryStore(),
            )
            ..user = {'id': 'A'}
            ..token = 'token-A';
      await c.synchronize();
      expect(c.unseenSharedCount, 1);
      await c.markShareSeen('shared');
      failNotifications = true;
      await c.synchronize();
      expect(c.unseenSharedCount, 0);
      c.dispose();
    },
  );

  testWidgets('SnackBar Open opens the shared note and clears its badge', (
    tester,
  ) async {
    final c = offlineController()..user!['verified'] = true;
    await tester.pumpWidget(NoteTogetherApp(controller: c));
    await tester.pumpAndSettle();
    c.notes = [sharedNote()];
    c.notifyListeners();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SnackBarAction, 'Mở'));
    await tester.pumpAndSettle();
    expect(c.unseenSharedCount, 0);
    expect(tester.widget<EditorScreen>(find.byType(EditorScreen)).id, 'shared');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  for (final width in [390.0, 800.0, 1440.0]) {
    for (final grid in [true, false]) {
      testWidgets('Badge and new chip clear on open: width $width grid $grid', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final semantics = tester.ensureSemantics();
        final c = offlineController()..user!['verified'] = true;
        c.preferences['grid'] = grid;
        c.notes = [sharedNote()];
        await tester.pumpWidget(NoteTogetherApp(controller: c));
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(RegExp('1 ghi chú mới được chia sẻ')),
          findsOneWidget,
        );
        // Shared notes live in their own destination, not the owner library.
        await tester.tap(find.text('Được chia sẻ').first);
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('card-shared'));
        await revealHome(tester, card);
        expect(
          find.descendant(of: card, matching: find.text('Mới')),
          findsOneWidget,
        );
        await tester.tap(
          find.descendant(of: card, matching: find.text('Shared title')),
        );
        await tester.pumpAndSettle();
        expect(c.unseenSharedCount, 0);
        final navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        navigator.pop();
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(RegExp('1 ghi chú mới được chia sẻ')),
          findsNothing,
        );
        expect(find.text('Mới'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
        semantics.dispose();
      });
    }
  }

  testWidgets(
    'Live share shows one actionable SnackBar and remote lock removes identity',
    (tester) async {
      final c = offlineController()..user!['verified'] = true;
      await tester.pumpWidget(NoteTogetherApp(controller: c));
      await tester.pumpAndSettle();
      c.notes = [sharedNote()];
      c.notifyListeners();
      await tester.pumpAndSettle();
      expect(
        find.text('Alice vừa chia sẻ một ghi chú với bạn'),
        findsOneWidget,
      );
      expect(find.widgetWithText(SnackBarAction, 'Mở'), findsOneWidget);
      c.notifyListeners();
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      c.notes = [
        Note.fromListingJson(sharedNote(locked: true).toListingJson()),
      ];
      c.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.textContaining('Alice'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'Locked sync produces only a neutral notification and no private cache',
    (tester) async {
      final store = MemoryStore();
      final c =
          AppController(
              Api(
                'http://test',
                client: MockClient((request) async {
                  if (request.url.path == '/me') {
                    return response({'id': 'A', 'verified': true});
                  }
                  if (request.url.path == '/notes') {
                    return response([sharedNote(locked: true).toListingJson()]);
                  }
                  if (request.url.path == '/me/share-notifications') {
                    return response([
                      {'note_id': 'shared', 'share_seen': false},
                    ]);
                  }
                  return response({'ok': true});
                }),
              ),
              store,
            )
            ..user = {'id': 'A', 'verified': true}
            ..token = 'token-A'
            ..ready = true;
      await tester.pumpWidget(NoteTogetherApp(controller: c));
      await tester.pumpAndSettle();
      await c.synchronize();
      await tester.pumpAndSettle();
      expect(c.unseenSharedCount, 1);
      expect(find.text('Bạn có một ghi chú mới được chia sẻ'), findsOneWidget);
      expect(find.textContaining('Alice'), findsNothing);
      final cached = jsonEncode(await store.read('account:A'));
      expect(cached, isNot(contains('Alice')));
      expect(cached, isNot(contains('Shared title')));
      expect(cached, isNot(contains('share_seen')));
      await c.markShareSeen('shared');
      await tester.pumpAndSettle();
      expect(c.unseenSharedCount, 0);
      expect(
        find.byWidgetPredicate(
          (w) => w is ShareNotificationBadge && w.count > 0,
        ),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
}
