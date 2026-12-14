import 'dart:convert';

import '_codec.dart';

/// Speaker role in an assistant conversation.
enum MessageRole { user, assistant }

/// Immutable chat message exchanged with the grounded schedule assistant.
class AssistantMessage {
  AssistantMessage({
    required this.id,
    required this.role,
    required this.content,
    List<String> citedTaskIds = const [],
    required this.createdAt,
    this.isError = false,
  }) : citedTaskIds = List<String>.unmodifiable(citedTaskIds);

  final String id;
  final MessageRole role;
  final String content;
  final List<String> citedTaskIds;
  final DateTime createdAt;
  final bool isError;

  /// Returns a copy with specified fields replaced.
  AssistantMessage copyWith({
    String? id,
    MessageRole? role,
    String? content,
    List<String>? citedTaskIds,
    DateTime? createdAt,
    bool? isError,
  }) {
    return AssistantMessage(
      id: id ?? this.id,
      role: role ?? this.role,
      content: content ?? this.content,
      citedTaskIds: citedTaskIds ?? this.citedTaskIds,
      createdAt: createdAt ?? this.createdAt,
      isError: isError ?? this.isError,
    );
  }

  /// Serializes this message into a SQLite/JSON-compatible map.
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'role': role.name,
      'content': content,
      'cited_task_ids': jsonEncode(citedTaskIds),
      'created_at': encodeIsoDateTime(createdAt),
      'is_error': encodeBool(isError),
    };
  }

  /// Hydrates an [AssistantMessage] from a SQLite row or JSON map.
  factory AssistantMessage.fromMap(Map<String, dynamic> map) {
    return AssistantMessage(
      id: map['id'] as String,
      role: decodeEnum(MessageRole.values, map['role'], MessageRole.assistant),
      content: (map['content'] as String?) ?? '',
      citedTaskIds: decodeStringList(
        map['cited_task_ids'] ?? map['citedTaskIds'],
      ),
      createdAt: decodeIsoDateTime(map['created_at'] ?? map['createdAt']),
      isError: decodeBool(map['is_error'] ?? map['isError']),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AssistantMessage &&
        other.id == id &&
        other.role == role &&
        other.content == content &&
        listEquals(other.citedTaskIds, citedTaskIds) &&
        other.createdAt == createdAt &&
        other.isError == isError;
  }

  @override
  int get hashCode => Object.hash(
        id,
        role,
        content,
        Object.hashAll(citedTaskIds),
        createdAt,
        isError,
      );

  @override
  String toString() =>
      'AssistantMessage(id: $id, role: ${role.name}, isError: $isError)';
}
