import 'package:flutter/services.dart';

const MethodChannel _alertSoundChannel = MethodChannel('xrempit/alert_sound');

Future<void> playShortProximityAlarm() async {
  try {
    await HapticFeedback.heavyImpact();
  } catch (_) {}
  try {
    await _alertSoundChannel.invokeMethod<void>('playAlert');
  } catch (_) {
    try {
      await SystemSound.play(SystemSoundType.alert);
    } catch (_) {}
  }
}

Future<void> requestAlertNotificationPermission() async {
  try {
    await _alertSoundChannel.invokeMethod<void>('requestNotificationPermission');
  } catch (_) {}
}

Future<void> showBackgroundProximityAlert({
  required String title,
  required String body,
}) async {
  try {
    await HapticFeedback.heavyImpact();
  } catch (_) {}
  try {
    await _alertSoundChannel.invokeMethod<void>('showProximityNotification', {
      'title': title,
      'body': body,
    });
  } catch (_) {
    await playShortProximityAlarm();
  }
}
