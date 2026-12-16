import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/camera_source.dart';
import '../data/photo_repository.dart';

class CameraViewModel extends ChangeNotifier {
  CameraViewModel(this.source, this.photos) {
    source.addListener(_changed);
    _hardwareSubscription = source.hardwareCaptures.listen((_) {
      if (_disposed ||
          !_foreground ||
          saving ||
          hasPendingPhoto ||
          source.phase != CameraPhase.live ||
          _hardwareDebounce != null) {
        return;
      }
      _hardwareDebounce = Timer(const Duration(milliseconds: 300), () {
        _hardwareDebounce = null;
      });
      unawaited(capture());
    });
  }
  late final StreamSubscription<void> _hardwareSubscription;
  Timer? _hardwareDebounce;
  bool _foreground = false;
  final CameraSource source;
  final PhotoRepository photos;
  bool saving = false;
  bool _disposed = false;
  Future<void> _lifecycle = Future<void>.value();
  String? notice;
  String? _pendingPhoto;
  bool get canCapture =>
      !_disposed &&
      !saving &&
      (_pendingPhoto != null || source.phase == CameraPhase.live);
  bool get hasPendingPhoto => _pendingPhoto != null;
  void _changed() {
    if (!_disposed) {
      source.setHardwareCaptureEnabled(
        _foreground &&
            !saving &&
            !hasPendingPhoto &&
            source.phase == CameraPhase.live,
      );
      notifyListeners();
    }
  }

  Future<void> setActive(bool active) {
    _foreground = active;
    if (!active) source.setHardwareCaptureEnabled(false);
    _lifecycle = _lifecycle
        .then((_) async {
          if (_disposed) return;
          if (active) {
            await source.start();
          } else {
            await source.stop();
          }
          _changed();
        })
        .catchError((Object error) {
          notice = 'Camera connection failed. Tap Retry.';
          _changed();
        });
    return _lifecycle;
  }

  Future<void> retry() async {
    await setActive(false);
    await setActive(true);
  }

  Future<void> capture() async {
    if (!canCapture) return;
    saving = true;
    notice = null;
    _changed();
    try {
      _pendingPhoto ??= await source.capture();
      await photos.save(_pendingPhoto!);
      _pendingPhoto = null;
      notice = 'Photo saved to your photo library.';
    } on PhotoAccessDenied {
      notice = 'Allow Photos access in Settings, then tap Save again.';
    } catch (_) {
      notice = _pendingPhoto != null
          ? 'Could not save the photo. Tap Save again to retry.'
          : 'Could not capture. Check the microscope connection and retry.';
    } finally {
      saving = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _hardwareDebounce?.cancel();
    unawaited(_hardwareSubscription.cancel());
    source.setHardwareCaptureEnabled(false);
    source.removeListener(_changed);
    _lifecycle
        .then((_) async {
          await source.stop();
          source.dispose();
        })
        .catchError((Object _) {
          /* App teardown. */
        });
    super.dispose();
  }
}
