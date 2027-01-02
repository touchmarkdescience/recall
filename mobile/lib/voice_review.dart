import 'recall_api.dart';
import 'reminder_time.dart';

// Match whole names only. Ignore spacing and case, keeping letters, numbers
// and punctuation inside names. Ambiguous contacts stay unlinked for review.
String _nameKey(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

String? voiceReviewContactId(String name, List<RecallContact> contacts) {
  final key = _nameKey(name);
  if (key.isEmpty) return null;
  final matches = contacts.where((contact) => _nameKey(contact.name) == key);
  final first = matches.firstOrNull;
  return first != null && matches.skip(1).isEmpty ? first.id : null;
}

const _clock = r'\d{1,2}(?::\d{2})?\s*[ap]\.?m\.?';
const _day = r'day after tomorrow|tomorrow|today';
const _name = r"[A-Za-z][A-Za-z'’-]*(?: +[A-Za-z][A-Za-z'’-]*){0,2}?";
const _ist = Duration(hours: 5, minutes: 30);

final _appointment = RegExp(
  r'^(call|meet(?:ing with)?|follow[ -]?up with) (' +
      _name +
      r')(?:(?: (' +
      _day +
      r'))|(?: on (?:the )?(\d{1,2})(?:st|nd|rd|th)?))(?: at (' +
      _clock +
      r'))?$',
  caseSensitive: false,
);
final _separateAlert = RegExp(
  r'[,\.]?\s+remind me (today|tonight|tomorrow) at (' + _clock + r')$',
  caseSensitive: false,
);
final _relative = RegExp(
  r'^remind me to call (' +
      _name +
      r') in (?:[a-z-]+|\d+) ?(?:minutes?|mins?|hours?|hrs?)$',
  caseSensitive: false,
);
final _nextClock = RegExp(
  r'^set (?:me )?a reminder for (' +
      _clock +
      r') to ((?:prepare|send|share) .{1,240} with (' +
      _name +
      r'))$',
  caseSensitive: false,
);
final _nonNameWord = RegExp(
  r'\b(?:a|an|the|my|our|him|her|them|client|customer|sir|with|then|and|or|for|about|regarding|at|by|on|before|after|later|today|tomorrow|tonight|next|week|month|again|back|please|morning|afternoon|evening|noon|midnight|now|am|pm|to|not)\b',
  caseSensitive: false,
);

Map<String, dynamic> _action(
  String kind,
  String title,
  DateTime? due, {
  required bool timed,
}) => {
  'kind': kind,
  'title': title,
  'dueAt': due?.toIso8601String(),
  'timeSpecified': timed,
  'reminderMinutes': 0,
};

DateTime? _calendarDay(String? relative, String? number, DateTime now) {
  final local = now.toUtc().add(_ist);
  if (relative != null) {
    final offset = switch (relative.toLowerCase()) {
      'today' => 0,
      'tomorrow' => 1,
      _ => 2,
    };
    return DateTime.utc(local.year, local.month, local.day + offset);
  }
  if (number == null) return null;
  final day = int.parse(number);
  if (day < 1 || day > 31) return null;
  for (var offset = 0; offset < 12; offset++) {
    final month = DateTime.utc(local.year, local.month + offset);
    final candidate = DateTime.utc(month.year, month.month, day);
    if (candidate.month == month.month && (offset > 0 || day >= local.day)) {
      return candidate;
    }
  }
  return null;
}

DateTime? _clockOnDay(String clock, DateTime day) {
  // Reuse the IST clock parser by giving it a reference within the target day.
  return spokenDatedClock('today at $clock', day);
}

/// High-confidence English patterns. Unrecognized phrases and invalid or
/// ambiguous schedules use the authenticated extraction endpoint as usual.
Map<String, dynamic>? localVoiceReview(String transcript, DateTime now) {
  final text = transcript.trim();
  if (text.length > 350 || text.contains(RegExp(r'[\r\n;]'))) return null;
  final note = text.replaceFirst(RegExp(r'[.!?]+$'), '');
  Map<String, dynamic>? result(
    String name,
    List<Map<String, dynamic>> actions,
  ) {
    if (_nonNameWord.hasMatch(name)) return null;
    return {'contactName': name, 'summary': text, 'actions': actions};
  }

  final relative = _relative.firstMatch(note);
  if (relative != null) {
    final due = relativeReminderTime(note, now);
    if (due == null) return null;
    return result(relative[1]!, [_action('reminder', note, due, timed: true)]);
  }
  final nextClock = _nextClock.firstMatch(note);
  if (nextClock != null) {
    if (RegExp(
      r'\b(?:and|then|also|at|by|today|tomorrow|tonight|before|after|remind)\b|\d|[,\.]',
      caseSensitive: false,
    ).hasMatch(nextClock[2]!)) {
      return null;
    }
    final today = spokenDatedClock('today at ${nextClock[1]}', now);
    if (today == null) return null;
    final due = today.isAfter(now) ? today : today.add(const Duration(days: 1));
    return result(nextClock[3]!, [
      _action('reminder', nextClock[2]!, due, timed: true),
    ]);
  }

  final alert = _separateAlert.firstMatch(note);
  final event = alert == null ? note : note.substring(0, alert.start).trim();
  final match = _appointment.firstMatch(event);
  if (match == null) return null;
  final meeting = match[1]!.toLowerCase().startsWith('meet');
  final day = _calendarDay(match[3], match[4], now);
  final clock = match[5];
  final due = clock == null
      ? day?.subtract(_ist)
      : day == null
      ? null
      : _clockOnDay(clock, day);
  if (day == null ||
      (clock != null && (due == null || !due.isAfter(now))) ||
      (meeting && clock == null)) {
    return null;
  }
  final actions = [
    _action(
      meeting ? 'meeting' : 'follow_up',
      event,
      due,
      timed: clock != null,
    ),
  ];
  if (alert != null) {
    final at = spokenDatedClock('${alert[1]} at ${alert[2]}', now);
    if (clock == null || at == null || !at.isAfter(now)) return null;
    actions.add(
      _action(
        'reminder',
        'Remind me ${alert[1]} at ${alert[2]}',
        at,
        timed: true,
      ),
    );
  }
  return result(match[2]!, actions);
}
