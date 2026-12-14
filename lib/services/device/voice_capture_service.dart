import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Error categories raised by [VoiceCaptureService].
enum VoiceCaptureErrorCode {
  permissionDenied,
  unavailable,
  notInitialized,
  recognitionFailed,
}

/// Typed exception thrown when voice dictation cannot initialize or start.
class VoiceCaptureException implements Exception {
  const VoiceCaptureException(this.code, this.message, [this.cause]);

  final VoiceCaptureErrorCode code;
  final String message;
  final Object? cause;

  @override
  String toString() => 'VoiceCaptureException(${code.name}): $message';
}

/// Wrapper around [SpeechToText] with status callbacks and permission/platform
/// error handling.
class VoiceCaptureService {
  VoiceCaptureService({SpeechToText? speechToText})
      : _speech = speechToText ?? SpeechToText();

  final SpeechToText _speech;

  void Function(String status)? _statusCallback;
  void Function(String message, {bool permanent})? _errorCallback;

  /// Whether speech recognition was initialized and is ready to listen.
  bool get isAvailable => _speech.isAvailable;

  /// Whether the microphone is currently actively listening.
  bool get isListening => _speech.isListening;

  /// Initializes the speech recognizer and checks microphone permission.
  ///
  /// Returns `true` if speech capture is ready; returns `false` and invokes
  /// [onError] if permission was denied or speech services are unavailable.
  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String message, {bool permanent})? onError,
  }) async {
    _statusCallback = onStatus;
    _errorCallback = onError;

    try {
      final ready = await _speech.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
      );
      if (!ready) {
        final hasPerm = await _safeHasPermission();
        final message = hasPerm
            ? 'Speech recognition service is unavailable on this device.'
            : 'Microphone permission is required for voice capture.';
        _errorCallback?.call(message, permanent: !hasPerm);
      }
      return ready;
    } on MissingPluginException {
      _errorCallback?.call(
        'Voice capture is not supported on this platform.',
        permanent: true,
      );
      return false;
    } on PlatformException catch (error) {
      _errorCallback?.call(
        error.message ?? 'Unable to initialize speech recognition.',
        permanent: true,
      );
      return false;
    }
  }

  /// Starts a speech recognition listening session, streaming partial and final
  /// transcripts via [onResult].
  ///
  /// Throws [VoiceCaptureException] if initialization fails or listening cannot
  /// start.
  Future<void> startListening({
    required void Function(String text, {required bool isFinal}) onResult,
    void Function(double level)? onSoundLevel,
    String? localeId,
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 4),
  }) async {
    if (!isAvailable) {
      final ready = await initialize(
        onStatus: _statusCallback,
        onError: _errorCallback,
      );
      if (!ready) {
        final hasPerm = await _safeHasPermission();
        throw VoiceCaptureException(
          hasPerm
              ? VoiceCaptureErrorCode.unavailable
              : VoiceCaptureErrorCode.permissionDenied,
          hasPerm
              ? 'Speech recognition is unavailable on this device.'
              : 'Microphone permission was denied. Grant access in settings to dictate tasks.',
        );
      }
    }

    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          onResult(result.recognizedWords, isFinal: result.finalResult);
        },
        onSoundLevelChange: onSoundLevel,
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.dictation,
          partialResults: true,
          cancelOnError: false,
          autoPunctuation: true,
          listenFor: listenFor,
          pauseFor: pauseFor,
          localeId: localeId,
        ),
      );
    } on SpeechToTextNotInitializedException catch (error) {
      throw VoiceCaptureException(
        VoiceCaptureErrorCode.notInitialized,
        'Speech recognition has not been initialized.',
        error,
      );
    } on PlatformException catch (error) {
      throw VoiceCaptureException(
        VoiceCaptureErrorCode.recognitionFailed,
        error.message ?? 'Could not start voice capture.',
        error,
      );
    }
  }

  /// Stops listening gracefully and allows the engine to deliver a final
  /// transcript.
  Future<void> stopListening() async {
    if (!isAvailable && !isListening) return;
    try {
      await _speech.stop();
    } on MissingPluginException {
      // Safe no-op on unsupported platforms.
    } on PlatformException {
      // Ignore stop errors if session already ended.
    }
  }

  /// Cancels the active listening session immediately without waiting for a
  /// final result.
  Future<void> cancel() async {
    if (!isAvailable && !isListening) return;
    try {
      await _speech.cancel();
    } on MissingPluginException {
      // Safe no-op on unsupported platforms.
    } on PlatformException {
      // Ignore cancel errors if session already ended.
    }
  }

  Future<bool> _safeHasPermission() async {
    try {
      return await _speech.hasPermission;
    } catch (_) {
      return false;
    }
  }

  void _handleStatus(String status) {
    _statusCallback?.call(status);
  }

  void _handleError(SpeechRecognitionError error) {
    final normalized = error.errorMsg.toLowerCase();
    final friendlyMessage = switch (normalized) {
      'error_permission' => 'Microphone permission was denied.',
      'error_no_match' => 'No speech was detected. Try speaking closer to the mic.',
      'error_speech_timeout' => 'Listening timed out due to silence.',
      'error_network' || 'error_network_timeout' =>
        'Network error interrupted speech recognition.',
      'error_audio_error' => 'Audio input error while recording.',
      _ => 'Speech recognition error (${error.errorMsg}).',
    };
    _errorCallback?.call(friendlyMessage, permanent: error.permanent);
  }
}
