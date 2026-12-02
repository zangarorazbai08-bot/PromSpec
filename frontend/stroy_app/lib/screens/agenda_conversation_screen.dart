import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/agenda_voice_stub.dart'
    if (dart.library.js_interop) '../core/agenda_voice_web.dart';
import '../core/warehouse_fields.dart';
import '../core/workspace.dart';

class AgendaConversationScreen extends StatefulWidget {
  const AgendaConversationScreen({super.key, this.event});

  final Map<String, dynamic>? event;

  @override
  State<AgendaConversationScreen> createState() => _AgendaConversationState();
}

class _AgendaConversationState extends State<AgendaConversationScreen> {
  final _speech = SpeechToText();
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <Map<String, String>>[];
  Map<String, dynamic>? _proposal;
  bool _busy = false, _listening = false, _voiceUnavailable = false;
  String? _error;
  int _listenRun = 0;
  int _voiceRun = 0;
  void Function({required bool cancel})? _endBrowserDictation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final event = widget.event;
      if (event == null) {
        if (!kIsWeb) unawaited(_listen());
      } else {
        final location = '${event['location'] ?? ''}';
        unawaited(
          _say(
            'Еске саламын. ${event['title']}. Уақыты ${workspaceDate(event['starts_at'])}. ${location.isEmpty ? '' : 'Орны $location.'}',
          ),
        );
      }
    });
  }

  void _bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
  });

  Future<void> _say(String message) async {
    if (!mounted || message.isEmpty) return;
    setState(() => _history.add({'role': 'assistant', 'message': message}));
    _bottom();
    await _play(message);
  }

  Future<void> _play(String message) async {
    final run = ++_voiceRun;
    var spoken = false;
    try {
      final data = await WorkspaceApi.post('voice/speech', {
        'message': message,
      });
      if (!mounted || run != _voiceRun) return;
      spoken = await playAgendaAudio(data['audio'] as String);
    } catch (_) {}
    if (!mounted || run != _voiceRun) return;
    if (!spoken) spoken = await speakAgendaReminder(message);
    if (mounted) setState(() => _voiceUnavailable = !spoken);
  }

  Future<void> _listen() async {
    if (_busy || _listening) return;
    _voiceRun++;
    final run = ++_listenRun;
    try {
      if (kIsWeb) {
        unawaited(stopAgendaVoice());
        setState(() {
          _listening = true;
          _error = null;
        });
        String? transcript;
        _endBrowserDictation = startAgendaDictation(
          (text) => transcript = text,
          (error) {
            if (!mounted || run != _listenRun) return;
            _endBrowserDictation = null;
            setState(() {
              _listening = false;
              if (error == 'not-allowed' || error == 'service-not-allowed') {
                _error = 'Chrome баптауынан микрофонға рұқсат беріңіз.';
              } else if (transcript == null) {
                _error = 'Сөзіңіз танылмады. Қайта айтып көріңіз.';
              }
            });
            if (transcript case final text?) {
              _input.text = text;
              unawaited(_send());
            }
          },
        );
        return;
      }
      await stopAgendaVoice();
      if (!mounted || run != _listenRun) return;
      final ready = await _speech.initialize(
        onStatus: (status) {
          if (mounted && (status == 'done' || status == 'notListening'))
            setState(() => _listening = false);
        },
      );
      if (!ready)
        throw StateError(
          'Микрофонмен сөйлеу қолжетімсіз. Хабарды мәтінмен жіберуге болады.',
        );
      final locale = (await _speech.locales())
          .where((entry) => entry.localeId.toLowerCase().startsWith('kk'))
          .firstOrNull;
      if (!mounted || run != _listenRun) return;
      setState(() {
        _listening = true;
        _error = null;
      });
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: locale?.localeId ?? 'kk-KZ',
        ),
        onResult: (result) {
          if (!mounted ||
              run != _listenRun ||
              result.recognizedWords.trim().isEmpty)
            return;
          _input.text = result.recognizedWords;
          if (result.finalResult) unawaited(_send());
        },
      );
    } catch (error) {
      if (mounted)
        setState(() {
          _listening = false;
          _error = kIsWeb
              ? 'Микрофон ашылмады. Хабарды мәтінмен де жіберуге болады.'
              : displayError(error);
        });
    }
  }

  Future<void> _send() async {
    final message = _input.text.trim();
    if (message.isEmpty || _busy) return;
    final history = _history.toList();
    _listenRun++;
    setState(() {
      _busy = true;
      _listening = false;
      _error = null;
      _proposal = null;
    });
    if (kIsWeb) {
      _endBrowserDictation?.call(cancel: true);
      _endBrowserDictation = null;
    } else if (_speech.isListening) {
      await _speech.stop();
    }
    _input.clear();
    setState(() => _history.add({'role': 'user', 'message': message}));
    _bottom();
    try {
      final data = await WorkspaceApi.post('voice', {
        'message': message,
        'history': history,
        'event_id': widget.event?['id'],
      });
      if (!mounted) return;
      final reply = Map<String, dynamic>.from(data['reply'] as Map);
      final date = DateTime.tryParse('${reply['starts_at']}');
      if ('${reply['title'] ?? ''}'.isNotEmpty &&
          date?.isAfter(DateTime.now()) == true) {
        setState(() => _proposal = reply);
      }
      await _say('${reply['details'] ?? ''}');
    } catch (error) {
      if (mounted)
        setState(() {
          _input.text = message;
          _error = displayError(error);
        });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReminder() async {
    final draft = _proposal;
    if (draft == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await WorkspaceApi.post('agenda', {
        'title': draft['title'],
        'location': draft['location'],
        'starts_at': draft['starts_at'],
      });
      if (!mounted) return;
      setState(() => _proposal = null);
      var scheduled = false;
      try {
        scheduled = await AgendaNotifications.schedule(
          Map<String, dynamic>.from(data['event'] as Map),
        );
      } catch (_) {}
      await _say(
        scheduled
            ? 'Жоспар сақталды. Таңдаған уақытта еске саламын.'
            : 'Жоспар сақталды. Еске салуды ашық қолданбадан көре аласыз.',
      );
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _listenRun++;
    if (kIsWeb) {
      _endBrowserDictation?.call(cancel: true);
    } else {
      unawaited(_speech.cancel());
    }
    unawaited(stopAgendaVoice());
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Stroy AI')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 650),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_history.isEmpty)
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 54),
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 34,
                                  backgroundColor: colors.primaryContainer,
                                  child: Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 34,
                                    color: colors.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  kIsWeb
                                      ? 'Микрофонды басып сөйлеңіз'
                                      : 'Айта беріңіз',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Мысалы, «Ертең сағат тоғызда үйдің кілтін алуды еске сал».',
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      for (final turn in _history)
                        Align(
                          alignment: turn['role'] == 'user'
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: turn['role'] == 'user'
                                  ? colors.primaryContainer
                                  : colors.surfaceContainer,
                              borderRadius: BorderRadius.circular(17),
                            ),
                            child: Text(
                              turn['message']!,
                              style: TextStyle(
                                color: turn['role'] == 'user'
                                    ? colors.onPrimaryContainer
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                        ),
                      if (_proposal case final draft?)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.alarm),
                            title: Text('${draft['title']}'),
                            subtitle: Text(workspaceDate(draft['starts_at'])),
                            trailing: FilledButton.tonal(
                              onPressed: _busy ? null : _confirmReminder,
                              child: const Text('Растау'),
                            ),
                          ),
                        ),
                      if (_error != null)
                        Text(_error!, style: TextStyle(color: colors.error)),
                      if (_voiceUnavailable)
                        const Text(
                          'Құрылғыда қазақша дыбыстау дауысы қолжетімсіз. Жауапты осы жерден оқи аласыз.',
                        ),
                      if (_history
                              .where((turn) => turn['role'] == 'assistant')
                              .lastOrNull
                          case final reply?)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _busy || _listening
                                ? null
                                : () => _play(reply['message']!),
                            icon: const Icon(Icons.volume_up_outlined),
                            label: const Text('Қайта тыңдау'),
                          ),
                        ),
                    ],
                  ),
                ),
                if (_busy) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      IconButton.filledTonal(
                        tooltip: _listening
                            ? 'Тыңдауды тоқтату'
                            : 'Қазақша сөйлеу',
                        onPressed: _busy
                            ? null
                            : _listening
                            ? () {
                                if (kIsWeb) {
                                  _endBrowserDictation?.call(cancel: false);
                                } else {
                                  unawaited(_speech.stop());
                                }
                              }
                            : _listen,
                        icon: Icon(
                          _listening
                              ? Icons.stop_rounded
                              : Icons.mic_none_rounded,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _input,
                          enabled: !_busy,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: _listening
                                ? 'Тыңдап тұрмын…'
                                : 'Хабар жазыңыз',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        tooltip: 'Жіберу',
                        onPressed: _busy ? null : _send,
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
