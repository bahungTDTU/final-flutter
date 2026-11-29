import 'dart:async';

import '../data/realtime_feed.dart';

/// Owns the live-update connection and the foreground state of the app. It only
/// signals that something changed; the caller decides how to refresh.
class RealtimeLink {
  RealtimeLink(
    this.feed, {
    required this.disposed,
    required this.signedIn,
    required this.session,
    required this.syncing,
    required this.synchronize,
    required this.onSignal,
    required this.onExpired,
    required this.onChanged,
  });

  final RealtimeFeed? feed;
  final bool Function() disposed, signedIn, syncing;
  final ({int generation, String? token}) Function() session;
  final Future<void> Function() synchronize, onExpired;
  final void Function() onSignal, onChanged;

  RealtimeStatus status = RealtimeStatus.idle;
  int signals = 0;
  Timer? _refresh;
  bool _foreground = true, _dirty = false;

  bool get foreground => _foreground;

  void setForeground(bool value) {
    if (_foreground == value || disposed()) return;
    _foreground = value;
    if (!value) {
      feed?.stop();
      status = RealtimeStatus.idle;
      _refresh?.cancel();
    } else {
      start();
      // A client without SSE must catch up on resume rather than wait 15s.
      if (feed == null) unawaited(synchronize());
    }
    onChanged();
  }

  void start() {
    final started = session();
    final token = started.token;
    if (feed == null ||
        !_foreground ||
        disposed() ||
        !signedIn() ||
        token == null) {
      return;
    }
    bool active() => !disposed() && _foreground && session() == started;
    feed!.start(
      token,
      onRefresh: () {
        if (!active()) return;
        signals++;
        _dirty = true;
        onSignal();
        scheduleRefresh();
      },
      onExpired: () {
        if (active()) unawaited(onExpired());
      },
      onState: (state) {
        if (!active()) return;
        status = state;
        onChanged();
      },
    );
  }

  void scheduleRefresh() {
    if (!_foreground ||
        disposed() ||
        !_dirty ||
        !signedIn() ||
        _refresh?.isActive == true) {
      return;
    }
    _refresh = Timer(const Duration(milliseconds: 100), () {
      if (syncing()) {
        return; // synchronize's finally drains a signal received in-flight.
      }
      _dirty = false;
      unawaited(synchronize());
    });
  }

  /// Drops the current connection, for example before switching accounts.
  void reset() {
    feed?.stop();
    _refresh?.cancel();
    _dirty = false;
  }

  void signOut() {
    reset();
    status = RealtimeStatus.idle;
  }

  void dispose() {
    _refresh?.cancel();
    feed?.stop();
  }
}
