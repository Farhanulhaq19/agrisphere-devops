import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/ux.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/shared/widgets/contact_prompt.dart';
import 'package:agrisphere/presentation/shared/widgets/location.dart';
import 'package:agrisphere/presentation/shared/widgets/media.dart';
import 'package:agrisphere/business/agri_inputs/agri_inputs_logic.dart';
import 'package:agrisphere/business/auth/auth_logic.dart';

class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});
  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _fc = FormCheck();
  final _phone = TextEditingController();

  @override
  void initState() {
    super.initState();
    // contact number is required on every post: fill it from the profile
    AuthLogic.get('/me').then((d) {
      final m = d as Map;
      final p = '${m['phone'] ?? ((m['profile'] as Map?)?['phone']) ?? ''}';
      if (mounted && _phone.text.isEmpty && p.isNotEmpty) setState(() => _phone.text = p);
    }).catchError((_) {});
  }
  final _title = TextEditingController();
  final _brand = TextEditingController();
  final _batch = TextEditingController();
  DateTime? _expiry;
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _desc = TextEditingController();
  List<String> _photos = [];
  Place? _place;
  String _cat = 'Seeds';
  // FR-43: crops this product is suitable for (farmers filter by these)
  final Set<String> _forCrops = {};
  static const _cropList = ['Wheat', 'Rice', 'Maize', 'Cotton', 'Sugarcane', 'Potato', 'Vegetables', 'Fruits'];
  String _unit = 'kg';
  bool _busy = false;

  Future<void> _save() async {
    final formErr = _fc.validate();
    if (formErr != null) {
      snack(context, formErr, error: true);
      return;
    }
    if (!await ensureContact(context, address: true, why: 'Farmers will call or WhatsApp you on this number.') || !mounted) return;
    setState(() => _busy = true);
    try {
      await AgriInputsLogic.post('/supplier/products', {
        'title': _title.text.trim(),
        'category': _cat,
        'crops': _forCrops.toList(),
        'brand': _brand.text.trim(),
        'batchNo': _batch.text.trim(),
        if (_expiry != null) 'expiryDate': _expiry!.toIso8601String(),
        'unit': _unit,
        'quantityKg': double.tryParse(_qty.text.trim()) ?? 0,
        'pricePerKg': double.tryParse(_price.text.trim()) ?? 0,
        'description': _desc.text.trim(),
        'photos': _photos,
        'phone': _phone.text.trim(),
        if (_place != null) ...{'lat': _place!.lat, 'lng': _place!.lng, 'address': _place!.address, if (_place!.city.isNotEmpty) 'location': _place!.city},
      });
      if (!mounted) return;
      snack(context, 'Product published to the marketplace');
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
          GreenHeader(title: tr('Add product')),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                PhotoPickerField(
                  photos: _photos,
                  folder: 'listings',
                  label: 'Product photos (first one is the cover)',
                  onChanged: (v) => _photos = v,
                ),
                LiveField('Product name', _title, form: _fc, check: V.minLen(2, 'Product name'),
                  hint: tr('DAP Fertilizer'),
                  icon: Icons.inventory_2_outlined,
                ),
                Text(
                  tr('Category'),
                  style: TextStyle(
                    fontSize: 12,
                    color: C.grey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                ChipRow(
                  items: const [
                    'Seeds',
                    'Fertilizer',
                    'Pesticide',
                    'Tools',
                    'Other',
                  ],
                  selected: _cat,
                  onSelect: (v) => setState(() => _cat = v),
                ),
                const SizedBox(height: 12),
                Text(
                  tr('Suitable for crops'),
                  style: const TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in _cropList)
                      FilterChip(
                        label: Text(tr(c)),
                        selected: _forCrops.contains(c),
                        onSelected: (on) => setState(() => on ? _forCrops.add(c) : _forCrops.remove(c)),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                field('Brand', _brand, hint: tr('Engro')),
                Row(children: [
                  Expanded(child: field('Batch number', _batch, hint: tr('Printed on the pack'))),
                  const SizedBox(width: 10),
                  Expanded(
                    child: pickerField('Expiry date', _expiry == null ? 'None' : fmtDate(_expiry!), Icons.event_busy_outlined, () async {
                      final x = await pickDate(context, initial: _expiry ?? DateTime.now().add(const Duration(days: 365)));
                      if (x != null) setState(() => _expiry = x);
                    }),
                  ),
                ]),
                Text(
                  tr('Unit'),
                  style: TextStyle(
                    fontSize: 12,
                    color: C.grey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                ChipRow(
                  items: const ['kg', 'bag', 'piece', 'litre'],
                  selected: _unit,
                  onSelect: (v) => setState(() => _unit = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: LiveField('Stock', _qty, form: _fc, check: V.number('Stock', min: 1),
                        hint: tr('500'),
                        type: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LiveField('Price per unit (Rs)', _price, form: _fc, check: V.number('Price', min: 1),
                        hint: tr('260'),
                        type: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                field(
                  'Description',
                  _desc,
                  hint: tr('What is it and who is it for?'),
                  lines: 3,
                ),
                LiveField('Mobile number (buyers will call you)', _phone, form: _fc, check: V.phone(), icon: Icons.phone_outlined, type: TextInputType.phone, hint: '03001234567'),
                LocationField(
                  label: 'Shop / pickup location',
                  value: _place,
                  onChanged: (p) => setState(() => _place = p),
                ),
                PrimaryButton(
                  label: tr('Publish product'),
                  icon: Icons.check,
                  loading: _busy,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
