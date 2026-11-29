import '../data/local_store.dart';
import 'write_queue.dart';

/// Password-encrypted envelopes of protected notes. Each change re-reads the
/// durable account record so ordinary snapshots cannot overwrite it.
/// `current` tells whether the account being written is still signed in.
class ProtectedVaultStore {
  ProtectedVaultStore(this.local, this.writes);

  final LocalStore local;
  final WriteQueue writes;
  Map<String, Map<String, dynamic>> records = {};

  static Map<String, Map<String, dynamic>> _decode(Map stored) => stored.map(
    (key, value) =>
        MapEntry(key as String, Map<String, dynamic>.from(value as Map)),
  );

  void restore(Object? cached) => records = _decode(cached as Map? ?? {});

  Future<void> store(
    String id,
    String account,
    Future<Map<String, dynamic>> Function() encrypt, {
    required Map<String, dynamic> fallback,
    required bool Function() current,
  }) {
    final key = 'account:$account';
    return writes.run(() async {
      final envelope = await encrypt();
      final snapshot = await local.read(key) ?? fallback;
      final stored = Map<String, dynamic>.from(
        snapshot['protected_vaults'] as Map? ?? {},
      );
      final old = stored[id] as Map?;
      stored[id] = {
        ...envelope,
        if (old?['copy_id'] != null) 'copy_id': old!['copy_id'],
      };
      snapshot['protected_vaults'] = stored;
      await local.write(key, snapshot);
      if (current()) records = _decode(stored);
    });
  }

  /// Keeps unsent edits for recovery and forgets everything else.
  Future<void> invalidate(
    String id,
    String account, {
    required bool Function() current,
  }) => writes.run(() async {
    final key = 'account:$account';
    final snapshot = await local.read(key);
    if (snapshot == null) return;
    final stored = Map<String, dynamic>.from(
      snapshot['protected_vaults'] as Map? ?? {},
    );
    final previous = stored[id] as Map?;
    if (previous?['dirty'] == true) {
      stored[id] = {...previous!, 'recovery_only': true};
    } else {
      stored.remove(id);
    }
    snapshot['protected_vaults'] = stored;
    await local.write(key, snapshot);
    if (current()) records = _decode(stored);
  });

  Future<Map<String, dynamic>?> read(String id, String account) async {
    await writes.settled();
    final snapshot = await local.read('account:$account');
    final value = (snapshot?['protected_vaults'] as Map?)?[id];
    return value == null ? null : Map<String, dynamic>.from(value as Map);
  }

  /// Records that the envelope with [ciphertext] now exists as note [copyId].
  Future<void> markCopied(
    String id,
    String account,
    String copyId,
    Object? ciphertext, {
    required bool Function() current,
  }) => writes.run(() async {
    final key = 'account:$account';
    final snapshot = await local.read(key);
    if (snapshot == null) return;
    final stored = Map<String, dynamic>.from(
      snapshot['protected_vaults'] as Map? ?? {},
    );
    final envelope = stored[id] as Map?;
    final copied =
        (snapshot['drafts'] as Map?)?.containsKey(copyId) == true ||
        (snapshot['notes'] as List? ?? []).any(
          (n) => (n as Map)['id'] == copyId,
        );
    // A later keystroke must not be marked as copied by an older copy request.
    if (!copied || envelope?['ciphertext'] != ciphertext) return;
    stored[id] = {...envelope!, 'recovered_copy_id': copyId};
    snapshot['protected_vaults'] = stored;
    await local.write(key, snapshot);
    if (current()) records = _decode(stored);
  });
}
