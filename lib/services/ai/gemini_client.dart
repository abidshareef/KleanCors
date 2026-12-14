import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';

/// Base exception type for all AI client and parsing failures.
sealed class AiException implements Exception {
  const AiException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Thrown when an operation requires a Gemini API key but none is configured.
final class MissingApiKeyException extends AiException {
  const MissingApiKeyException([
    super.message = 'Gemini API key is not configured.',
  ]);
}

/// Thrown when the Gemini API rejects requests due to quota or rate limits.
final class AiRateLimitException extends AiException {
  const AiRateLimitException([
    super.message = 'Gemini API rate limit exceeded. Please try again shortly.',
  ]);
}

/// Thrown on network connectivity failures, timeouts, or upstream HTTP errors.
final class AiNetworkException extends AiException {
  const AiNetworkException(super.message, {this.statusCode});

  final int? statusCode;
}

/// Thrown when the Gemini response payload cannot be decoded or violates the
/// expected schema.
final class AiParseException extends AiException {
  const AiParseException(super.message);
}

/// Lightweight REST client for the Google Gemini `generateContent` endpoint.
class GeminiClient {
  GeminiClient({
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 25),
    int maxRetries = 2,
    this.initialRetryDelay = const Duration(milliseconds: 500),
  })  : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _maxRetries = maxRetries < 0 ? 0 : maxRetries;

  static const String _baseUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';

  final http.Client _httpClient;
  final bool _ownsClient;
  final Duration timeout;
  final int _maxRetries;
  final Duration initialRetryDelay;

  /// Sends a text or multimodal prompt to Gemini and returns the generated text.
  ///
  /// Throws [MissingApiKeyException], [AiRateLimitException],
  /// [AiNetworkException], or [AiParseException] on failure. Never includes raw
  /// API keys in thrown error messages.
  Future<String> generateContent({
    required ApiConfig config,
    required String prompt,
    String? systemInstruction,
    Uint8List? imageBytes,
    String mimeType = 'image/jpeg',
    bool expectJson = false,
    double temperature = 0.2,
  }) async {
    final apiKey = config.apiKey.trim();
    if (apiKey.isEmpty) {
      throw const MissingApiKeyException();
    }

    final model = config.model.trim().isEmpty
        ? AppConfig.defaultGeminiModel
        : config.model.trim();
    if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(model)) {
      throw const AiParseException(
        'Invalid Gemini model name. Use letters, numbers, dots, underscores, or hyphens.',
      );
    }

    final uri = Uri.parse('$_baseUrl/$model:generateContent');
    final parts = <Map<String, dynamic>>[
      {'text': prompt},
    ];
    if (imageBytes != null && imageBytes.isNotEmpty) {
      parts.add({
        'inlineData': {
          'mimeType': mimeType,
          'data': base64Encode(imageBytes),
        },
      });
    }

    final body = <String, dynamic>{
      'contents': [
        {'role': 'user', 'parts': parts},
      ],
      'generationConfig': {
        'temperature': temperature,
        if (expectJson) 'responseMimeType': 'application/json',
      },
      if (systemInstruction != null && systemInstruction.trim().isNotEmpty)
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction.trim()},
          ],
        },
    };

    final encodedBody = jsonEncode(body);
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'x-goog-api-key': apiKey,
    };

    Object? lastTransientError;

    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      if (attempt > 0) {
        final delay = initialRetryDelay * (1 << (attempt - 1));
        await Future<void>.delayed(delay);
      }

      try {
        final response = await _httpClient
            .post(uri, headers: headers, body: encodedBody)
            .timeout(timeout);

        final statusCode = response.statusCode;

        if (statusCode >= 200 && statusCode < 300) {
          return _extractTextFromResponse(response.body, apiKey);
        }

        if (statusCode == 429) {
          lastTransientError = const AiRateLimitException();
          if (attempt < _maxRetries) continue;
          throw lastTransientError;
        }

        if (statusCode == 503 || statusCode == 502 || statusCode == 504) {
          lastTransientError = AiNetworkException(
            'Gemini service temporarily unavailable (HTTP $statusCode).',
            statusCode: statusCode,
          );
          if (attempt < _maxRetries) continue;
          throw lastTransientError;
        }

        if (statusCode == 401 || statusCode == 403) {
          throw AiNetworkException(
            'Gemini API key was rejected (HTTP $statusCode).',
            statusCode: statusCode,
          );
        }

        final detail = _extractErrorDetail(response.body, apiKey);
        throw AiNetworkException(
          detail == null
              ? 'Gemini request failed with HTTP $statusCode.'
              : 'Gemini request failed (HTTP $statusCode): $detail',
          statusCode: statusCode,
        );
      } on MissingApiKeyException {
        rethrow;
      } on AiRateLimitException {
        rethrow;
      } on AiParseException {
        rethrow;
      } on AiNetworkException catch (error) {
        final isRetryable = error.statusCode == 502 ||
            error.statusCode == 503 ||
            error.statusCode == 504;
        if (!isRetryable || attempt >= _maxRetries) rethrow;
        lastTransientError = error;
      } on TimeoutException {
        lastTransientError = const AiNetworkException(
          'Gemini request timed out.',
        );
        if (attempt >= _maxRetries) throw lastTransientError;
      } on SocketException catch (error) {
        lastTransientError = AiNetworkException(
          _sanitize('Network error reaching Gemini: ${error.message}', apiKey),
        );
        if (attempt >= _maxRetries) throw lastTransientError;
      } on http.ClientException catch (error) {
        lastTransientError = AiNetworkException(
          _sanitize('HTTP client error reaching Gemini: ${error.message}', apiKey),
        );
        if (attempt >= _maxRetries) throw lastTransientError;
      }
    }

    if (lastTransientError is AiException) {
      throw lastTransientError;
    }
    throw const AiNetworkException('Gemini request failed after retries.');
  }

  /// Verifies whether [config] can reach the Gemini endpoint and produce a
  /// valid response. Returns `false` if unconfigured or on any failure.
  Future<bool> testConnection(ApiConfig config) async {
    if (!config.isConfigured) return false;
    try {
      final reply = await generateContent(
        config: config,
        prompt: 'Reply with OK.',
        temperature: 0.0,
      );
      return reply.trim().isNotEmpty;
    } on AiException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Releases the underlying [http.Client] if owned by this instance.
  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  String _extractTextFromResponse(String rawBody, String apiKey) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (error) {
      throw AiParseException(
        _sanitize('Invalid JSON from Gemini API: $error', apiKey),
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const AiParseException('Unexpected Gemini response shape.');
    }

    final promptFeedback = decoded['promptFeedback'];
    if (promptFeedback is Map<String, dynamic>) {
      final blockReason = promptFeedback['blockReason'];
      if (blockReason is String && blockReason.trim().isNotEmpty) {
        throw AiParseException('Gemini blocked the prompt ($blockReason).');
      }
    }

    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) {
      throw const AiParseException('Gemini returned no response candidates.');
    }

    final firstCandidate = candidates.first;
    if (firstCandidate is! Map<String, dynamic>) {
      throw const AiParseException('Malformed Gemini candidate entry.');
    }

    final content = firstCandidate['content'];
    if (content is! Map<String, dynamic>) {
      throw const AiParseException('Gemini candidate is missing content.');
    }

    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) {
      throw const AiParseException('Gemini candidate content has no parts.');
    }

    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map<String, dynamic>) {
        final text = part['text'];
        if (text is String) {
          buffer.write(text);
        }
      }
    }

    final result = buffer.toString().trim();
    if (result.isEmpty) {
      throw const AiParseException('Gemini returned an empty text payload.');
    }
    return result;
  }

  String? _extractErrorDetail(String rawBody, String apiKey) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final message = error['message'];
          if (message is String && message.trim().isNotEmpty) {
            return _sanitize(message.trim(), apiKey);
          }
        }
      }
    } catch (_) {
      // Ignore unparseable error bodies and fall back to status code.
    }
    return null;
  }

  String _sanitize(String message, String apiKey) {
    if (apiKey.isEmpty) return message;
    return message.replaceAll(apiKey, '[REDACTED]');
  }
}
