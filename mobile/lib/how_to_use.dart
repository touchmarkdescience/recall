import 'package:flutter/material.dart';

import 'recall_ui.dart';

class HowToUsePage extends StatefulWidget {
  final VoidCallback onSpeak;

  const HowToUsePage({super.key, required this.onSpeak});

  @override
  State<HowToUsePage> createState() => _HowToUsePageState();
}

enum _GuideTopic { practice, siri, google, watch }

class _HowToUsePageState extends State<HowToUsePage> {
  static const phrases = [
    (
      'Follow-up',
      'Follow up with Richard tomorrow about the proposal.',
      'Tomorrow · Any time · No individual alert',
    ),
    (
      'Meeting',
      'I have a meeting with Arvind tomorrow at 3 p.m.',
      'Tomorrow · 3:00 PM IST',
    ),
    (
      'Reminder',
      'Remind me tomorrow at 11 a.m. to send the presentation.',
      'Tomorrow · 11:00 AM IST',
    ),
  ];

  _GuideTopic? openTopic = _GuideTopic.practice;
  int phraseIndex = 0;

  Widget topic(
    _GuideTopic topic,
    IconData icon,
    String title,
    Widget content, {
    String? subtitle,
  }) {
    final expanded = openTopic == topic;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RecallSurface(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: expanded,
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                leading: Icon(icon, color: recallInk),
                title: Text(title),
                subtitle: subtitle == null ? null : Text(subtitle),
                trailing: Icon(
                  expanded ? Icons.expand_less : Icons.expand_more,
                  color: recallInk,
                ),
                onTap: () =>
                    setState(() => openTopic = expanded ? null : topic),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: content,
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final phrase = phrases[phraseIndex];
    return Scaffold(
      appBar: AppBar(title: const Text('How to use Recall')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            const RecallSurface(
              color: recallMint,
              padding: EdgeInsets.all(16),
              child: Text(
                'Tap Speak or type a note. Review the name, action and timing, then save. Enable notifications for timed alerts.',
              ),
            ),
            const SizedBox(height: 12),
            topic(
              _GuideTopic.practice,
              Icons.mic_none_rounded,
              'Practice phrases',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      for (var i = 0; i < phrases.length; i++)
                        ChoiceChip(
                          label: Text(phrases[i].$1),
                          selected: i == phraseIndex,
                          onSelected: (_) => setState(() => phraseIndex = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '“${phrase.$2}”',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(phrase.$3, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            topic(
              _GuideTopic.siri,
              Icons.record_voice_over_outlined,
              'Siri on iPhone',
              const Text(
                'On iOS 16 or later, sign in to Recall and say “Hey Siri, create in Recall.” When Siri asks for details, say one of the practice phrases. Recall saves clear requests automatically and Siri can read back what was saved.',
              ),
            ),
            topic(
              _GuideTopic.google,
              Icons.assistant_outlined,
              'Voice reminder on Android',
              const Text(
                'Long-press the Recall app icon and choose Voice reminder. '
                'Say the reminder and its time. A clear reminder saves automatically.',
              ),
              subtitle: 'Use the launcher shortcut',
            ),
            topic(
              _GuideTopic.watch,
              Icons.watch_outlined,
              'Apple Watch',
              const Text(
                'Sign in on your paired iPhone and tap Sync with iPhone on your Watch. Use New note to dictate, then Send to iPhone to review and save.',
              ),
            ),
            const SizedBox(height: 8),
            RecallPrimaryButton(label: 'Open Speak', onPressed: widget.onSpeak),
          ],
        ),
      ),
    );
  }
}
