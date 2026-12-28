import 'package:web/web.dart' as web;

web.AudioContext? _sharedAudioContext;

void _scheduleBeep(
  web.AudioContext ctx, {
  required double frequency,
  required double startTime,
  required double duration,
}) {
  final osc = ctx.createOscillator();
  final gain = ctx.createGain();
  osc.type = 'sine';
  osc.frequency.setValueAtTime(frequency, startTime);

  gain.gain.setValueAtTime(0.001, startTime);
  gain.gain.linearRampToValueAtTime(0.18, startTime + 0.02);
  gain.gain.exponentialRampToValueAtTime(0.001, startTime + duration);

  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(startTime);
  osc.stop(startTime + duration);
}

Future<void> playShortProximityAlarm() async {
  try {
    final ctx = _sharedAudioContext ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      ctx.resume();
    }
    final now = ctx.currentTime;
    _scheduleBeep(ctx, frequency: 880, startTime: now, duration: 0.14);
    _scheduleBeep(ctx, frequency: 1175, startTime: now + 0.17, duration: 0.18);
  } catch (_) {}
}

Future<void> requestAlertNotificationPermission() async {}

Future<void> showBackgroundProximityAlert({
  required String title,
  required String body,
}) async {
  await playShortProximityAlarm();
}
