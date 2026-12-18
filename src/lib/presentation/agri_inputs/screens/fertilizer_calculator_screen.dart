import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/media.dart';
import 'package:agrisphere/business/product_selling/product_selling_logic.dart';

/// Fertilizer calculator: crop + acres -> bags of DAP / Urea / SOP,
/// the cheapest suppliers that have them in stock, and one tap to add all to the cart.
class FertilizerCalculatorScreen extends StatefulWidget {
  final String crop;
  const FertilizerCalculatorScreen({super.key, this.crop = 'Wheat'});
  @override
  State<FertilizerCalculatorScreen> createState() => _FertilizerCalculatorScreenState();
}

class _FertilizerCalculatorScreenState extends State<FertilizerCalculatorScreen> {
  static const _crops = ['Wheat', 'Rice', 'Maize', 'Cotton', 'Sugarcane', 'Potato', 'Vegetables'];
  late String _crop = _crops.contains(widget.crop) ? widget.crop : 'Wheat';
  final _acres = TextEditingController(text: '5');
  Map? _plan;
  String? _err;
  bool _loading = false;
  bool _adding = false;
  // chosen seller for each fertilizer (index into its offers)
  final Map<String, int> _pick = {};

  @override
  void initState() {
    super.initState();
    _calc();
  }

  @override
  void dispose() {
    _acres.dispose();
    super.dispose();
  }

  Future<void> _calc() async {
    final a = num.tryParse(_acres.text.trim()) ?? 0;
    if (a <= 0) {
      setState(() => _err = 'Enter your land in acres');
      return;
    }
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final r = await ProductSellingLogic.get('/fertilizer-plan?crop=${Uri.encodeQueryComponent(_crop)}&acres=$a');
      if (!mounted) return;
      setState(() {
        _plan = r as Map;
        _pick.clear();
      });
    } catch (e) {
      if (mounted) setState(() => _err = '$e'.replaceFirst('Exception: ', ''));
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map> get _items => ((_plan?['items'] as List?) ?? const []).cast<Map>();

  Map? _chosen(Map it) {
    final offers = ((it['offers'] as List?) ?? const []).cast<Map>();
    if (offers.isEmpty) return null;
    return offers[(_pick['${it['product']}'] ?? 0).clamp(0, offers.length - 1)];
  }

  num get _total => _items.fold<num>(0, (a, it) {
        final o = _chosen(it);
        return o == null ? a : a + toNum(o['pricePerBag']) * toNum(it['bags']);
      });

  Future<void> _addAll() async {
    final lines = [
      for (final it in _items)
        if (_chosen(it) != null) {'listingId': '${_chosen(it)!['id']}', 'qtyKg': toNum(it['bags'])},
    ];
    if (lines.isEmpty) return snack(context, 'No supplier has these in stock right now', error: true);
    setState(() => _adding = true);
    final ok = await runAction(context, () async {
      for (final l in lines) {
        await ProductSellingLogic.post('/cart', l);
      }
    }, ok: tr('Added to cart. Items are kept for you for 30 minutes.'));
    if (mounted) setState(() => _adding = false);
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: Column(children: [
        GreenHeader(title: tr('Fertilizer calculator'), subtitle: tr('How many bags your crop needs')),
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Text(tr('Crop'), style: const TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            ChipRow(items: _crops, selected: _crop, onSelect: (v) {
              setState(() => _crop = v);
              _calc();
            }),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(child: field('Land (acres)', _acres, type: TextInputType.number, icon: Icons.landscape_outlined)),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ElevatedButton.icon(onPressed: _loading ? null : _calc, icon: const Icon(Icons.calculate_outlined), label: Text(tr('Calculate'))),
              ),
            ]),
            if (_loading) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: C.green))),
            if (_err != null) AppCard(child: Text(tr(_err!), style: const TextStyle(color: Colors.red))),
            if (!_loading && _plan != null) ...[
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${tr(_crop)} · ${numStr(toNum(_plan!['acres']))} ${tr('acres')}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  for (final it in _items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(children: [
                        const Icon(Icons.inventory_2_outlined, size: 18, color: C.green),
                        const SizedBox(width: 8),
                        Expanded(child: Text(tr('${it['product']}'), style: const TextStyle(fontWeight: FontWeight.w700))),
                        Text('${toNum(it['bags'])} ${tr('bags')}', style: const TextStyle(fontWeight: FontWeight.w800, color: C.green)),
                        Text('  (${numStr(toNum(it['perAcre']))}/${tr('acre')})', style: const TextStyle(fontSize: 11, color: C.grey)),
                      ]),
                    ),
                  const SizedBox(height: 6),
                  Text(tr('${_plan!['note']}'), style: const TextStyle(fontSize: 12, color: C.grey)),
                  const SizedBox(height: 4),
                  Text(tr('General advice for 50 kg bags. A soil test gives the exact dose.'), style: const TextStyle(fontSize: 11, color: C.grey, fontStyle: FontStyle.italic)),
                ]),
              ),
              const SectionTitle('Cheapest suppliers in stock'),
              for (final it in _items) _productCard(it),
              AppCard(
                child: Row(children: [
                  Expanded(child: Text(tr('Total'), style: const TextStyle(fontWeight: FontWeight.w700))),
                  Text(rs(_total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: C.green)),
                ]),
              ),
              PrimaryButton(label: 'Add all to cart', icon: Icons.add_shopping_cart, loading: _adding, onPressed: _total > 0 ? _addAll : null),
              const SizedBox(height: 24),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _productCard(Map it) {
    final offers = ((it['offers'] as List?) ?? const []).cast<Map>();
    final key = '${it['product']}';
    return AppCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${tr(key)} · ${toNum(it['bags'])} ${tr('bags')}', style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        if (offers.isEmpty) Text(tr('No supplier has this in stock right now'), style: const TextStyle(color: Colors.red, fontSize: 12)),
        for (var i = 0; i < offers.length; i++)
          InkWell(
            onTap: () => setState(() => _pick[key] = i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon((_pick[key] ?? 0) == i ? Icons.radio_button_checked : Icons.radio_button_off, color: C.green, size: 20),
                const SizedBox(width: 6),
                if ('${offers[i]['photo'] ?? ''}'.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(right: 8), child: NetPhoto(url: '${offers[i]['photo']}', width: 40, height: 40, radius: 8)),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(child: Text(tr('${offers[i]['title']}'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                      if (offers[i]['verified'] == true) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.verified, size: 14, color: C.green)),
                    ]),
                    Text('${offers[i]['sellerName'] ?? ''} · ${offers[i]['location'] ?? ''}', style: const TextStyle(fontSize: 11, color: C.grey)),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${rs(toNum(offers[i]['pricePerBag']))}/${tr('bag')}', style: const TextStyle(fontSize: 11.5, color: C.grey)),
                  Text(rs(toNum(offers[i]['cost'])), style: const TextStyle(fontWeight: FontWeight.w800, color: C.green)),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }
}
