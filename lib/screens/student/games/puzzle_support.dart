import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

const puzzleMistakeMessage = 'روح ركز بالمحاضرة أحسنلك';

String puzzleVictoryMessage(int seconds) =>
    'مبروك!! خسرت ${_formatPuzzleTime(seconds)} من وقتك';

String puzzleTimeLabel(int elapsed) => 'الوقت ${_formatPuzzleTime(elapsed)}';

String _formatPuzzleTime(int elapsed) {
  final minutes = (elapsed ~/ 60).toString().padLeft(2, '0');
  final seconds = (elapsed % 60).toString().padLeft(2, '0');
  return '\u2066$minutes:$seconds\u2069';
}

Future<bool> confirmPuzzleRestart(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('بدء جولة جديدة؟'),
        content: const Text('ستُعاد اللوحة ويبدأ العداد من الصفر.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ابدأ من جديد'),
          ),
        ],
      ),
    ) ??
    false;

void showPuzzleRules(BuildContext context, String rules) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('طريقة اللعب'),
      content: Text(rules),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('حسناً'),
        ),
      ],
    ),
  );
}

class PuzzleNotice extends StatelessWidget {
  const PuzzleNotice({super.key, required this.message, required this.won});

  final String message;
  final bool won;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        tileColor: won ? colors.primaryContainer : colors.errorContainer,
        iconColor: won ? colors.onPrimaryContainer : colors.onErrorContainer,
        textColor: won ? colors.onPrimaryContainer : colors.onErrorContainer,
        leading: Icon(
          won ? Icons.emoji_events_outlined : Icons.warning_amber_rounded,
        ),
        title: Text(message),
      ),
    );
  }
}

class PuzzleClock {
  PuzzleClock() {
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycleChange);
  }

  final _stopwatch = Stopwatch();
  final _elapsed = ValueNotifier(0);
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _playing = false;

  ValueListenable<int> get elapsed => _elapsed;
  int get seconds => _elapsed.value;

  void start() {
    _playing = true;
    _resume();
  }

  void finish() {
    _playing = false;
    _pause();
  }

  void reset() {
    finish();
    _stopwatch.reset();
    _elapsed.value = 0;
  }

  void dispose() {
    _lifecycle.dispose();
    _timer?.cancel();
    _stopwatch.stop();
    _elapsed.dispose();
  }

  void _onLifecycleChange(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _playing) {
      _resume();
    } else {
      _pause();
    }
  }

  void _resume() {
    if (_stopwatch.isRunning) return;
    _stopwatch.start();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _publish());
  }

  void _pause() {
    _timer?.cancel();
    _timer = null;
    _stopwatch.stop();
    _publish();
  }

  void _publish() => _elapsed.value = _stopwatch.elapsed.inSeconds;
}
