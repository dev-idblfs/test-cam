import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scalp_scope/main.dart';
import 'package:scalp_scope/ui/camera_view_model.dart';

import 'fakes.dart';

void main() {
  testWidgets(
    'one capture button enables on connection and confirms local save',
    (tester) async {
      final camera = FakeCamera();
      final photos = FakePhotos();
      await tester.pumpWidget(
        ScalpScopeApp(model: CameraViewModel(camera, photos)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      camera.connect();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Capture'));
      await tester.pumpAndSettle();
      expect(find.text('Photo saved to your photo library.'), findsOneWidget);
      expect(photos.writes, 1);
      camera.disconnect();
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1024, 1366),
  ]) {
    testWidgets('camera screen fits $size with large text', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        ScalpScopeApp(model: CameraViewModel(FakeCamera(), FakePhotos())),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Capture'), findsOneWidget);
    });
  }
}
