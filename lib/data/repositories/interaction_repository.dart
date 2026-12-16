import '../../core/followup.dart';
import '../daos/interactions_dao.dart';
import '../db/database.dart';
import 'settings_repository.dart';

class InteractionRepository {
  InteractionRepository(this._dao, this._settings);
  final InteractionsDao _dao;
  final SettingsRepository _settings;

  Stream<List<InteractionListItem>> watchList(
    InteractionFilter filter, {
    required String today,
    FollowUpQueueBounds queue = const FollowUpQueueBounds(),
    int? limit,
  }) =>
      _dao.watchList(filter, today: today, queue: queue, limit: limit);

  Stream<QueueCounts> watchQueueCounts(
          {required String today, required String weekEnd}) =>
      _dao.watchQueueCounts(today: today, weekEnd: weekEnd);

  Future<Interaction?> getById(String id) => _dao.getById(id);

  Future<List<Attachment>> getVoiceNotes(String interactionId) =>
      _dao.getAttachments(interactionId);

  Future<InteractionDraft> _withReminder(InteractionDraft d) async {
    final s = await _settings.get();
    return InteractionDraft(
      customerId: d.customerId,
      occurredOn: d.occurredOn,
      occurredTime: d.occurredTime,
      contactTypeId: d.contactTypeId,
      subject: d.subject,
      conversation: d.conversation,
      outcomeId: d.outcomeId,
      statusId: d.statusId,
      nextAction: d.nextAction,
      nextFollowUp: d.nextFollowUp,
      reminderAt: reminderAtFor(d.nextFollowUp, s.reminderTime),
      handledBy: d.handledBy,
    );
  }

  /// Creates an interaction (log number assigned here) with its voice notes.
  /// The reminder time comes from the reminder setting (default 09:00).
  Future<Interaction> create(InteractionDraft draft,
          {List<VoiceNoteDraft> voiceNotes = const []}) async =>
      _dao.insert(await _withReminder(draft), voiceNotes: voiceNotes);

  Future<void> update(
    String id,
    InteractionDraft draft, {
    List<VoiceNoteDraft> voiceNotes = const [],
    Set<String> removedAttachmentIds = const {},
  }) async =>
      _dao.update(id, await _withReminder(draft),
          voiceNotes: voiceNotes, removedAttachmentIds: removedAttachmentIds);

  Future<void> setStatus(String id, String statusId) =>
      _dao.setStatus(id, statusId);

  Future<void> delete(String id) => _dao.setDeleted(id, deleted: true);
  Future<void> restore(String id) => _dao.setDeleted(id, deleted: false);
}
