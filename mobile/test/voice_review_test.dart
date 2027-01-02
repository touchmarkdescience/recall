import 'package:flutter_test/flutter_test.dart';
import 'package:recall_mobile/recall_api.dart';
import 'package:recall_mobile/voice_review.dart';

void main() {
  final reference = DateTime.utc(2027, 1, 2, 7, 30);

  test(
    'Anand stays explicit and an unrelated or duplicate contact stays unlinked',
    () {
      final unrelated = RecallContact({'id': 'other', 'name': 'Anand Office'});
      final exact = RecallContact({'id': 'correct', 'name': 'Anand'});
      final draft = localVoiceReview('Follow up with Anand today.', reference)!;
      expect(draft['contactName'], 'Anand');
      expect(voiceReviewContactId('Anand', [unrelated]), isNull);
      expect(voiceReviewContactId(' Anand ', [unrelated, exact]), 'correct');
      expect(voiceReviewContactId('Anand', [exact, exact]), isNull);
      final action = (draft['actions'] as List).single as Map;
      expect(action['timeSpecified'], isFalse);
      expect(action['dueAt'], '2027-01-01T18:30:00.000Z');
    },
  );

  test('local review keeps independent times for a meeting and an alert', () {
    final draft = localVoiceReview(
      'Meet Arjun tomorrow at 3 PM, remind me tonight at 6 PM.',
      reference,
    )!;
    final actions = draft['actions'] as List;
    expect(draft['contactName'], 'Arjun');
    expect(actions.map((action) => action['kind']), ['meeting', 'reminder']);
    expect(actions.map((action) => action['dueAt']), [
      '2027-01-03T09:30:00.000Z',
      '2027-01-02T12:30:00.000Z',
    ]);
  });

  test(
    'local review handles ordinal dates, a next clock and a relative delay',
    () {
      Map action(String input) =>
          (localVoiceReview(input, reference)!['actions'] as List).single
              as Map;
      final dateOnly = action('Call Priya on the 20th.');
      expect(dateOnly['dueAt'], '2027-01-19T18:30:00.000Z');
      expect(dateOnly['timeSpecified'], isFalse);
      expect(
        action(
          'Set a reminder for 5:00 a.m. to prepare a presentation with Arumugam.',
        )['dueAt'],
        '2027-01-02T23:30:00.000Z',
      );
      expect(
        action('Remind me to call Sujay in 15 minutes.')['dueAt'],
        '2027-01-02T07:45:00.000Z',
      );
    },
  );

  test(
    'ambiguous clocks and notes with multiple requests use server extraction',
    () {
      for (final note in [
        'Call Anand tomorrow at 3.',
        'Call Anand at 3 PM.',
        'Meet Arjun tomorrow at 3 PM or 6 PM.',
        'Call Anand and Priya tomorrow.',
        'Call Priya on the 32nd.',
        'Call my client today.',
        'Call Anand Monday.',
        'Meet Anand tomorrow.',
        'Set a reminder for 5 AM to prepare and send the presentation with Anand.',
      ]) {
        expect(localVoiceReview(note, reference), isNull, reason: note);
      }
    },
  );
}
