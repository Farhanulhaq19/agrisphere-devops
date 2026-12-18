import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';

/// Availability calendar: one cell per day, coloured free / partly booked / full.
/// Used on the machine page (booked slots) and the warehouse page (free tons per day).
enum DayState { free, part, full }

class DayCalendar extends StatelessWidget {
  final DateTime start;
  final int days;
  final DayState Function(int i) stateOf;
  final String? Function(int i)? labelOf;
  const DayCalendar({super.key, required this.start, required this.days, required this.stateOf, this.labelOf});

  static const _free = Color(0xFF16A34A);
  static const _part = Color(0xFFF59E0B);
  static const _full = Color(0xFFDC2626);

  @override
  Widget build(BuildContext context) {
    final names = AppLang.isUrdu ? const ['پیر', 'منگل', 'بدھ', 'جمعرات', 'جمعہ', 'ہفتہ', 'اتوار'] : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final lead = start.weekday - 1; // empty cells before the first day
    final cells = lead + days;
    return AppCard(
      child: Column(children: [
        Row(children: [for (final n in names) Expanded(child: Center(child: Text(n, style: const TextStyle(fontSize: 10, color: C.grey, fontWeight: FontWeight.w700))))]),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, mainAxisSpacing: 4, crossAxisSpacing: 4, childAspectRatio: 0.9),
          itemBuilder: (_, k) {
            if (k < lead) return const SizedBox.shrink();
            final i = k - lead;
            final d = start.add(Duration(days: i));
            final st = stateOf(i);
            final c = st == DayState.free ? _free : (st == DayState.part ? _part : _full);
            final label = labelOf?.call(i);
            return Container(
              decoration: BoxDecoration(color: c.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(8), border: Border.all(color: c.withValues(alpha: i == 0 ? 1 : 0.35), width: i == 0 ? 1.6 : 1)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('${d.day}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: c)),
                if (label != null) Text(label, maxLines: 1, style: TextStyle(fontSize: 8.5, color: c, fontWeight: FontWeight.w600)),
              ]),
            );
          },
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 12, children: [
          _legend(_free, 'Free'),
          _legend(_part, 'Partly booked'),
          _legend(_full, 'Full'),
        ]),
      ]),
    );
  }

  Widget _legend(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 4),
        Text(tr(t), style: const TextStyle(fontSize: 11, color: C.grey)),
      ]);
}

/// Machine calendar from its booked slots: a day is full when booked for 8+ hours.
class MachineCalendar extends StatelessWidget {
  final List slots;
  final int days;
  const MachineCalendar({super.key, required this.slots, this.days = 35});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final ranges = [
      for (final s in slots)
        if (DateTime.tryParse('${(s as Map)['startAt']}') != null && DateTime.tryParse('${s['endAt']}') != null)
          (DateTime.parse('${s['startAt']}').toLocal(), DateTime.parse('${s['endAt']}').toLocal()),
    ];
    double hours(int i) {
      final d0 = start.add(Duration(days: i)), d1 = d0.add(const Duration(days: 1));
      var h = 0.0;
      for (final (a, b) in ranges) {
        final s = a.isAfter(d0) ? a : d0;
        final e = b.isBefore(d1) ? b : d1;
        if (e.isAfter(s)) h += e.difference(s).inMinutes / 60;
      }
      return h;
    }

    return DayCalendar(
      start: start,
      days: days,
      stateOf: (i) {
        final h = hours(i);
        return h <= 0 ? DayState.free : (h >= 8 ? DayState.full : DayState.part);
      },
      labelOf: (i) {
        final h = hours(i);
        return h > 0 && h < 8 ? '${h.round()}h' : null;
      },
    );
  }
}
