import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/calendar.dart';
import 'package:agrisphere/presentation/shared/widgets/live.dart';
import 'package:agrisphere/presentation/shared/widgets/contact.dart';
import 'package:agrisphere/presentation/notifications/screens/chat.dart';
import 'package:agrisphere/presentation/product_selling/screens/favorites.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/location.dart';
import 'package:agrisphere/presentation/shared/widgets/media.dart';
import 'package:agrisphere/presentation/warehouse/screens/my_storage_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/request_storage_screen.dart';
import 'package:agrisphere/business/warehouse/warehouse_logic.dart';

class WarehouseDetailScreen extends StatefulWidget {
  final String warehouseId;
  const WarehouseDetailScreen({super.key, required this.warehouseId});
  @override
  State<WarehouseDetailScreen> createState() => _WarehouseDetailScreenState();
}

class _WarehouseDetailScreenState extends State<WarehouseDetailScreen> with LiveRefresh {
  late Future<dynamic> _f;

  @override
  void initState() {
    super.initState();
    listenLive(const {'warehouse'}, _reload);
    _f = WarehouseLogic.get('/warehouses/${widget.warehouseId}');
  }

  void _reload() => setState(() => _f = WarehouseLogic.get('/warehouses/${widget.warehouseId}'));

  Future<void> _request(Map w) async {
    final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => RequestStorageScreen(warehouse: w)));
    if (done == true && mounted) {
      await Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const MyStorageScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: Async(
        future: _f,
        onRetry: _reload,
        builder: (data) {
          final w = data as Map;
          final types = (w['storageTypes'] as List?) ?? [];
          final fac = (w['facilities'] as List?) ?? [];
          final canBook = '${w['status']}' == 'active' && w['isMine'] != true && toNum(w['availableTons']) > 0;
          return Column(
            children: [
              GreenHeader(
                eyebrow: '${w['city'] ?? ''}',
                title: '${w['name']}',
                subtitle: '${w['ownerName'] ?? ''}',
                trailing: toNum(w['ratingCount']) > 0 ? Pill('${w['rating']} (${w['ratingCount']})', color: Colors.white) : null,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    PhotoGallery(photos: (w['photos'] as List?) ?? const [], kind: 'warehouse'),
                    const SizedBox(height: 10),
                    if (w['isMine'] != true)
                      Row(children: [
                        Expanded(
                          child: ChatWithButton(
                            to: '${w['owner']}',
                            toName: '${w['ownerName'] ?? 'Owner'}',
                            kind: 'warehouse',
                            refId: '${w['id']}',
                            title: '${w['name']}',
                            label: 'Chat with owner',
                          ),
                        ),
                        const SizedBox(width: 8),
                        FavoriteButton(kind: 'warehouse', id: '${w['id']}'),
                      ]),
                    if (w['isMine'] != true && '${w['ownerPhone'] ?? ''}'.isNotEmpty)
                      AppCard(
                        margin: const EdgeInsets.only(top: 10),
                        child: ContactRow(
                          label: 'Contact the owner',
                          name: '${w['ownerName'] ?? 'Owner'}',
                          phone: '${w['ownerPhone']}',
                          whatsappText: 'Assalam o Alaikum, I saw your ${w['name']} on AgriSphere.',
                        ),
                      ),
                    const SizedBox(height: 10),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('${numStr(toNum(w['availableTons']))} t free of ${numStr(toNum(w['capacityTons']))} t'), style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(value: (toNum(w['occupancy']) / 100).clamp(0.0, 1.0).toDouble(), minHeight: 8, backgroundColor: C.light, color: toNum(w['occupancy']) > 85 ? Colors.red : C.green),
                          ),
                          // free space of each storage type today (many farmers share one warehouse)
                          if (((w['space'] as List?) ?? const []).isNotEmpty && (w['space'] as List).first['shared'] != true) ...[
                            const SizedBox(height: 10),
                            for (final sp in (w['space'] as List))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(children: [
                                  Icon('${sp['storageType']}' == 'Cold Storage' ? Icons.ac_unit_rounded : Icons.warehouse_outlined, size: 18, color: C.green),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(tr('${sp['storageType']}'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                                  Text('${numStr(toNum(sp['freeTons']))} / ${numStr(toNum(sp['capacityTons']))} t ${tr('free')}',
                                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: toNum(sp['freeTons']) > 0 ? C.green : Colors.red)),
                                ]),
                              ),
                          ],
                          const SizedBox(height: 10),
                          InfoRow('Rate', '${rs(toNum(w['ratePerTonDay']))} per ton per day'),
                          InfoRow('Minimum booking', '${numStr(toNum(w['minTons']))} t'),
                          if ('${w['address'] ?? ''}'.isNotEmpty) InfoRow('Address', '${w['address']}, ${w['city'] ?? ''}'),
                        ],
                      ),
                    ),
                    if (Place.fromItem(w) != null) ...[
                      const SectionTitle('Location'),
                      MapPreview(lat: Place.fromItem(w)!.lat, lng: Place.fromItem(w)!.lng, label: '${w['address'] ?? ''}, ${w['city'] ?? ''}'),
                    ],
                    const SectionTitle('Free space by day'),
                    _SpaceCalendar(key: ValueKey('cal-${w['id']}-${w['updatedAt']}'), warehouseId: '${w['id']}'),
                    if (types.isNotEmpty) ...[
                      const SectionTitle('Storage types'),
                      Wrap(spacing: 6, runSpacing: 6, children: types.map((e) => Pill('$e', color: Colors.indigo)).toList()),
                    ],
                    if (fac.isNotEmpty) ...[
                      const SectionTitle('Facilities'),
                      Wrap(spacing: 6, runSpacing: 6, children: fac.map((e) => Pill('$e')).toList()),
                    ],
                    if ('${w['description'] ?? ''}'.isNotEmpty) ...[
                      const SectionTitle('About'),
                      Text(tr('${w['description']}'), style: const TextStyle(color: C.grey, height: 1.4)),
                    ],
                    const SizedBox(height: 70),
                  ],
                ),
              ),
              if (canBook)
                SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: C.line))),
                    child: PrimaryButton(label: tr('Request storage space'), icon: Icons.inventory_2_outlined, onPressed: () => _request(w)),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}


/// Free tons of each storage type for every day of the next 6 weeks.
class _SpaceCalendar extends StatefulWidget {
  final String warehouseId;
  const _SpaceCalendar({super.key, required this.warehouseId});
  @override
  State<_SpaceCalendar> createState() => _SpaceCalendarState();
}

class _SpaceCalendarState extends State<_SpaceCalendar> {
  Map? _cal;
  String _type = '';

  @override
  void initState() {
    super.initState();
    WarehouseLogic.get('/warehouses/${widget.warehouseId}/calendar?days=35').then((r) {
      if (!mounted) return;
      final m = r as Map;
      final types = ((m['types'] as Map?) ?? const {}).keys.map((e) => '$e').toList();
      setState(() {
        _cal = m;
        _type = types.isEmpty ? '' : types.first;
      });
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_cal == null) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(color: C.green)));
    final types = ((_cal!['types'] as Map?) ?? const {});
    if (types.isEmpty || _type.isEmpty) return const SizedBox.shrink();
    final t = types[_type] as Map;
    final cap = toNum(t['capacityTons']);
    final free = ((t['free'] as List?) ?? const []).map(toNum).toList();
    final start = DateTime.tryParse('${_cal!['from']}')?.toLocal() ?? DateTime.now();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (types.length > 1) ...[
        ChipRow(items: types.keys.map((e) => '$e').toList(), selected: _type, onSelect: (v) => setState(() => _type = v)),
        const SizedBox(height: 8),
      ],
      DayCalendar(
        start: DateTime(start.year, start.month, start.day),
        days: free.length,
        stateOf: (i) => free[i] <= 0 ? DayState.full : (free[i] < cap ? DayState.part : DayState.free),
        labelOf: (i) => '${numStr(free[i])}t',
      ),
    ]);
  }
}
