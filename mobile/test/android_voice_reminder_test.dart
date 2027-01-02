import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recall_mobile/main.dart';
import 'package:timezone/data/latest.dart' as tz;

import 'how_to_use_test.dart' show GuideTestApi;

class AndroidVoiceTestApi extends GuideTestApi {
  final posts = <String>[];

  @override
  Future<Map<String, dynamic>> post(
    String route,
    Map<String, dynamic> body,
  ) async {
    posts.add(route);
    if (route == 'extract') {
      expect(
        body['transcript'],
        'Remind me to check the proposal in five minutes',
      );
      return {
        'actions': [
          {'kind': 'reminder', 'title': 'Check the proposal'},
        ],
      };
    }
    final action = (body['actions'] as List).single as Map;
    expect(action['timeSpecified'], true);
    expect(action['kind'], 'reminder');
    return {'ok': true};
  }
}

void main() {
  setUpAll(tz.initializeTimeZones);

  testWidgets(
    'Android launcher shortcut saves only after capturing fresh speech',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({
        'seen_onboarding_v2': 'yes',
        'session': 'test-session',
      });
      final api = AndroidVoiceTestApi();
      final speech = Completer<String>();
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('recall/android_voice');
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'takeReminderRequest') return true;
        if (call.method == 'listenForReminder') return speech.future;
        throw MissingPluginException();
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(MaterialApp(home: Root(client: api)));
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Voice reminder'), findsOneWidget);
      expect(api.posts, isEmpty);

      speech.complete('check the proposal in five minutes');
      await tester.pumpAndSettle();
      expect(api.posts, ['extract', 'save']);
      expect(
        find.textContaining('Saved your reminder in Recall'),
        findsOneWidget,
      );
      expect(find.text('Review details'), findsNothing);
    },
  );
}
