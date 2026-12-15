import 'package:flutter/services.dart';

Future<void> playShortProximityAlarm() async {
  try {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.heavyImpact();
  } catch (_) {
    // Ignore audio/haptic errors on unsupported or headless environments.
  }
}
