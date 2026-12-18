import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/machinery/machinery_logic.dart';
import 'package:agrisphere/business/warehouse/warehouse_logic.dart';

/// Owner usage for the last 30 days: one bar per day, plus a line per machine / warehouse.
/// kind: 'machinery' ("Tractor busy 18 of 30 days") or 'warehouse' (how full, in percent).
class OwnerUsageCard extends StatefulWidget {
  final String kind;
  const OwnerUsageCard({super.key, required this.kind});
  @override
  State<OwnerUsageCard> createState() => _OwnerUsageCardState();
}

class _OwnerUsageCardState extends State<OwnerUsageCard> {
  Map? _d;

  bool get _mach => widget.kind == 'machinery';

  @override
  void initState() {
    super.initState();
    (_mach ? MachineryLogic.get('/machinery-owner/usage') : WarehouseLogic.get('/warehouse-owner/usage')).then((r) {
      if (mounted) setState(() => _d = r as Map);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_d == null) return const SizedBox.shrink();
    final perDay = ((_d!['perDay'] as List?) ?? const []).cast<Map>();
    final rows = ((_d![_mach ? 'machines' : 'warehouses'] as List?) ?? const []).cast<Map>();
    if (rows.isEmpty) return const SizedBox.shrink();
    final values = perDay.map((x) => toNum(_mach ? x['busy'] : x['percent']).toDouble()).toList();
    final top = _mach ? (rows.length.toDouble()) : 100.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle('Usage, last 30 days'),
      AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('${toNum(_d!['averagePercent']).round()}%', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: C.green)),
            const SizedBox(width: 8),
            Expanded(child: Text(tr(_mach ? 'average time your machines were working' : 'average space in use'), style: const TextStyle(fontSize: 12, color: C.grey))),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 70,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final v in values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Container(
                      height: top <= 0 ? 2 : (2 + 68 * (v / top).clamp(0.0, 1.0)),
                      decoration: BoxDecoration(color: v > 0 ? C.green : C.light, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                ),
            ]),
          ),
          Row(children: [
            Text(tr('30 days ago'), style: const TextStyle(fontSize: 10, color: C.grey)),
            const Spacer(),
            Text(tr('Today'), style: const TextStyle(fontSize: 10, color: C.grey)),
          ]),
          const Divider(height: 20),
          for (final r in rows.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(tr('${r['name']}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                  Text(
                    _mach ? '${toNum(r['busyDays'])}/30 ${tr('days')}' : '${toNum(r['averagePercent'])}% ${tr('full')}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (toNum(_mach ? r['percent'] : r['averagePercent']) / 100).clamp(0.0, 1.0).toDouble(),
                    minHeight: 6,
                    backgroundColor: C.light,
                    color: C.green,
                  ),
                ),
              ]),
            ),
        ]),
      ),
    ]);
  }
}
