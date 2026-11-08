enum TodoPriority { low, normal, high, urgent }

class WorkspaceTodo {
  const WorkspaceTodo({
    required this.id,
    required this.title,
    required this.createdAt,
    this.notes = '',
    this.category = '',
    this.priority = TodoPriority.normal,
    this.dueAt,
    this.reminderOffsetsMinutes = const [60, 5],
    this.reminderAt,
    this.completedAt,
  });

  final String id;
  final String title;
  final String notes;
  final String category;
  final TodoPriority priority;
  final DateTime createdAt;
  final DateTime? dueAt;
  final List<int> reminderOffsetsMinutes;
  final DateTime? reminderAt;
  final DateTime? completedAt;

  bool get isComplete => completedAt != null;

  WorkspaceTodo copyWith({
    String? title,
    String? notes,
    String? category,
    TodoPriority? priority,
    DateTime? dueAt,
    bool clearDueAt = false,
    List<int>? reminderOffsetsMinutes,
    DateTime? reminderAt,
    bool clearReminderAt = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) => WorkspaceTodo(
    id: id,
    title: title ?? this.title,
    notes: notes ?? this.notes,
    category: category ?? this.category,
    priority: priority ?? this.priority,
    createdAt: createdAt,
    dueAt: clearDueAt ? null : dueAt ?? this.dueAt,
    reminderOffsetsMinutes:
        reminderOffsetsMinutes ?? this.reminderOffsetsMinutes,
    reminderAt: clearReminderAt ? null : reminderAt ?? this.reminderAt,
    completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'notes': notes,
    'category': category,
    'priority': priority.name,
    'createdAt': createdAt.toIso8601String(),
    if (dueAt != null) 'dueAt': dueAt!.toIso8601String(),
    'reminderOffsetsMinutes': reminderOffsetsMinutes,
    if (reminderAt != null) 'reminderAt': reminderAt!.toIso8601String(),
    if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
  };

  static WorkspaceTodo? fromJson(Object? value) {
    if (value is! Map ||
        value['id'] is! String ||
        value['title'] is! String ||
        value['createdAt'] is! String) {
      return null;
    }
    final createdAt = DateTime.tryParse(value['createdAt'] as String);
    if (createdAt == null) return null;
    final priorityName = value['priority'];
    final priority =
        TodoPriority.values
            .where((item) => item.name == priorityName)
            .firstOrNull;
    return WorkspaceTodo(
      id: value['id'] as String,
      title: value['title'] as String,
      notes: value['notes'] as String? ?? '',
      category: value['category'] as String? ?? '',
      priority: priority ?? TodoPriority.normal,
      createdAt: createdAt,
      dueAt: DateTime.tryParse(value['dueAt'] as String? ?? ''),
      reminderOffsetsMinutes:
          (value['reminderOffsetsMinutes'] as List?)
              ?.whereType<num>()
              .map((minutes) => minutes.toInt())
              .where((minutes) => minutes > 0)
              .toList() ??
          const [60, 5],
      reminderAt: DateTime.tryParse(value['reminderAt'] as String? ?? ''),
      completedAt: DateTime.tryParse(value['completedAt'] as String? ?? ''),
    );
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
