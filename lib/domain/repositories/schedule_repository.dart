import '../models/schedule_block.dart';

/// Persistence contract for scheduled focus blocks ([ScheduleBlock]).
abstract interface class ScheduleRepository {
  /// Returns all blocks overlapping the local calendar date of [date],
  /// ordered chronologically by `startTime`.
  Future<List<ScheduleBlock>> getForDate(DateTime date);

  /// Returns all persisted schedule blocks ordered by `startTime`.
  Future<List<ScheduleBlock>> getAll();

  /// Returns the block with [id], or `null` if not found.
  Future<ScheduleBlock?> getById(String id);

  /// Creates or updates [block] transactionally.
  Future<void> save(ScheduleBlock block);

  /// Creates or updates all [blocks] in a single transaction.
  Future<void> saveAll(List<ScheduleBlock> blocks);

  /// Atomically replaces schedule blocks for [date]. When [preserveLocked] is
  /// `true`, existing blocks marked `isLocked` on that date are retained.
  Future<void> replaceScheduleForDate(
    DateTime date,
    List<ScheduleBlock> blocks, {
    bool preserveLocked = true,
  });

  /// Deletes the block with [id].
  Future<void> delete(String id);

  /// Deletes all persisted schedule blocks.
  Future<void> deleteAll();
}
