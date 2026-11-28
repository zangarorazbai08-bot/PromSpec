import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/call_recording.dart';
import '../core/warehouse_fields.dart';
import '../core/workspace.dart';

class WorkspaceCallScreen extends StatefulWidget {
  const WorkspaceCallScreen({
    super.key,
    required this.call,
    required this.caller,
  });
  final Map<String, dynamic> call;
  final bool caller;

  @override
  State<WorkspaceCallScreen> createState() => _CallState();
}

class _CallState extends State<WorkspaceCallScreen> {
  final _renderer = RTCVideoRenderer();
  final _delayedCandidates = <RTCIceCandidate>[];
  final _lifetime = Stopwatch()..start();
  RTCPeerConnection? _peer;
  MediaStream? _stream;
  MediaRecorder? _recorder;
  Future<void>? _startingRecording;
  Timer? _timer;
  int _cursor = 0;
  String? _recording;
  String? _error;
  String _label = 'Қосылып жатыр…';
  bool _remoteDescription = false,
      _polling = false,
      _ended = false,
      _ending = false,
      _muted = false;
  bool _rendererInitialized = false;
  int _pollFailures = 0;

  int get _id => widget.call['id'] as int;

  @override
  void initState() {
    super.initState();
    _label = widget.caller ? 'Жауап күтілуде…' : 'Байланыс орнатылып жатыр…';
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _poll();
  }

  Future<void> _signal(String type, Map<String, dynamic> data) async {
    await WorkspaceApi.post('calls/$_id/signals', {
      'kind': type,
      'payload': data,
    });
  }

  Future<void> _openPeer(Map<dynamic, dynamic> call) async {
    final renderer = _renderer;
    await renderer.initialize();
    _rendererInitialized = true;
    if (!mounted || _ending) return;
    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': false,
    });
    if (!mounted || _ending) {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
      return;
    }
    _stream = stream;
    const stun = String.fromEnvironment(
      'STROY_STUN_URL',
      defaultValue: 'stun:stun.l.google.com:19302',
    );
    const turn = String.fromEnvironment('STROY_TURN_URL');
    final peer = await createPeerConnection({
      'iceServers': [
        {'urls': stun},
        if (turn.isNotEmpty)
          {
            'urls': turn,
            'username': const String.fromEnvironment('STROY_TURN_USERNAME'),
            'credential': const String.fromEnvironment('STROY_TURN_CREDENTIAL'),
          },
      ],
    });
    if (!mounted || _ending) {
      await peer.close();
      await peer.dispose();
      return;
    }
    _peer = peer;
    peer.onIceCandidate = (candidate) {
      if (candidate.candidate != null && !_ending) {
        _signal('ice', candidate.toMap()).catchError((Object error) {
          if (mounted && !_ending) setState(() => _error = displayError(error));
        });
      }
    };
    peer.onTrack = (event) {
      if (event.streams.isNotEmpty && mounted && !_ending) {
        renderer.srcObject = event.streams.first;
      }
    };
    peer.onConnectionState = (state) {
      if (!mounted || _ending) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        setState(() => _label = 'Қоңырау жүріп жатыр');
        if (call['caller_consent'] == true && call['callee_consent'] == true) {
          _startingRecording ??= _startRecording();
        }
      }
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        setState(
          () => _error = 'Дауыс байланысы орнамады. Желі баптауын тексеріңіз.',
        );
      }
    };
    for (final track in stream.getAudioTracks()) {
      await peer.addTrack(track, stream);
    }
    if (widget.caller) {
      final offer = await peer.createOffer();
      await peer.setLocalDescription(offer);
      await _signal('offer', offer.toMap());
    }
  }

  Future<void> _startRecording() async {
    if (_recorder != null || _ending) return;
    if (!kIsWeb && defaultTargetPlatform != TargetPlatform.android) {
      if (mounted) {
        setState(() => _error = 'Автоматты жазба Android-та қолжетімді.');
      }
      return;
    }
    try {
      final stream = _stream;
      if (stream == null) return;
      final recorder = MediaRecorder();
      if (kIsWeb) {
        try {
          recorder.startWeb(stream, mimeType: 'audio/webm');
        } catch (_) {
          recorder.startWeb(stream, mimeType: 'audio/mp4');
        }
      } else {
        _recording = await recordingPath(_id);
        if (_ending) return;
        await recorder.start(_recording!, audioChannel: RecorderAudioChannel.INPUT);
      }
      _recorder = recorder;
      if (mounted && !_ending) setState(() {});
    } catch (error) {
      _recorder = null;
      if (mounted && !_ending) {
        setState(
          () =>
              _error = 'Жазбаны бастау мүмкін болмады: ${displayError(error)}',
        );
      }
    }
  }

  Future<void> _signals(List<Map<String, dynamic>> signals) async {
    final peer = _peer;
    if (peer == null) return;
    for (final signal in signals) {
      final data = signal['payload'] as Map;
      switch (signal['kind']) {
        case 'ice':
          final candidate = RTCIceCandidate(
            data['candidate'] as String?,
            data['sdpMid'] as String?,
            data['sdpMLineIndex'] as int?,
          );
          if (_remoteDescription) {
            await peer.addCandidate(candidate);
          } else {
            _delayedCandidates.add(candidate);
          }
        case 'offer':
        case 'answer':
          await peer.setRemoteDescription(
            RTCSessionDescription(
              data['sdp'] as String?,
              data['type'] as String?,
            ),
          );
          _remoteDescription = true;
          for (final candidate in _delayedCandidates) {
            await peer.addCandidate(candidate);
          }
          _delayedCandidates.clear();
          if (signal['kind'] == 'offer') {
            final answer = await peer.createAnswer();
            await peer.setLocalDescription(answer);
            await _signal('answer', answer.toMap());
          }
      }
      _cursor = signal['id'] as int;
    }
  }

  Future<void> _poll() async {
    if (_polling || _ending || _ended) return;
    _polling = true;
    try {
      final data = await WorkspaceApi.get('calls/$_id?after=$_cursor');
      if (!mounted || _ending) return;
      final call = data['call'] as Map;
      if (call['state'] == 'ended') {
        await _finish(remote: true);
        return;
      }
      if (call['state'] == 'ringing' &&
          _lifetime.elapsed > const Duration(seconds: 85)) {
        await _finish();
        return;
      }
      if (call['state'] == 'accepted') {
        if (_peer == null) await _openPeer(call);
        if (!_ending) await _signals(records(data['signals']));
      }
      _pollFailures = 0;
    } catch (error) {
      if (mounted && !_ending) {
        setState(() => _error = displayError(error));
        if (++_pollFailures >= 4) await _finish();
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _toggleMute() async {
    final stream = _stream;
    if (stream == null) return;
    final mute = !_muted;
    setState(() => _muted = mute);
    try {
      for (final track in stream.getAudioTracks()) {
        track.enabled = !mute;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await Helper.setMicrophoneMuted(mute);
      }
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    }
  }

  Future<void> _releaseMedia() async {
    final stream = _stream;
    _stream = null;
    if (stream != null) {
      if (_muted &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        try {
          await Helper.setMicrophoneMuted(false);
        } catch (_) {}
      }
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
    }
    final peer = _peer;
    _peer = null;
    if (peer != null) {
      await peer.close();
      await peer.dispose();
    }
    if (_rendererInitialized) {
      _rendererInitialized = false;
      _renderer.srcObject = null;
      await _renderer.dispose();
    }
  }

  Future<void> _finish({bool remote = false}) async {
    if (_ending || _ended) return;
    _ending = true;
    _timer?.cancel();
    if (mounted) setState(() => _label = 'Аяқталып жатыр…');
    String? path;
    Object? recordingError;
    try {
      try {
        await _startingRecording;
        path = _recording;
        final result = await _recorder?.stop().timeout(const Duration(seconds: 8));
        if (kIsWeb && result is String) path = result;
      } catch (error) {
        recordingError = error;
      } finally {
        await _releaseMedia();
      }
      if (!remote) await WorkspaceApi.patch('calls/$_id', {'action': 'end'});
      if (recordingError != null) throw recordingError;
      if (path != null) {
        if (mounted) setState(() => _label = 'Жазба мәтінге түсіріліп жатыр…');
        final audio = await readRecording(path);
        if (audio != null) {
          await WorkspaceApi.post('calls/$_id/transcript', {'audio': audio});
        }
      }
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      _recorder = null;
      _recording = null;
      if (path != null) {
        try {
          await removeRecording(path);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _ended = true;
          _ending = false;
          _label = 'Қоңырау аяқталды';
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_ending && !_ended) unawaited(_finish());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _ended,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Stroy APP қоңырауы'),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 44,
                child: Icon(
                  _ended ? Icons.call_end : Icons.person_outline,
                  size: 38,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '${widget.call[widget.caller ? 'callee_name' : 'caller_name']}',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              Text(_label),
              if (_rendererInitialized && !_ending)
                SizedBox(width: 1, height: 1, child: RTCVideoView(_renderer)),
              if (_recorder != null && !_ending)
                const Chip(
                  avatar: Icon(Icons.fiber_manual_record, color: Colors.red),
                  label: Text('AI жазбасы қосулы'),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (_ended)
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Дайын'),
                )
              else if (_ending)
                const CircularProgressIndicator()
              else
                Wrap(
                  spacing: 12,
                  children: [
                    IconButton.filledTonal(
                      tooltip: _muted ? 'Микрофонды қосу' : 'Микрофонды өшіру',
                      onPressed: _stream == null ? null : _toggleMute,
                      icon: Icon(
                        _muted ? Icons.mic_off_outlined : Icons.mic_none,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _finish,
                      icon: const Icon(Icons.call_end),
                      label: const Text('Аяқтау'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
