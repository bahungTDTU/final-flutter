import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../state/app_controller.dart';

class LiveEditors extends StatefulWidget {
  const LiveEditors({
    super.key,
    required this.controller,
    required this.noteId,
  });
  final AppController controller;
  final String noteId;
  @override
  State<LiveEditors> createState() => _LiveEditorsState();
}

class _LiveEditorsState extends State<LiveEditors> {
  late final token = widget.controller.token;
  late final path = '/notes/${Uri.encodeComponent(widget.noteId)}';
  String? instance;
  Timer? timer;
  Future<void> heartbeat = Future.value();
  List<Map<String, dynamic>> peers = [];
  final photos = <String, Uint8List>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) == false) {
      leave();
    } else if (instance == null && token != null) {
      final id = widget.controller.uuid.v4();
      instance = id;
      heartbeat = beat(id);
    }
  }

  Future<void> beat(String id) async {
    final api = widget.controller.api;
    bool current() =>
        mounted &&
        instance == id &&
        widget.controller.foreground &&
        widget.controller.token == token;
    try {
      final data = await api.call('POST', '$path/editors/$id', token: token);
      if (!current()) return;
      final rows = (data as List).cast<Map<String, dynamic>>();
      setState(() => peers = rows);
      final visible = rows.take(3);
      final keys = {
        for (final p in visible) "${p['id']}/${p['avatar_revision']}",
      };
      photos.removeWhere((key, _) => !keys.contains(key));
      await Future.wait(
        visible.where((p) => p['avatar_revision'] != null).map((p) async {
          final key = "${p['id']}/${p['avatar_revision']}";
          if (photos.containsKey(key)) return;
          try {
            final response = await api.binary(
              'GET',
              '$path/editor-avatars/$key',
              token: token!,
            );
            if (current()) setState(() => photos[key] = response.bodyBytes);
          } catch (_) {
            /* Use initials while the avatar is unavailable. */
          }
        }),
      );
    } catch (_) {
      if (current()) {
        setState(() {
          peers = [];
          photos.clear();
        });
      }
    } finally {
      if (current()) {
        timer = Timer(const Duration(seconds: 3), () => heartbeat = beat(id));
      }
    }
  }

  void leave() {
    final id = instance;
    if (id == null) return;
    instance = null;
    timer?.cancel();
    peers = [];
    photos.clear();
    final api = widget.controller.api;
    unawaited(
      heartbeat.then((_) async {
        try {
          await api.call('DELETE', '$path/editors/$id', token: token);
        } catch (_) {}
      }),
    );
  }

  @override
  void dispose() {
    leave();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (peers.length < 2) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    final visible = peers.take(3).toList();
    final label = context.tr("Đang chỉnh sửa: {0}", [
      peers.map((p) => p['name']).join(', '),
    ]);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 32 + 22.0 * (visible.length - 1),
                  height: 32,
                  child: Stack(
                    children: [
                      for (final (i, peer) in visible.indexed)
                        PositionedDirectional(
                          start: 22.0 * i,
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: colors.surface,
                            child: CircleAvatar(
                              radius: 14,
                              backgroundColor: i.isEven
                                  ? colors.primaryContainer
                                  : colors.tertiaryContainer,
                              foregroundColor: i.isEven
                                  ? colors.onPrimaryContainer
                                  : colors.onTertiaryContainer,
                              foregroundImage:
                                  switch (photos["${peer['id']}/${peer['avatar_revision']}"]) {
                                    final bytes? => MemoryImage(bytes),
                                    null => null,
                                  },
                              child: Text(
                                (peer['name'] as String)
                                    .trim()
                                    .characters
                                    .take(1)
                                    .toString()
                                    .toUpperCase(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (peers.length > visible.length)
                  Text('+${peers.length - visible.length}'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
