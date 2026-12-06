import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Foreground service that keeps playback alive while the app is in the
/// background (Android notification; iOS uses the audio background mode).
class BackgroundAudioService {
  static void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'playora_audio_channel',
        channelName: 'Playora playback',
        channelDescription: 'Keeps playing when the app is in the background',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  static Future<void> start(String title) async {
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await updateNotification(title);
        return;
      }
      await FlutterForegroundTask.startService(
        serviceId: 1001,
        notificationTitle: 'Playora — Playing',
        notificationText: title,
      );
    } catch (e) {
      debugPrint('Background service start failed: $e');
    }
  }

  static Future<void> updateNotification(String title) async {
    try {
      await FlutterForegroundTask.updateService(
        notificationTitle: 'Playora — Playing',
        notificationText: title,
      );
    } catch (e) {
      debugPrint('Background service update failed: $e');
    }
  }

  static Future<void> stop() async {
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (e) {
      debugPrint('Background service stop failed: $e');
    }
  }

  static Future<bool> get isRunning async =>
      FlutterForegroundTask.isRunningService;
}
