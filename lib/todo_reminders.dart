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
  final _linuxTimers = <int, Timer>{};
  final error = ValueNotifier<Object?>(null);
  bool _initialized = false;

  int _notificationId(String taskId) {
    var hash = 0x811c9dc5;
    for (final unit in taskId.codeUnits) {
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
    final reminders =
        todos
            .where(
              (task) =>
                  !task.isComplete &&
                  task.reminderAt != null &&
                  task.reminderAt!.isAfter(DateTime.now()),
            )
            .toList();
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
      for (final task in reminders) {
        await _notifications.zonedSchedule(
          id: _notificationId(task.id),
          title: 'Emlékeztető',
          body: task.title,
          scheduledDate: timezone.TZDateTime.from(
            task.reminderAt!,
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
          payload: task.id,
        );
      }
    } else if (Platform.isLinux) {
      for (final timer in _linuxTimers.values) {
        timer.cancel();
      }
      _linuxTimers.clear();
      for (final task in reminders) {
        final id = _notificationId(task.id);
        _linuxTimers[id] = Timer(
          task.reminderAt!.difference(DateTime.now()),
          () {
            unawaited(_showLinuxReminder(id, task.title));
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
        title: 'Emlékeztető',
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
