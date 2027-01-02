import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:recall_mobile/main.dart';
import 'package:recall_mobile/recall_api.dart';
import 'package:timezone/data/latest.dart' as tz;

class GuideTestApi extends RecallApi {
  GuideTestApi() : super(null);

  @override
  Future<Map<String, dynamic>> get(String route) async => switch (route) {
    'me' => {
      'user': {'id': 'guide-user', 'name': 'Mohan'},
    },
    _ => {'contacts': [], 'actions': []},
  };
}

void main() {
  setUpAll(tz.initializeTimeZones);

  testWidgets('Today and Settings open the same compact guide', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'seen_onboarding_v2': 'yes',
      'session': 'test-session',
    });
    await tester.pumpWidget(MaterialApp(home: Root(client: GuideTestApi())));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('How to use Recall'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Follow up with Richard'), findsOneWidget);
    await tester.tap(find.text('Reminder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('send the presentation'), findsOneWidget);
    await tester.tap(find.text('Voice reminder on Android'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Long-press the Recall app icon'),
      findsOneWidget,
    );
    expect(find.textContaining('send the presentation'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('How to use Recall'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Open Speak'), 180);
    await tester.tap(find.text('Open Speak'));
    await tester.pumpAndSettle();
    expect(find.byType(CapturePage), findsOneWidget);
  });
}
