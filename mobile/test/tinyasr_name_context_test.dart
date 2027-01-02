import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:recall_mobile/android_tinyasr.dart';

void main() {
  test('Name hints preserve spelling and cap the per-recording vocabulary', () {
    final context = tinyAsrNameContext([
      '  arumugam ',
      'Dr.  ஸ்ரீ பிரியா',
      'உமா',
      'Anita, add a meeting',
      'Room 5',
      ...List.generate(
        25,
        (index) => 'Contact ${String.fromCharCode(65 + index)}',
      ),
    ]);
    final names = context.split(', ');
    expect(names.take(3), ['Arumugam', 'Arjun', 'Priya']);
    expect(names.where((name) => name.toLowerCase() == 'arumugam').length, 1);
    expect(names, containsAll(['Dr. ஸ்ரீ பிரியா', 'உமா']));
    expect(names, isNot(contains('Room 5')));
    expect(context, isNot(contains('add a meeting')));
    expect(names.length, 20);
    expect(utf8.encode(context).length, lessThanOrEqualTo(1024));
  });
}
