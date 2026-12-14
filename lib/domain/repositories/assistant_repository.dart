import '../models/assistant_message.dart';

/// Persistence contract for grounded assistant conversation history.
abstract interface class AssistantRepository {
  /// Returns stored messages ordered chronologically (`createdAt` ascending).
  /// When [limit] is provided, returns the most recent [limit] messages in
  /// chronological order.
  Future<List<AssistantMessage>> getMessages({int? limit});

  /// Persists a single [message].
  Future<void> saveMessage(AssistantMessage message);

  /// Deletes all stored assistant messages.
  Future<void> clearHistory();
}
