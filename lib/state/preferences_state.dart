import '../domain/app_palette.dart';

/// Account preferences plus the operations still waiting for the server.
class PreferencesState {
  static Map<String, dynamic> defaults() => {
    'grid': true,
    'dark': false,
    'font_size': 16.0,
    'locale': 'vi',
  };

  Map<String, dynamic> values = defaults();
  List<Map<String, dynamic>> pending = [];

  bool get grid => values['grid'] as bool? ?? true;
  bool get dark => values['dark'] as bool? ?? false;
  double get fontSize => (values['font_size'] as num? ?? 16).toDouble();

  void reset() {
    values = defaults();
    pending = [];
  }

  void restorePending(Object? cached) {
    pending = (cached as List? ?? [])
        .map((op) => Map<String, dynamic>.from(op as Map))
        .toList();
  }

  static bool _accepts(String key, Object? value) => switch (key) {
    'palette' => AppPalette.accepts(value),
    'locale' => ['vi', 'en'].contains(value),
    'font_size' => value is num && value.isFinite && value >= 14 && value <= 24,
    'grid' || 'dark' => value is bool,
    _ => false,
  };

  /// Applies valid changes locally and queues one operation for them.
  /// Returns false when nothing actually changes.
  bool queue(Map<String, dynamic> changes, String Function() newId) {
    if (changes.isEmpty ||
        changes.entries.any((e) => !_accepts(e.key, e.value))) {
      throw ArgumentError('Invalid preferences');
    }
    final changed = Map<String, dynamic>.from(changes)
      ..removeWhere((key, value) => values[key] == value);
    if (changed.isEmpty) return false;
    values = {...values, ...changed};
    pending = [
      ...pending,
      {'op_id': newId(), ...changed},
    ];
    return true;
  }

  void acknowledge(Object? opId) {
    pending = pending.where((op) => op['op_id'] != opId).toList();
  }

  /// Server values win, except for fields that still have a queued operation.
  void applyServer(Map? server) {
    values = {...defaults(), ...Map<String, dynamic>.from(server ?? {})};
    for (final op in pending) {
      values.addAll(Map<String, dynamic>.from(op)..remove('op_id'));
    }
  }
}
