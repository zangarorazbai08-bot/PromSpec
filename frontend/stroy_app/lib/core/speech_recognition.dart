import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

// Android browsers can return successive versions of the entire utterance.
// Keep the latest version so earlier guesses are not appended to it.
final speechRecognitionOptions = [
  if (kIsWeb && defaultTargetPlatform == TargetPlatform.android)
    SpeechToText.webDoNotAggregate,
];
