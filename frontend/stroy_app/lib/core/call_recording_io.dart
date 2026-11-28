import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> recordingPath(int id) async {
  final directory = await getTemporaryDirectory();
  return '${directory.path}/stroy-call-$id-${DateTime.now().microsecondsSinceEpoch}.mp4';
}

Future<String?> readRecording(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  final length = await file.length();
  if (length == 0) return null;
  if (length > 3500000) {
    throw Exception(
      'Жазба 3,5 МБ-тан үлкен. Қысқартылған аудионы қолмен қосыңыз.',
    );
  }
  return 'data:audio/mp4;base64,${base64Encode(await file.readAsBytes())}';
}

Future<void> removeRecording(String path) async {
  final file = File(path);
  if (await file.exists()) await file.delete();
}
