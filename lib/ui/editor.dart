import '../l10n/app_strings.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../domain/note.dart';
import '../domain/collaborative_text.dart';
import 'live_editors.dart';
import '../domain/writing_tools.dart';
import '../state/focus_session.dart';
import '../state/app_controller.dart';
import 'design_system.dart';
import 'language_picker.dart';
import 'palette_picker.dart';
import 'attachments.dart';
import 'sharing.dart';
import 'edit_request_panel.dart';
import 'ai.dart';
import 'note_text_field.dart';
import 'writing_studio.dart';
import 'rich_note_field.dart';
import 'document_workspace.dart';
import 'note_inspector.dart';
import 'note_protection.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.controller, required this.id});
  final AppController controller;
  final String id;
  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen>
    with WidgetsBindingObserver {
  late final TextEditingController title, content;
  late final NoteDocumentController document;
  late final String account;
  Timer? debounce;
  String feedback = 'Sẵn sàng';
  bool canLeave = false, dirty = false;
  int baseRevision = 0;
  Map<String, dynamic>? liveBase;
  int editVersion = 0;
  Future<void>? flushing;
  bool focusMode = false;
  final focusSession = FocusSession();
  final contentFocus = FocusNode();
  final toolsKey = GlobalKey();
  final editorScroll = ScrollController();
  bool saveFailed = false;
  bool existedAtOpen = false;
  bool requiresReopen = false;
  AppController get c => widget.controller;
  bool get authorized => c.user?['id'] == account;
  bool get canWrite =>
      mounted &&
      authorized &&
      editable &&
      !requiresReopen &&
      c.notes.where((n) => n.id == widget.id).firstOrNull?.locked != true;
  bool get editable =>
      !c.accessUnavailable.contains(widget.id) &&
      (!existedAtOpen || c.notes.any((n) => n.id == widget.id)) &&
      c.notes.where((n) => n.id == widget.id).firstOrNull?.role != 'viewer';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(c.markShareSeen(widget.id));
    });
    WidgetsBinding.instance.addObserver(this);
    account = c.user!['id'] as String;
    final note = c.notes.where((n) => n.id == widget.id).firstOrNull;
    existedAtOpen = note != null;
    baseRevision = c.draftBaseRevision(widget.id, note);
    final draft = c.drafts[widget.id] as Map?;
    if (note != null && note.isShared && note.role != 'viewer') {
      liveBase =
          draft?['live_base'] as Map<String, dynamic>? ??
          (baseRevision == note.revision ? editBase(note) : null);
    }
    title = TextEditingController(
      text: draft?['title'] as String? ?? note?.title ?? '',
    );
    content = TextEditingController(
      text: draft?['content'] as String? ?? note?.content ?? '',
    );
    document = NoteDocumentController(
      source: content,
      canEdit: () => canWrite,
      collaborating: () => liveBase != null && canWrite,
      onChanged: () => unawaited(input()),
    );
    dirty = draft != null;
    if (dirty) {
      feedback =
          noteValidationError(title.text, content.text) ??
          'Bản nháp đã lưu trên thiết bị';
    }
    c.addListener(changed);
  }

  void changed() {
    final note = c.notes.where((n) => n.id == widget.id).firstOrNull;
    if (!authorized || !editable || note?.locked == true) focusSession.pause();
    if (!authorized ||
        !editable ||
        note?.locked == true ||
        note?.isShared != true) {
      liveBase = null;
    }
    if (!authorized) {
      debounce?.cancel();
      dirty = false;
      title.clear();
      content.clear();
    }
    if (authorized &&
        (note?.locked == true || (existedAtOpen && note == null))) {
      debounce?.cancel();
      dirty = false;
      title.clear();
      content.clear();
    }
    if (authorized && note?.locked == false && note?.role == 'viewer') {
      debounce?.cancel();
      dirty = false;
      acceptRemote(title, note!.title);
      acceptRemote(content, note.content);
      requiresReopen = false;
    } else if (authorized &&
        note != null &&
        !note.locked &&
        note.isShared &&
        editable &&
        c.online &&
        !c.conflicts.containsKey(widget.id) &&
        liveBase != null &&
        note.revision >= baseRevision &&
        (note.revision != baseRevision ||
            note.title != liveBase!['title'] ||
            note.content != liveBase!['content'])) {
      final merged = mergeEdit(liveBase!, {
        'title': title.text,
        'content': content.text,
      }, note);
      if (merged == null) {
        if (mounted) setState(() {});
        return;
      }
      liveBase = editBase(note);
      baseRevision = note.revision;
      requiresReopen = false;
      acceptRemote(title, merged['title'] as String);
      acceptRemote(content, merged['content'] as String);
      if (title.text != note.title || content.text != note.content) {
        unawaited(input());
      }
    } else if (authorized &&
        note != null &&
        !note.locked &&
        !dirty &&
        !c.drafts.containsKey(widget.id) &&
        !c.hasPending(widget.id) &&
        !c.conflicts.containsKey(widget.id)) {
      acceptRemote(title, note.title);
      acceptRemote(content, note.content);
      // Display live updates without silently rebasing an editor opened earlier.
      requiresReopen = note.revision > baseRevision;
      if (note.isShared && editable && c.online && !requiresReopen) {
        liveBase = editBase(note);
      }
    }
    if (mounted) setState(() {});
  }

  void acceptRemote(TextEditingController field, String text) {
    if (field.text == text) return;
    final selection = field.selection;
    field.value = TextEditingValue(
      text: text,
      selection: selection.isValid
          ? TextSelection(
              baseOffset: selection.baseOffset.clamp(0, text.length),
              extentOffset: selection.extentOffset.clamp(0, text.length),
              affinity: selection.affinity,
              isDirectional: selection.isDirectional,
            )
          : selection,
    );
  }

  @override
  void dispose() {
    debounce?.cancel();
    c.removeListener(changed);
    WidgetsBinding.instance.removeObserver(this);
    document.dispose();
    title.dispose();
    content.dispose();
    contentFocus.dispose();
    focusSession.dispose();
    editorScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) focusSession.pause();
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(flush());
    }
  }

  Future<void> input() async {
    if (!canWrite) return;
    saveFailed = false;
    final version = ++editVersion;
    dirty = true;
    if (liveBase == null) debounce?.cancel();
    setState(() => feedback = context.tr("Đang lưu trên thiết bị…"));
    try {
      await c.draft(
        widget.id,
        title.text,
        content.text,
        baseRevision: baseRevision,
        liveBase: liveBase,
      );
      if (!canWrite || !dirty || (liveBase == null && version != editVersion)) {
        return;
      }
      setState(
        () => feedback = context.trMessage(
          noteValidationError(title.text, content.text) ??
              'Bản nháp đã lưu trên thiết bị',
        ),
      );
      if (debounce?.isActive != true) {
        debounce = Timer(
          Duration(milliseconds: liveBase == null ? 650 : 300),
          () => unawaited(flush()),
        );
      }
    } catch (e) {
      if (canWrite && dirty && version == editVersion) {
        setState(() {
          saveFailed = true;
          feedback = context.tr(
            "Chưa lưu được thay đổi trên thiết bị. Vui lòng thử lại.",
          );
        });
      }
    }
  }

  void toggleTask(String expected, WritingTask task) {
    final note = c.notes.where((n) => n.id == widget.id).firstOrNull;
    if (!authorized || !editable || requiresReopen || note?.locked == true) {
      return;
    }
    if (expected != content.text) return;
    document.setTask(task.markerOffset, !task.done);
  }

  void jumpToHeading(int offset) {
    if (!authorized || offset > document.text.length) return;
    contentFocus.requestFocus();
    document.select(offset);
    final field = contentFocus.context;
    if (field != null) Scrollable.ensureVisible(field, duration: Duration.zero);
  }

  Future<void> flush() async {
    debounce?.cancel();
    if (flushing != null) {
      await flushing;
      if (dirty && !saveFailed) await flush();
      return;
    }
    if (!dirty || !canWrite) return;
    flushing = flushSnapshot();
    await flushing;
    flushing = null;
    if (dirty && !saveFailed) await flush();
  }

  Future<void> flushSnapshot() async {
    final version = editVersion;
    final titleValue = title.text, contentValue = content.text;
    saveFailed = false;
    try {
      await c.draft(
        widget.id,
        titleValue,
        contentValue,
        baseRevision: baseRevision,
        liveBase: liveBase,
      );
      if (version != editVersion || !canWrite || !dirty) return;
      final validation = noteValidationError(titleValue, contentValue);
      if (validation == null) {
        final previousBase = liveBase;
        final sendingRevision = baseRevision;
        if (previousBase != null) {
          final current = c.notes.where((n) => n.id == widget.id).firstOrNull;
          if (current != null &&
              (current.title != titleValue.trim() ||
                  current.content != contentValue)) {
            baseRevision++;
            liveBase = {
              'title': titleValue.trim(),
              'content': contentValue,
              'revision': baseRevision,
            };
          }
        }
        await c.save(
          widget.id,
          titleValue,
          contentValue,
          baseRevision: sendingRevision,
          liveBase: previousBase,
        );
        if (!canWrite || !dirty) return;
        baseRevision =
            c.notes.where((n) => n.id == widget.id).firstOrNull?.revision ??
            baseRevision;
        if (version == editVersion) {
          setState(() => feedback = context.tr("Đã lưu trên thiết bị"));
        }
      } else if (mounted) {
        setState(() => feedback = context.trMessage(validation));
      }
      dirty = version != editVersion;
    } catch (e) {
      if (canWrite && dirty && version == editVersion) {
        setState(() {
          saveFailed = true;
          feedback = context.tr(
            "Chưa lưu được thay đổi trên thiết bị. Vui lòng thử lại.",
          );
        });
      }
    }
  }

  Future<void> leave() async {
    await flush();
    if (!mounted || saveFailed || canLeave) return;
    setState(() => canLeave = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      } else {
        setState(() => canLeave = false);
      }
    });
  }

  Future<void> toolAction(String action) async {
    if (!authorized) return;
    final note = c.notes.where((n) => n.id == widget.id).firstOrNull;
    if (note?.locked == true || c.accessUnavailable.contains(widget.id)) return;
    switch (action) {
      case 'outline':
        final target = toolsKey.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            duration: PrismMotion.duration(
              context,
              const Duration(milliseconds: 240),
            ),
          );
        }
      case 'palette':
        await showPalettePicker(context, c);
      case 'theme':
        await c.setPreferences({'dark': !c.dark});
      case 'sync':
        await flush();
        if (!mounted || !authorized || saveFailed) return;
        await c.synchronize();
      case 'ai':
        if (note == null ||
            dirty ||
            c.hasPending(widget.id) ||
            c.drafts.containsKey(widget.id)) {
          return;
        }
        await showDialog<void>(
          context: context,
          builder: (_) => AiSummaryDialog(controller: c, noteId: widget.id),
        );
      case 'share':
        if (note?.role != 'owner' || c.hasPending(widget.id)) return;
        await showDialog<void>(
          context: context,
          builder: (_) => ShareDialog(controller: c, noteId: widget.id),
        );
      case 'files':
        if (note == null || c.hasPending(widget.id)) return;
        await showDialog<void>(
          context: context,
          builder: (_) => AttachmentsDialog(
            controller: c,
            noteId: widget.id,
            canEdit: editable,
          ),
        );
      case 'protect':
        if (note?.role != 'owner' ||
            dirty ||
            c.hasPending(widget.id) ||
            c.drafts.containsKey(widget.id) ||
            requiresReopen) {
          return;
        }
        await showDialog<void>(
          context: context,
          builder: (_) => NoteProtectionDialog(
            controller: c,
            id: widget.id,
            action: ProtectionAction.enable,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!authorized) {
      return Scaffold(
        appBar: noteAppBar(),
        body: Center(child: Text(context.tr("Phiên tài khoản đã kết thúc."))),
      );
    }
    final note = c.notes.where((n) => n.id == widget.id).firstOrNull;
    if (note?.locked == true) {
      return Scaffold(
        appBar: noteAppBar(),
        body: Center(child: Text(context.tr("Ghi chú đã bị khóa."))),
      );
    }

    if (existedAtOpen && note == null && !c.hasPending(widget.id)) {
      return Scaffold(
        appBar: noteAppBar(),
        body: EmptyNotes(
          title: context.tr("Bạn không còn quyền truy cập ghi chú này."),
          detail: context.tr("Quay lại danh sách để tiếp tục."),
        ),
      );
    }
    final status = saveFailed
        ? context.trMessage(feedback)
        : c.conflicts.containsKey(widget.id)
        ? c.conflicts[widget.id]['status'] == 422
              ? context.tr('Máy chủ từ chối thay đổi · xử lý trong danh sách')
              : context.tr("Có hai phiên bản thay đổi · xử lý trong danh sách")
        : dirty || c.drafts.containsKey(widget.id)
        ? context.trMessage(feedback)
        : c.hasPending(widget.id)
        ? c.syncing
              ? context.tr("Đang đồng bộ…")
              : c.online
              ? context.tr("Đã lưu trên thiết bị · chờ đồng bộ")
              : context.tr("Đã lưu trên thiết bị. Sẽ đồng bộ khi có kết nối.")
        : note != null && note.revision > 0
        ? context.tr("Đã đồng bộ")
        : context.tr("Bắt đầu ghi chú mới");
    final compactTools =
        MediaQuery.sizeOf(context).width < 600 ||
        MediaQuery.textScalerOf(context).scale(18) > 24 ||
        focusMode;
    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(leave());
      },
      child: Scaffold(
        appBar: noteAppBar(
          leading: IconButton(
            tooltip: context.tr("Quay lại"),
            onPressed: leave,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(
            focusMode
                ? context.tr("Viết tập trung")
                : editable
                ? context.tr("Không gian viết")
                : context.tr("Chỉ xem"),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            if (editable && note?.isShared == true && c.online && c.foreground)
              LiveEditors(controller: c, noteId: widget.id),
            IconButton(
              key: const Key('focus-mode'),
              tooltip: focusMode
                  ? context.tr("Thoát tập trung")
                  : context.tr("Viết tập trung"),
              icon: Icon(
                focusMode
                    ? Icons.fullscreen_exit
                    : Icons.center_focus_strong_outlined,
              ),
              onPressed: () {
                setState(() => focusMode = !focusMode);
                if (!focusMode) focusSession.pause();
                if (focusMode && editorScroll.hasClients) {
                  editorScroll.jumpTo(0);
                }
              },
            ),
            if (compactTools) LanguagePicker(controller: c, iconOnly: true),
            if (compactTools)
              PopupMenuButton<String>(
                key: const Key('editor-tools-menu'),
                tooltip: context.tr("Công cụ ghi chú"),
                onSelected: (action) => unawaited(toolAction(action)),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'outline',
                    child: Text(context.tr("Dàn ý & checklist")),
                  ),
                  if (note != null)
                    PopupMenuItem(
                      value: 'ai',
                      enabled:
                          !dirty &&
                          !c.hasPending(widget.id) &&
                          !c.drafts.containsKey(widget.id),
                      child: Text(context.tr("Tóm tắt bằng AI")),
                    ),
                  if (note?.role == 'owner' && !c.hasPending(widget.id))
                    PopupMenuItem(
                      value: 'share',
                      child: Text(context.tr("Chia sẻ ghi chú")),
                    ),
                  if (note != null && !c.hasPending(widget.id))
                    PopupMenuItem(
                      value: 'files',
                      child: Text(context.tr("Đính kèm")),
                    ),
                  PopupMenuItem(
                    value: 'palette',
                    child: Text(context.tr('Bảng màu giao diện')),
                  ),
                  PopupMenuItem(
                    value: 'theme',
                    child: Text(context.tr("Đổi giao diện")),
                  ),
                  PopupMenuItem(
                    value: 'sync',
                    child: Text(context.tr("Đồng bộ")),
                  ),
                ],
              ),
            if (!compactTools) ...[
              IconButton(
                tooltip: context.tr("Dàn ý & checklist"),
                onPressed: () {
                  final target = toolsKey.currentContext;
                  if (target != null) {
                    Scrollable.ensureVisible(
                      target,
                      duration: PrismMotion.duration(
                        context,
                        const Duration(milliseconds: 240),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.account_tree_outlined),
              ),
              if (!focusMode && note != null)
                IconButton(
                  tooltip: context.tr("Tóm tắt bằng AI"),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  onPressed:
                      dirty ||
                          c.hasPending(widget.id) ||
                          c.drafts.containsKey(widget.id)
                      ? null
                      : () => showDialog<void>(
                          context: context,
                          builder: (_) =>
                              AiSummaryDialog(controller: c, noteId: widget.id),
                        ),
                ),
              if (!focusMode &&
                  note?.role == 'owner' &&
                  !c.hasPending(widget.id))
                IconButton(
                  tooltip: context.tr("Chia sẻ ghi chú"),
                  icon: const Icon(Icons.person_add_alt_outlined),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) =>
                        ShareDialog(controller: c, noteId: widget.id),
                  ),
                ),
              if (!focusMode && note != null && !c.hasPending(widget.id))
                IconButton(
                  tooltip: context.tr("Đính kèm"),
                  icon: const Icon(Icons.attach_file),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AttachmentsDialog(
                      controller: c,
                      noteId: widget.id,
                      canEdit: editable,
                    ),
                  ),
                ),
              LanguagePicker(controller: c, iconOnly: true),
              IconButton(
                tooltip: context.tr('Bảng màu giao diện'),
                icon: const Icon(Icons.palette_outlined),
                onPressed: () => showPalettePicker(context, c),
              ),
              IconButton(
                tooltip: context.tr("Đổi giao diện"),
                onPressed: () => c.setPreferences({'dark': !c.dark}),
                icon: Icon(
                  c.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
              ),
              IconButton(
                tooltip: context.tr("Đồng bộ"),
                onPressed: () => toolAction('sync'),
                icon: const Icon(Icons.sync),
              ),
            ],
          ],
        ),
        body: DocumentWorkspace(
          title: title,
          document: document,
          contentFocus: contentFocus,
          scrollController: editorScroll,
          readOnly: !editable || requiresReopen,
          titleKey: const Key('note-title'),
          contentKey: const Key('note-content'),
          fontSize: c.fontSize,
          focusMode: focusMode,
          onTitleChanged: () => unawaited(input()),
          leading: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null &&
                  !note.locked &&
                  (note.role == 'viewer' || note.role == 'owner'))
                EditRequestPanel(controller: c, note: note),
              if (focusMode) ...[
                FocusBar(session: focusSession),
                const SizedBox(height: 16),
              ],
              Semantics(
                liveRegion: true,
                child: SurfacePanel(
                  padding: const EdgeInsets.all(16),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            saveFailed
                                ? Icons.error_outline
                                : dirty || c.drafts.containsKey(widget.id)
                                ? Icons.edit_note_outlined
                                : c.hasPending(widget.id)
                                ? Icons.cloud_upload_outlined
                                : Icons.check_circle_outline,
                            size: 20,
                            color: saveFailed
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              status,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                      if (c.realtime != null && c.online)
                        MetadataPill(
                          c.realtimeLive
                              ? context.tr("Trực tiếp")
                              : context.tr("Đang nối lại"),
                          icon: Icons.cloud_outlined,
                        ),
                      if (saveFailed)
                        TextButton(
                          onPressed: () async {
                            saveFailed = false;
                            await flush();
                          },
                          child: Text(context.tr("Thử lại")),
                        ),
                    ],
                  ),
                ),
              ),
              if (!editable)
                Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: StatusNotice(
                    message: context.tr(
                      "Bạn có quyền chỉ xem. Nội dung có thể chọn và sao chép.",
                    ),
                    icon: Icons.visibility_outlined,
                  ),
                ),
              if (requiresReopen && editable)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusNotice(
                        message: context.tr(
                          "Đã nhận phiên bản mới. Bắt đầu phiên chỉnh sửa mới để tiếp tục.",
                        ),
                        icon: Icons.sync_outlined,
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  EditorScreen(controller: c, id: widget.id),
                            ),
                          );
                        },
                        child: Text(context.tr("Chỉnh sửa phiên bản mới")),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          organisation: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!focusMode && note != null && note.role == 'owner') ...[
                const SizedBox(height: 16),
                NoteSection(
                  label: context.tr("Sắp xếp"),
                  icon: Icons.label_outline,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        avatar: Icon(
                          note.pinnedAt == null
                              ? Icons.push_pin_outlined
                              : Icons.push_pin,
                          size: 18,
                        ),
                        label: Text(
                          note.pinnedAt == null
                              ? context.tr("Ghim ghi chú")
                              : context.tr("Đã ghim"),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onPressed: requiresReopen
                            ? null
                            : () async {
                                await flush();
                                if (!canWrite || saveFailed) return;
                                await c.save(
                                  note.id,
                                  title.text,
                                  content.text,
                                  baseRevision: baseRevision,
                                  updatePin: true,
                                  pinnedAt: note.pinnedAt == null
                                      ? DateTime.now().toUtc().toIso8601String()
                                      : null,
                                );
                                if (!mounted || !authorized) return;
                                baseRevision =
                                    c.notes
                                        .where((n) => n.id == widget.id)
                                        .firstOrNull
                                        ?.revision ??
                                    baseRevision;
                              },
                      ),
                      if (note.labels.length >= maxNoteLabels)
                        Text(context.tr('Tối đa 30 nhãn cho mỗi ghi chú.')),
                      ...c.labels.map(
                        (label) => FilterChip(
                          label: Text(
                            c.labelName(label),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: note.labels.contains(label),
                          onSelected:
                              requiresReopen ||
                                  (note.labels.length >= maxNoteLabels &&
                                      !note.labels.contains(label))
                              ? null
                              : (v) async {
                                  await flush();
                                  if (!canWrite || saveFailed) return;
                                  await c.save(
                                    note.id,
                                    title.text,
                                    content.text,
                                    baseRevision: baseRevision,
                                    noteLabels: v
                                        ? [...note.labels, label]
                                        : note.labels
                                              .where((l) => l != label)
                                              .toList(),
                                  );
                                  if (!mounted || !authorized) return;
                                  baseRevision =
                                      c.notes
                                          .where((n) => n.id == widget.id)
                                          .firstOrNull
                                          ?.revision ??
                                      baseRevision;
                                },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          tools: WritingToolsPanel(
            key: toolsKey,
            controller: content,
            documentSource: () => document.snapshotSource,
            readOnly: !editable || requiresReopen,
            onToggle: toggleTask,
            onHeading: jumpToHeading,
          ),
          actions: [
            if (note != null)
              InspectorAction(
                icon: Icons.attach_file,
                label: context.tr("Đính kèm"),
                onPressed: !c.hasPending(widget.id)
                    ? () => unawaited(toolAction('files'))
                    : null,
              ),
            if (note != null)
              InspectorAction(
                icon: Icons.auto_awesome_outlined,
                label: context.tr("Tóm tắt AI"),
                onPressed:
                    !dirty &&
                        !c.hasPending(widget.id) &&
                        !c.drafts.containsKey(widget.id)
                    ? () => unawaited(toolAction('ai'))
                    : null,
              ),
            if (note?.role == 'owner')
              InspectorAction(
                icon: Icons.lock_outline,
                label: context.tr("Bảo vệ ghi chú"),
                onPressed:
                    !dirty &&
                        !c.hasPending(widget.id) &&
                        !c.drafts.containsKey(widget.id) &&
                        !requiresReopen
                    ? () => unawaited(toolAction('protect'))
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
