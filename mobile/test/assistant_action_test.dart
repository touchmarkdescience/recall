import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest.dart' as tz;

import 'package:recall_mobile/assistant_action.dart';

void main() {
  final now = DateTime.utc(2026, 12, 22, 12);
  const action = {'kind': 'follow_up', 'title': 'Call Arvind'};

  setUpAll(tz.initializeTimeZones);

  test('undated follow-up is due today in IST without an alert', () {
    final result = prepareAssistantSave(
      {
        'actions': [action],
      },
      'Follow up with Arvind',
      now,
    );

    final saved = (result!['actions'] as List).single as Map;
    expect(saved['dueAt'], '2026-12-21T18:30:00.000Z');
    expect(saved['timeSpecified'], false);
    expect(saved['reminderMinutes'], 0);
  });

  test('a clear reminder keeps its spoken time', () {
    final result = prepareAssistantSave(
      {
        'actions': [
          {...action, 'kind': 'reminder'},
        ],
      },
      'Remind me tomorrow at 11 a.m. to call Arvind',
      now,
    );

    final saved = (result!['actions'] as List).single as Map;
    expect(saved['dueAt'], '2026-12-23T05:30:00.000Z');
    expect(saved['timeSpecified'], true);
  });

  test('ambiguous or past timing does not save any actions', () {
    expect(
      prepareAssistantSave(
        {
          'actions': [
            {
              ...action,
              'timeChoices': ['2026-12-23T05:30:00Z', '2026-12-23T17:30:00Z'],
            },
          ],
        },
        'Call Arvind tomorrow at 11 or 23',
        now,
      ),
      isNull,
    );
    expect(
      prepareAssistantSave(
        {
          'actions': [
            action,
            {...action, 'kind': 'meeting', 'dueAt': '2026-12-22T10:00:00Z'},
          ],
        },
        'Follow up with Arvind and meet this morning',
        now,
      ),
      isNull,
    );
  });

  test('Siri reads back the saved action and its due time in India', () {
    expect(
      assistantSaveConfirmation([
        {
          'kind': 'reminder',
          'title': 'Check the proposal.',
          'dueAt': '2026-12-23T05:30:00Z',
          'timeSpecified': true,
        },
      ], now),
      'Saved your reminder in Recall. Check the proposal. Scheduled for tomorrow at 11:00 AM India time.',
    );
    expect(
      assistantSaveConfirmation([
        {...action, 'dueAt': '2026-12-21T18:30:00Z', 'timeSpecified': false},
      ], now),
      'Saved your follow-up in Recall. Call Arvind. Scheduled for today, any time.',
    );
  });

  test('Android voice rejects two spoken alternatives before extracting', () {
    expect(
      androidReminderTranscript('send it tomorrow at 3 or 5 p.m.'),
      isNull,
    );
    expect(
      androidReminderTranscript('check it today at three or five'),
      isNull,
    );
    expect(
      androidReminderTranscript('send the proposal for OriginBI by 6 p.m.'),
      'Remind me to send the proposal for OriginBI by 6 p.m.',
    );
  });
}
