import 'dart:js_interop';

@JS('SpeechSynthesisUtterance')
extension type _Utterance._(JSObject _) implements JSObject {
  external factory _Utterance(String text);
  external set lang(String value);
  external set voice(_Voice value);
}

extension type _Voice(JSObject _) implements JSObject {
  external String get lang;
}

@JS('speechSynthesis.getVoices')
external JSArray<_Voice> _voices();
@JS('speechSynthesis.speak')
external void _speak(_Utterance utterance);
@JS('speechSynthesis.cancel')
external void _stop();

@JS('Audio')
extension type _Audio._(JSObject _) implements JSObject {
  external factory _Audio(String source);
  external JSPromise<JSAny?> play();
  external void pause();
}

_Audio? _playing;

Future<bool> playAgendaAudio(String wav) async {
  try {
    await stopAgendaVoice();
    final audio = _Audio('data:audio/wav;base64,$wav');
    _playing = audio;
    await audio.play().toDart;
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> speakAgendaReminder(String message) async {
  try {
    final voice = _voices().toDart
        .where((voice) => voice.lang.toLowerCase().startsWith('kk'))
        .firstOrNull;
    if (voice == null) return false;
    _stop();
    _speak(
      _Utterance(message)
        ..lang = 'kk-KZ'
        ..voice = voice,
    );
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> stopAgendaVoice() async {
  try {
    _playing?.pause();
    _playing = null;
    _stop();
  } catch (_) {}
}
