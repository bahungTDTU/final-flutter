import 'package:flutter/material.dart';

import '../domain/note.dart';
import '../l10n/app_strings.dart';
import '../state/app_controller.dart';
import 'note_inspector.dart';

class EditRequestPanel extends StatelessWidget {
  const EditRequestPanel({
    super.key,
    required this.controller,
    required this.note,
  });
  final AppController controller;
  final Note note;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final token = controller.token;
      final current = controller.notes
          .where((n) => n.id == note.id)
          .firstOrNull;
      if (token == null ||
          !controller.foreground ||
          current?.role != note.role ||
          current?.locked != note.locked) {
        return const SizedBox.shrink();
      }
      final request = controller.editRequests[note.id];
      final review = note.role == 'owner' && request?.status == 'review';
      if (!review && note.role != 'viewer') return const SizedBox.shrink();
      if (review && !controller.online) {
        return Text(context.tr('Kết nối mạng để duyệt yêu cầu chỉnh sửa.'));
      }
      return _RequestAction(
        key: ValueKey((token, note.id, note.role, request, controller.online)),
        controller: controller,
        token: token,
        noteId: note.id,
        requestId: request?.id,
        status: request?.status,
        review: review,
      );
    },
  );
}

class _RequestAction extends StatefulWidget {
  const _RequestAction({
    super.key,
    required this.controller,
    required this.token,
    required this.noteId,
    required this.requestId,
    required this.status,
    required this.review,
  });
  final AppController controller;
  final String token, noteId;
  final String? requestId, status;
  final bool review;

  @override
  State<_RequestAction> createState() => _RequestActionState();
}

class _RequestActionState extends State<_RequestAction> {
  bool busy = false, submitted = false;
  String? error, requester;
  String get path => '/notes/${widget.noteId}/edit-requests';
  bool get active =>
      mounted &&
      widget.controller.token == widget.token &&
      widget.controller.foreground;

  @override
  void initState() {
    super.initState();
    if (widget.review && widget.controller.online) loadRequester();
  }

  Future<void> loadRequester() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final row = await widget.controller.api.call(
        'GET',
        '$path/${widget.requestId}',
        token: widget.token,
      );
      if (active) {
        setState(() => requester = '${row['name']} (${row['email']})');
      }
    } catch (_) {
      if (active) setState(() => error = 'Chưa tải được yêu cầu chỉnh sửa.');
    } finally {
      if (active) setState(() => busy = false);
    }
  }

  Future<void> submit([String? decision]) async {
    if (busy || submitted || !active || !widget.controller.online) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (decision == null) {
        await widget.controller.api.call(
          'POST',
          path,
          token: widget.token,
          body: {
            if (widget.status == 'denied') 'previous_id': widget.requestId,
          },
        );
      } else {
        await widget.controller.api.call(
          'POST',
          '$path/${widget.requestId}/$decision',
          token: widget.token,
        );
      }
      if (active) setState(() => submitted = true);
    } catch (_) {
      if (active) {
        setState(() => error = 'Chưa cập nhật được yêu cầu. Vui lòng thử lại.');
      }
    } finally {
      if (active) {
        setState(() => busy = false);
        await widget.controller.synchronize();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.controller.online && !busy && !submitted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) Text(context.tr(error!)),
        if (widget.review) ...[
          if (requester != null && !submitted) ...[
            Semantics(
              liveRegion: true,
              child: Text(
                context.tr('{0} yêu cầu quyền chỉnh sửa.', [requester!]),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton(
                  onPressed: enabled ? () => submit('approve') : null,
                  child: Text(context.tr('Cho phép chỉnh sửa')),
                ),
                TextButton(
                  onPressed: enabled ? () => submit('deny') : null,
                  child: Text(context.tr('Từ chối')),
                ),
              ],
            ),
          ] else if (error != null)
            TextButton(
              onPressed: enabled ? loadRequester : null,
              child: Text(context.tr('Thử lại')),
            )
          else
            Text(
              context.tr(
                submitted ? 'Đã xử lý yêu cầu.' : 'Đang tải yêu cầu chỉnh sửa…',
              ),
            ),
        ] else ...[
          if (widget.status == 'denied' && !submitted)
            Text(context.tr('Chủ sở hữu đã từ chối yêu cầu.')),
          InspectorAction(
            icon: Icons.edit_note,
            onPressed: enabled && widget.status != 'pending'
                ? () => submit()
                : null,
            label: context.tr(
              widget.status == 'pending' || submitted
                  ? 'Đang chờ chủ sở hữu duyệt'
                  : 'Yêu cầu quyền chỉnh sửa',
            ),
          ),
        ],
      ],
    );
  }
}
