import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// Error categories raised by [ImageCaptureService].
enum ImageCaptureErrorCode {
  permissionDenied,
  cameraUnavailable,
  unsupportedSource,
  failed,
}

/// Typed exception thrown when image capture or gallery selection fails.
class ImageCaptureException implements Exception {
  const ImageCaptureException(this.code, this.message, [this.cause]);

  final ImageCaptureErrorCode code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'ImageCaptureException(${code.name}): $message';
}

/// Normalized image payload returned across Android, iOS, and Web.
class CapturedImageResult {
  const CapturedImageResult({
    required this.bytes,
    required this.path,
    required this.mimeType,
    required this.name,
  });

  final Uint8List bytes;
  final String? path;
  final String mimeType;
  final String name;
}

/// Cross-platform wrapper around [ImagePicker] for camera and gallery capture.
class ImageCaptureService {
  ImageCaptureService({ImagePicker? picker})
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// Captures an image from the device camera.
  ///
  /// Returns `null` if the user cancels the capture flow.
  /// Throws [ImageCaptureException] if permission is denied or no camera exists.
  Future<CapturedImageResult?> pickFromCamera({
    double? maxWidth = 1920,
    double? maxHeight = 1920,
    int? imageQuality = 88,
  }) {
    return _pick(
      source: ImageSource.camera,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
  }

  /// Selects an image from the device photo library or file picker.
  ///
  /// Returns `null` if the user cancels selection.
  /// Throws [ImageCaptureException] if permission is denied or reading fails.
  Future<CapturedImageResult?> pickFromGallery({
    double? maxWidth = 1920,
    double? maxHeight = 1920,
    int? imageQuality = 88,
  }) {
    return _pick(
      source: ImageSource.gallery,
      maxWidth: maxWidth,
      maxHeight: maxHeight,
      imageQuality: imageQuality,
    );
  }

  Future<CapturedImageResult?> _pick({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
  }) async {
    try {
      if (!_picker.supportsImageSource(source)) {
        throw ImageCaptureException(
          ImageCaptureErrorCode.unsupportedSource,
          source == ImageSource.camera
              ? 'Camera capture is not supported on this platform.'
              : 'Gallery selection is not supported on this platform.',
        );
      }

      final file = await _picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );
      if (file == null) return null;

      final bytes = await file.readAsBytes();
      final name = file.name.trim().isNotEmpty ? file.name.trim() : 'image.jpg';
      final path = (!kIsWeb && file.path.trim().isNotEmpty) ? file.path : null;

      return CapturedImageResult(
        bytes: bytes,
        path: path,
        mimeType: _resolveMimeType(file.mimeType, name),
        name: name,
      );
    } on ImageCaptureException {
      rethrow;
    } on PlatformException catch (error) {
      throw _mapPlatformException(error, source);
    } on UnimplementedError catch (error) {
      throw ImageCaptureException(
        ImageCaptureErrorCode.unsupportedSource,
        'Image capture is unavailable on this platform.',
        error,
      );
    } catch (error) {
      throw ImageCaptureException(
        ImageCaptureErrorCode.failed,
        'Could not load the selected image.',
        error,
      );
    }
  }

  ImageCaptureException _mapPlatformException(
    PlatformException error,
    ImageSource source,
  ) {
    final code = error.code.toLowerCase();
    if (code.contains('denied') || code.contains('permission')) {
      final target = source == ImageSource.camera ? 'Camera' : 'Photo library';
      return ImageCaptureException(
        ImageCaptureErrorCode.permissionDenied,
        '$target permission was denied. Enable access in system settings to continue.',
        error,
      );
    }
    if (code.contains('no_available_camera') || code.contains('camera')) {
      return ImageCaptureException(
        ImageCaptureErrorCode.cameraUnavailable,
        'No usable camera was found on this device.',
        error,
      );
    }
    return ImageCaptureException(
      ImageCaptureErrorCode.failed,
      error.message ?? 'Failed to capture image.',
      error,
    );
  }

  static String _resolveMimeType(String? reportedMime, String fileName) {
    final trimmedMime = reportedMime?.trim().toLowerCase() ?? '';
    if (trimmedMime.startsWith('image/')) {
      return trimmedMime;
    }

    final lower = fileName.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
    return 'image/jpeg';
  }
}
