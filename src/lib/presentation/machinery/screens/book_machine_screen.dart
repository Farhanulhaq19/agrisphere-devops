import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/media.dart';
import 'package:agrisphere/presentation/shared/widgets/confirm.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/contact_prompt.dart';
import 'package:agrisphere/presentation/shared/widgets/location.dart';
import 'package:agrisphere/business/machinery/machinery_logic.dart';

/// Pick the time, how long, and whether you want a technician (and for how many hours).
class BookMachineScreen extends StatefulWidget {
  final Map machine;
  const BookMachineScreen({super.key, required this.machine});
  @override
  State<BookMachineScreen> createState() => _BookMachineScreenState();
}

class _BookMachineScreenState extends State<BookMachineScreen> {
  late String _unit;
  DateTime? _start;
  int _qty = 1;
  bool _tech = false;
  int _techHours = 1;
  bool _busy = false;
  final _field = TextEditingController();
  final _notes = TextEditingController();
  final _phone = TextEditingController();
  Place? _fieldPlace;

  Map get m => widget.machine;
  bool get _hasHour => toNum(m['rentPerHour']) > 0;
  bool get _hasDay => toNum(m['rentPerDay']) > 0;
  bool get _hasAcre => toNum(m['rentPerAcre']) > 0;
  int get _span => _unit == 'hour' ? _qty : (_unit == 'acre' ? (_qty / (toNum(m['acresPerHour']) <= 0 ? 1 : toNum(m['acresPerHour']))).ceil().clamp(1, 9999).toInt() : _qty * 24);
  num get _rent => _unit == 'hour' ? _qty * toNum(m['rentPerHour']) : (_unit == 'acre' ? _qty * toNum(m['rentPerAcre']) : _qty * toNum(m['rentPerDay']));
  num get _techCost => _tech ? _techHours * toNum(m['operatorRatePerHour']) : 0;
  num get _transport => toNum(m['transportCharge']);
  num get _acres => _unit == 'acre' ? _qty : (_unit == 'hour' ? _qty * (toNum(m['acresPerHour']) <= 0 ? 1 : toNum(m['acresPerHour'])) : 0);
  num get _fuelLitres => (toNum(m['fuelLitresPerAcre']) * _acres * 10).round() / 10;
  static const _dieselRs = 265;
  num get _total => _rent + _techCost + _transport;
  String get _unitWord => _unit == 'hour' ? 'hours' : (_unit == 'acre' ? 'acres' : 'days');
  String get _unitWordUr => _unit == 'hour' ? 'گھنٹے' : (_unit == 'acre' ? 'ایکڑ' : 'دن');
  // group booking: neighbours share one visit (per-acre only)
  final List<(TextEditingController, TextEditingController, TextEditingController)> _group = [];
  num get _groupAcres => _group.fold<num>(0, (a, g) => a + (num.tryParse(g.$3.text.trim()) ?? 0));
  num _shareOf(num acres) => acres * toNum(m['rentPerAcre']) + _transport / (_group.length + 1) + (_qty == 0 ? 0 : _techCost * acres / _qty);

  @override
  void initState() {
    super.initState();
    prefillPhone(_phone);
    _unit = _hasAcre ? 'acre' : (_hasHour ? 'hour' : 'day');
    _qty = _unit == 'hour' ? toNum(m['minHours']).round().clamp(1, 240).toInt() : 1;
    _techHours = _unit == 'hour' ? _qty : 8;
  }

  @override
  void dispose() {
    _field.dispose();
    _notes.dispose();
    _phone.dispose();
    for (final g in _group) {
      g.$1.dispose();
      g.$2.dispose();
      g.$3.dispose();
    }
    super.dispose();
  }

  void _setUnit(String u) {
    setState(() {
      _unit = u;
      _qty = u == 'hour' ? toNum(m['minHours']).round().clamp(1, 240).toInt() : 1;
      _techHours = u == 'hour' ? _qty : 8;
    });
  }

  void _setQty(int q) {
    final min = _unit == 'hour' ? toNum(m['minHours']).round() : 1;
    final max = _unit == 'hour' ? 240 : (_unit == 'acre' ? 500 : 60);
    setState(() {
      _qty = q.clamp(min < 1 ? 1 : min, max).toInt();
      // keep the technician hours sensible: by default they work the whole booking (max 8 h a day)
      final natural = _unit == 'hour' ? _qty : _qty * 8;
      if (_techHours > _span || _techHours == 0) _techHours = natural;
      if (_unit == 'hour') _techHours = _techHours.clamp(1, _span).toInt();
    });
  }

  Future<void> _submit() async {
    if (_start == null) return snack(context, 'Pick the date and time you need the machine', error: true);
    final u = AppLang.isUrdu;
    if (_group.isNotEmpty && _groupAcres >= _qty) return snack(context, 'Total acres must include your own acres too', error: true);
    final total = _total;
    final pic = firstPhoto(m);
    final yes = await confirmBig(
      context,
      title: u ? 'کیا مشین بک کر دیں؟' : 'Book this machine?',
      image: pic.isEmpty ? null : pic,
      lines: [
        (Icons.agriculture_rounded, '${m['name']}'),
        (Icons.event_rounded, fmtDate(_start!)),
        (Icons.timer_rounded, u ? '$_qty $_unitWordUr' : '$_qty $_unitWord'),
        if (_group.isNotEmpty) (Icons.groups_rounded, u ? '${_group.length} پڑوسی ساتھ' : 'With ${_group.length} neighbour(s)'),
        (Icons.payments_rounded, u ? 'کل رقم: ${rs(total)}' : 'Total: ${rs(total)}'),
      ],
      spoken: u ? '${m['name']}، $_qty $_unitWordUr، کل ${total.round()} روپے۔ ٹھیک ہے تو ہاں دبائیں۔'
          : '${m['name']}, $_qty $_unitWord, total ${total.round()} rupees. Press yes if this is right.',
      yes: 'Yes, book',
    );
    if (!yes || !mounted) return;
    // the owner calls the farmer about the job: make sure we have a mobile number
    if (!await ensureContact(context, why: 'The machine owner will call you on this number about the job.', typed: _phone.text) || !mounted) return;
    await prefillPhone(_phone); // the booking carries the number the owner will call
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(
      context,
      () => MachineryLogic.post('/machinery/${m['id']}/book', {
        'type': 'rent',
        'startAt': _start!.toIso8601String(),
        'rateUnit': _unit,
        'quantity': _qty,
        'withTechnician': _tech,
        'techHours': _tech ? _techHours : 0,
        if (_unit == 'acre' && _group.isNotEmpty)
          'group': [
            for (final g in _group) {'name': g.$1.text.trim(), 'phone': g.$2.text.trim(), 'acres': num.tryParse(g.$3.text.trim()) ?? 0},
          ],
        'fieldLocation': _field.text.trim(),
        if (_fieldPlace != null) ...{'fieldLat': _fieldPlace!.lat, 'fieldLng': _fieldPlace!.lng},
        'notes': _notes.text.trim(),
        'phone': _phone.text.trim(),
      }),
      ok: 'Request sent to ${m['ownerName'] ?? 'the owner'}',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final unitLabel = _unit == 'hour' ? 'hour(s)' : (_unit == 'acre' ? 'acre(s)' : 'day(s)');
    Widget unitChip(String u, String label) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: ChoiceChip(label: Text(tr(label)), selected: _unit == u, showCheckmark: false, selectedColor: C.green, labelStyle: TextStyle(color: _unit == u ? Colors.white : C.text), onSelected: (_) => _setUnit(u)),
        );
    return Scaffold(
      backgroundColor: C.bg,
      body: Column(
        children: [
          GreenHeader(title: 'Book ${m['name']}', subtitle: '${m['ownerName'] ?? ''}  -  ${m['city'] ?? ''}'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if ([_hasHour, _hasDay, _hasAcre].where((x) => x).length > 1) ...[
                  Text(tr('Rent by'), style: TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(runSpacing: 6, children: [
                    if (_hasAcre) unitChip('acre', 'Acre  ${rs(toNum(m['rentPerAcre']))}'),
                    if (_hasHour) unitChip('hour', 'Hour  ${rs(toNum(m['rentPerHour']))}'),
                    if (_hasDay) unitChip('day', 'Day  ${rs(toNum(m['rentPerDay']))}'),
                  ]),
                  const SizedBox(height: 14),
                ],
                pickerField('Start date & time', _start == null ? 'Pick date and time' : fmtIso(_start!.toIso8601String()), Icons.event, () async {
                  final d = await pickDateTime(context, initial: _start);
                  if (d != null) setState(() => _start = d);
                }),
                AppCard(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Expanded(child: Text(AppLang.isUrdu ? 'کتنے $_unitWordUr؟' : 'How many $unitLabel?', style: const TextStyle(fontWeight: FontWeight.w600))),
                      QtyStepper(value: _qty, onMinus: () => _setQty(_qty - 1), onPlus: () => _setQty(_qty + 1)),
                    ],
                  ),
                ),
                if (m['operatorAvailable'] == true) ...[
                  switchRow('Add a technician / operator', '${rs(toNum(m['operatorRatePerHour']))} per hour worked', _tech, (v) => setState(() => _tech = v)),
                  if (_tech)
                    AppCard(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(tr('Technician hours'), style: TextStyle(fontWeight: FontWeight.w600))),
                              QtyStepper(
                                value: _techHours,
                                unit: ' h',
                                onMinus: () => setState(() => _techHours = (_techHours - 1).clamp(1, _span).toInt()),
                                onPlus: () => setState(() => _techHours = (_techHours + 1).clamp(1, _span).toInt()),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('${tr('How many hours you want the technician to work')} (1-$_span)', style: const TextStyle(fontSize: 11.5, color: C.grey)),
                        ],
                      ),
                    ),
                ],
                if (_unit == 'acre') ...[
                  const SectionTitle('Book with neighbours'),
                  Text(tr('Neighbours in your village can share this visit. Everyone pays for their own acres and the transport charge is split.'),
                      style: const TextStyle(fontSize: 11.5, color: C.grey)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _group.length; i++)
                    AppCard(
                      child: Column(children: [
                        Row(children: [
                          Expanded(child: field('Neighbour name', _group[i].$1)),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.red),
                            onPressed: () => setState(() {
                              final g = _group.removeAt(i);
                              g.$1.dispose();
                              g.$2.dispose();
                              g.$3.dispose();
                            }),
                          ),
                        ]),
                        Row(children: [
                          Expanded(child: field('Phone', _group[i].$2, type: TextInputType.phone)),
                          const SizedBox(width: 8),
                          Expanded(child: field('Their acres', _group[i].$3, type: TextInputType.number, onChanged: (_) => setState(() {}))),
                        ]),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text('${tr('Their share')}: ${rs(_shareOf(num.tryParse(_group[i].$3.text.trim()) ?? 0).round())}', style: const TextStyle(fontWeight: FontWeight.w700, color: C.green)),
                        ),
                      ]),
                    ),
                  if (_group.length < 9)
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _group.add((TextEditingController(), TextEditingController(), TextEditingController()))),
                      icon: const Icon(Icons.group_add_outlined),
                      label: Text(tr('Add a neighbour')),
                    ),
                  const SizedBox(height: 12),
                ],
                field('Field location', _field, hint: tr('Village / field name'), icon: Icons.location_on_outlined),
                LocationField(
                  label: 'Pin your field on the map (owner gets directions)',
                  value: _fieldPlace,
                  onChanged: (p) => setState(() {
                    _fieldPlace = p;
                    if (_field.text.trim().isEmpty) _field.text = p.address;
                  }),
                ),
                field('Your phone', _phone, type: TextInputType.phone, icon: Icons.phone_outlined),
                field('Notes for the owner', _notes, lines: 2, hint: tr('Crop, field size, attachments needed...')),
                const SectionTitle('Price'),
                AppCard(
                  child: Column(
                    children: [
                      InfoRow(AppLang.isUrdu ? 'مشین ($_qty $_unitWordUr)' : 'Machine ($_qty $unitLabel)', rs(_rent)),
                      if (_tech) InfoRow('Technician ($_techHours h)', rs(_techCost)),
                      if (_transport > 0) InfoRow('Transport to field', rs(_transport)),
                      const Divider(),
                      InfoRow('Total', rs(_total), bold: true),
                      if (_group.isNotEmpty) InfoRow('Your share', rs((_total - _group.fold<num>(0, (a, g) => a + _shareOf(num.tryParse(g.$3.text.trim()) ?? 0).round())).round()), bold: true),
                      if (_fuelLitres > 0) ...[
                        const Divider(),
                        InfoRow('Diesel (estimate, you buy it)', '${numStr(_fuelLitres)} L ≈ ${rs((_fuelLitres * _dieselRs).round())}'),
                      ],
                    ],
                  ),
                ),
                Text(tr('You pay after the owner accepts your request.'), style: TextStyle(fontSize: 11.5, color: C.grey)),
                const SizedBox(height: 14),
                PrimaryButton(label: tr('Send booking request'), icon: Icons.send, loading: _busy, onPressed: _submit),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
