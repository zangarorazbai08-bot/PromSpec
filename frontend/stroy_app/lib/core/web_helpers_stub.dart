abstract class WebCameraHelper {
  static void registerCameraView(String viewType) {}
  static Future<bool> startCamera() async => false;
  static void switchCamera() {}
  static void stopCamera() {}
  static String? captureFrame() => null;
  static void startVoice(void Function(String) onResult, void Function(String) onError) {}
  static void stopVoice() {}
}
