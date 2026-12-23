import 'package:flutter/services.dart';

Future<void> playShortProximityAlarm() async {
  try {
    await SystemSound.play(SystemSoundType.alert);
  } catch (_) {}
}
