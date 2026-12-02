import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

void Function({required bool cancel}) startAgendaDictation(
  void Function(String) onText,
  void Function(String?) onEnd,
) => throw UnsupportedError('Browser speech recognition unavailable');

const _channel = MethodChannel('stroy/reminder_calls');
Future<bool> playAgendaAudio(String wav) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    return await _channel.invokeMethod<bool>('playWav', wav) ?? false;
  } catch (_) {
    return false;
  }
}

Future<bool> speakAgendaReminder(String message) async {
  if (defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    return await _channel.invokeMethod<bool>('speak', message) ?? false;
  } catch (_) {
    return false;
  }
}

Future<void> stopAgendaVoice() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await _channel.invokeMethod<void>('stopSpeaking');
  } catch (_) {}
}
