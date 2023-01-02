import 'package:flutter_foreground_task/flutter_foreground_task.dart';

class BackgroundAudioService {
  static void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'encore_audio_channel',
        channelName: 'Encore Audio Playback',
        channelDescription: 'Keeps audio playing when screen is off',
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
    await FlutterForegroundTask.startService(
      serviceId: 1001,
      notificationTitle: 'Encore — Playing',
      notificationText: title,
    );
  }

  static Future<void> updateNotification(String title) async {
    await FlutterForegroundTask.updateService(
      notificationTitle: 'Encore — Playing',
      notificationText: title,
    );
  }

  static Future<void> stop() async {
    await FlutterForegroundTask.stopService();
  }

  static Future<bool> get isRunning async =>
      FlutterForegroundTask.isRunningService;
}
