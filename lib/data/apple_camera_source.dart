import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'camera_source.dart';

class AppleCameraSource extends CameraSource {
  static const _channel = MethodChannel('scalp_scope/external_camera');
  Timer? _timer;
  bool _active = false;
  bool _checking = false;
  int _generation = 0;
  bool _hardwareEnabled = false;
  int _hardwareRequest = 0;
  @override
  bool get usesAppleView => true;

  @override
  Future<void> start() async {
    if (_active) return;
    if (!Platform.isIOS) {
      phase = CameraPhase.unsupported;
      message =
          'Run this app on Android or a USB-C iPad with iPadOS 17 or later.';
      notifyListeners();
      return;
    }
    _active = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'hardwareCapture' &&
          _active &&
          _hardwareEnabled &&
          phase == CameraPhase.live) {
        emitHardwareCapture();
      }
    });
    ++_generation;
    await _check();
    if (_active &&
        phase != CameraPhase.unsupported &&
        phase != CameraPhase.permissionDenied) {
      _timer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_check()),
      );
    }
  }

  Future<void> _check() async {
    if (!_active || _checking) return;
    _checking = true;
    final generation = _generation;
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('connect');
      if (!_active || generation != _generation) return;
      phase = CameraPhase.values.byName(result!['phase'] as String);
      message = result['message'] as String;
      aspectRatio = (result['aspectRatio'] as num?)?.toDouble() ?? 4 / 3;
      notifyListeners();
    } catch (_) {
      if (_active && generation == _generation) {
        phase = CameraPhase.error;
        message = 'Unable to open the external camera. Tap Retry.';
        notifyListeners();
      }
    } finally {
      _checking = false;
    }
  }

  @override
  Future<String> capture() async =>
      (await _channel.invokeMethod<String>('capture'))!;

  @override
  void setHardwareCaptureEnabled(bool enabled) {
    if (!_active || _hardwareEnabled == enabled) return;
    _hardwareEnabled = enabled;
    final request = ++_hardwareRequest;
    unawaited(
      _channel
          .invokeMethod<bool>('setHardwareCaptureEnabled', enabled)
          .then((registered) {
            if (request == _hardwareRequest && enabled && registered != true) {
              // Retry from the next live-state update once the host view exists.
              _hardwareEnabled = false;
            }
          })
          .catchError((Object _) {
            if (request == _hardwareRequest) _hardwareEnabled = false;
          }),
    );
  }

  @override
  Future<void> stop() async {
    setHardwareCaptureEnabled(false);
    ++_hardwareRequest;
    _hardwareEnabled = false;
    _active = false;
    _channel.setMethodCallHandler(null);
    ++_generation;
    _timer?.cancel();
    _timer = null;
    if (Platform.isIOS) await _channel.invokeMethod<void>('stop');
    phase = CameraPhase.waiting;
  }
}
