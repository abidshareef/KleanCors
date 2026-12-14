import '_codec.dart';

/// Origin modality of a captured raw input.
enum CaptureType { text, image, voice, shared }

/// Processing pipeline state for a [CaptureRecord].
enum CaptureProcessingStatus { pending, parsed, clarificationNeeded, failed }

/// Immutable domain record representing raw user input before or after
/// AI/OCR task extraction.
class CaptureRecord {
  const CaptureRecord({
    required this.id,
    required this.captureType,
    required this.rawContent,
    this.imagePath,
    this.extractedText,
    this.processingStatus = CaptureProcessingStatus.pending,
    this.errorMessage,
    required this.createdAt,
  });

  final String id;
  final CaptureType captureType;
  final String rawContent;
  final String? imagePath;
  final String? extractedText;
  final CaptureProcessingStatus processingStatus;
  final String? errorMessage;
  final DateTime createdAt;

  /// Returns a copy with specified fields replaced. Pass `null` explicitly for
  /// nullable fields (`imagePath`, `extractedText`, `errorMessage`) to clear them.
  CaptureRecord copyWith({
    String? id,
    CaptureType? captureType,
    String? rawContent,
    Object? imagePath = unsetCopyValue,
    Object? extractedText = unsetCopyValue,
    CaptureProcessingStatus? processingStatus,
    Object? errorMessage = unsetCopyValue,
    DateTime? createdAt,
  }) {
    return CaptureRecord(
      id: id ?? this.id,
      captureType: captureType ?? this.captureType,
      rawContent: rawContent ?? this.rawContent,
      imagePath: identical(imagePath, unsetCopyValue)
          ? this.imagePath
          : imagePath as String?,
      extractedText: identical(extractedText, unsetCopyValue)
          ? this.extractedText
          : extractedText as String?,
      processingStatus: processingStatus ?? this.processingStatus,
      errorMessage: identical(errorMessage, unsetCopyValue)
          ? this.errorMessage
          : errorMessage as String?,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Serializes this capture into a SQLite/JSON-compatible map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'capture_type': captureType.name,
      'raw_content': rawContent,
      'image_path': imagePath,
      'extracted_text': extractedText,
      'processing_status': processingStatus.name,
      'error_message': errorMessage,
      'created_at': encodeIsoDateTime(createdAt),
    };
  }

  /// Hydrates a [CaptureRecord] from a SQLite row or JSON map.
  factory CaptureRecord.fromMap(Map<String, dynamic> map) {
    return CaptureRecord(
      id: map['id'] as String,
      captureType: decodeEnum(
        CaptureType.values,
        map['capture_type'] ?? map['captureType'],
        CaptureType.text,
      ),
      rawContent: (map['raw_content'] ?? map['rawContent'] ?? '') as String,
      imagePath: (map['image_path'] ?? map['imagePath']) as String?,
      extractedText: (map['extracted_text'] ?? map['extractedText']) as String?,
      processingStatus: decodeEnum(
        CaptureProcessingStatus.values,
        map['processing_status'] ?? map['processingStatus'],
        CaptureProcessingStatus.pending,
      ),
      errorMessage: (map['error_message'] ?? map['errorMessage']) as String?,
      createdAt: decodeIsoDateTime(map['created_at'] ?? map['createdAt']),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CaptureRecord &&
        other.id == id &&
        other.captureType == captureType &&
        other.rawContent == rawContent &&
        other.imagePath == imagePath &&
        other.extractedText == extractedText &&
        other.processingStatus == processingStatus &&
        other.errorMessage == errorMessage &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        captureType,
        rawContent,
        imagePath,
        extractedText,
        processingStatus,
        errorMessage,
        createdAt,
      );

  @override
  String toString() =>
      'CaptureRecord(id: $id, type: ${captureType.name}, status: ${processingStatus.name})';
}
