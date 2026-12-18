import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/media.dart';
import 'package:agrisphere/presentation/shared/widgets/confirm.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/contact_prompt.dart';
import 'package:agrisphere/business/warehouse/warehouse_logic.dart';

/// Crop, quantity, how many days, start date: shows the price before you send.
class RequestStorageScreen extends StatefulWidget {
  final Map warehouse;
  const RequestStorageScreen({super.key, required this.warehouse});
  @override
  State<RequestStorageScreen> createState() => _RequestStorageScreenState();
}

class _RequestStorageScreenState extends State<RequestStorageScreen> {
  final _crop = TextEditingController();
  final _tons = TextEditingController();
  final _days = TextEditingController(text: tr('30'));
  final _notes = TextEditingController();
  final _phone = TextEditingController();
  DateTime? _start;
  late String _type;
  bool _loading = false;
  bool _needLoading = false;

  Map get w => widget.warehouse;

  // free tons of each storage type for the chosen dates (many farmers share one warehouse)
  List _space = const [];
  bool _checking = false;

  Future<void> _checkSpace() async {
    final from = _start ?? DateTime.now();
    final days = _d < 1 ? 1 : _d.round();
    setState(() => _checking = true);
    try {
      final r = await WarehouseLogic.get('/warehouses/${w['id']}?from=${from.toIso8601String().substring(0, 10)}&days=$days');
      if (mounted) setState(() => _space = ((r as Map)['space'] as List?) ?? const []);
    } catch (_) {}
    if (mounted) setState(() => _checking = false);
  }

  num get _free {
    final s = _space.cast<Map>().where((x) => '${x['storageType']}' == _type);
    return s.isEmpty ? toNum(w['availableTons']) : toNum(s.first['freeTons']);
  }

  @override
  void initState() {
    super.initState();
    prefillPhone(_phone);
    final t = (w['storageTypes'] as List?) ?? [];
    _type = t.isEmpty ? 'Dry Store' : '${t.first}';
    _tons.text = numStr(toNum(w['minTons']));
    _space = (w['space'] as List?) ?? const [];
    _checkSpace();
  }

  @override
  void dispose() {
    for (final c in [_crop, _tons, _days, _notes, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  num get _t => num.tryParse(_tons.text.trim()) ?? 0;
  num get _d => num.tryParse(_days.text.trim()) ?? 0;
  num get _cost => (_t * _d * toNum(w['ratePerTonDay'])).round();

  Future<void> _submit() async {
    if (_crop.text.trim().isEmpty) return snack(context, 'Enter the crop you want to store', error: true);
    if (_t < toNum(w['minTons'])) return snack(context, 'Minimum is ${numStr(toNum(w['minTons']))} tons', error: true);
    if (_t > _free) return snack(context, '${tr('Only')} ${numStr(_free)} ${tr('tons of')} ${tr(_type)} ${tr('are free for those dates')}', error: true);
    if (_d < 1) return snack(context, 'Enter the number of days', error: true);
    if (_start == null) return snack(context, 'Pick the date you will bring the crop', error: true);
    final u = AppLang.isUrdu;
    final pic = firstPhoto(w);
    final yes = await confirmBig(
      context,
      title: u ? 'کیا گودام کی درخواست بھیج دیں؟' : 'Send this storage request?',
      image: pic.isEmpty ? null : pic,
      lines: [
        (Icons.warehouse_rounded, '${w['name']}'),
        (Icons.grass_rounded, '${tr(_crop.text.trim())} · ${numStr(_t)} ${u ? 'ٹن' : 'tons'}'),
        (Icons.event_rounded, '${fmtDate(_start!)} · ${numStr(_d)} ${u ? 'دن' : 'days'}'),
        (Icons.payments_rounded, u ? 'کرایہ: ${rs(_cost)}' : 'Rent: ${rs(_cost)}'),
      ],
      spoken: u ? '${tr(_crop.text.trim())}، ${numStr(_t)} ٹن، ${numStr(_d)} دن، کرایہ ${_cost.round()} روپے۔ ٹھیک ہے تو ہاں دبائیں۔'
          : '${_crop.text.trim()}, ${numStr(_t)} tons for ${numStr(_d)} days, rent ${_cost.round()} rupees. Press yes if this is right.',
      yes: 'Yes, send',
    );
    if (!yes || !mounted) return;
    if (!await ensureContact(context, why: 'The warehouse owner will call you on this number about your crop.', typed: _phone.text) || !mounted) return;
    await prefillPhone(_phone); // the booking carries the number the owner will call
    if (!mounted) return;
    setState(() => _loading = true);
    final ok = await runAction(
      context,
      () => WarehouseLogic.post('/warehouses/${w['id']}/request', {
        'crop': _crop.text.trim(),
        'quantityTons': _t,
        'days': _d,
        'startDate': _start!.toIso8601String(),
        'storageType': _type,
        'notes': _notes.text.trim(),
        'phone': _phone.text.trim(),
        'needLoading': _needLoading,
      }),
      ok: 'Request sent to ${w['ownerName'] ?? 'the warehouse'}',
    );
    if (!mounted) return;
    setState(() => _loading = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final types = ((w['storageTypes'] as List?) ?? []).map((e) => '$e').toList();
    return Scaffold(
      backgroundColor: C.bg,
      body: Column(
        children: [
          GreenHeader(title: tr('Request storage'), subtitle: '${w['name']}  -  ${w['city'] ?? ''}'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                field('Crop', _crop, hint: tr('e.g. Wheat'), icon: Icons.grass),
                Row(
                  children: [
                    Expanded(child: field('Quantity (tons)', _tons, type: TextInputType.number, onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 10),
                    Expanded(child: field('Days', _days, type: TextInputType.number, onChanged: (_) => _checkSpace())),
                  ],
                ),
                pickerField('Bring the crop on', _start == null ? 'Pick a date' : fmtDate(_start!), Icons.event, () async {
                  final d = await pickDate(context, initial: _start);
                  if (d != null) {
                    setState(() => _start = d);
                    _checkSpace();
                  }
                }),
                if (types.length > 1) ...[
                  Text(tr('Storage type'), style: TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  ChipRow(items: types, selected: _type, onSelect: (v) => setState(() => _type = v)),
                  const SizedBox(height: 12),
                ],
                AppCard(
                  child: Row(children: [
                    Icon(_t > _free ? Icons.error_outline : Icons.check_circle_outline, color: _t > _free ? Colors.red : C.green),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _checking
                            ? tr('Checking free space...')
                            : '${numStr(_free)} t ${tr(_type)} ${tr('free for your dates')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                switchRow('I need loading / unloading help', 'The warehouse will schedule labour and tell you the charge', _needLoading, (v) => setState(() => _needLoading = v)),
                field('Your phone', _phone, type: TextInputType.phone, icon: Icons.phone_outlined),
                field('Notes', _notes, lines: 2, hint: tr('Bags, moisture, anything the warehouse should know')),
                const SectionTitle('Estimated storage cost'),
                AppCard(
                  child: Column(
                    children: [
                      InfoRow('${numStr(_t)} t x ${numStr(_d)} days', rs(_cost)),
                      InfoRow('Rate', '${rs(toNum(w['ratePerTonDay']))}/ton/day'),
                      const Divider(),
                      InfoRow('Total (before handling)', rs(_cost), bold: true),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                PrimaryButton(label: tr('Send request'), icon: Icons.send, loading: _loading, onPressed: _submit),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
