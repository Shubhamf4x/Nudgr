import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../shared/models/task_model.dart';
import '../../shared/models/category_model.dart';
import '../../core/services/database_service.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/sync_service.dart';

class TasksState {
  final List<TaskModel> tasks;
  final List<CategoryModel> categories;
  final String? selectedCategoryId;
  final String? selectedPriority;
  final bool showCompleted;
  final String searchQuery;
  final bool isLoading;
  const TasksState({
    this.tasks = const [],
    this.categories = const [],
    this.selectedCategoryId,
    this.selectedPriority,
    this.showCompleted = true,
    this.searchQuery = '',
    this.isLoading = true,
  });
  TasksState copyWith({
    List<TaskModel>? tasks,
    List<CategoryModel>? categories,
    String? selectedCategoryId,
    String? selectedPriority,
    bool? showCompleted,
    String? searchQuery,
    bool? isLoading,
    bool clearCategory = false,
    bool clearPriority = false,
  }) => TasksState(
    tasks: tasks ?? this.tasks,
    categories: categories ?? this.categories,
    selectedCategoryId: clearCategory
        ? null
        : (selectedCategoryId ?? this.selectedCategoryId),
    selectedPriority: clearPriority
        ? null
        : (selectedPriority ?? this.selectedPriority),
    showCompleted: showCompleted ?? this.showCompleted,
    searchQuery: searchQuery ?? this.searchQuery,
    isLoading: isLoading ?? this.isLoading,
  );
  List<TaskModel> get filteredTasks {
    var filtered = List<TaskModel>.from(tasks);
    if (selectedCategoryId != null) {
      filtered = filtered
          .where((t) => t.categoryId == selectedCategoryId)
          .toList();
    }
    if (selectedPriority != null) {
      filtered = filtered.where((t) => t.priority == selectedPriority).toList();
    }
    if (!showCompleted) {
      filtered = filtered.where((t) => !t.isCompleted).toList();
    }
    if (searchQuery.isNotEmpty) {
      final query = searchQuery.toLowerCase();
      filtered = filtered.where((t) {
        return t.title.toLowerCase().contains(query) ||
            (t.description?.toLowerCase().contains(query) ?? false) ||
            t.tags.any((tag) => tag.toLowerCase().contains(query));
      }).toList();
    }
    filtered.sort((a, b) {
      if (a.isCompleted != b.isCompleted) return a.isCompleted ? 1 : -1;
      final priorityOrder = {'urgent': 0, 'high': 1, 'medium': 2, 'low': 3};
      final aPriority = priorityOrder[a.priority] ?? 2;
      final bPriority = priorityOrder[b.priority] ?? 2;
      if (aPriority != bPriority) return aPriority.compareTo(bPriority);
      if (a.dueDate != null && b.dueDate != null) {
        return a.dueDate!.compareTo(b.dueDate!);
      }
      if (a.dueDate != null) return -1;
      if (b.dueDate != null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return filtered;
  }
}

class TasksProvider extends ChangeNotifier {
  final DatabaseService _db = DatabaseService.getInstance();
  final SyncService _sync = SyncService.getInstance();
  final Uuid _uuid = const Uuid();
  TasksState _state = const TasksState();
  TasksState get state => _state;
  Future<void> initialize() => loadData();

  Future<void> loadData() async {
    _state = _state.copyWith(isLoading: true);
    notifyListeners();
    final tasks = _db.getTasks();
    final categories = _db.getCategories();
    _state = _state.copyWith(
      tasks: tasks,
      categories: categories,
      isLoading: false,
    );
    notifyListeners();
  }

  Future<void> _scheduleTaskAlerts(TaskModel task) async {
    try {
      await NotificationService.getInstance().cancelTaskNotification(task.id);
      await NotificationService.getInstance().cancelTaskReminder(task.id);
      if (task.isCompleted) return;
      final due = task.dueTime;
      if (due != null && due.isAfter(DateTime.now())) {
        await NotificationService.getInstance().scheduleTaskNotification(
          task.id,
          task.title,
          due,
        );
      }
      final reminder = task.reminderTime;
      if (reminder != null && reminder.isAfter(DateTime.now())) {
        await NotificationService.getInstance().scheduleTaskReminder(
          task.id,
          task.title,
          reminder,
        );
      }
    } catch (_) {}
  }

  Future<void> addTask(TaskModel task) => updateTask(task);

  Future<void> updateTask(TaskModel task) async {
    await Future.wait([_db.saveTask(task), _sync.saveTaskToFirestore(task)]);
    await loadData();
    await _scheduleTaskAlerts(task);
  }

  Future<void> deleteTask(String taskId) async {
    await Future.wait([
      _db.deleteTask(taskId),
      _sync.deleteTaskFromFirestore(taskId),
    ]);
    await loadData();
    final notifications = NotificationService.getInstance();
    await notifications.cancelTaskNotification(taskId);
    await notifications.cancelTaskReminder(taskId);
  }

  Future<void> toggleTask(TaskModel task) async {
    final tasks = _db.getTasks();
    final index = tasks.indexWhere((t) => t.id == task.id);
    if (index < 0 || tasks[index].isCompleted != task.isCompleted) return;
    final completing = !task.isCompleted;
    final updated = tasks[index].copyWith(
      isCompleted: completing,
      completedAt: completing ? DateTime.now() : null,
      clearCompletedAt: !completing,
      updatedAt: DateTime.now(),
      isSynced: false,
    );
    tasks[index] = updated;
    final date = updated.nextOccurrenceDate();
    final next = completing && date != null
        ? updated.nextOccurrence(
            _uuid.v5(
              Namespace.url.value,
              'nudgr/${task.id}/${date.toIso8601String()}',
            ),
          )
        : null;
    final insert = next != null && !tasks.any((t) => t.id == next.id);
    if (insert) tasks.add(next);
    await Future.wait([
      _db.saveTasks(tasks),
      _sync.saveTaskToFirestore(updated),
      if (insert) _sync.saveTaskToFirestore(next),
    ]);
    await loadData();
    await _scheduleTaskAlerts(updated);
    if (insert) await _scheduleTaskAlerts(next);
  }

  Future<void> toggleSubtask(String taskId, String subtaskId) async {
    final task = _state.tasks.where((t) => t.id == taskId).firstOrNull;
    if (task == null || task.id.isEmpty) return;
    final subtaskIndex = task.subtasks.indexWhere((s) => s.id == subtaskId);
    if (subtaskIndex < 0) return;
    final updated = task.copyWith(
      subtasks: [
        for (var i = 0; i < task.subtasks.length; i++)
          i == subtaskIndex
              ? task.subtasks[i].copyWith(
                  isCompleted: !task.subtasks[i].isCompleted,
                )
              : task.subtasks[i],
      ],
      updatedAt: DateTime.now(),
      isSynced: false,
    );
    await updateTask(updated);
  }

  Future<void> addCategory(CategoryModel category) async {
    await Future.wait([
      _db.saveCategory(category),
      _sync.saveCategoryToFirestore(category),
    ]);
    await loadData();
  }

  Future<void> deleteCategory(String categoryId) async {
    await Future.wait([
      _db.deleteCategory(categoryId),
      _sync.deleteCategoryFromFirestore(categoryId),
    ]);
    await loadData();
  }

  void updateFilter({
    String? categoryId,
    String? priority,
    bool? showCompleted,
    String? searchQuery,
    bool clearCategory = false,
    bool clearPriority = false,
  }) {
    _state = _state.copyWith(
      selectedCategoryId: categoryId,
      selectedPriority: priority,
      showCompleted: showCompleted,
      searchQuery: searchQuery,
      clearCategory: clearCategory,
      clearPriority: clearPriority,
    );
    notifyListeners();
  }
}
