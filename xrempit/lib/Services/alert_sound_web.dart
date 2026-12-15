import 'package:flutter/services.dart';

Future<void> playShortProximityAlarm() async {
  try {
    await SystemSound.play(SystemSoundType.alert);
  } catch (_) {
    // Ignore audio errors when web audio is blocked or unavailable.
  }
}
