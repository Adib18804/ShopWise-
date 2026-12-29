import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../models/insight_models.dart';

/// Wraps [FlutterLocalNotificationsPlugin] for ShopWise smart alerts.
///
/// Call [init] once in [main] before [runApp]. Then call
/// [showExpiryWarning] / [showStockOutWarning] from the dashboard after the
/// Smart Assistant summary loads.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialised = false;

  // ---------------------------------------------------------------------------
  // Initialisation
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    if (_initialised) return;
    tz_data.initializeTimeZones();
    try {
      final timezoneName = await const MethodChannel('shopwise/timezone')
          .invokeMethod<String>('localTimezone');
      if (timezoneName != null) {
        tz.setLocalLocation(tz.getLocation(timezoneName));
      }
    } catch (error) {
      debugPrint('Could not load device timezone; using UTC: $error');
    }

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(initSettings);

    // Request Android 13+ notification permission (no-op on older versions).
    bool? permissionGranted;
    try {
      permissionGranted = await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } on PlatformException catch (error) {
      // A second request can arrive while Android is showing the first one.
      // Notifications are optional and must never block app startup.
      debugPrint('Notification prompt could not complete: ${error.code}');
    }

    debugPrint(
      'Local notification initialization complete; '
      'Android notification permission: ${permissionGranted ?? 'not applicable'}.',
    );

    _initialised = true;
  }

  // ---------------------------------------------------------------------------
  // Alert helpers
  // ---------------------------------------------------------------------------

  /// Shows a Bangla expiry warning: "সতর্কতা: N টি পণ্যের মেয়াদ শেষ হচ্ছে!"
  Future<void> showExpiryWarning(int count) async {
    if (!_initialised || count <= 0) return;
    await _showOncePerDay(
      id: 1,
      key: 'expiry',
      title: 'সতর্কতা: মেয়াদ শেষের ঝুঁকি ⚠️',
      body: '$count টি পণ্যের মেয়াদ শেষ হচ্ছে! এখনই পদক্ষেপ নিন।',
    );
  }

  /// Shows a Bangla stock-out warning: "সতর্কতা: N টি পণ্যের স্টক শেষ হচ্ছে!"
  Future<void> showStockOutWarning(int count) async {
    if (!_initialised || count <= 0) return;
    await _showOncePerDay(
      id: 2,
      key: 'stock',
      title: 'সতর্কতা: স্টক শেষ হওয়ার ঝুঁকি 📦',
      body: '$count টি পণ্যের স্টক শেষ হতে পারে। রিস্টক করুন।',
    );
  }

  /// Schedules reminders from the last successfully loaded shop snapshot.
  /// Changes made on other devices are reflected after the next refresh.
  Future<void> syncBusinessReminders(
    SmartSummary summary, {
    required bool hasDues,
    required bool checkExpiry,
    double todaySales = 0,
    double todayDue = 0,
    int overdueBakiCount = 0,
  }) async {
    if (!_initialised || kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      const key = 'shopwise_scheduled_business_ids';
      final previous = prefs.getStringList(key) ?? const <String>[];
      for (final value in previous) {
        final id = int.tryParse(value);
        if (id != null) await _plugin.cancel(id);
      }
      await _plugin.cancel(10);
      await _plugin.cancel(11);
      await _plugin.cancel(12);
      final ids = <String>[];
      await prefs.setStringList(key, ids);
      final now = DateTime.now();
      final tomorrowAtNine = DateTime(now.year, now.month, now.day, 9);
      final firstDaily = tomorrowAtNine.isAfter(now)
          ? tomorrowAtNine
          : DateTime(now.year, now.month, now.day + 1, 9);
      {
        await _plugin.zonedSchedule(
          10,
          'ব্যবসার দৈনিক স্মরণিকা',
          _dailyReminderBody(summary, hasDues, checkExpiry),
          tz.TZDateTime.from(firstDaily, tz.local),
          const NotificationDetails(android: _androidDetails),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      }
      // 10:00 PM auto-closing daily summary notification
      final todayAtTenPm = DateTime(now.year, now.month, now.day, 22);
      final firstClosing = todayAtTenPm.isAfter(now)
          ? todayAtTenPm
          : DateTime(now.year, now.month, now.day + 1, 22);
      final closingBody = todaySales > 0 || todayDue > 0
          ? 'আজকের বিক্রি ৳${todaySales.toStringAsFixed(0)}, বাকি ৳${todayDue.toStringAsFixed(0)}। দিনশেষের হিসাব মিলিয়ে নিন।'
          : 'দিনশেষে আজকের বিক্রি, বাকি ও খরচের হিসাব মিলিয়ে নিন।';
      await _plugin.zonedSchedule(
        11,
        'রাত ১০টার ব্যবসার সামারি',
        closingBody,
        tz.TZDateTime.from(firstClosing, tz.local),
        const NotificationDetails(android: _androidDetails),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      if (overdueBakiCount > 0) {
        await _show(
          id: 12,
          title: '৭+ দিনের বকেয়া রিমাইন্ডার',
          body:
              '$overdueBakiCount জন গ্রাহকের বাকি ৭+ দিন ধরে বকেয়া আছে—WhatsApp রিমাইন্ডার পাঠান।',
        );
      }
      if (!checkExpiry) return;
      var scheduled = 0;
      for (final alert in summary.expiryAlerts) {
        for (final threshold in [30, 14, 7]) {
          if (scheduled >= 40 || alert.daysUntilExpiry <= threshold) continue;
          final day = DateTime(now.year, now.month,
              now.day + alert.daysUntilExpiry - threshold, 9);
          if (!day.isAfter(now)) continue;
          var hash = 0x811c9dc5;
          for (final unit
              in (alert.batchId + ':' + threshold.toString()).codeUnits) {
            hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
          }
          final id = 1500000000 + hash % 100000000;
          if (ids.contains(id.toString())) continue;
          // Record the id first so a later refresh can cancel an interrupted schedule.
          ids.add(id.toString());
          await prefs.setStringList(key, ids);
          await _plugin.zonedSchedule(
            id,
            'মেয়াদ যাচাই করুন',
            'একটি ব্যাচের মেয়াদ কাছাকাছি ছিল। বর্তমান স্টক দেখে নিন।',
            tz.TZDateTime.from(day, tz.local),
            const NotificationDetails(android: _androidDetails),
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
          scheduled++;
        }
      }
    } catch (error) {
      debugPrint(
          'Business reminders could not be refreshed: ' + error.toString());
    }
  }

  String _dailyReminderBody(SmartSummary summary, bool hasDues, bool checkExpiry) {
    final parts = <String>[
      if (summary.stockOutAlerts.isNotEmpty) 'কম স্টক: ' + summary.stockOutAlerts.length.toString(),
      if (checkExpiry && summary.expiryAlerts.isNotEmpty) 'মেয়াদ যাচাই: ' + summary.expiryAlerts.length.toString(),
      if (hasDues) 'বাকি আদায় যাচাই করুন',
    ];
    return parts.isEmpty
        ? 'ShopWise খুলে আজকের বিক্রি ও ব্যবসার হিসাব দেখুন।'
        : 'সর্বশেষ হিসাব অনুযায়ী ' + parts.join(' • ') + '। বর্তমান তথ্য দেখতে অ্যাপ খুলুন।';
  }

  Future<void> scheduleLibraryReturnReminder({
    required String issueId,
    required String memberName,
    required String bookName,
    required DateTime dueDate,
  }) async {
    if (!_initialised) return;
    final dueDay = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final now = DateTime.now();
    var reminderAt = dueDay.subtract(const Duration(days: 1)).add(
          const Duration(hours: 9),
        );
    // If an issue is made after that day's 9am reminder time, send the
    // one-day-before reminder shortly after creation rather than lose it.
    if (!reminderAt.isAfter(now)) {
      if (dueDay.difference(DateTime(now.year, now.month, now.day)).inDays ==
          1) {
        reminderAt = now.add(const Duration(minutes: 1));
      } else {
        return;
      }
    }

    try {
      final id = _libraryNotificationId(issueId);
      const details = NotificationDetails(android: _androidDetails);
      await _plugin.zonedSchedule(
        id,
        'বই ফেরতের সময় কাছাকাছি',
        '$memberName-এর “$bookName” বইটি আগামীকাল ফেরত দেওয়ার কথা।',
        tz.TZDateTime.from(reminderAt, tz.local),
        details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: 'library_issue:$issueId',
      );
    } catch (error) {
      debugPrint('Could not schedule book return reminder: $error');
    }
  }

  Future<void> cancelLibraryReturnReminder(String issueId) async {
    if (!_initialised) return;
    await _plugin.cancel(_libraryNotificationId(issueId));
  }

  int _libraryNotificationId(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
    }
    return 10000 + (hash % 0x3fffffff);
  }

  // ---------------------------------------------------------------------------
  // Private
  // ---------------------------------------------------------------------------

  static const AndroidNotificationDetails _androidDetails =
      AndroidNotificationDetails(
    'shopwise_alerts', // channel id
    'ShopWise সতর্কতা', // channel name
    channelDescription: 'স্টক ও মেয়াদ সংক্রান্ত সতর্কতা',
    importance: Importance.high,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
  );

  Future<void> _show({
    required int id,
    required String title,
    required String body,
  }) async {
    const details = NotificationDetails(android: _androidDetails);
    await _plugin.show(id, title, body, details);
  }

  /// Avoid repeating the same dashboard alert every time the screen refreshes.
  Future<void> _showOncePerDay({
    required int id,
    required String key,
    required String title,
    required String body,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final dayKey = '${now.year}-${now.month}-${now.day}';
    final userId = FirebaseAuth.instance.currentUser?.uid ?? 'signed_out';
    final storageKey = 'shopwise_alert_${userId}_${key}_last_day';
    if (preferences.getString(storageKey) == dayKey) return;
    await _show(id: id, title: title, body: body);
    await preferences.setString(storageKey, dayKey);
  }
}
