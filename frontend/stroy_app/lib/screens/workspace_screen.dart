import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'warehouse_request_screens.dart';

import '../core/warehouse_fields.dart';
import '../core/speech_recognition.dart';
import '../core/workspace.dart';
import '../providers/auth_provider.dart';
import 'workspace_call_screen.dart';
import 'executive_meeting_screen.dart';
import 'agenda_conversation_screen.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key, this.openAgenda = false, this.openCalls = false});

  final bool openAgenda;
  final bool openCalls;

  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  List<Map<String, dynamic>> _tasks = [], _events = [], _calls = [];
  List<Map<String, dynamic>> _notices = [];
  String? _error;
  bool _loading = true;
  bool _refreshingCallHistory = false;
  int _tab = 0;
  Timer? _callHistoryTimer;

  Map<String, dynamic>? get _account => context.read<AuthProvider>().user;
  bool get _assistant => canUseExecutiveAssistant(_account);
  bool get _manager =>
      ['general_director', 'director', 'foreman'].contains(_account?['role']);

  @override
  void initState() {
    super.initState();
    if (widget.openAgenda && _assistant) _tab = 1;
    if (widget.openCalls && _assistant) _tab = 2;
    _load();
    if (_assistant) {
      _callHistoryTimer = Timer.periodic(
        const Duration(seconds: 12),
        (_) => _refreshCallHistory(),
      );
    }
  }

  Future<void> _refreshCallHistory() async {
    if (_tab != 2 || _loading || _refreshingCallHistory || !_assistant) return;
    _refreshingCallHistory = true;
    try {
      final reply = await WorkspaceApi.get('calls/history');
      if (mounted && !_loading) setState(() => _calls = records(reply['calls']));
    } catch (error) {
      debugPrint('Call history refresh: ${displayError(error)}');
    } finally {
      _refreshingCallHistory = false;
    }
  }

  @override
  void dispose() {
    _callHistoryTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _loading = true;
    });
    try {
      final reply = await Future.wait([
        WorkspaceApi.get('tasks'),
        WorkspaceApi.get('notices'),
        if (_assistant) WorkspaceApi.get('agenda'),
        if (_assistant) WorkspaceApi.get('calls/history'),
      ]);
      if (!mounted) return;
      setState(() {
        _tasks = records(reply[0]['tasks']);
        _notices = records(reply[1]['notices']);
        if (_assistant) {
          _events = records(reply[2]['events']);
          _calls = records(reply[3]['calls']);
        }
      });
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _composer(bool agenda, {int? callId, int? recipient}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => WorkspaceComposer(
          agenda: agenda,
          ai: _assistant,
          callId: callId,
          recipient: recipient,
        ),
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _openTask(Map<String, dynamic> task) async {
    final assigned = task['assignee_id'] == _account?['id'];
    if (assigned && task['read_at'] == null) {
      try {
        await WorkspaceApi.patch('tasks/${task['id']}', {});
      } catch (error) {
        if (mounted) _notice(displayError(error));
      }
    }
    if (!mounted) return;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${task['title']}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(
                task['author_role'] == 'general_director'
                    ? 'Гендиректордан · ${task['author_name']}'
                    : 'Кімнен · ${task['author_name']}',
              ),
              Text('Орындаушы · ${task['assignee_name']}'),
              if (task['due_at'] != null)
                Text('Мерзім · ${workspaceDate(task['due_at'])}'),
              const SizedBox(height: 16),
              SelectableText('${task['details']}'),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context, 'pdf'),
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('PDF'),
                  ),
                  if (assigned && task['status'] == 'new')
                    FilledButton(
                      onPressed: () => Navigator.pop(context, 'in_progress'),
                      child: const Text('Жұмысқа алдым'),
                    ),
                  if (assigned && task['status'] != 'done')
                    FilledButton(
                      onPressed: () => Navigator.pop(context, 'done'),
                      child: const Text('Орындалды'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    try {
      if (action == 'pdf') {
        await shareTaskPdf(task);
      } else if (action != null) {
        await WorkspaceApi.patch('tasks/${task['id']}', {'status': action});
      }
    } catch (error) {
      if (mounted) _notice(displayError(error));
    }
    if (mounted) await _load();
  }

  Future<void> _openNotice(Map<String, dynamic> notice) async {
    final role = _account?['role']?.toString() ?? '';
    try {
      await WorkspaceApi.patch('notices/${notice['id']}', {});
      if (!mounted) return;
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => WarehouseRequestDetails(
            id: notice['request_id'] as int,
            role: role,
          ),
        ),
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted) _notice(displayError(error));
    }
  }

  void _notice(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _newCall() async {
    try {
      final contacts = records((await WorkspaceApi.get('contacts'))['contacts'])
          .where(
            (person) =>
                person['role'] == 'general_director' ||
                (person['role'] == 'director' && person['ai_enabled'] == true),
          )
          .toList();
      if (!mounted) return;
      if (contacts.isEmpty) {
        _notice('Қолжетімді басшы табылмады.');
        return;
      }
      var selected = contacts.first['id'] as int;
      var consent = false;
      final selection = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, refresh) => AlertDialog(
            title: const Text('Қоңырау шалу'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Кімге'),
                  items: [
                    for (final person in contacts)
                      DropdownMenuItem(
                        value: person['id'] as int,
                        child: Text('${person['full_name']}'),
                      ),
                  ],
                  onChanged: (id) => refresh(() => selected = id!),
                ),
                SwitchListTile(
                  value: consent,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Жиналысты жазып, AI құжат дайындауына келісемін'),
                  subtitle: const Text(
                    'Жазба екінші адам да келіскенде қосылады.',
                  ),
                  onChanged: (value) => refresh(() => consent = value),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Бас тарту'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, {
                  'callee_id': selected,
                  'consent': consent,
                  'auto_tasks': consent,
                }),
                child: const Text('Қоңырау'),
              ),
            ],
          ),
        ),
      );
      if (selection == null || !mounted) return;
      final response = await WorkspaceApi.post('calls', selection);
      if (!mounted) return;
      final call = Map<String, dynamic>.from(response['call'] as Map);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => WorkspaceCallScreen(call: call, caller: true),
        ),
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted) _notice(displayError(error));
    }
  }

  Future<void> _groupCall() async {
    final userId = _account?['id'] as int?;
    if (userId == null) return;
    final recording = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.groups_2_outlined),
        title: const Text('Барлық директорларға қоңырау шалу'),
        content: const Text('AI рұқсаты бар директорларға шақыру түседі. Жазбаға келіскендер ғана жазылатын жиналысқа қосылады. AI әр қатысушының өз тапсырмасын жеке жібереді.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Бас тарту')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Жазбасыз')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Жазбамен бастау')),
        ],
      ),
    );
    if (recording == null || !mounted) return;
    try {
      final response = await WorkspaceApi.post('meetings', {'recording': recording});
      if (!mounted) return;
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => ExecutiveMeetingScreen(room: Map<String,dynamic>.from(response['room'] as Map), userId: userId),
      ));
      if (mounted) await _load();
    } catch (error) {
      if (mounted) _notice(displayError(error));
    }
  }

  Future<void> _openPersonalInbox() async {
    final accountId = _account?['id'];
    if (accountId == null) return;
    final documents = _tasks.where((task) => task['assignee_id'] == accountId &&
        (task['call_id'] != null || task['meeting_id'] != null)).toList();
    final task = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.fromLTRB(24,0,24,12), child: Align(
          alignment: Alignment.centerLeft,
          child: Text('Жеке хабарламалар', style: Theme.of(sheetContext).textTheme.titleLarge),
        )),
        if (documents.isEmpty)
          const ListTile(leading: Icon(Icons.inbox_outlined), title: Text('Қоңыраудан келген PDF тапсырмалар әзірге жоқ'))
        else Flexible(child: ListView(shrinkWrap: true, children: [
          for (final item in documents) ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: Text('${item['title']}'),
            subtitle: Text('${item['author_name']} · ${workspaceDate(item['created_at'])}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pop(sheetContext, item),
          ),
        ])),
        const SizedBox(height: 12),
      ]),
    );
    if (task != null && mounted) await _openTask(task);
  }

  @override
  Widget build(BuildContext context) {
    final accountId = _account?['id'];
    final unread = _tasks
        .where(
          (task) => task['assignee_id'] == accountId && task['read_at'] == null,
        )
        .length;
    final color = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_assistant ? 'Басшы көмекшісі' : 'Жұмыс кеңістігі'),
        actions: [IconButton(
          tooltip: 'Жеке хабарламалар',
          onPressed: _openPersonalInbox,
          icon: Badge(isLabelVisible: unread > 0, label: Text('$unread'), child: const Icon(Icons.forum_outlined)),
        )],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (_assistant)
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    icon: const Icon(Icons.task_alt),
                    label: Text(unread > 0 ? 'Істер · $unread' : 'Істер'),
                  ),
                  const ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.calendar_today_outlined),
                    label: Text('Кесте'),
                  ),
                  const ButtonSegment(
                    value: 2,
                    icon: Icon(Icons.call_outlined),
                    label: Text('Қоңырау'),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (tab) => setState(() => _tab = tab.single),
              ),
            const SizedBox(height: 12),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              ListTile(
                title: Text(_error!, style: TextStyle(color: color.error)),
                trailing: TextButton(
                  onPressed: _load,
                  child: const Text('Қайта көру'),
                ),
              ),
            if (_tab == 0) ...[
              if (_manager)
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: () => _composer(false),
                    icon: const Icon(Icons.add),
                    label: const Text('Тапсырма беру'),
                  ),
                ),
              if (!_loading && _tasks.isEmpty)
                const ListTile(
                  leading: Icon(Icons.inbox_outlined),
                  title: Text('Тапсырмалар әзірге жоқ'),
                ),
              for (final notice in _notices)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.local_shipping_outlined),
                    title: Text('${notice['title']}'),
                    subtitle: Text('${notice['detail']}'),
                    trailing: notice['read_at'] == null
                        ? const Icon(
                            Icons.circle,
                            size: 10,
                            semanticLabel: 'Жаңа',
                          )
                        : const Icon(Icons.chevron_right),
                    onTap: () => _openNotice(notice),
                  ),
                ),
              for (final task in _tasks)
                Card(
                  child: ListTile(
                    onTap: () => _openTask(task),
                    leading: Icon(switch (task['status']) {
                      'done' => Icons.task_alt,
                      'in_progress' => Icons.timelapse,
                      _ => Icons.assignment_outlined,
                    }),
                    title: Text('${task['title']}'),
                    subtitle: Text(
                      task['author_role'] == 'general_director'
                          ? 'Гендиректордан · ${task['author_name']}'
                          : '${task['author_name']} → ${task['assignee_name']}',
                    ),
                    trailing:
                        task['assignee_id'] == accountId &&
                            task['read_at'] == null
                        ? Icon(
                            Icons.circle,
                            size: 10,
                            color: color.primary,
                            semanticLabel: 'Жаңа тапсырма',
                          )
                        : const Icon(Icons.chevron_right),
                  ),
                ),
            ],
            if (_tab == 1) ...[
              if (kIsWeb)
                const ListTile(
                  leading: Icon(Icons.notifications_outlined),
                  title: Text('Еске салуды Android немесе iOS қолданбасында қосуға болады'),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.icon(
                  onPressed: () => _composer(true),
                  icon: const Icon(Icons.add),
                  label: const Text('Жоспар қосу'),
                ),
              ),
              if (!_loading && _events.isEmpty)
                const ListTile(
                  leading: Icon(Icons.event_outlined),
                  title: Text('Кездесулер әзірге жоқ'),
                ),
              for (final event in _events)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.event_outlined),
                    title: Text('${event['title']}'),
                    subtitle: Text(
                      '${workspaceDate(event['starts_at'])} · ${event['location']}',
                    ),
                    trailing: kIsWeb ? null : IconButton(
                      tooltip: 'Осы телефонға еске салу',
                      icon: const Icon(Icons.notifications_active_outlined),
                      onPressed: () async {
                        try {
                          final ok = await AgendaNotifications.schedule(event);
                          if (mounted) {
                            _notice(
                              ok ? 'Еске салу қосылды' : 'Еске салу қосылмады',
                            );
                          }
                        } catch (error) {
                          if (mounted) _notice(displayError(error));
                        }
                      },
                    ),
                  ),
                ),
            ],
            if (_tab == 2) ...[
              Card(child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [
                  ListTile(leading: const Icon(Icons.graphic_eq_rounded), title: const Text('AI-ға қоңырау шалу'), subtitle: const Text('Қазақша сөйлесіп, істі дауыспен жоспарлау'), trailing: const Icon(Icons.chevron_right), onTap: () async {
                    await Navigator.of(context, rootNavigator: true).push<void>(
                      MaterialPageRoute(builder: (_) => const AgendaConversationScreen()),
                    );
                    if (mounted) await _load();
                  }),
                  const Divider(indent: 56, endIndent: 16, height: 1),
                  ListTile(leading: const Icon(Icons.alarm_outlined), title: const Text('Еске салу қоңырауын жоспарлау'), trailing: const Icon(Icons.chevron_right), onTap: () => _composer(true)),
                  const Divider(indent: 56, endIndent: 16, height: 1),
                  ListTile(leading: const Icon(Icons.call_outlined), title: const Text('Директорға қоңырау шалу'), trailing: const Icon(Icons.chevron_right), onTap: _newCall),
                  const Divider(indent: 56, endIndent: 16, height: 1),
                  ListTile(leading: const Icon(Icons.groups_2_outlined), title: const Text('Барлығына қоңырау шалу'), trailing: const Icon(Icons.chevron_right), onTap: _groupCall),
                ]),
              )),
              if (!_loading && _calls.isEmpty)
                const ListTile(
                  leading: Icon(Icons.history),
                  title: Text('Қоңырау тарихы бос'),
                ),
              for (final call in _calls)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.call_outlined),
                    title: Text(
                      '${call['caller_name']} · ${call['callee_name']}',
                    ),
                    subtitle: Text([
                      workspaceDate(call['created_at']),
                      if (call['delivered'] == true)
                        'PDF тапсырма жіберілді'
                      else if (call['draft_ready'] == true)
                        'AI жобасы дайын'
                      else if (call['transcripts_ready'] == true)
                        'Екі тараптың жазбасы өңделді'
                      else if (call['caller_consent'] == true && call['callee_consent'] == true)
                        'Екі тараптың жазбасы күтілуде'
                      else
                        'Жазбасыз қоңырау',
                    ].join(' · ')),
                    trailing: call['transcripts_ready'] == true
                        ? IconButton(
                            icon: const Icon(Icons.auto_awesome_outlined),
                            tooltip: call['draft_ready'] == true
                                ? 'Тапсырма жобасын ашу'
                                : 'Тапсырма жобасын дайындау',
                            onPressed: () => _composer(
                              false,
                              callId: call['id'] as int,
                              recipient:
                                  (call['caller_id'] == accountId
                                          ? call['callee_id']
                                          : call['caller_id'])
                                      as int?,
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class WorkspaceComposer extends StatefulWidget {
  const WorkspaceComposer({
    super.key,
    required this.agenda,
    required this.ai,
    this.callId,
    this.recipient,
  });
  final bool agenda, ai;
  final int? callId, recipient;

  @override
  State<WorkspaceComposer> createState() => _WorkspaceComposerState();
}

class _WorkspaceComposerState extends State<WorkspaceComposer> {
  final _source = TextEditingController();
  final _title = TextEditingController();
  final _body = TextEditingController();
  List<Map<String, dynamic>> _contacts = [];
  int? _recipient;
  DateTime? _date;
  DateTime? _reminderAt;
  bool _busy = false;
  bool _listening = false;
  final _speech = SpeechToText();
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.agenda) {
      _run(() async {
        _contacts = records((await WorkspaceApi.get('contacts'))['contacts']);
        if (_contacts.any((row) => row['id'] == widget.recipient)) {
          _recipient = widget.recipient;
        }
        if (widget.callId != null) await _draft();
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _dictate() async {
    try {
      if (_listening) {
        await _speech.stop();
        if (mounted) setState(() => _listening = false);
        return;
      }
      final available = await _speech.initialize(
        options: speechRecognitionOptions,
        onStatus: (status) {
          if (mounted && (status == 'done' || status == 'notListening')) {
            setState(() => _listening = false);
          }
        },
      );
      if (!available) {
        throw Exception(
          'Телефонда микрофон рұқсаты немесе дауысты тану қолжетімсіз.',
        );
      }
      final locale = (await _speech.locales())
          .where((entry) => entry.localeId.startsWith('kk'))
          .firstOrNull;
      if (!mounted) return;
      setState(() => _listening = true);
      await _speech.listen(
        listenOptions: SpeechListenOptions(localeId: locale?.localeId),
        onResult: (result) {
          if (mounted) _source.text = result.recognizedWords;
        },
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = displayError(error);
          _listening = false;
        });
      }
    }
  }

  Future<void> _draft({String? audio}) async {
    final response = widget.callId == null
        ? await WorkspaceApi.post('draft', {
            'source': _source.text,
            'audio': audio,
            'kind': widget.agenda ? 'agenda' : 'task',
          })
        : await WorkspaceApi.post('calls/${widget.callId}/draft', {});
    if (!mounted) return;
    final draft = response['draft'] as Map;
    _title.text = draft['title']?.toString() ?? '';
    _body.text =
        (widget.agenda ? draft['location'] : draft['details'])?.toString() ??
        '';
    _date = DateTime.tryParse(
      '${widget.agenda ? draft['starts_at'] : draft['due_at']}',
    )?.toUtc();
  }

  Future<void> _pickTime({bool reminder = false}) async {
    const zone = Duration(hours: 5);
    final current = (reminder ? _reminderAt ?? _date : _date)?.add(zone);
    final day = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      initialDate: current ?? DateTime.now().toUtc().add(zone),
      lastDate: DateTime(2100),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: current == null ? const TimeOfDay(hour: 9, minute: 0) : TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    final selected = DateTime.utc(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ).subtract(zone);
    setState(() {
      if (reminder) {
        _reminderAt = selected;
      } else {
        _date = selected;
        if (_reminderAt?.isAfter(selected) == true) _reminderAt = null;
      }
    });
  }

  Future<void> _save() => _run(() async {
    if (_title.text.trim().isEmpty) throw Exception('Атауын толтырыңыз.');
    if (widget.agenda) {
      if (_date == null) throw Exception('Күн мен уақытты таңдаңыз.');
      final response = await WorkspaceApi.post('agenda', {
        'title': _title.text,
        'location': _body.text,
        'starts_at': _date!.toIso8601String(),
        'reminder_at': _reminderAt?.toIso8601String(),
      });
      if (mounted) {
        try {
          final enabled = await AgendaNotifications.schedule(
            Map<String, dynamic>.from(response['event'] as Map),
          );
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  enabled
                      ? 'Кесте мен еске салу сақталды'
                      : 'Кесте сақталды. Қосымша ашық кезде еске салу көрсетіледі.',
                ),
              ),
            );
          }
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Кесте сақталды. Телефон еске салуы қосылмады.'),
              ),
            );
          }
        }
      }
    } else {
      if (_recipient == null) throw Exception('Орындаушыны таңдаңыз.');
      if (_body.text.trim().isEmpty) {
        throw Exception('Тапсырма мазмұнын толтырыңыз.');
      }
      await WorkspaceApi.post('tasks', {
        'title': _title.text,
        'details': _body.text,
        'assignee_id': _recipient,
        'due_at': _date?.toIso8601String(),
      });
    }
    if (mounted) Navigator.pop(context, true);
  });

  @override
  void dispose() {
    if (_listening) _speech.cancel();
    _source.dispose();
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.agenda ? 'Кездесу немесе жоспар' : 'Тапсырма жобасы'),
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.all(16),
      child: FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(
          widget.agenda ? 'Растау және сақтау' : 'Растау және жіберу',
        ),
      ),
    ),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (widget.ai && widget.callId == null) ...[
          TextField(
            controller: _source,
            enabled: !_busy,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: widget.agenda
                  ? 'Мысалы, ертең 10:00-де нысанға барамын'
                  : 'AI үшін тапсырманы жазыңыз',
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _run(_draft),
                icon: const Icon(Icons.auto_awesome),
                label: const Text('AI жобасы'),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                        final audio = await pickAudio();
                        if (audio != null) await _draft(audio: audio);
                      }),
                icon: const Icon(Icons.audio_file_outlined),
                label: const Text('Аудио қосу'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _dictate,
                icon: Icon(
                  _listening ? Icons.stop_circle_outlined : Icons.mic_none,
                ),
                label: Text(_listening ? 'Тоқтату' : 'Айтып жазу'),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (widget.callId != null)
          TextButton.icon(
            onPressed: _busy ? null : () => _run(_draft),
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Қоңыраудан қайта дайындау'),
          ),
        TextField(
          controller: _title,
          enabled: !_busy,
          maxLength: 180,
          decoration: const InputDecoration(labelText: 'Атауы'),
        ),
        TextField(
          controller: _body,
          enabled: !_busy,
          maxLines: widget.agenda ? 1 : 5,
          maxLength: widget.agenda ? 180 : 8000,
          decoration: InputDecoration(
            labelText: widget.agenda ? 'Орны' : 'Не істеу керек?',
          ),
        ),
        if (!widget.agenda && _contacts.isNotEmpty)
          DropdownButtonFormField<int>(
            initialValue: _recipient,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Орындаушы'),
            items: [
              for (final person in _contacts)
                DropdownMenuItem(
                  value: person['id'] as int,
                  child: Text('${person['full_name']}'),
                ),
            ],
            onChanged: _busy
                ? null
                : (value) => setState(() => _recipient = value),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: Text(
            _date == null
                ? 'Күн мен уақытты таңдау'
                : '${workspaceDate(_date!.toIso8601String())} (UTC+5)',
          ),
          onTap: _busy ? null : () => _pickTime(),
          trailing: _date == null || widget.agenda
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: _busy ? null : () => setState(() => _date = null),
                ),
        ),
        if (widget.agenda) ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.alarm_outlined),
          title: const Text('Маған қоңырау шалатын уақыт'),
          subtitle: Text(_reminderAt == null ? 'Жоспарланған істің дәл уақытында' : '${workspaceDate(_reminderAt!.toIso8601String())} (UTC+5)'),
          onTap: _busy ? null : () => _pickTime(reminder: true),
          trailing: _reminderAt == null ? null : IconButton(tooltip: 'Арнайы уақытты тазарту', onPressed: _busy ? null : () => setState(() => _reminderAt = null), icon: const Icon(Icons.close)),
        ),
      ],
    ),
  );
}
