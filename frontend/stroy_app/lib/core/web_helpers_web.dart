// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use

import 'dart:async';
import 'dart:html' as html;
import 'dart:js' as js;
import 'dart:ui_web' as ui_web;

class WebCameraHelper {
  static html.VideoElement? _videoElement;
  static html.MediaStream? _stream;
  static bool _registered = false;
  static String _facingMode = 'environment';

  static void registerCameraView(String viewType) {
    if (_registered) return;
    try {
      ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
        final video = html.VideoElement()
          ..id = 'web-cam-video-$viewId'
          ..classes.add('prom-camera-feed')
          ..autoplay = true
          ..muted = true
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.objectFit = 'cover'
          ..style.backgroundColor = '#000000'
          ..style.borderRadius = '18px';
        video.setAttribute('playsinline', 'true');
        video.setAttribute('webkit-playsinline', 'true');
        _videoElement = video;
        if (_stream != null) {
          video.srcObject = _stream;
          video.play();
        }
        return video;
      });
      _registered = true;
    } catch (_) {}
  }

  static void _attachStreamToAllVideos() {
    if (_stream == null) return;
    try {
      final videos = html.document.querySelectorAll('video.prom-camera-feed');
      for (final el in videos) {
        if (el is html.VideoElement) {
          el.srcObject = _stream;
          el.play();
        }
      }
      if (_videoElement != null) {
        _videoElement!.srcObject = _stream;
        _videoElement!.play();
      }
    } catch (_) {}
  }

  static Future<bool> startCamera({String? facing}) async {
    if (facing != null) {
      _facingMode = facing;
    }
    try {
      if (_stream != null) {
        for (final track in _stream!.getTracks()) {
          track.stop();
        }
        _stream = null;
      }

      final stream = await html.window.navigator.mediaDevices?.getUserMedia({
        'video': {
          'facingMode': _facingMode,
        },
        'audio': false,
      });
      _stream = stream;
      _attachStreamToAllVideos();
      return stream != null;
    } catch (e) {
      try {
        final stream = await html.window.navigator.mediaDevices?.getUserMedia({
          'video': true,
          'audio': false,
        });
        _stream = stream;
        _attachStreamToAllVideos();
        return stream != null;
      } catch (err) {
        return false;
      }
    }
  }

  static Future<void> switchCamera() async {
    _facingMode = _facingMode == 'user' ? 'environment' : 'user';
    await startCamera();
  }

  static void stopCamera() {
    try {
      if (_stream != null) {
        for (final track in _stream!.getTracks()) {
          track.stop();
        }
        _stream = null;
      }
      if (_videoElement != null) {
        _videoElement!.srcObject = null;
      }
    } catch (_) {}
  }

  static String? captureFrame() {
    html.VideoElement? video = _videoElement;
    if (video == null || video.videoWidth == 0) {
      final el = html.document.querySelector('video.prom-camera-feed');
      if (el is html.VideoElement && el.videoWidth > 0) {
        video = el;
      }
    }
    if (video == null) return null;
    try {
      final width = video.videoWidth;
      final height = video.videoHeight;
      if (width == 0 || height == 0) return null;

      final canvas = html.CanvasElement(width: width, height: height);
      final ctx = canvas.context2D;
      ctx.drawImageScaled(video, 0, 0, width, height);
      return canvas.toDataUrl('image/jpeg', 0.85);
    } catch (e) {
      return null;
    }
  }

  static void startVoice(void Function(String) onResult, void Function(String) onError) {
    try {
      final voiceObj = js.context['stroyAppWebVoice'];
      if (voiceObj != null) {
        voiceObj.callMethod('start', [
          (dynamic text, dynamic err) {
            if (err != null) {
              onError(err.toString());
            } else if (text != null) {
              onResult(text.toString());
            }
          }
        ]);
      } else {
        onError('Voice recognition not initialized');
      }
    } catch (e) {
      onError(e.toString());
    }
  }

  static void stopVoice() {
    try {
      final voiceObj = js.context['stroyAppWebVoice'];
      if (voiceObj != null) {
        voiceObj.callMethod('stop', []);
      }
    } catch (_) {}
  }
}
