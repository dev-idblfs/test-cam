import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/camera_source.dart';
import 'camera_view_model.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key, required this.model});
  final CameraViewModel model;
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  CameraViewModel get model => widget.model;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(model.setActive(true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs make the app inactive. Keep the session during dialogs.
    if (state == AppLifecycleState.resumed) unawaited(model.setActive(true));
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      unawaited(model.setActive(false));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final camera = model.source;
      final live = camera.phase == CameraPhase.live;
      final colors = Theme.of(context).colorScheme;
      return Scaffold(
        appBar: AppBar(title: const Text('Scalp Scope'), centerTitle: false),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: ColoredBox(
                      color: Colors.black,
                      child: SizedBox.expand(
                        child: live
                            ? Center(
                                child: AspectRatio(
                                  aspectRatio: camera.aspectRatio,
                                  child: camera.usesAppleView
                                      ? const UiKitView(
                                          viewType: 'scalp_scope/preview',
                                        )
                                      : Texture(textureId: camera.textureId!),
                                ),
                              )
                            : Center(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.usb_rounded,
                                        size: 48,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(height: 24),
                                      Text(
                                        camera.message,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 16),
                                      if (camera.phase ==
                                          CameraPhase.connecting)
                                        const CircularProgressIndicator()
                                      else if (camera.phase !=
                                          CameraPhase.unsupported)
                                        TextButton.icon(
                                          onPressed: model.retry,
                                          icon: const Icon(Icons.refresh),
                                          label: const Text('Retry'),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
              Flexible(
                flex: 0,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        live ? 'Live · USB microscope' : 'USB microscope',
                        style: TextStyle(
                          color: live
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(200, 64),
                        ),
                        onPressed: model.canCapture ? model.capture : null,
                        icon: model.saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.camera_alt_outlined),
                        label: Text(
                          model.saving
                              ? 'Saving…'
                              : model.hasPendingPhoto
                              ? 'Save again'
                              : 'Capture',
                        ),
                      ),
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          model.notice ??
                              'Photos save directly to your photo library.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
