import 'dart:io';

import 'package:gal/gal.dart';

class PhotoRepository {
  /// Retain the temporary capture on failure so saving can be retried.
  Future<void> save(String path) async {
    if (!await Gal.hasAccess() && !await Gal.requestAccess()) {
      throw const PhotoAccessDenied();
    }
    await Gal.putImage(path);
    try {
      await File(path).delete();
    } on FileSystemException {
      /* Cache cleanup only. */
    }
  }
}

class PhotoAccessDenied implements Exception {
  const PhotoAccessDenied();
}
