import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:quran_ai/data/models/quran_models.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static const int dailyWirdId = 101;
  static const int fridayKahfId = 102;
  static const int weeklyReviewId = 103;
  static const int testNotificationId = 999;

  static const String _channelId = 'quran_ai_reminders';
  static const String _channelName = 'تذكيرات الورد والأهداف';
  static const String _channelDescription =
      'إشعارات ذكية للتذكير بالورد اليومي وسورة الكهف والمراجعة الأسبوعية.';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _initialized = true;
      return;
    }

    try {
      tz_data.initializeTimeZones();
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService init failed: $e');
    }
  }

  Future<bool> requestPermissions() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return false;
    await initialize();
    try {
      if (Platform.isAndroid) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? true;
      }
      if (Platform.isIOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            true;
      }
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
    }
    return false;
  }

  NotificationDetails _details() {
    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDescription,
      importance: Importance.high,
      priority: Priority.high,
    );
    const darwinDetails = DarwinNotificationDetails();
    return const NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );
  }

  Future<void> showTestNotification() async {
    await initialize();
    if (!_initialized || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return;
    }
    try {
      await _plugin.show(
        id: testNotificationId,
        title: 'Quran AI • إشعار تجريبي',
        body: 'التذكيرات الذكية تعمل بنجاح. بارك الله في وردك اليومي!',
        notificationDetails: _details(),
      );
    } catch (e) {
      debugPrint('Test notification failed: $e');
    }
  }

  Future<void> syncGoalReminders({
    required ReminderSettings settings,
    required bool dailyGoalMetToday,
    required int currentStreak,
    required int mistakesCount,
    required bool hasKahfGoal,
  }) async {
    await initialize();
    if (!_initialized || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      return;
    }

    try {
      // 1. Daily Wird reminder (skips today if daily goal already completed)
      await _plugin.cancel(id: dailyWirdId);
      if (settings.dailyEnabled) {
        final scheduled = _nextDailyTime(
          settings.dailyHour,
          settings.dailyMinute,
          skipToday: dailyGoalMetToday,
        );
        final body = currentStreak > 0
            ? 'لا تدع سلسلتك ($currentStreak يوم) تنقطع! خصّص بضع دقائق لوردك الآن.'
            : 'حان وقت وردك اليومي من كتاب الله. ابدأ ببضع آيات.';
        await _plugin.zonedSchedule(
          id: dailyWirdId,
          title: 'تذكير الورد اليومي',
          body: body,
          scheduledDate: scheduled,
          notificationDetails: _details(),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      }

      // 2. Friday Surah Al-Kahf reminder
      await _plugin.cancel(id: fridayKahfId);
      if (settings.fridayKahfEnabled) {
        final scheduled = _nextWeekdayTime(
          DateTime.friday,
          settings.fridayHour,
          settings.fridayMinute,
        );
        final body = hasKahfGoal
            ? 'جمعة مباركة! حان وقت هدفك: قراءة سورة الكهف.'
            : 'جمعة مباركة! لا تنسَ قراءة سورة الكهف ونور ما بين الجمعتين.';
        await _plugin.zonedSchedule(
          id: fridayKahfId,
          title: 'سورة الكهف • يوم الجمعة',
          body: body,
          scheduledDate: scheduled,
          notificationDetails: _details(),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }

      // 3. Weekly review reminder
      await _plugin.cancel(id: weeklyReviewId);
      if (settings.weeklyReviewEnabled) {
        final scheduled = _nextWeekdayTime(
          settings.weeklyWeekday,
          settings.weeklyHour,
          settings.weeklyMinute,
        );
        final body = mistakesCount > 0
            ? 'لديك $mistakesCount كلمة في قائمة المراجعة. خصّص دقائق لتثبيتها اليوم.'
            : 'حان موعد مراجعتك الأسبوعية لتثبيت ما حفظت وقرأت.';
        await _plugin.zonedSchedule(
          id: weeklyReviewId,
          title: 'المراجعة الأسبوعية',
          body: body,
          scheduledDate: scheduled,
          notificationDetails: _details(),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } catch (e) {
      debugPrint('Failed to sync goal reminders: $e');
    }
  }

  tz.TZDateTime _nextDailyTime(
    int hour,
    int minute, {
    bool skipToday = false,
  }) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (skipToday || !scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }

  tz.TZDateTime _nextWeekdayTime(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled =
        tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    var daysToAdd = (weekday - scheduled.weekday) % 7;
    if (daysToAdd < 0) daysToAdd += 7;
    scheduled = scheduled.add(Duration(days: daysToAdd));
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 7));
    }
    return scheduled;
  }
}
