import 'package:uuid/uuid.dart';

import '../domain/focus_session.dart';
import '../domain/note.dart';
import '../domain/note_plan.dart';
import '../domain/workspace.dart';
import '../domain/writing_tools.dart';

/// Rules for the personal workspace (planner, focus timer, favourites, saved
/// views and templates). [edit] applies one change to the durable record.
class WorkspaceActions {
  WorkspaceActions({
    required this.edit,
    required this.visibleNotes,
    required this.labels,
    required this.uuid,
  });

  final Future<void> Function(WorkspaceData Function(WorkspaceData)) edit;
  final List<Note> Function() visibleNotes;
  final List<String> Function() labels;
  final Uuid uuid;

  bool _visible(String id) => visibleNotes().any((n) => n.id == id);

  void _requireVisible(String id) {
    if (!_visible(id)) throw StateError('Ghi chú không còn khả dụng.');
  }

  Future<void> saveNotePlan(
    String id, {
    PlanStage stage = PlanStage.planned,
    PlanPriority priority = PlanPriority.normal,
    String? dueDay,
  }) => edit((current) {
    _requireVisible(id);
    if (!validPlanDay(dueDay)) throw StateError('Ngày hạn không hợp lệ.');
    if (!current.plans.containsKey(id) && current.plans.length >= 500) {
      throw StateError('Tối đa 500 ghi chú trong kế hoạch.');
    }
    return current.copy(
      plans: {
        ...current.plans,
        id: NotePlan(id, stage: stage, priority: priority, dueDay: dueDay),
      },
    );
  });

  Future<void> moveNotePlan(String id, PlanStage stage) => edit((current) {
    _requireVisible(id);
    final plan = current.plans[id];
    if (plan == null) throw StateError('Ghi chú đã được bỏ khỏi kế hoạch.');
    return current.copy(plans: {...current.plans, id: plan.move(stage)});
  });

  Future<void> removeNotePlan(String id) =>
      edit((current) => current.copy(plans: {...current.plans}..remove(id)));

  Future<void> startFocus(
    int minutes, {
    bool breakTime = false,
    DateTime? now,
  }) => edit((current) {
    if (![5, 15, 25, 50].contains(minutes) || (breakTime && minutes != 5)) {
      throw StateError('Thời lượng không hợp lệ.');
    }
    if (current.focus.session != null) {
      throw StateError('Hãy kết thúc phiên hiện tại trước khi bắt đầu.');
    }
    final clock = now ?? DateTime.now();
    final session = FocusSession(
      id: uuid.v4(),
      breakTime: breakTime,
      seconds: minutes * 60,
      remainingSeconds: minutes * 60,
      endsAtMs: clock.millisecondsSinceEpoch + minutes * 60000,
    );
    return current.copy(focus: current.focus.copy(session: session));
  });

  Future<void> changeFocus(String id, String action, {DateTime? now}) => edit((
    current,
  ) {
    final focus = current.focus;
    final session = focus.session;
    if (session == null || session.id != id) return current;
    final clock = now ?? DateTime.now();
    if (session.running && session.remaining(clock) == 0) {
      // Use the deadline, not the later reopen time, for daily statistics.
      final records =
          !session.breakTime && !focus.completed.any((v) => v.id == id)
          ? [
              FocusCompletion(id, session.endsAtMs!, session.seconds),
              ...focus.completed,
            ].take(100).toList()
          : focus.completed;
      return current.copy(
        focus: focus.copy(clearSession: true, completed: records),
      );
    }
    if (action == 'reset') {
      return current.copy(focus: focus.copy(clearSession: true));
    }
    if (action == 'pause' && session.running) {
      return current.copy(focus: focus.copy(session: session.pause(clock)));
    }
    if (action == 'resume' && !session.running) {
      return current.copy(focus: focus.copy(session: session.resume(clock)));
    }
    if (action != 'finish') throw StateError('Thao tác đồng hồ không hợp lệ.');
    return current;
  });

  Future<void> setFocusGoal(int goal) => edit((current) {
    if (goal < 1 || goal > 12) throw StateError('Mục tiêu từ 1 đến 12 phiên.');
    return current.copy(focus: current.focus.copy(dailyGoal: goal));
  });

  Future<void> recordRecent(String id) => edit((current) {
    if (!_visible(id)) return current;
    return current.copy(
      recent: [id, ...current.recent.where((v) => v != id)].take(20).toList(),
    );
  });

  Future<void> toggleFavorite(String id) => edit((current) {
    _requireVisible(id);
    final ids = {...current.favorites};
    if (!ids.remove(id)) {
      if (ids.length >= 500) {
        throw StateError('Bạn đã có 500 ghi chú yêu thích.');
      }
      ids.add(id);
    }
    return current.copy(favorites: ids);
  });

  Future<void> saveWorkspaceView(
    String name,
    String query,
    Set<String> selectedLabels, {
    bool shared = false,
    String? id,
  }) => edit((current) {
    if (name.trim().isEmpty ||
        name.trim().length > 60 ||
        query.length > 200 ||
        selectedLabels.length > 30 ||
        !selectedLabels.every(labels().contains)) {
      throw StateError('Tên, từ khóa hoặc nhãn không hợp lệ.');
    }
    if (id == null && current.views.length >= 20) {
      throw StateError('Tối đa 20 bộ sưu tập.');
    }
    if (id != null && !current.views.any((v) => v.id == id)) {
      throw StateError('Bộ sưu tập đã bị xóa.');
    }
    final value = WorkspaceView(
      id ?? uuid.v4(),
      name.trim(),
      query.trim(),
      labels: selectedLabels,
      shared: shared,
    );
    return current.copy(
      views: [value, ...current.views.where((v) => v.id != value.id)],
    );
  });

  Future<void> deleteWorkspaceView(String id) => edit(
    (current) =>
        current.copy(views: current.views.where((v) => v.id != id).toList()),
  );

  Future<void> savePersonalTemplate(
    String title,
    String description,
    String content, {
    String? id,
  }) => edit((current) {
    if (!validPortable(title, content) || description.trim().length > 140) {
      throw StateError(
        'Mẫu cần tiêu đề, nội dung hợp lệ và mô tả tối đa 140 ký tự.',
      );
    }
    if (id == null && current.templates.length >= 30) {
      throw StateError('Tối đa 30 mẫu riêng.');
    }
    if (id != null && !current.templates.any((v) => v.id == id)) {
      throw StateError('Mẫu đã bị xóa.');
    }
    final value = NoteTemplate(
      id ?? uuid.v4(),
      title.trim(),
      description.trim(),
      content,
    );
    return current.copy(
      templates: [value, ...current.templates.where((v) => v.id != value.id)],
    );
  });

  Future<void> deletePersonalTemplate(String id) => edit(
    (current) => current.copy(
      templates: current.templates.where((v) => v.id != id).toList(),
    ),
  );
}
