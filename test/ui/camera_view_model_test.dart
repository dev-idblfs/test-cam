import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scalp_scope/data/photo_repository.dart';
import 'package:scalp_scope/ui/camera_view_model.dart';

import '../fakes.dart';

void main() {
  late FakeCamera camera;
  late FakePhotos photos;
  late CameraViewModel model;
  setUp(() {
    camera = FakeCamera();
    photos = FakePhotos();
    model = CameraViewModel(camera, photos);
  });
  tearDown(() => model.dispose());

  test(
    'physical Snap uses the same capture and photo-library save path',
    () async {
      await model.setActive(true);
      camera.connect();
      camera.pressSnap();
      await Future<void>.delayed(Duration.zero);
      expect(camera.captures, 1);
      expect(photos.writes, 1);
      expect(model.notice, contains('Photo saved'));
    },
  );

  test(
    'hardware bounce and presses during saving do not queue more photos',
    () async {
      await model.setActive(true);
      camera.connect();
      camera.pendingCapture = Completer<String>();
      camera.pressSnap();
      camera.pressSnap();
      expect(camera.captures, 1);
      camera.pendingCapture!.complete('/temporary/scalp.jpg');
      await Future<void>.delayed(Duration.zero);
      camera.pressSnap();
      await Future<void>.delayed(Duration.zero);
      expect(camera.captures, 1);
      expect(photos.writes, 1);
    },
  );

  test('Snap is ignored while backgrounded, disconnected or a failed photo awaits saving', () async {
    camera.pressSnap();
    await model.setActive(true);
    camera.pressSnap();
    expect(camera.captures, 0);
    camera.connect();
    await model.setActive(false);
    camera.pressSnap();
    expect(camera.captures, 0);
    await model.setActive(true);
    photos.failure = const PhotoAccessDenied();
    await model.capture();
    camera.pressSnap();
    await Future<void>.delayed(Duration.zero);
    expect(camera.captures, 1);
    expect(photos.writes, 1);
    expect(model.hasPendingPhoto, isTrue);
  });

  test('capture stays disabled until a microscope connects', () async {
    await model.capture();
    expect(camera.captures, 0);
    expect(model.canCapture, isFalse);
    camera.connect();
    await model.capture();
    expect(camera.captures, 1);
    expect(photos.writes, 1);
    expect(model.notice, contains('Photo saved'));
  });

  test('rapid presses produce one capture and one library write', () async {
    camera.connect();
    camera.pendingCapture = Completer<String>();
    final capture = model.capture();
    await model.capture();
    expect(model.canCapture, isFalse);
    expect(camera.captures, 1);
    camera.pendingCapture!.complete('/temporary/scalp.jpg');
    await capture;
    expect(photos.writes, 1);
  });

  test(
    'denied library access preserves the capture for saving after unplugging',
    () async {
      camera.connect();
      photos.failure = const PhotoAccessDenied();
      await model.capture();
      expect(model.notice, contains('Allow Photos'));
      expect(model.hasPendingPhoto, isTrue);
      camera.disconnect();
      photos.failure = null;
      expect(model.canCapture, isTrue);
      await model.capture();
      expect(camera.captures, 1);
      expect(photos.writes, 2);
      expect(model.hasPendingPhoto, isFalse);
      expect(model.canCapture, isFalse);
    },
  );

  test('a failed write never reports success', () async {
    camera.connect();
    photos.failure = StateError('Disk full');
    await model.capture();
    expect(model.notice, contains('Could not save'));
    expect(model.hasPendingPhoto, isTrue);
    expect(model.saving, isFalse);
  });

  test('pause and resume are ordered before retry reconnects', () async {
    final start = model.setActive(true);
    final stop = model.setActive(false);
    final resume = model.setActive(true);
    await Future.wait([start, stop, resume]);
    await model.retry();
    expect(camera.calls, ['start', 'stop', 'start', 'stop', 'start']);
  });

  test(
    'finishing a capture after screen disposal does not notify a dead view',
    () async {
      camera.connect();
      camera.pendingCapture = Completer<String>();
      final capture = model.capture();
      model.dispose();
      camera.pendingCapture!.complete('/temporary/scalp.jpg');
      await capture;
      expect(photos.writes, 1);
      // Avoid a second dispose in tearDown.
      model = CameraViewModel(FakeCamera(), FakePhotos());
    },
  );
}
