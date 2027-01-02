import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'speech_capture.dart';

bool get androidSpeechPilot =>
    const bool.fromEnvironment('RECALL_ANDROID_STT_PILOT') &&
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android;

// A small pilot vocabulary complements the account's saved names. The hints
// guide decoding only and are never used to link a contact or rewrite text.
String tinyAsrNameContext(Iterable<String> savedNames) {
  const pilotNames = ['Arumugam', 'Arjun', 'Priya'];
  final seen = <String>{};
  final separators = RegExp(r'\s+');
  final name = RegExp(r"^[\p{L}\p{M} .’'-]+$", unicode: true);
  final context = <String>[];
  var size = 0;
  for (final raw in [...pilotNames, ...savedNames]) {
    final entry = raw.trim().replaceAll(separators, ' ');
    if (entry.length < 2 ||
        entry.length > 64 ||
        entry.split(' ').length > 4 ||
        !name.hasMatch(entry) ||
        !seen.add(entry.toLowerCase())) {
      continue;
    }
    final bytes = utf8.encode(entry).length;
    if (size + bytes + 2 > 1024) break;
    context.add(entry);
    size += bytes + 2;
    if (context.length == 20) break;
  }
  return context.join(', ');
}

class TinyAsrSpeechInput implements SpeechInput {
  TinyAsrSpeechInput(Iterable<String> savedNames)
    : _nameContext = tinyAsrNameContext(savedNames);

  final String _nameContext;
  static const _channel = MethodChannel('recall/tinyasr');
  void Function(String, bool)? _onResult;
  void Function(String)? _onStatus;

  @override
  Future<bool> initialize({
    required void Function(String, bool) onError,
    required void Function(String) onStatus,
  }) async {
    _onStatus = onStatus;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'partial') {
        _onResult?.call(call.arguments as String, false);
      } else if (call.method == 'failed') {
        onError('TinyASR could not capture this note.', true);
      }
    });
    return await _channel.invokeMethod<bool>('prepare') ?? false;
  }

  @override
  Future<void> listen({
    required Duration remaining,
    required void Function(String, bool) onResult,
    required void Function(double) onLevel,
  }) async {
    _onResult = onResult;
    await _channel.invokeMethod<void>('start', _nameContext);
  }

  @override
  Future<void> stop() async {
    final text = await _channel.invokeMethod<String>('stop');
    if (text != null) _onResult?.call(text, true);
    _onResult = null;
    _onStatus?.call('done');
  }

  @override
  Future<void> cancel() async {
    _onResult = null;
    _onStatus = null;
    _channel.setMethodCallHandler(null);
    await _channel.invokeMethod<void>('cancel');
  }
}
