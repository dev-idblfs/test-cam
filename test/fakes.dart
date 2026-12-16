import 'dart:async';

import 'package:scalp_scope/data/camera_source.dart';
import 'package:scalp_scope/data/photo_repository.dart';

class FakeCamera extends CameraSource {
  int captures = 0;
  final calls = <String>[];
  Completer<String>? pendingCapture;
  void pressSnap() => emitHardwareCapture();
  @override
  Future<void> start() async {
    calls.add('start');
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  @override
  Future<String> capture() async {
    captures++;
    return pendingCapture == null
        ? '/temporary/scalp.jpg'
        : pendingCapture!.future;
  }

  void connect() {
    phase = CameraPhase.live;
    textureId = 1;
    notifyListeners();
  }

  void disconnect() {
    phase = CameraPhase.waiting;
    textureId = null;
    notifyListeners();
  }
}

class FakePhotos extends PhotoRepository {
  int writes = 0;
  Object? failure;
  @override
  Future<void> save(String path) async {
    writes++;
    if (failure != null) throw failure!;
  }
}
