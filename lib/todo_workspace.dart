import 'package:flutter/material.dart';

import 'workspace_todo.dart';

class TodoWorkspace extends StatefulWidget {
  const TodoWorkspace({
    required this.tasks,
    required this.onChanged,
    super.key,
  });

  final List<WorkspaceTodo> tasks;
  final ValueChanged<List<WorkspaceTodo>> onChanged;

  @override
  State<TodoWorkspace> createState() => _TodoWorkspaceState();
}

class _TodoWorkspaceState extends State<TodoWorkspace> {
  final _search = TextEditingController();
  String _view = 'all';
  TodoPriority? _priorityFilter;
  DateTime _selectedDay = DateUtils.dateOnly(DateTime.now());
  DateTime _month = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime? first, DateTime second) =>
      first != null &&
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  List<WorkspaceTodo> get _visibleTasks {
    final query = _search.text.trim().toLowerCase();
    final tasks =
        widget.tasks.where((task) {
          if (_view == 'completed' && !task.isComplete) return false;
          if (_view != 'completed' && task.isComplete) return false;
          if (_view == 'upcoming' &&
              (task.dueAt == null ||
                  task.dueAt!.isBefore(DateUtils.dateOnly(DateTime.now())))) {
            return false;
          }
          if (_view == 'calendar' && !_isSameDay(task.dueAt, _selectedDay)) {
            return false;
          }
          if (_priorityFilter != null && task.priority != _priorityFilter) {
            return false;
          }
          if (query.isNotEmpty &&
              !'${task.title} ${task.notes} ${task.category}'
                  .toLowerCase()
                  .contains(query)) {
            return false;
          }
          return true;
        }).toList();
    tasks.sort((a, b) {
      final priority = b.priority.index.compareTo(a.priority.index);
      if (priority != 0) return priority;
      final first = a.dueAt ?? DateTime(9999);
      final second = b.dueAt ?? DateTime(9999);
      return first.compareTo(second);
    });
    return tasks;
  }

  Future<void> _createTask() async {
    final task = await showDialog<WorkspaceTodo>(
      context: context,
      builder:
          (context) => TodoEditDialog(
            initialDueAt: _view == 'calendar' ? _selectedDay : null,
          ),
    );
    if (task == null) return;
    widget.onChanged([...widget.tasks, task]);
  }

  Future<void> _editTask(WorkspaceTodo task) async {
    final updated = await showDialog<WorkspaceTodo>(
      context: context,
      builder: (context) => TodoEditDialog(task: task),
    );
    if (updated == null) return;
    widget.onChanged([
      for (final item in widget.tasks) item.id == task.id ? updated : item,
    ]);
  }

  void _toggleTask(WorkspaceTodo task, bool complete) {
    widget.onChanged([
      for (final item in widget.tasks)
        if (item.id == task.id)
          item.copyWith(
            completedAt: complete ? DateTime.now() : null,
            clearCompletedAt: !complete,
          )
        else
          item,
    ]);
  }

  void _deleteTask(WorkspaceTodo task) {
    widget.onChanged(widget.tasks.where((item) => item.id != task.id).toList());
  }

  void _setView(String view) => setState(() => _view = view);

  String get _viewTitle => switch (_view) {
    'all' => 'Összes',
    'upcoming' => 'Közelgő',
    'completed' => 'Kész',
    'calendar' => 'Naptár',
    _ => 'Összes',
  };

  int _count(String view) =>
      widget.tasks.where((task) {
        if (view == 'completed') return task.isComplete;
        if (task.isComplete) return false;
        if (view == 'all') return true;
        if (view == 'upcoming') {
          return task.dueAt != null &&
              !task.dueAt!.isBefore(DateUtils.dateOnly(DateTime.now()));
        }
        return false;
      }).length;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 620;
      final palette = Theme.of(context).colorScheme;
      return Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(compact ? 14 : 22, 16, 16, 12),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: palette.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.task_alt_rounded,
                    color: palette.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TODO',
                        style: TextStyle(
                          color: palette.onSurface,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      Text(
                        '${widget.tasks.where((task) => !task.isComplete).length} nyitott feladat',
                        style: TextStyle(
                          color: palette.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: _createTask,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(compact ? 'Új' : 'Új feladat'),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: palette.outlineVariant),
          Expanded(
            child: Row(
              children: [
                if (!compact) SizedBox(width: 156, child: _navigation(palette)),
                if (!compact)
                  VerticalDivider(width: 1, color: palette.outlineVariant),
                Expanded(
                  child: Column(
                    children: [
                      if (compact)
                        SizedBox(
                          height: 48,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            children: [
                              for (final entry in _views)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text(entry.$2),
                                    selected: _view == entry.$1,
                                    onSelected: (_) => _setView(entry.$1),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      Expanded(
                        child:
                            _view == 'calendar'
                                ? _calendar(palette)
                                : _taskList(palette, compact),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );

  static const _views = <(String, String, IconData)>[
    ('all', 'Összes', Icons.list_alt_rounded),
    ('upcoming', 'Közelgő', Icons.upcoming_outlined),
    ('calendar', 'Naptár', Icons.calendar_month_outlined),
    ('completed', 'Kész', Icons.check_circle_outline_rounded),
  ];

  Widget _navigation(ColorScheme palette) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 14, 8, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in _views)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: _TodoNavItem(
              label: entry.$2,
              icon: entry.$3,
              count: entry.$1 == 'calendar' ? null : _count(entry.$1),
              selected: _view == entry.$1,
              colorScheme: palette,
              onTap: () => _setView(entry.$1),
            ),
          ),
        const Spacer(),
        Text(
          'D WORKSPACE',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.onSurfaceVariant.withValues(alpha: .6),
            fontSize: 8,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.3,
          ),
        ),
      ],
    ),
  );

  Widget _taskList(ColorScheme palette, bool compact) {
    final tasks = _visibleTasks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(compact ? 14 : 22, 15, 16, 9),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _viewTitle,
                  style: TextStyle(
                    color: palette.onSurface,
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -.6,
                  ),
                ),
              ),
              SizedBox(
                width: compact ? 145 : 190,
                height: 36,
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 11),
                  decoration: InputDecoration(
                    hintText: 'Keresés',
                    prefixIcon: const Icon(Icons.search_rounded, size: 16),
                    prefixIconConstraints: const BoxConstraints(minWidth: 34),
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                    filled: true,
                    fillColor: palette.surfaceContainerHighest.withValues(
                      alpha: .55,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              PopupMenuButton<TodoPriority?>(
                tooltip: 'Prioritás szűrése',
                initialValue: _priorityFilter,
                onSelected: (value) => setState(() => _priorityFilter = value),
                itemBuilder:
                    (context) => [
                      const PopupMenuItem(
                        value: null,
                        child: Text('Minden prioritás'),
                      ),
                      for (final priority in TodoPriority.values)
                        PopupMenuItem(
                          value: priority,
                          child: Text(_priorityName(priority)),
                        ),
                    ],
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color:
                        _priorityFilter == null
                            ? palette.surfaceContainerHighest.withValues(
                              alpha: .55,
                            )
                            : palette.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.tune_rounded,
                    size: 17,
                    color:
                        _priorityFilter == null
                            ? palette.onSurfaceVariant
                            : palette.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_priorityFilter != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                label: Text(
                  _priorityName(_priorityFilter!),
                  style: const TextStyle(fontSize: 10),
                ),
                onDeleted: () => setState(() => _priorityFilter = null),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
        Expanded(
          child:
              tasks.isEmpty
                  ? _emptyState(palette)
                  : ListView.separated(
                    padding: EdgeInsets.fromLTRB(compact ? 12 : 22, 4, 16, 28),
                    itemCount: tasks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 7),
                    itemBuilder: (context, index) {
                      final task = tasks[index];
                      return _TodoTaskCard(
                        task: task,
                        palette: palette,
                        onTap: () => _editTask(task),
                        onToggle: (value) => _toggleTask(task, value),
                        onEdit: () => _editTask(task),
                        onDelete: () => _deleteTask(task),
                      );
                    },
                  ),
        ),
      ],
    );
  }

  Widget _calendar(ColorScheme palette) {
    final firstOfMonth = DateTime(_month.year, _month.month);
    final startOffset = firstOfMonth.weekday - DateTime.monday;
    final gridStart = firstOfMonth.subtract(Duration(days: startOffset));
    final monthTasks = widget.tasks.where(
      (task) => !task.isComplete && task.dueAt != null,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_monthNames[_month.month - 1]} ${_month.year}',
                  style: TextStyle(
                    color: palette.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Előző hónap',
                onPressed:
                    () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
                    ),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Következő hónap',
                onPressed:
                    () => setState(
                      () => _month = DateTime(_month.year, _month.month + 1),
                    ),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            children: [
              Row(
                children: [
                  for (final day in _weekdays)
                    Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: TextStyle(
                            color: palette.onSurfaceVariant,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              for (var week = 0; week < 6; week++)
                Row(
                  children: [
                    for (var weekday = 0; weekday < 7; weekday++)
                      Builder(
                        builder: (context) {
                          final date = gridStart.add(
                            Duration(days: week * 7 + weekday),
                          );
                          final dayTasks =
                              monthTasks
                                  .where((task) => _isSameDay(task.dueAt, date))
                                  .toList();
                          return Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(11),
                              onTap:
                                  () => setState(
                                    () =>
                                        _selectedDay = DateUtils.dateOnly(date),
                                  ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                margin: const EdgeInsets.all(2),
                                height: 38,
                                decoration: BoxDecoration(
                                  color:
                                      _isSameDay(date, _selectedDay)
                                          ? palette.primaryContainer
                                          : Colors.transparent,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '${date.day}',
                                      style: TextStyle(
                                        color:
                                            date.month != _month.month
                                                ? palette.onSurfaceVariant
                                                    .withValues(alpha: .42)
                                                : _isSameDay(date, _selectedDay)
                                                ? palette.primary
                                                : palette.onSurface,
                                        fontSize: 10,
                                        fontWeight:
                                            _isSameDay(date, DateTime.now())
                                                ? FontWeight.w700
                                                : FontWeight.w400,
                                      ),
                                    ),
                                    if (dayTasks.isNotEmpty)
                                      Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: palette.primary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
            ],
          ),
        ),
        Divider(height: 18, color: palette.outlineVariant),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 5),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${_selectedDay.day}. ${_monthNames[_selectedDay.month - 1]}',
                  style: TextStyle(
                    color: palette.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _createTask,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Feladat'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              final selectedTasks =
                  widget.tasks
                      .where(
                        (task) =>
                            !task.isComplete &&
                            _isSameDay(task.dueAt, _selectedDay),
                      )
                      .toList()
                    ..sort((a, b) {
                      final priority = b.priority.index.compareTo(
                        a.priority.index,
                      );
                      if (priority != 0) return priority;
                      return (a.dueAt ?? DateTime(9999)).compareTo(
                        b.dueAt ?? DateTime(9999),
                      );
                    });
              return selectedTasks.isEmpty
                  ? _emptyState(palette)
                  : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                    itemCount: selectedTasks.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 7),
                    itemBuilder: (context, index) {
                      final task = selectedTasks[index];
                      return _TodoTaskCard(
                        task: task,
                        palette: palette,
                        onTap: () => _editTask(task),
                        onToggle: (value) => _toggleTask(task, value),
                        onEdit: () => _editTask(task),
                        onDelete: () => _deleteTask(task),
                      );
                    },
                  );
            },
          ),
        ),
      ],
    );
  }

  Widget _emptyState(ColorScheme palette) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _view == 'completed'
              ? Icons.done_all_rounded
              : _view == 'calendar'
              ? Icons.event_available_rounded
              : Icons.check_circle_outline_rounded,
          size: 34,
          color: palette.primary.withValues(alpha: .55),
        ),
        const SizedBox(height: 9),
        Text(
          _search.text.isNotEmpty
              ? 'Nincs találat'
              : _view == 'completed'
              ? 'Még nincs kész feladat'
              : _view == 'calendar'
              ? 'Nincs feladat erre a napra'
              : 'Minden rendben. Nincs feladat.',
          style: TextStyle(color: palette.onSurfaceVariant, fontSize: 11),
        ),
        if (_view != 'completed' && _view != 'calendar' && _search.text.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextButton.icon(
              onPressed: _createTask,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Feladat hozzáadása'),
            ),
          ),
      ],
    ),
  );

  static const _weekdays = ['H', 'K', 'Sze', 'Cs', 'P', 'Szo', 'V'];
  static const _monthNames = [
    'január',
    'február',
    'március',
    'április',
    'május',
    'június',
    'július',
    'augusztus',
    'szeptember',
    'október',
    'november',
    'december',
  ];
}

class _TodoNavItem extends StatelessWidget {
  const _TodoNavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.colorScheme,
    required this.onTap,
    this.count,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final ColorScheme colorScheme;
  final VoidCallback onTap;
  final int? count;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? colorScheme.primaryContainer : Colors.transparent,
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color:
                  selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? colorScheme.primary : colorScheme.onSurface,
                  fontSize: 10,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (count != null)
              Text(
                '$count',
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 9,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _TodoTaskCard extends StatelessWidget {
  const _TodoTaskCard({
    required this.task,
    required this.palette,
    required this.onTap,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  final WorkspaceTodo task;
  final ColorScheme palette;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final priorityColor = switch (task.priority) {
      TodoPriority.low => palette.tertiary,
      TodoPriority.normal => palette.outline,
      TodoPriority.high => palette.primary,
      TodoPriority.urgent => palette.error,
    };
    final due = task.dueAt;
    final overdue =
        !task.isComplete && due != null && due.isBefore(DateTime.now());
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 9, 5, 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: palette.outlineVariant.withValues(alpha: .65),
            ),
          ),
          child: Row(
            children: [
              Checkbox(
                value: task.isComplete,
                onChanged: (value) => onToggle(value ?? false),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              Container(
                width: 3,
                height: 34,
                decoration: BoxDecoration(
                  color: priorityColor.withValues(alpha: .8),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.onSurface,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        decoration:
                            task.isComplete ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (task.notes.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        task.notes,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.onSurfaceVariant,
                          fontSize: 9,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 9,
                      runSpacing: 4,
                      children: [
                        if (due != null)
                          _TodoMeta(
                            icon:
                                overdue
                                    ? Icons.error_outline_rounded
                                    : Icons.event_outlined,
                            text: _formatDue(due),
                            color:
                                overdue
                                    ? palette.error
                                    : palette.onSurfaceVariant,
                          ),
                        if (task.reminderAt != null)
                          _TodoMeta(
                            icon: Icons.notifications_none_rounded,
                            text: _formatTime(task.reminderAt!),
                            color: palette.onSurfaceVariant,
                          ),
                        if (task.category.isNotEmpty)
                          _TodoMeta(
                            icon: Icons.sell_outlined,
                            text: task.category,
                            color: palette.onSurfaceVariant,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Feladat műveletei',
                onSelected: (action) {
                  if (action == 'edit') onEdit();
                  if (action == 'delete') onDelete();
                },
                itemBuilder:
                    (context) => const [
                      PopupMenuItem(value: 'edit', child: Text('Szerkesztés')),
                      PopupMenuItem(value: 'delete', child: Text('Törlés')),
                    ],
                icon: Icon(
                  Icons.more_horiz_rounded,
                  size: 17,
                  color: palette.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodoMeta extends StatelessWidget {
  const _TodoMeta({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 11, color: color),
      const SizedBox(width: 3),
      Text(text, style: TextStyle(color: color, fontSize: 9)),
    ],
  );
}

class TodoEditDialog extends StatefulWidget {
  const TodoEditDialog({this.task, this.initialDueAt, super.key});

  final WorkspaceTodo? task;
  final DateTime? initialDueAt;

  @override
  State<TodoEditDialog> createState() => _TodoEditDialogState();
}

class _TodoEditDialogState extends State<TodoEditDialog> {
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late final TextEditingController _category;
  late TodoPriority _priority;
  late DateTime? _dueAt;
  late List<int> _reminderOffsetsMinutes;
  late DateTime? _reminderAt;
  bool _hasDueDate = false;
  bool _hasReminder = false;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _title = TextEditingController(text: task?.title ?? '');
    _notes = TextEditingController(text: task?.notes ?? '');
    _category = TextEditingController(text: task?.category ?? '');
    _priority = task?.priority ?? TodoPriority.normal;
    _dueAt = task?.dueAt ?? widget.initialDueAt;
    _reminderOffsetsMinutes = List.of(
      task?.reminderOffsetsMinutes ?? const [60, 5],
    );
    _reminderAt = task?.reminderAt;
    _hasDueDate = _dueAt != null;
    _hasReminder = _reminderAt != null;
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _category.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _dueAt ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Határidő',
    );
    if (selected == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _dueAt != null && (_dueAt!.hour != 0 || _dueAt!.minute != 0)
            ? _dueAt!
            : DateTime(selected.year, selected.month, selected.day, 17),
      ),
      helpText: 'Határidő időpontja',
    );
    if (time == null) return;
    setState(() {
      _dueAt = DateTime(
        selected.year,
        selected.month,
        selected.day,
        time.hour,
        time.minute,
      );
      _hasDueDate = true;
    });
  }

  Future<void> _pickReminder() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _reminderAt ?? _dueAt ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Értesítés napja',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _reminderAt ?? _dueAt ?? DateTime.now(),
      ),
      helpText: 'Értesítés időpontja',
    );
    if (time == null) return;
    setState(() {
      _reminderAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
      _hasReminder = true;
    });
  }

  void _save() {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    final old = widget.task;
    Navigator.of(context).pop(
      WorkspaceTodo(
        id: old?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: title,
        notes: _notes.text.trim(),
        category: _category.text.trim(),
        priority: _priority,
        createdAt: old?.createdAt ?? DateTime.now(),
        dueAt: _hasDueDate ? _dueAt : null,
        reminderOffsetsMinutes: _reminderOffsetsMinutes,
        reminderAt: _hasReminder ? _reminderAt : null,
        completedAt: old?.completedAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500, maxHeight: 700),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.task == null
                          ? 'Új feladat'
                          : 'Feladat szerkesztése',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Bezárás',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                autofocus: true,
                maxLength: 140,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Feladat',
                  hintText: 'Mi a következő lépés?',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _notes,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Jegyzet',
                  hintText: 'Részletek, linkek, kontextus',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<TodoPriority>(
                initialValue: _priority,
                decoration: const InputDecoration(labelText: 'Prioritás'),
                items: [
                  for (final priority in TodoPriority.values)
                    DropdownMenuItem(
                      value: priority,
                      child: Row(
                        children: [
                          Icon(
                            Icons.flag_rounded,
                            size: 16,
                            color: switch (priority) {
                              TodoPriority.low => palette.tertiary,
                              TodoPriority.normal => palette.outline,
                              TodoPriority.high => palette.primary,
                              TodoPriority.urgent => palette.error,
                            },
                          ),
                          const SizedBox(width: 8),
                          Text(_priorityName(priority)),
                        ],
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _priority = value);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _category,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Lista / kategória',
                  hintText: 'Például: Személyes, Munka',
                  prefixIcon: Icon(Icons.sell_outlined),
                ),
              ),
              const SizedBox(height: 12),
              _TodoDateSetting(
                icon: Icons.event_outlined,
                title: 'Határidő',
                subtitle:
                    _hasDueDate && _dueAt != null
                        ? _formatDue(_dueAt!)
                        : 'Nincs határidő',
                selected: _hasDueDate,
                onTap: _pickDueDate,
                onClear:
                    _hasDueDate
                        ? () => setState(() {
                          _hasDueDate = false;
                          _dueAt = null;
                        })
                        : null,
              ),
              if (_hasDueDate) ...[
                const SizedBox(height: 8),
                Text(
                  'Értesítések a határidő előtt',
                  style: TextStyle(
                    color: palette.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 0,
                  children: [
                    for (final option in const [
                      (1440, '1 nap'),
                      (60, '1 óra'),
                      (30, '30 perc'),
                      (15, '15 perc'),
                      (5, '5 perc'),
                    ])
                      FilterChip(
                        label: Text(option.$2),
                        selected: _reminderOffsetsMinutes.contains(option.$1),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _reminderOffsetsMinutes.add(option.$1);
                            } else {
                              _reminderOffsetsMinutes.remove(option.$1);
                            }
                          });
                        },
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 6),
              _TodoDateSetting(
                icon: Icons.notifications_active_outlined,
                title: 'Értesítés',
                subtitle:
                    _hasReminder && _reminderAt != null
                        ? '${_formatDue(_reminderAt!)} · ${_formatTime(_reminderAt!)}'
                        : 'Értesítést küld a megadott időpontban',
                selected: _hasReminder,
                onTap: _pickReminder,
                onClear:
                    _hasReminder
                        ? () => setState(() => _hasReminder = false)
                        : null,
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Mégse'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _title.text.trim().isEmpty ? null : _save,
                    child: const Text('Mentés'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TodoDateSetting extends StatelessWidget {
  const _TodoDateSetting({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).colorScheme;
    return Material(
      color: palette.surfaceContainerHighest.withValues(alpha: .4),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? palette.primary : palette.onSurfaceVariant,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: palette.onSurfaceVariant,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  tooltip: 'Eltávolítás',
                  onPressed: onClear,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: palette.onSurfaceVariant,
                  ),
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  color: palette.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _priorityName(TodoPriority priority) => switch (priority) {
  TodoPriority.low => 'Alacsony',
  TodoPriority.normal => 'Normál',
  TodoPriority.high => 'Magas',
  TodoPriority.urgent => 'Sürgős',
};

String _formatDue(DateTime date) {
  final now = DateTime.now();
  if (DateUtils.isSameDay(date, now)) return 'Ma';
  if (DateUtils.isSameDay(date, now.add(const Duration(days: 1)))) {
    return 'Holnap';
  }
  return '${date.year}. ${date.month.toString().padLeft(2, '0')}. ${date.day.toString().padLeft(2, '0')}.';
}

String _formatTime(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
