import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'data/camera_source.dart';
import 'data/android_camera_source.dart';
import 'data/apple_camera_source.dart';
import 'data/photo_repository.dart';
import 'ui/camera_screen.dart';
import 'ui/camera_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final CameraSource source = Platform.isAndroid
      ? AndroidCameraSource()
      : AppleCameraSource();
  runApp(ScalpScopeApp(model: CameraViewModel(source, PhotoRepository())));
}

class ScalpScopeApp extends StatelessWidget {
  const ScalpScopeApp({super.key, required this.model});
  final CameraViewModel model;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Scalp Scope',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff82dfc2),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xff101414),
      useMaterial3: true,
    ),
    home: CameraScreen(model: model),
  );
}
