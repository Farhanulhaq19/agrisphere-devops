import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/product_selling/screens/market_insight_screen.dart';
import 'package:agrisphere/presentation/shared/widgets/ux.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/contact_prompt.dart';
import 'package:agrisphere/presentation/shared/widgets/location.dart';
import 'package:agrisphere/presentation/shared/widgets/media.dart';
import 'package:agrisphere/presentation/shared/widgets/crops.dart';
import 'package:agrisphere/presentation/shared/widgets/voice.dart';
import 'package:agrisphere/presentation/shared/widgets/confirm.dart';
import 'package:agrisphere/presentation/shared/widgets/big_tiles.dart';
import 'package:agrisphere/business/auth/auth_logic.dart';
import 'package:agrisphere/business/product_selling/product_selling_logic.dart';
import 'package:agrisphere/business/shared/shared_logic.dart';

class SellProduceScreen extends StatefulWidget {
  final String? cropName;
  const SellProduceScreen({super.key, this.cropName});
  @override
  State<SellProduceScreen> createState() => _SellProduceScreenState();
}

class _SellProduceScreenState extends State<SellProduceScreen> {
  final _fc = FormCheck();
  final _phone = TextEditingController();
  late final TextEditingController _title;
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _loc = TextEditingController(text: tr('Haripur, Khyber Pakhtunkhwa'));
  final _until = TextEditingController();
  final _desc = TextEditingController();
  List<String> _photos = [];
  Place? _place;
  String _cat = 'Grains';
  String _grade = 'Grade A';
  DateTime? _untilDate;
  num _avg = 0;
  bool _busy = false;
  Crop? _crop; // picked from the pictures
  Map<String, num> _rates = {}; // today's mandi rate per crop key

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.cropName ?? '');
    // contact number is required on every post: fill it from the profile
    AuthLogic.get('/me').then((d) {
      final m = d as Map;
      final p = '${m['phone'] ?? ((m['profile'] as Map?)?['phone']) ?? ''}';
      if (mounted && _phone.text.isEmpty && p.isNotEmpty) setState(() => _phone.text = p);
    }).catchError((_) {});
    if ((widget.cropName ?? '').isNotEmpty) _checkAvg(widget.cropName!);
    ProductSellingLogic.get('/mandi-rates').then((d) {
      final m = <String, num>{};
      for (final r in ((d as Map)['rates'] as List? ?? const [])) {
        m['${r['key']}'] = toNum(r['price']);
      }
      if (mounted) setState(() => _rates = m);
    }).catchError((_) {});
    final c = cropFor(widget.cropName ?? '');
    if (c != null) WidgetsBinding.instance.addPostFrameCallback((_) => _pick(c, speak: false));
  }

  // step 1: tap a crop picture -> name, category and today's price are filled in
  void _pick(Crop c, {bool speak = true}) {
    setState(() {
      _crop = c;
      _title.text = c.name;
      _cat = c.category;
      _price.text = '${(_rates[c.key] ?? c.price).round()}';
    });
    _checkAvg(c.name);
    if (speak) Speak.say(AppLang.isUrdu ? '${c.urdu}۔ کتنے کلو بیچنے ہیں؟' : '${c.name}. How many kilos do you want to sell?');
  }

  void _addKg(num kg) {
    final cur = num.tryParse(_qty.text.trim()) ?? 0;
    setState(() => _qty.text = '${(cur + kg).round()}');
  }

  // step 3: picture + spoken summary, then publish
  Future<void> _confirmAndPublish() async {
    final err = _fc.validate();
    if (err != null) {
      snack(context, err, error: true);
      return;
    }
    final qty = num.tryParse(_qty.text.trim()) ?? 0;
    final price = num.tryParse(_price.text.trim()) ?? 0;
    final name = _crop?.label ?? _title.text.trim();
    final u = AppLang.isUrdu;
    final ok = await confirmBig(
      context,
      title: u ? 'کیا آپ یہ بیچنا چاہتے ہیں؟' : 'Sell this?',
      image: _crop?.photo,
      lines: [
        (Icons.grass_rounded, name),
        (Icons.scale_rounded, u ? '$qty کلو (${(qty / 40).toStringAsFixed(1)} من)' : '$qty kg (${(qty / 40).toStringAsFixed(1)} maund)'),
        (Icons.sell_rounded, u ? '${rs(price)} فی کلو' : '${rs(price)} per kg'),
        (Icons.payments_rounded, u ? 'کل رقم: ${rs(qty * price)}' : 'Total: ${rs(qty * price)}'),
      ],
      spoken: u
          ? '$name، $qty کلو، ${price.round()} روپے فی کلو۔ کل ${(qty * price).round()} روپے۔ ٹھیک ہے تو ہاں دبائیں۔'
          : '$name, $qty kilos at ${price.round()} rupees per kilo. Total ${(qty * price).round()} rupees. Press yes if this is right.',
      yes: 'Yes, sell',
    );
    if (ok) await _publish();
  }

  Future<void> _checkAvg(String q) async {
    if (q.trim().length < 3) {
      if (_avg != 0) setState(() => _avg = 0);
      return;
    }
    try {
      final r = await ProductSellingLogic.get(
        '/market-average?q=${Uri.encodeQueryComponent(q.trim())}',
      );
      if (mounted && _title.text == q) {
        setState(() => _avg = toNum(r['average']));
      }
    } catch (_) {}
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime(2035),
    );
    if (d != null) {
      setState(() {
        _untilDate = d;
        _until.text = fmtDate(d);
      });
    }
  }

  Future<void> _publish() async {
    final formErr = _fc.validate();
    if (formErr != null) {
      snack(context, formErr, error: true);
      return;
    }
    // buyers call or WhatsApp the seller: make sure we have the seller's mobile number
    if (!await ensureContact(context, address: true, why: 'Buyers will call or WhatsApp you on this number.') || !mounted) return;
    setState(() => _busy = true);
    try {
      await ProductSellingLogic.post('/listings', {
        'title': _title.text.trim(),
        'category': _cat,
        'grade': _grade,
        'quantityKg': double.tryParse(_qty.text.trim()) ?? 0,
        'pricePerKg': double.tryParse(_price.text.trim()) ?? 0,
        'location': _loc.text.trim(),
        'description': _desc.text.trim(),
        'photos': _photos,
        'phone': _phone.text.trim(),
        if (_place != null) ...{'lat': _place!.lat, 'lng': _place!.lng, 'address': _place!.address},
        if (_untilDate != null) 'availableUntil': _untilDate!.toIso8601String(),
      });
      if (!mounted) return;
      snack(context, 'Listing published');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, cleanErr(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: Column(
        children: [
          GreenHeader(title: tr('Sell crop'), trailing: HelpButton(howTo: 'Sell in 3 steps. One: tap the picture of your crop. Two: say or type how many kilos. The price is filled in from today\'s mandi rate. Three: press Sell now and check the summary.')),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _stepTitle('1', 'Tap your crop'),
                GridView.count(
                  crossAxisCount: MediaQuery.of(context).size.width > 600 ? 5 : 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 0.82,
                  children: kCrops.map(_cropTile).toList(),
                ),
                const SizedBox(height: 8),
                LiveField('Crop / produce', _title, form: _fc, check: V.minLen(2, 'Produce name'),
                  hint: tr('Or type / say another crop'),
                  icon: Icons.grass,
                  suffix: MicButton(onDone: (w) {
                    final c = cropFor(w);
                    if (c != null) {
                      _pick(c);
                    } else {
                      setState(() => _title.text = w);
                      _checkAvg(w);
                    }
                  }),
                  onChanged: (v) {
                    if (_crop != null && v != _crop!.name) setState(() => _crop = null);
                    _checkAvg(v);
                  },
                ),
                _stepTitle('2', 'How much?'),
                LiveField('Quantity (kg)', _qty, form: _fc, check: V.number('Quantity', min: 1),
                  hint: tr('2000'),
                  type: TextInputType.number,
                  icon: Icons.scale_rounded,
                  suffix: VoiceNumberButton(controller: _qty, onChanged: () => setState(() {})),
                ),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  for (final (kg, label) in const [(40, '+1 maund'), (100, '+100 kg'), (500, '+500 kg'), (1000, '+1000 kg')])
                    ActionChip(
                      avatar: const Icon(Icons.add_circle_outline, size: 18, color: C.green),
                      label: Text(tr(label)),
                      onPressed: () => _addKg(kg),
                    ),
                ]),
                const SizedBox(height: 12),
                LiveField('Price / kg (Rs)', _price, form: _fc, check: V.number('Price', min: 1),
                  hint: tr('120'),
                  type: TextInputType.number,
                  icon: Icons.sell_outlined,
                  suffix: VoiceNumberButton(controller: _price, onChanged: () => setState(() {})),
                  onChanged: (_) => setState(() {}),
                ),
                if (_crop != null || _avg > 0)
                  AppCard(
                    child: Row(children: [
                      const Icon(Icons.bar_chart, color: C.green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('${tr("Today's mandi rate")}: ${rs(_avg > 0 ? _avg : (_rates[_crop?.key] ?? _crop?.price ?? 0))}/kg'),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ]),
                  ),
                if (_phone.text.trim().isEmpty)
                  LiveField('Mobile number (buyers will call you)', _phone, form: _fc, check: V.phone(), icon: Icons.phone_outlined, type: TextInputType.phone, hint: '03001234567'),
                const SizedBox(height: 4),
                Card(
                  elevation: 0,
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: C.line)),
                  child: ExpansionTile(
                    leading: const Icon(Icons.tune_rounded, color: C.green),
                    title: Text(tr('More details (optional)'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(tr('Photos, quality, pickup point, description'), style: const TextStyle(fontSize: 12)),
                    childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    children: [
                      PhotoPickerField(
                        photos: _photos,
                        folder: 'listings',
                        label: 'Produce photos (first one is the cover)',
                        onChanged: (v) => _photos = v,
                      ),
                      Align(alignment: AlignmentDirectional.centerStart, child: Text(tr('Category'), style: const TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600))),
                      const SizedBox(height: 6),
                      ChipRow(items: const ['Grains', 'Veggies', 'Fruits', 'Seeds'], selected: _cat, onSelect: (v) => setState(() => _cat = v)),
                      const SizedBox(height: 14),
                      Align(alignment: AlignmentDirectional.centerStart, child: Text(tr('Quality grade'), style: const TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600))),
                      const SizedBox(height: 6),
                      ChipRow(items: const ['Grade A', 'Grade B', 'Grade C'], selected: _grade, onSelect: (v) => setState(() => _grade = v)),
                      const SizedBox(height: 14),
                      field('Pickup location', _loc, icon: Icons.location_on_outlined),
                      if (_phone.text.trim().isNotEmpty)
                        LiveField('Mobile number (buyers will call you)', _phone, form: _fc, check: V.phone(), icon: Icons.phone_outlined, type: TextInputType.phone, hint: '03001234567'),
                      LocationField(
                        label: 'Pickup point on map (buyers see distance)',
                        value: _place,
                        onChanged: (p) => setState(() {
                          _place = p;
                          if (p.city.isNotEmpty) _loc.text = p.city;
                        }),
                      ),
                      field('Description', _desc, lines: 3, hint: 'Freshly harvested, moisture, packing...', icon: Icons.notes),
                      field('Available until', _until, hint: tr('Pick date'), icon: Icons.calendar_today, readOnly: true, onTap: _pickDate),
                      if (_title.text.trim().length >= 3)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MarketInsightScreen(product: _title.text.trim()))),
                            icon: const Icon(Icons.show_chart),
                            label: Text(tr('See price trend: sell now or hold?')),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _stepTitle('3', 'Sell'),
                PrimaryButton(
                  label: tr('Sell now'),
                  icon: Icons.check,
                  loading: _busy,
                  onPressed: _confirmAndPublish,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepTitle(String n, String t) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 8),
        child: Row(children: [
          CircleAvatar(radius: 13, backgroundColor: C.green, child: Text(tr(n), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13))),
          const SizedBox(width: 8),
          Expanded(child: Text(tr(t), style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800))),
          SpeakButton(text: t, dark: true, small: true),
        ]),
      );

  Widget _cropTile(Crop c) {
    final on = _crop?.key == c.key;
    return Material(
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      child: InkWell(
        onTap: () => _pick(c),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? C.green : C.line, width: on ? 3 : 1)),
          child: Column(children: [
            Expanded(
              child: Stack(fit: StackFit.expand, children: [
                Image.asset(c.photo, fit: BoxFit.cover, errorBuilder: (_, _, _) => const ColoredBox(color: C.line)),
                if (on) const Positioned(top: 4, right: 4, child: CircleAvatar(radius: 11, backgroundColor: C.green, child: Icon(Icons.check, size: 15, color: Colors.white))),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
              child: Text(tr(c.label), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}
