import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import 'workspace_todo.dart';

class TodoReminderService {
  TodoReminderService._();

  static final instance = TodoReminderService._();

  final _notifications = FlutterLocalNotificationsPlugin();
  final _linuxTimers = <String, Timer>{};
  final error = ValueNotifier<Object?>(null);
  bool _initialized = false;

  int _notificationId(String reminderKey) {
    var hash = 0x811c9dc5;
    for (final unit in reminderKey.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    timezone_data.initializeTimeZones();
    final localTimezone = await FlutterTimezone.getLocalTimezone();
    timezone.setLocalLocation(timezone.getLocation(localTimezone.identifier));
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        linux: LinuxInitializationSettings(defaultActionName: 'Megnyitás'),
      ),
    );
    _initialized = true;
    error.value = null;
  }

  Future<bool> synchronize(List<WorkspaceTodo> todos) async {
    final now = DateTime.now();
    final reminders = [
      for (final task in todos)
        if (!task.isComplete) ...[
          if (task.reminderAt case final reminderAt?
              when reminderAt.isAfter(now))
            _ScheduledTodoReminder(
              key: '${task.id}:notification',
              taskId: task.id,
              scheduledAt: reminderAt,
              body: task.title,
            ),
          if (task.dueAt case final dueAt?)
            for (final offset in task.reminderOffsetsMinutes)
              if (dueAt.subtract(Duration(minutes: offset)).isAfter(now))
                _ScheduledTodoReminder(
                  key: '${task.id}:due:$offset',
                  taskId: task.id,
                  scheduledAt: dueAt.subtract(Duration(minutes: offset)),
                  body: '${task.title} · ${_offsetLabel(offset)} a határidőig',
                ),
        ],
    ];
    if (reminders.isEmpty && !_initialized) return true;
    if (!_initialized) await initialize();

    if (Platform.isAndroid) {
      final android =
          _notifications
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      final permitted = await android?.requestNotificationsPermission();
      if (permitted == false) return false;
      await _notifications.cancelAllPendingNotifications();
      for (final reminder in reminders) {
        await _notifications.zonedSchedule(
          id: _notificationId(reminder.key),
          title: 'Feladat értesítés',
          body: reminder.body,
          scheduledDate: timezone.TZDateTime.from(
            reminder.scheduledAt,
            timezone.local,
          ),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'd_todo_reminders',
              'TODO emlékeztetők',
              channelDescription: 'Emlékeztetők a D feladataihoz.',
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: reminder.taskId,
        );
      }
    } else if (Platform.isLinux) {
      for (final timer in _linuxTimers.values) {
        timer.cancel();
      }
      _linuxTimers.clear();
      for (final reminder in reminders) {
        final id = _notificationId(reminder.key);
        _linuxTimers[reminder.key] = Timer(
          reminder.scheduledAt.difference(DateTime.now()),
          () {
            unawaited(_showLinuxReminder(id, reminder.body));
          },
        );
      }
    }
    error.value = null;
    return true;
  }

  Future<void> _showLinuxReminder(int id, String title) async {
    try {
      await _notifications.show(
        id: id,
        title: 'Feladat értesítés',
        body: title,
        notificationDetails: const NotificationDetails(
          linux: LinuxNotificationDetails(
            urgency: LinuxNotificationUrgency.normal,
          ),
        ),
      );
    } catch (exception) {
      error.value = exception;
    }
  }

  void dispose() {
    for (final timer in _linuxTimers.values) {
      timer.cancel();
    }
    _linuxTimers.clear();
    error.dispose();
  }
}

class _ScheduledTodoReminder {
  const _ScheduledTodoReminder({
    required this.key,
    required this.taskId,
    required this.scheduledAt,
    required this.body,
  });

  final String key;
  final String taskId;
  final DateTime scheduledAt;
  final String body;
}

String _offsetLabel(int minutes) {
  if (minutes % 1440 == 0) {
    return '${minutes ~/ 1440} nappal';
  }
  if (minutes % 60 == 0) {
    return '${minutes ~/ 60} órával';
  }
  return '$minutes perccel';
}
