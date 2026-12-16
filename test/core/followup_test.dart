import 'package:flutter_test/flutter_test.dart';
import 'package:salesup/core/followup.dart';

void main() {
  group('overdue (Excel Log R)', () {
    test('open, set and before the reference date', () {
      expect(
          isFollowUpOverdue(
              nextFollowUp: '2026-12-14', statusCode: 'OPEN', refDate: '2026-12-15'),
          isTrue);
      expect(
          isFollowUpOverdue(
              nextFollowUp: '2026-12-14',
              statusCode: 'IN_PROGRESS',
              refDate: '2026-12-15'),
          isTrue);
    });

    test('not overdue on the day itself, when closed or when blank', () {
      expect(
          isFollowUpOverdue(
              nextFollowUp: '2026-12-15', statusCode: 'OPEN', refDate: '2026-12-15'),
          isFalse);
      expect(
          isFollowUpOverdue(
              nextFollowUp: '2026-12-01', statusCode: 'CLOSED', refDate: '2026-12-15'),
          isFalse);
      expect(
          isFollowUpOverdue(
              nextFollowUp: null, statusCode: 'OPEN', refDate: '2026-12-15'),
          isFalse);
      expect(
          isFollowUpOverdue(
              nextFollowUp: '', statusCode: 'OPEN', refDate: '2026-12-15'),
          isFalse);
    });
  });

  test('next follow-up chips: +1 day, +3 days, +1 week (across month end)',
      () {
    expect(followUpShortcutDate(FollowUpShortcut.plus1d, '2026-12-31'),
        '2027-01-01');
    expect(followUpShortcutDate(FollowUpShortcut.plus3d, '2026-12-30'),
        '2027-01-02');
    expect(followUpShortcutDate(FollowUpShortcut.plus1w, '2026-02-25'),
        '2026-03-04');
  });

  test('reminder time comes from the setting', () {
    expect(reminderAtFor('2026-12-20', '09:00'), '2026-12-20T09:00');
    expect(reminderAtFor('2026-12-20', '7:30'), '2026-12-20T07:30');
    expect(reminderAtFor('2026-12-20', 'bad'), '2026-12-20T09:00');
    expect(reminderAtFor(null, '09:00'), isNull);
  });

  test('normalizeTime', () {
    expect(normalizeTime('9:05'), '09:05');
    expect(normalizeTime('23:59'), '23:59');
    expect(normalizeTime('24:00'), isNull);
    expect(normalizeTime('12:60'), isNull);
    expect(normalizeTime(null), isNull);
  });

  test('dictation appends to what is already typed', () {
    expect(appendDictation('', 'hello'), 'hello');
    expect(appendDictation('Called him.', 'he wants a quote'),
        'Called him. he wants a quote');
    expect(appendDictation('Line\n', 'next'), 'Line\nnext');
    expect(appendDictation('text', '  '), 'text');
    expect(appendDictation('اتصلت', 'يريد عرض سعر'), 'اتصلت يريد عرض سعر');
  });

  test('formatDuration', () {
    expect(formatDuration(Duration.zero), '0:00');
    expect(formatDuration(const Duration(seconds: 65)), '1:05');
    expect(formatDuration(const Duration(minutes: 12, seconds: 3)), '12:03');
  });
}
