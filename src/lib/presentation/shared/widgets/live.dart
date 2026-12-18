import 'dart:async';
import 'package:flutter/material.dart';
import 'package:agrisphere/business/shared/shared_logic.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';

/// NFR-02: refresh a screen when another user changes machinery availability,
/// warehouse space or product stock (the server sends 'catalog:changed').
mixin LiveRefresh<T extends StatefulWidget> on State<T> {
  StreamSubscription<String>? _live;
  Timer? _wait;

  /// [kinds]: 'machinery', 'warehouse', 'listing'.
  void listenLive(Set<String> kinds, VoidCallback onChange) {
    if (kinds.isEmpty) return;
    _live = SharedLogic.liveChanges.where(kinds.contains).listen((_) {
      _wait?.cancel();
      _wait = Timer(const Duration(milliseconds: 300), () {
        if (mounted) onChange();
      });
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    _wait?.cancel();
    super.dispose();
  }
}

/// Counts down a hold (cart stock, a booking slot, warehouse space), e.g. "Kept for you: 28:41".
/// When it reaches zero it calls [onEnd] (usually: reload the screen).
class HoldTimer extends StatefulWidget {
  final num secondsLeft;
  final String label;
  final VoidCallback? onEnd;
  const HoldTimer({super.key, required this.secondsLeft, this.label = 'Kept for you', this.onEnd});
  @override
  State<HoldTimer> createState() => _HoldTimerState();
}

class _HoldTimerState extends State<HoldTimer> {
  late DateTime _end;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _end = DateTime.now().add(Duration(seconds: widget.secondsLeft.round()));
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (DateTime.now().isAfter(_end)) {
        _t?.cancel();
        widget.onEnd?.call();
      }
      setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = _end.difference(DateTime.now());
    final s = left.isNegative ? 0 : left.inSeconds;
    final mm = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    final low = s < 300;
    final color = low ? const Color(0xFFDC2626) : const Color(0xFFD97706);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.timer_outlined, size: 14, color: color),
      const SizedBox(width: 4),
      Text('${tr(widget.label)}: $mm:$ss', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
    ]);
  }
}
