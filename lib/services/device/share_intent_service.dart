import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Content shared into Klean Cors from another Android app via `ACTION_SEND`
/// or `ACTION_PROCESS_TEXT`.
class SharedPayload {
  const SharedPayload({
    this.text,
    this.imagePath,
  });

  final String? text;
  final String? imagePath;

  /// Whether non-empty shared text is present.
  bool get hasText => text != null && text!.trim().isNotEmpty;

  /// Whether a local cached image file path is present.
  bool get hasImage => imagePath != null && imagePath!.trim().isNotEmpty;

  /// Whether neither text nor image was provided.
  bool get isEmpty => !hasText && !hasImage;

  factory SharedPayload.fromMap(Map<Object?, Object?> map) {
    final rawText = map['text']?.toString().trim();
    final rawImagePath = map['imagePath']?.toString().trim();
    return SharedPayload(
      text: (rawText == null || rawText.isEmpty) ? null : rawText,
      imagePath:
          (rawImagePath == null || rawImagePath.isEmpty) ? null : rawImagePath,
    );
  }
}

/// Bridges Android share intents over [MethodChannel] (`com.voiddeamon.klean_cors/share`).
class ShareIntentService {
  ShareIntentService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'com.voiddeamon.klean_cors/share';

  final MethodChannel _channel;
  final StreamController<SharedPayload> _controller =
      StreamController<SharedPayload>.broadcast();
  bool _listening = false;

  /// Whether Android share intent bridging is active on the current platform.
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Stream of payloads shared while the app is already running (`onNewIntent`).
  Stream<SharedPayload> get onSharedContent => _controller.stream;

  /// Registers the platform method call handler for live share events.
  void startListening() {
    if (!isSupported || _listening) return;
    _listening = true;
    _channel.setMethodCallHandler(_handleMethodCall);
  }

  /// Reads the share payload that cold-started the app, if any.
  Future<SharedPayload?> getInitialSharedContent() async {
    if (!isSupported) return null;
    try {
      final result = await _channel.invokeMethod<Object?>(
        'getInitialSharedContent',
      );
      if (result is! Map<Object?, Object?>) return null;
      final payload = SharedPayload.fromMap(result);
      return payload.isEmpty ? null : payload;
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> _handleMethodCall(MethodCall call) async {
    if (call.method != 'onSharedContent') return;
    final args = call.arguments;
    if (args is! Map<Object?, Object?>) return;
    final payload = SharedPayload.fromMap(args);
    if (!payload.isEmpty && !_controller.isClosed) {
      _controller.add(payload);
    }
  }

  /// Detaches the method call handler and closes the stream controller.
  Future<void> dispose() async {
    if (_listening && isSupported) {
      _channel.setMethodCallHandler(null);
      _listening = false;
    }
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}
