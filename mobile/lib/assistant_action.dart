import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminder_time.dart';

/// A shortcut bypasses review only when the normal parser has enough detail.
Map<String, dynamic>? prepareAssistantSave(
  Map<String, dynamic> extraction,
  String transcript,
  DateTime now,
) {
  final parsed = resolveReminderTiming(extraction, transcript, now);
  if (parsed['timingNote'] != null) return null;
  final extracted = parsed['actions'] as List? ?? [];
  if (extracted.isEmpty || extracted.length > 20) return null;

  final ist = tz.getLocation('Asia/Kolkata');
  final today = tz.TZDateTime.from(now, ist);
  final startOfToday = tz.TZDateTime(ist, today.year, today.month, today.day);
  final actions = <Map<String, dynamic>>[];
  for (final item in extracted) {
    final action = Map<String, dynamic>.from(item as Map);
    final kind = action['kind'];
    final title = '${action['title'] ?? ''}'.trim();
    final dueAt = DateTime.tryParse('${action['dueAt'] ?? ''}');
    final timed =
        action['timeSpecified'] == true ||
        (action['timeSpecified'] == null && dueAt != null);
    final lead = (action['reminderMinutes'] as num?)?.toInt() ?? 0;

    if (!['follow_up', 'reminder', 'meeting'].contains(kind) ||
        title.isEmpty ||
        title.length > 500 ||
        (action['timeChoices'] as List? ?? []).length > 1 ||
        action['scheduleWarning'] != null ||
        (timed
            ? dueAt == null ||
                  !dueAt.isAfter(now) ||
                  ![0, 10, 30, 60, 1440].contains(lead)
            : kind != 'follow_up' ||
                  (dueAt != null && dueAt.isBefore(startOfToday)))) {
      return null;
    }
    actions.add({
      'kind': kind,
      'title': title,
      'dueAt': (dueAt ?? startOfToday).toUtc().toIso8601String(),
      'timeSpecified': timed,
      'reminderMinutes': timed ? lead : 0,
      'durationMinutes': 30,
    });
  }

  final matched = '${parsed['matchedContactId'] ?? ''}';
  final person = '${parsed['contactName'] ?? ''}'.trim();
  final summary = '${parsed['summary'] ?? ''}'.trim();
  return {
    'transcript': transcript,
    'summary': summary.isEmpty ? transcript : summary,
    'contactId': matched,
    'contactName': matched.isEmpty ? person : '',
    'actions': actions,
  };
}

String assistantSaveConfirmation(
  List<Map<String, dynamic>> actions,
  DateTime now,
) {
  if (actions.length != 1) return 'Saved ${actions.length} actions in Recall.';
  final action = actions.single;
  final kind = switch (action['kind']) {
    'reminder' => 'reminder',
    'meeting' => 'meeting',
    _ => 'follow-up',
  };
  final title = (action['title'] as String)
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'[.!?]+$'), '');
  final shortTitle = title.length > 100
      ? '${title.substring(0, 100).trimRight()}…'
      : title;
  final due = DateTime.parse(action['dueAt'] as String);
  final ist = tz.getLocation('Asia/Kolkata');
  final localDue = tz.TZDateTime.from(due, ist);
  final today = tz.TZDateTime.from(now, ist);
  final difference = DateTime.utc(
    localDue.year,
    localDue.month,
    localDue.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final day = switch (difference) {
    0 => 'today',
    1 => 'tomorrow',
    _ => DateFormat('EEEE, MMMM d', 'en_US').format(localDue),
  };
  final schedule = action['timeSpecified'] == true
      ? '$day at ${DateFormat('h:mm a', 'en_US').format(localDue)} India time'
      : '$day, any time';
  return 'Saved your $kind in Recall. $shortTitle. Scheduled for $schedule.';
}

String? androidReminderTranscript(String words) {
  final timeAlternative = RegExp(
    r'\b(?:or|versus|instead)\s+(?:(?:at|by|around|on|in)\s+)?'
    r'(?:\d|one\b|two\b|three\b|four\b|five\b|six\b|seven\b|'
    r'eight\b|nine\b|ten\b|eleven\b|twelve\b|noon\b|midnight\b|'
    r'today\b|tomorrow\b|tonight\b|(?:mon|tues|wednes|thurs|fri|satur|sun)day\b)',
    caseSensitive: false,
  );
  if (timeAlternative.hasMatch(words)) return null;

  final reminderCue = RegExp(
    r'^(?:remind me|(?:set|create|add)(?: me)? (?:a )?reminder)\b',
    caseSensitive: false,
  );
  return reminderCue.hasMatch(words) ? words : 'Remind me to $words';
}
