import 'dart:convert';
import 'dart:js_interop';

import 'package:http/http.dart' as http;

@JS('URL.revokeObjectURL')
external void _revokeObjectUrl(JSString url);

Future<String> recordingPath(int id) async =>
    throw UnsupportedError('The browser returns a recording URL after stopping');

Future<String?> readRecording(String path) async {
  final response = await http.get(Uri.parse(path));
  final bytes = response.bodyBytes;
  if (response.statusCode != 200) throw StateError('Жазбаны оқу мүмкін болмады.');
  if (bytes.isEmpty) return null;
  if (bytes.length > 3500000) {
    throw StateError('Жазба 3,5 МБ-тан үлкен. Қысқартылған аудионы қосыңыз.');
  }
  final mimeType = response.headers['content-type']?.split(';').first;
  if (mimeType != 'audio/mp4' && mimeType != 'audio/webm') {
    throw StateError('Жазба форматы қолдау таппайды.');
  }
  return 'data:$mimeType;base64,${base64Encode(bytes)}';
}

Future<void> removeRecording(String path) async => _revokeObjectUrl(path.toJS);
