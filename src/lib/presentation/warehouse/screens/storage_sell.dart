import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/warehouse/warehouse_logic.dart';
import 'package:agrisphere/business/product_selling/product_selling_logic.dart';

/// Warehouse + Marketplace together:
/// - sell stored crop on the marketplace (buyers collect it from the warehouse)
/// - price alert: "tell me when potato is above Rs 60/kg"

Future<num> _marketPrice(String crop) async {
  try {
    final r = await ProductSellingLogic.get('/market-price?crop=${Uri.encodeQueryComponent(crop)}');
    return toNum((r as Map)['price']);
  } catch (_) {
    return 0;
  }
}

Widget _sheetBody(BuildContext ctx, String title, List<Widget> children) => Padding(
      padding: EdgeInsets.only(left: 16, right: 16, top: 16, bottom: MediaQuery.of(ctx).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(title), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          ...children,
        ]),
      ),
    );

/// List stored crop on the marketplace. Returns true when listed.
Future<bool> showSellFromStorage(BuildContext context, Map b) async {
  final crop = '${b['crop']}';
  final maxKg = (toNum(b['currentTons']) * 1000).round();
  final kg = TextEditingController(text: '$maxKg');
  final price = TextEditingController();
  var grade = 'Grade A';
  var busy = false;
  final market = await _marketPrice(crop);
  if (market > 0) price.text = '$market';
  if (!context.mounted) return false;
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setM) => _sheetBody(ctx, 'Sell from storage', [
        Text('${tr(crop)} · ${numStr(toNum(b['currentTons']))} t ${tr('in')} ${b['warehouseName']}', style: const TextStyle(color: C.grey)),
        const SizedBox(height: 4),
        if (market > 0) Text('${tr('Market price now')}: ${rs(market)}/kg', style: const TextStyle(fontWeight: FontWeight.w700, color: C.green)),
        const SizedBox(height: 12),
        field('Quantity (kg)', kg, type: TextInputType.number, icon: Icons.scale_outlined),
        field('Price per kg (Rs)', price, type: TextInputType.number, icon: Icons.sell_outlined),
        Text(tr('Quality'), style: const TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        ChipRow(items: const ['Grade A', 'Grade B', 'Grade C'], selected: grade, onSelect: (v) => setM(() => grade = v)),
        const SizedBox(height: 8),
        Text(tr('Buyers collect it from the warehouse. The warehouse owner is told.'), style: const TextStyle(fontSize: 11.5, color: C.grey)),
        const SizedBox(height: 12),
        PrimaryButton(
          label: 'List on marketplace',
          icon: Icons.storefront_outlined,
          loading: busy,
          onPressed: () async {
            setM(() => busy = true);
            final ok = await runAction(ctx, () => WarehouseLogic.post('/storage-bookings/${b['id']}/sell', {
                  'quantityKg': kg.text.trim(),
                  'pricePerKg': price.text.trim(),
                  'grade': grade,
                }), ok: tr('Listed. Buyers can now see it in the marketplace.'));
            setM(() => busy = false);
            if (ok && ctx.mounted) Navigator.pop(ctx, true);
          },
        ),
      ]),
    ),
  );
  kg.dispose();
  price.dispose();
  return done == true;
}

/// Ask to be told when the crop's market price reaches a target.
Future<bool> showPriceAlertSheet(BuildContext context, {required String crop, String? storageBookingId}) async {
  final cropC = TextEditingController(text: crop);
  final target = TextEditingController();
  var busy = false;
  final market = crop.isEmpty ? 0 : await _marketPrice(crop);
  if (market > 0) target.text = '${(market * 1.15).round()}';
  if (!context.mounted) return false;
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setM) => _sheetBody(ctx, 'Price alert', [
        Text(tr('We will notify you when the market price reaches your target.'), style: const TextStyle(color: C.grey)),
        const SizedBox(height: 12),
        field('Crop', cropC, icon: Icons.grass, readOnly: crop.isNotEmpty),
        if (market > 0) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('${tr('Market price now')}: ${rs(market)}/kg', style: const TextStyle(fontWeight: FontWeight.w700, color: C.green))),
        field('Tell me when price is above (Rs/kg)', target, type: TextInputType.number, icon: Icons.notifications_active_outlined),
        PrimaryButton(
          label: 'Set alert',
          icon: Icons.notifications_active_outlined,
          loading: busy,
          onPressed: () async {
            setM(() => busy = true);
            final ok = await runAction(ctx, () => ProductSellingLogic.post('/price-alerts', {
                  'crop': cropC.text.trim(),
                  'targetPrice': target.text.trim(),
                  if (storageBookingId != null) 'storageBookingId': storageBookingId,
                }), ok: tr('Alert set'));
            setM(() => busy = false);
            if (ok && ctx.mounted) Navigator.pop(ctx, true);
          },
        ),
      ]),
    ),
  );
  cropC.dispose();
  target.dispose();
  return done == true;
}

/// All my price alerts.
class PriceAlertsScreen extends StatefulWidget {
  const PriceAlertsScreen({super.key});
  @override
  State<PriceAlertsScreen> createState() => _PriceAlertsScreenState();
}

class _PriceAlertsScreenState extends State<PriceAlertsScreen> {
  late Future<dynamic> _f = ProductSellingLogic.get('/price-alerts');
  void _reload() => setState(() => _f = ProductSellingLogic.get('/price-alerts'));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: C.green,
        onPressed: () async {
          if (await showPriceAlertSheet(context, crop: '')) _reload();
        },
        icon: const Icon(Icons.add_alert_outlined, color: Colors.white),
        label: Text(tr('New alert'), style: const TextStyle(color: Colors.white)),
      ),
      body: Column(children: [
        GreenHeader(title: tr('Price alerts'), subtitle: tr('Know the right time to sell')),
        Expanded(
          child: FutureBuilder(
            future: _f,
            builder: (_, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator(color: C.green));
              final items = (((snap.data as Map?)?['items'] as List?) ?? const []).cast<Map>();
              if (items.isEmpty) return const EmptyState(icon: Icons.notifications_none, text: 'No price alerts yet. Set a target price and we will tell you when to sell.');
              return ListView(padding: const EdgeInsets.all(16), children: [
                for (final a in items)
                  AppCard(
                    child: Row(children: [
                      Icon(a['active'] == true ? Icons.notifications_active_outlined : Icons.check_circle, color: a['active'] == true ? C.amber : C.green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${tr('${a['crop']}')} ≥ ${rs(toNum(a['targetPrice']))}/kg', style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('${tr('Now')}: ${rs(toNum(a['currentPrice']))}/kg · ${tr(a['active'] == true ? 'Watching' : 'Reached')}', style: const TextStyle(fontSize: 12, color: C.grey)),
                          if ('${a['storageBooking'] ?? ''}'.isNotEmpty) Text(tr('Linked to your stored crop'), style: const TextStyle(fontSize: 11, color: Colors.indigo)),
                        ]),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () async {
                          if (await runAction(context, () => ProductSellingLogic.delete('/price-alerts/${a['id']}'))) _reload();
                        },
                      ),
                    ]),
                  ),
              ]);
            },
          ),
        ),
      ]),
    );
  }
}
