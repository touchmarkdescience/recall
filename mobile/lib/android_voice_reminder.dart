import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'recall_ui.dart';

class AndroidVoiceReminder extends StatefulWidget {
  final Future<String?> Function(String prompt) listen;
  final Future<Object> Function(String transcript) save;

  const AndroidVoiceReminder({
    super.key,
    required this.listen,
    required this.save,
  });

  @override
  State<AndroidVoiceReminder> createState() => _AndroidVoiceReminderState();
}

class _AndroidVoiceReminderState extends State<AndroidVoiceReminder> {
  String message = 'Say what you want to be reminded about and when.';
  bool busy = true;
  bool saved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) capture();
    });
  }

  Future<void> capture() async {
    try {
      // Only use speech returned by a recognizer launched from this screen.
      // The shortcut launch intent never supplies or saves reminder text.
      for (var attempt = 0; attempt < 2; attempt++) {
        final words = await widget.listen(message);
        if (!mounted) return;
        if (words == null || words.trim().isEmpty) {
          finish('No reminder was saved.');
          return;
        }
        setState(() => message = 'Checking your reminder…');
        final result = await widget.save(words);
        if (!mounted) return;
        if (result is Map<String, String>) {
          final alerts = switch (result['alerts']) {
            'off' => ' Phone alerts are turned off.',
            'check' => ' Open Recall’s Settings to check phone alerts.',
            _ => '',
          };
          finish('${result['confirmation']}$alerts', didSave: true);
          return;
        }
        if (result != 'clarify') {
          finish(switch (result) {
            'signIn' => 'Sign in to Recall, then try the command again.',
            'busy' =>
              'Recall is already saving a request. Try again in a moment.',
            _ =>
              'Could not confirm the save. Check your Recall actions before trying again.',
          });
          return;
        }
        setState(() {
          message =
              'Say the reminder again and include a future time, with AM or PM.';
        });
      }
      finish('No reminder was saved. Include a clear future date and time.');
    } on PlatformException {
      if (mounted) finish('Voice recognition is unavailable on this phone.');
    }
  }

  void finish(String text, {bool didSave = false}) {
    setState(() {
      message = text;
      busy = false;
      saved = didSave;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Voice reminder')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          RecallSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  saved ? Icons.check_circle_outline : Icons.mic_none_rounded,
                  color: recallInk,
                  size: 32,
                ),
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    message,
                    style: const TextStyle(fontSize: 17, color: recallInk),
                  ),
                ),
                if (busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
