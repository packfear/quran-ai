import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:quran_ai/data/services/app_update_service.dart';

/// Foreground background service powered by `flutter_background_service`
/// so APK update downloads continue even if the app is backgrounded or closed,
/// and preserve `.part` files for HTTP Range resumption after network drops.
class UpdateBackgroundService {
  static const String notificationChannelId = 'quran_ai_update_channel';
  static const int notificationId = 991;

  static const String eventStartDownload = 'startDownload';
  static const String eventCancelDownload = 'cancelDownload';
  static const String eventProgress = 'updateProgress';
  static const String eventCompleted = 'updateCompleted';
  static const String eventError = 'updateError';

  static bool _configured = false;

  static bool get isSupported => !kIsWeb && Platform.isAndroid;

  static Future<void> initialize() async {
    if (!isSupported || _configured) return;

    const channel = AndroidNotificationChannel(
      notificationChannelId,
      'تحديثات التطبيق',
      description: 'إشعار تقدم تحميل تحديث Quran AI في الخلفية',
      importance: Importance.low,
    );
    final notificationsPlugin = FlutterLocalNotificationsPlugin();
    await notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);

    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onUpdateServiceStart,
        autoStart: false,
        autoStartOnBoot: false,
        isForegroundMode: true,
        notificationChannelId: notificationChannelId,
        initialNotificationTitle: 'Quran AI',
        initialNotificationContent: 'جاري تحضير تحميل التحديث...',
        foregroundServiceNotificationId: notificationId,
        foregroundServiceTypes: [AndroidForegroundType.dataSync],
      ),
      iosConfiguration: IosConfiguration(
        autoStart: false,
        onForeground: onUpdateServiceStart,
      ),
    );
    _configured = true;
  }

  static Future<void> startDownload(AppUpdateInfo info) async {
    if (!isSupported) {
      throw UnsupportedError('Background download service is Android-only.');
    }
    await initialize();
    final service = FlutterBackgroundService();
    final running = await service.isRunning();
    if (!running) {
      await service.startService();
      // Give the background isolate a brief moment to register listeners.
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    service.invoke(eventStartDownload, info.toJson());
  }

  static Future<void> cancelDownload() async {
    if (!isSupported) return;
    final service = FlutterBackgroundService();
    if (await service.isRunning()) {
      service.invoke(eventCancelDownload);
    }
  }

  static Stream<Map<String, dynamic>?> get onProgress =>
      FlutterBackgroundService().on(eventProgress);

  static Stream<Map<String, dynamic>?> get onCompleted =>
      FlutterBackgroundService().on(eventCompleted);

  static Stream<Map<String, dynamic>?> get onError =>
      FlutterBackgroundService().on(eventError);
}

@pragma('vm:entry-point')
void onUpdateServiceStart(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  final updateService = AppUpdateService();
  var isDownloading = false;
  var cancelRequested = false;

  Future<void> setNotification(String title, String content) async {
    if (service is AndroidServiceInstance) {
      try {
        await service.setForegroundNotificationInfo(
          title: title,
          content: content,
        );
      } catch (_) {
        // Ignore transient notification update errors.
      }
    }
  }

  service.on(UpdateBackgroundService.eventCancelDownload).listen((_) async {
    cancelRequested = true;
    if (!isDownloading) {
      service.stopSelf();
    }
  });

  service.on('stopService').listen((_) {
    cancelRequested = true;
    service.stopSelf();
  });

  service.on(UpdateBackgroundService.eventStartDownload).listen((payload) async {
    if (payload == null || isDownloading) return;
    isDownloading = true;
    cancelRequested = false;

    final info = AppUpdateInfo.fromJson(payload);
    var lastPercent = -1;
    var lastEmitTime = DateTime.fromMillisecondsSinceEpoch(0);
    var latestReceived = await updateService.getPartialDownloadBytes(info);
    var latestTotal = info.assetSizeBytes;

    await setNotification(
      'تحديث Quran AI (v${info.displayVersion})',
      latestReceived > 0
          ? 'جاري استكمال التحميل...'
          : 'جاري بدء التحميل...',
    );

    try {
      final path = await updateService.downloadUpdateApk(
        info,
        isCancelled: () => cancelRequested,
        onProgress: (progress, receivedBytes, totalBytes) {
          latestReceived = receivedBytes;
          latestTotal = totalBytes;
          final percent = (progress * 100).round();
          final now = DateTime.now();
          if (percent != lastPercent ||
              now.difference(lastEmitTime).inMilliseconds >= 500) {
            lastPercent = percent;
            lastEmitTime = now;

            final recMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            final totMb = totalBytes > 0
                ? ' / ${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                : ' MB';
            unawaited(
              setNotification(
                'جاري تحميل التحديث ($percent%)',
                '$recMb$totMb',
              ),
            );
            service.invoke(UpdateBackgroundService.eventProgress, {
              'progress': progress,
              'receivedBytes': receivedBytes,
              'totalBytes': totalBytes,
            });
          }
        },
      );

      await setNotification(
        'اكتمل تحميل التحديث',
        'اضغط داخل التطبيق للتثبيت الآن.',
      );
      service.invoke(UpdateBackgroundService.eventCompleted, {
        'path': path,
        'tagName': info.tagName,
      });
    } catch (e) {
      final partialNow = await updateService.getPartialDownloadBytes(info);
      if (partialNow > 0) latestReceived = partialNow;
      final progressNow = latestTotal > 0
          ? (latestReceived / latestTotal).clamp(0.0, 1.0)
          : 0.0;
      service.invoke(UpdateBackgroundService.eventError, {
        'error': e.toString().replaceFirst('Exception: ', ''),
        'receivedBytes': latestReceived,
        'totalBytes': latestTotal,
        'progress': progressNow,
        'cancelled': cancelRequested,
      });
    } finally {
      isDownloading = false;
      service.stopSelf();
    }
  });
}
