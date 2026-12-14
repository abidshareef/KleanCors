import '../models/capture_record.dart';

/// Persistence contract for [CaptureRecord] entities.
abstract interface class CaptureRepository {
  /// Returns captures optionally filtered by [status], newest first.
  Future<List<CaptureRecord>> getAll({CaptureProcessingStatus? status});

  /// Returns the capture with [id], or `null` if not found.
  Future<CaptureRecord?> getById(String id);

  /// Creates or updates [record] transactionally.
  Future<void> save(CaptureRecord record);

  /// Updates processing metadata for capture [id].
  Future<void> updateStatus(
    String id,
    CaptureProcessingStatus status, {
    String? extractedText,
    String? errorMessage,
  });

  /// Deletes the capture with [id].
  Future<void> delete(String id);

  /// Deletes all persisted captures.
  Future<void> deleteAll();
}
