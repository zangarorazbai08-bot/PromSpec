import 'dart:js_interop';

@JS('SpeechSynthesisUtterance')
extension type _Utterance._(JSObject _) implements JSObject {
  external factory _Utterance(String text);
  external set lang(String value);
}

@JS('speechSynthesis.speak')
external void _speak(_Utterance utterance);

void speakAgendaReminder(String message) {
  try {
    _speak(_Utterance(message)..lang = 'kk-KZ');
  } catch (_) {
    // The reminder details remain visible if speech synthesis is unavailable.
  }
}
