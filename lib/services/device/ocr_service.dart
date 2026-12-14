import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Extracted text payload returned by [OcrService].
class OcrResult {
  const OcrResult({
    required this.text,
    required this.lineCount,
    required this.blockCount,
  });

  final String text;
  final int lineCount;
  final int blockCount;

  /// Whether any non-whitespace text was recognized.
  bool get hasText => text.trim().isNotEmpty;
}

/// Thrown when on-device ML Kit OCR is invoked on an unsupported platform or
/// fails to initialize.
class OcrUnavailableException implements Exception {
  const OcrUnavailableException([
    this.message =
        'On-device OCR is only available on Android and iOS. Use AI vision extraction or paste text manually on this platform.',
  ]);

  final String message;

  @override
  String toString() => 'OcrUnavailableException: $message';
}

/// On-device optical character recognition wrapper using Google ML Kit.
class OcrService {
  OcrService({this._recognizer});

  TextRecognizer? _recognizer;
  bool _disposed = false;

  /// Whether on-device ML Kit text recognition is supported on this platform.
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Extracts text and line count from a local image file at [imagePath].
  ///
  /// Throws [OcrUnavailableException] on Web/desktop or if the native recognizer
  /// is unavailable.
  Future<OcrResult> extractTextFromPath(String imagePath) async {
    if (!isSupported) {
      throw const OcrUnavailableException();
    }
    if (imagePath.trim().isEmpty) {
      throw ArgumentError.value(
        imagePath,
        'imagePath',
        'Image path cannot be empty.',
      );
    }

    try {
      final recognizer = _getOrCreateRecognizer();
      final inputImage = InputImage.fromFilePath(imagePath);
      final recognized = await recognizer.processImage(inputImage);

      final lineCount = recognized.blocks.fold<int>(
        0,
        (total, block) => total + block.lines.length,
      );

      return OcrResult(
        text: recognized.text.trim(),
        lineCount: lineCount,
        blockCount: recognized.blocks.length,
      );
    } on MissingPluginException catch (error) {
      throw OcrUnavailableException(
        'On-device OCR plugin is not available (${error.message ?? 'missing plugin'}).',
      );
    } on PlatformException catch (error) {
      throw OcrUnavailableException(
        error.message ?? 'Failed to run on-device text recognition.',
      );
    }
  }

  TextRecognizer _getOrCreateRecognizer() {
    if (_disposed) {
      _disposed = false;
    }
    return _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
  }

  /// Releases native ML Kit text recognizer resources.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final recognizer = _recognizer;
    _recognizer = null;
    if (recognizer == null || !isSupported) return;
    try {
      await recognizer.close();
    } on MissingPluginException {
      // Safe no-op in tests or environments without platform channels.
    } on PlatformException {
      // Ignore cleanup errors on teardown.
    }
  }
}
