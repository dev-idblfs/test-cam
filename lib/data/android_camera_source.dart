import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:uvccamera/uvccamera.dart';

import 'camera_source.dart';
import 'snap_button_state.dart';

class AndroidCameraSource extends CameraSource {
  StreamSubscription<UvcCameraDeviceEvent>? _devices;
  StreamSubscription<UvcCameraErrorEvent>? _errors;
  StreamSubscription<UvcCameraButtonEvent>? _buttons;
  final _snapButton = SnapButtonState();
  UvcCameraController? _controller;
  Future<void> _operations = Future<void>.value();
  bool _active = false;
  bool _permissionPending = false;
  int _generation = 0;
  String? _selected;

  // Serialize native open/close calls across hotplug and lifecycle changes.
  Future<void> _enqueue(Future<void> Function() operation) {
    _operations = _operations.then((_) => operation()).catchError((
      Object error,
    ) {
      if (_active) {
        phase = CameraPhase.error;
        message = 'Could not open the microscope. Reconnect it and tap Retry.';
        notifyListeners();
      }
    });
    return _operations;
  }

  @override
  Future<void> start() async {
    if (_active) return;
    _active = true;
    final generation = ++_generation;
    phase = CameraPhase.connecting;
    message = 'Looking for your microscope…';
    notifyListeners();
    try {
      final supported = await UvcCamera.isSupported();
      if (!_active || generation != _generation) return;
      if (!supported) {
        phase = CameraPhase.unsupported;
        message = 'This Android device does not support USB host cameras.';
        notifyListeners();
        return;
      }
      _devices = UvcCamera.deviceEventStream.listen(
        (event) {
          if (!_active) return;
          if (event.type == UvcCameraDeviceEventType.attached) {
            if (_selected == null) unawaited(_discover());
          } else if (event.device.name == _selected) {
            if (event.type == UvcCameraDeviceEventType.connected) {
              final generation = _generation;
              unawaited(_enqueue(() => _open(event.device, generation)));
            } else if (event.type == UvcCameraDeviceEventType.detached ||
                event.type == UvcCameraDeviceEventType.disconnected) {
              ++_generation;
              _selected = null;
              textureId = null;
              phase = CameraPhase.waiting;
              message = 'Microscope disconnected. Plug it in to resume.';
              notifyListeners();
              unawaited(_enqueue(_close));
            }
          }
        },
        onError: (Object error) {
          phase = CameraPhase.error;
          message =
              'USB connection failed. Reconnect the microscope and retry.';
          notifyListeners();
        },
      );
      await _discover();
    } catch (_) {
      if (!_active || generation != _generation) return;
      phase = CameraPhase.error;
      message = 'Unable to access USB cameras. Tap Retry.';
      notifyListeners();
    }
  }

  Future<void> _discover() async {
    if (!_active || _permissionPending || _selected != null) return;
    _permissionPending = true;
    final generation = _generation;
    try {
      final devices = (await UvcCamera.getDevices()).values
          .where((d) => d.vendorId == 0x05e3 && d.productId == 0xf12b)
          .toList();
      if (!_active || generation != _generation) return;
      // Select only the inspected ST301; unrelated USB peripherals are ignored.
      if (devices.isEmpty) {
        phase = CameraPhase.waiting;
        message = 'Connect your USB-C microscope to begin.';
        notifyListeners();
        return;
      }
      final device = devices.first;
      phase = CameraPhase.connecting;
      message = 'Allow camera and USB access when Android asks.';
      notifyListeners();
      final permission = await Permission.camera.request();
      if (!_active || generation != _generation) return;
      if (!permission.isGranted) {
        phase = CameraPhase.permissionDenied;
        message = 'Allow Camera access in Settings, then tap Retry.';
        notifyListeners();
        return;
      }
      _selected = device.name;
      final allowed = await UvcCamera.requestDevicePermission(device);
      if (!_active || generation != _generation) return;
      if (!allowed) {
        _selected = null;
        phase = CameraPhase.permissionDenied;
        message =
            'USB access was declined. Tap Retry and allow the microscope.';
        notifyListeners();
      } else {
        // The connected event can precede this result. _open is idempotent.
        await _enqueue(() => _open(device, generation));
      }
    } catch (_) {
      if (_active && generation == _generation) {
        _selected = null;
        phase = CameraPhase.error;
        message = 'Could not connect. Unplug the microscope and tap Retry.';
        notifyListeners();
      }
    } finally {
      _permissionPending = false;
    }
  }

  Future<void> _open(UvcCameraDevice device, int generation) async {
    if (!_active || generation != _generation || _controller != null) return;
    final controller = UvcCameraController(
      device: device,
      resolutionPreset: UvcCameraResolutionPreset.low,
    );
    try {
      await controller.initialize();
      if (!_active || generation != _generation) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      textureId = controller.textureId;
      aspectRatio = controller.value.previewMode!.aspectRatio;
      _errors = controller.cameraErrorEvents.listen((event) {
        textureId = null;
        phase = CameraPhase.error;
        message = 'The microscope stream stopped. Tap Retry to reconnect.';
        notifyListeners();
      });
      _snapButton.reset();
      _buttons = controller.cameraButtonEvents.listen((event) {
        if (_snapButton.update(button: event.button, state: event.state) &&
            _active &&
            phase == CameraPhase.live) {
          emitHardwareCapture();
        }
      });
      phase = CameraPhase.live;
      message = 'Microscope connected';
      notifyListeners();
    } catch (_) {
      try {
        await controller.dispose();
      } catch (_) {
        /* Failed initialization. */
      }
      rethrow;
    }
  }

  Future<void> _close() async {
    await _buttons?.cancel();
    _buttons = null;
    _snapButton.reset();
    await _errors?.cancel();
    _errors = null;
    final controller = _controller;
    _controller = null;
    textureId = null;
    if (controller != null) {
      try {
        await controller.dispose();
      } catch (_) {
        /* USB may be detached. */
      }
    }
  }

  @override
  Future<void> stop() async {
    _active = false;
    ++_generation;
    _selected = null;
    await _devices?.cancel();
    _devices = null;
    await _enqueue(_close);
    phase = CameraPhase.waiting;
  }

  @override
  Future<String> capture() async {
    final controller = _controller;
    if (phase != CameraPhase.live || controller == null) {
      throw StateError('Microscope disconnected');
    }
    return (await controller.takePicture()).path;
  }
}
