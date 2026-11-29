import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:timezone/timezone.dart' as tz;

import 'api.dart';

bool canUseExecutiveAssistant(Map<String, dynamic>? account) =>
    account?['role'] == 'general_director' ||
    (account?['role'] == 'director' && account?['ai_enabled'] == true);

Map<String, dynamic> stroyIceConfiguration() {
  const stun = String.fromEnvironment('STROY_STUN_URL', defaultValue: 'stun:stun.l.google.com:19302');
  const turn = String.fromEnvironment('STROY_TURN_URL');
  return {'iceServers': [
    {'urls': stun},
    if (turn.isNotEmpty) {
      'urls': turn,
      'username': const String.fromEnvironment('STROY_TURN_USERNAME'),
      'credential': const String.fromEnvironment('STROY_TURN_CREDENTIAL'),
    },
  ]};
}

class WorkspaceApi {
  static Future<dynamic> get(String path) => Api.request('/workspace/$path');
  static Future<dynamic> post(String path, Map<String, dynamic> body) =>
      Api.request(
        '/workspace/$path',
        method: 'POST',
        body: body,
        timeout: const Duration(seconds: 100),
      );
  static Future<dynamic> patch(String path, Map<String, dynamic> body) =>
      Api.request('/workspace/$path', method: 'PATCH', body: body);
}

Future<String?> pickAudio() async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['mp3', 'm4a', 'wav', 'ogg', 'aac', 'webm'],
  );
  if (files.isEmpty) return null;
  final file = files.first;
  if ((await file.length() ?? 0) > 3500000) {
    throw Exception('Аудио көлемі 3,5 МБ-тан аспауы керек.');
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty || bytes.length > 3500000) {
    throw Exception('Аудио бос немесе көлемі тым үлкен.');
  }
  final mime = switch (file.extension?.toLowerCase()) {
    'mp3' => 'mpeg',
    'm4a' => 'mp4',
    'ogg' => 'ogg',
    'aac' => 'aac',
    'webm' => 'webm',
    _ => 'wav',
  };
  return 'data:audio/$mime;base64,${base64Encode(bytes)}';
}

class AgendaNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _androidCalls = MethodChannel('stroy/reminder_calls');
  static Future<bool?>? _initialized;
  static final pendingAnswer = ValueNotifier<int?>(null);

  static bool get supported => !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static void _answered(NotificationResponse? response) {
    final payload = response?.payload;
    if (payload == null || !payload.startsWith('agenda:')) return;
    pendingAnswer.value = int.tryParse(payload.substring(7));
  }

  static Future<bool?> _initialize() => _initialized ??= _plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
    ),
    onDidReceiveNotificationResponse: _answered,
  );

  static Future<void> restoreLaunch() async {
    if (!supported) return;
    await _initialize();
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp == true) _answered(details?.notificationResponse);
    if (defaultTargetPlatform == TargetPlatform.android) {
      _androidCalls.setMethodCallHandler((call) async {
        if (call.method == 'answer') pendingAnswer.value = call.arguments as int?;
      });
      pendingAnswer.value = await _androidCalls.invokeMethod<int>('pendingAnswer') ?? pendingAnswer.value;
    }
  }

  static Future<void> cancelAll() async {
    pendingAnswer.value = null;
    if (!supported) return;
    await _initialize();
    await _plugin.cancelAll();
    if (defaultTargetPlatform == TargetPlatform.android) await _androidCalls.invokeMethod<void>('cancelAll');
  }

  static Future<bool> handlesReminder(int id) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    try { return await _androidCalls.invokeMethod<bool>('isScheduled', id) ?? false; }
    catch (_) { return false; }
  }

  static Future<bool> schedule(Map<String, dynamic> event) async {
    if (!supported) return false;
    await _initialize();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final allowed = defaultTargetPlatform == TargetPlatform.android
        ? await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission()
        : await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, sound: true);
    if (allowed == false) return false;
    if (android != null) {
      if (await android.requestExactAlarmsPermission() != true) return false;
      await android.requestFullScreenIntentPermission();
    }
    final eventTime = DateTime.parse(event['starts_at'] as String).toUtc();
    final exact = DateTime.tryParse('${event['reminder_at']}')?.toUtc();
    final time = exact ?? eventTime;
    if (!time.isAfter(DateTime.now().toUtc())) return false;
    if (android != null) {
      await _androidCalls.invokeMethod<void>('schedule', {'id': event['id'], 'at': time.millisecondsSinceEpoch});
      return true;
    }
    await _plugin.zonedSchedule(
      id: event['id'] as int,
      title: 'Stroy APP · Кездесу туралы қоңырау',
      body: 'Еске салуды тыңдау үшін жауап беріңіз.',
      payload: 'agenda:${event['id']}',
      scheduledDate: tz.TZDateTime.from(time, tz.UTC),
      notificationDetails: const NotificationDetails(
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
    return true;
  }
}

Future<void> shareTaskPdf(Map<String, dynamic> task) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/NotoSans-Regular.ttf'),
  );
  final document = pw.Document(
    author: 'Stroy APP',
    title: task['title'].toString(),
  );
  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(42),
      theme: pw.ThemeData.withFont(base: font),
      header: (_) => pw.Text(
        'STROY APP / ТАПСЫРМА № ${task['id']}',
        style: const pw.TextStyle(color: PdfColors.blueGrey700),
      ),
      build: (_) => [
        pw.SizedBox(height: 16),
        pw.Text('${task['title']}', style: const pw.TextStyle(fontSize: 22)),
        pw.SizedBox(height: 12),
        pw.Text(
          '${task['author_role'] == 'general_director' ? 'Гендиректордан' : 'Тапсырма беруші'}: ${task['author_name']}',
        ),
        pw.Text('Орындаушы: ${task['assignee_name']}'),
        if (task['due_at'] != null)
          pw.Text('Мерзімі: ${workspaceDate(task['due_at'])} (UTC+5)'),
        pw.Divider(),
        for (final line in '${task['details']}'.split('\n'))
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(line),
          ),
      ],
    ),
  );
  await Printing.sharePdf(
    bytes: await document.save(),
    filename: 'task-${task['id']}.pdf',
  );
}

String workspaceDate(dynamic isoDate) {
  final date = DateTime.tryParse('$isoDate')
      ?.toUtc()
      .add(const Duration(hours: 5));
  if (date == null) return '—';
  String pad(int value) => value.toString().padLeft(2, '0');
  return '${pad(date.day)}.${pad(date.month)}.${date.year} ${pad(date.hour)}:${pad(date.minute)}';
}
