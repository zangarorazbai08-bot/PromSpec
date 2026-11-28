import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/call_recording.dart';
import '../core/warehouse_fields.dart';
import '../core/workspace.dart';

class ExecutiveMeetingScreen extends StatefulWidget {
  const ExecutiveMeetingScreen({
    super.key,
    required this.room,
    required this.userId,
  });

  final Map<String, dynamic> room;
  final int userId;

  @override
  State<ExecutiveMeetingScreen> createState() => _ExecutiveMeetingScreenState();
}

class _MeetingPeer {
  _MeetingPeer(this.connection, this.audio);

  final RTCPeerConnection connection;
  final RTCVideoRenderer audio;
  final candidates = <RTCIceCandidate>[];
  bool hasDescription = false;

  Future<void> close() async {
    await connection.close();
    await connection.dispose();
    await audio.dispose();
  }
}

class _ExecutiveMeetingScreenState extends State<ExecutiveMeetingScreen> {
  final _peers = <int, _MeetingPeer>{};
  List<Map<String, dynamic>> _members = [];
  MediaStream? _mic;
  MediaRecorder? _recorder;
  String? _path;
  String? _error;
  Timer? _timer;
  Future<void>? _recordingStart;
  int _cursor = 0;
  bool _polling = false, _ending = false, _ended = false, _muted = false;

  int get _id => widget.room['id'] as int;
  bool get _record => widget.room['recording'] == true;
  bool get _host => widget.room['host_id'] == widget.userId;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    unawaited(_poll());
  }

  Future<void> _signal(
    int target,
    String kind,
    Map<String, dynamic> data,
  ) async {
    await WorkspaceApi.post('meetings/$_id/signals', {
      'target': target,
      'kind': kind,
      'payload': data,
    });
  }

  Future<_MeetingPeer> _connect(int target, MediaStream stream) async {
    final audio = RTCVideoRenderer();
    await audio.initialize();
    final connection = await createPeerConnection(stroyIceConfiguration());
    final peer = _MeetingPeer(connection, audio);
    _peers[target] = peer;
    connection.onTrack = (event) {
      if (event.streams.isNotEmpty && !_ending)
        audio.srcObject = event.streams.first;
    };
    connection.onIceCandidate = (candidate) {
      if (candidate.candidate != null && !_ending) {
        unawaited(
          _signal(target, 'ice', candidate.toMap()).catchError((Object _) {}),
        );
      }
    };
    for (final track in stream.getAudioTracks()) {
      await connection.addTrack(track, stream);
    }
    if (widget.userId < target) {
      final offer = await connection.createOffer();
      await connection.setLocalDescription(offer);
      await _signal(target, 'offer', offer.toMap());
    }
    return peer;
  }

  Future<void> _applySignal(
    _MeetingPeer peer,
    Map<String, dynamic> signal,
  ) async {
    final data = signal['payload'] as Map;
    if (signal['kind'] == 'ice') {
      final candidate = RTCIceCandidate(
        data['candidate'] as String?,
        data['sdpMid'] as String?,
        data['sdpMLineIndex'] as int?,
      );
      if (peer.hasDescription) {
        await peer.connection.addCandidate(candidate);
      } else {
        peer.candidates.add(candidate);
      }
      return;
    }
    await peer.connection.setRemoteDescription(
      RTCSessionDescription(data['sdp'] as String?, data['type'] as String?),
    );
    peer.hasDescription = true;
    for (final candidate in peer.candidates) {
      await peer.connection.addCandidate(candidate);
    }
    peer.candidates.clear();
    if (signal['kind'] == 'offer') {
      final answer = await peer.connection.createAnswer();
      await peer.connection.setLocalDescription(answer);
      await _signal(signal['sender_id'] as int, 'answer', answer.toMap());
    }
  }

  Future<void> _poll() async {
    if (_polling || _ending || _ended) return;
    _polling = true;
    try {
      final data = await WorkspaceApi.get('meetings/$_id?after=$_cursor');
      if (!mounted || _ending) return;
      if (data['room']['ended_at'] != null) {
        await _finish(remote: true);
        return;
      }
      final members = records(data['members']);
      final joined = members
          .where(
            (person) =>
                person['state'] == 'joined' && person['id'] != widget.userId,
          )
          .map((person) => person['id'] as int)
          .toSet();
      for (final id in _peers.keys.toList()) {
        if (!joined.contains(id)) await _peers.remove(id)?.close();
      }
      if (joined.isNotEmpty) {
        final stream = _mic ??= await navigator.mediaDevices.getUserMedia({
          'audio': true,
          'video': false,
        });
        if (_ending || _ended || !mounted) {
          _mic = null;
          await stream.dispose();
          return;
        }
        for (final id in joined) {
          if (_ending) return;
          if (!_peers.containsKey(id)) await _connect(id, stream);
        }
        if (_record) _recordingStart ??= _startRecording(stream);
        for (final signal in records(data['signals'])) {
          if (_ending) return;
          final peer = _peers[signal['sender_id']];
          if (peer != null) await _applySignal(peer, signal);
          _cursor = signal['id'] as int;
        }
      }
      if (mounted && !_ending) setState(() => _members = members);
    } catch (error) {
      if (mounted && !_ending) setState(() => _error = displayError(error));
    } finally {
      _polling = false;
    }
  }

  Future<void> _startRecording(MediaStream stream) async {
    try {
      final recorder = MediaRecorder();
      if (kIsWeb) {
        try {
          recorder.startWeb(stream, mimeType: 'audio/webm');
        } catch (_) {
          recorder.startWeb(stream, mimeType: 'audio/mp4');
        }
      } else if (defaultTargetPlatform == TargetPlatform.android) {
        _path = await recordingPath(_id);
        if (_ending) return;
        await recorder.start(_path!, audioChannel: RecorderAudioChannel.INPUT);
      } else {
        throw UnsupportedError('Жазба браузерде және Android-та қолжетімді.');
      }
      _recorder = recorder;
      if (mounted && !_ending) setState(() {});
    } catch (error) {
      if (mounted && !_ending) setState(() => _error = displayError(error));
    }
  }

  Future<void> _finish({bool remote = false}) async {
    if (_ending || _ended) return;
    _ending = true;
    if (mounted) setState(() {});
    _timer?.cancel();
    String? path;
    try {
      if (!remote)
        await WorkspaceApi.patch('meetings/$_id', {'action': 'leave'});
      await _recordingStart;
      path = _path;
      final result = await _recorder?.stop().timeout(
        const Duration(seconds: 8),
      );
      if (kIsWeb && result is String) path = result;
      if (_record) {
        final audio = path == null ? null : await readRecording(path);
        await WorkspaceApi.post('meetings/$_id/transcript', {
          'audio': audio,
          'empty': audio == null,
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = displayError(error));
    } finally {
      if (path != null) await removeRecording(path).catchError((Object _) {});
      final peers = _peers.values.toList();
      _peers.clear();
      await Future.wait(
        peers.map((peer) => peer.close().catchError((Object _) {})),
      );
      final stream = _mic;
      _mic = null;
      for (final track in stream?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop().catchError((Object _) {});
      }
      await stream?.dispose();
      if (mounted)
        setState(() {
          _ending = false;
          _ended = true;
        });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (!_ended && !_ending) unawaited(_finish());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: _ended,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Директорлар жиналысы'),
          automaticallyImplyLeading: false,
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Icon(
              Icons.groups_2_outlined,
              size: 50,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              _ended
                  ? 'Жиналыс аяқталды'
                  : _ending
                  ? 'Жазба өңделіп жатыр…'
                  : '${widget.room['host_name']}',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            if (_recorder != null && !_ending && !_ended)
              const Center(
                child: Chip(
                  avatar: Icon(Icons.fiber_manual_record, color: Colors.red),
                  label: Text('Жазба қосулы'),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            for (final member in _members)
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text('${member['full_name']}'),
                subtitle: Text(switch (member['state']) {
                  'joined' => 'Қосылды',
                  'invited' => 'Жауап күтілуде',
                  'declined' => 'Қабылдамады',
                  _ => 'Шықты',
                }),
              ),
            for (final peer in _peers.values)
              SizedBox(width: 1, height: 1, child: RTCVideoView(peer.audio)),
          ],
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!_ended && !_ending) ...[
                IconButton.filledTonal(
                  tooltip: _muted ? 'Микрофонды қосу' : 'Микрофонды өшіру',
                  onPressed: _mic == null
                      ? null
                      : () {
                          setState(() => _muted = !_muted);
                          for (final track in _mic!.getAudioTracks()) {
                            track.enabled = !_muted;
                          }
                        },
                  icon: Icon(_muted ? Icons.mic_off_outlined : Icons.mic_none),
                ),
                const SizedBox(width: 12),
              ],
              FilledButton.icon(
                onPressed: _ending
                    ? null
                    : _ended
                    ? () => Navigator.pop(context)
                    : _finish,
                icon: Icon(_ended ? Icons.done : Icons.call_end),
                label: Text(
                  _ended
                      ? 'Дайын'
                      : _host
                      ? 'Жиналысты аяқтау'
                      : 'Жиналыстан шығу',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
