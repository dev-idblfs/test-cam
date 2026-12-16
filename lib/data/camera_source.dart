import 'dart:async';

import 'package:flutter/foundation.dart';

enum CameraPhase {
  waiting,
  connecting,
  live,
  permissionDenied,
  unsupported,
  error,
}

/// Camera transport only. Captures are temporary JPEGs until saved.
abstract class CameraSource extends ChangeNotifier {
  final _hardwareCaptures = StreamController<void>.broadcast(sync: true);
  Stream<void> get hardwareCaptures => _hardwareCaptures.stream;

  @protected
  void emitHardwareCapture() => _hardwareCaptures.add(null);

  void setHardwareCaptureEnabled(bool enabled) {}

  CameraPhase phase = CameraPhase.waiting;
  String message = 'Connect your USB-C microscope to begin.';
  int? textureId;
  double aspectRatio = 4 / 3;
  bool get usesAppleView => false;
  Future<void> start();
  Future<void> stop();
  Future<String> capture();

  @override
  void dispose() {
    unawaited(_hardwareCaptures.close());
    super.dispose();
  }
}
