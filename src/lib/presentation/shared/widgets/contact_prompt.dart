import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:agrisphere/business/shared/shared_logic.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';

final _mobile = RegExp(r'^(\+92|0)3\d{9}$');
String _clean(String p) => p.replaceAll(RegExp(r'[\s-]'), '');

/// Fills [c] with the mobile number saved on this phone (from the profile), if it is empty.
Future<void> prefillPhone(TextEditingController c) async {
  try {
    final ph = (await SharedPreferences.getInstance()).getString('user_phone') ?? '';
    if (c.text.trim().isEmpty && ph.isNotEmpty) c.text = ph;
  } catch (_) {}
}

/// Sign-up asks only for the email (that is what we verify). The first time the user
/// books a machine, asks for storage or lists something for sale, this asks for the
/// mobile number (and the address when [address] is true) and saves them on the profile,
/// so it is asked only once. A valid number already typed in the form ([typed]) is saved
/// without asking. Returns false if the user closes the sheet.
Future<bool> ensureContact(BuildContext context, {bool address = false, String why = '', String typed = ''}) async {
  Map me;
  try {
    me = (await SharedLogic.get('/me')) as Map;
  } catch (_) {
    return true; // offline: the screen's own request will show the problem
  }
  if (me['demo'] == true) return true;
  final p = (me['profile'] as Map?) ?? const {};
  final phone = _clean('${me['phone'] ?? ''}'.isNotEmpty ? '${me['phone']}' : '${p['phone'] ?? ''}');
  final addr = '${p['address'] ?? ''}'.trim();
  var needPhone = !_mobile.hasMatch(phone);
  final needAddress = address && addr.length < 10;
  if (needPhone && _mobile.hasMatch(_clean(typed))) {
    try {
      await SharedLogic.put('/profile', {'phone': _clean(typed)});
      await (await SharedPreferences.getInstance()).setString('user_phone', _clean(typed));
      needPhone = false;
    } catch (_) {}
  }
  if (!needPhone && !needAddress) return true;
  if (!context.mounted) return false;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ContactSheet(needPhone: needPhone, needAddress: needAddress, phone: needPhone ? _clean(typed) : phone, address: addr, why: why),
  );
  return saved == true;
}

class _ContactSheet extends StatefulWidget {
  final bool needPhone;
  final bool needAddress;
  final String phone;
  final String address;
  final String why;
  const _ContactSheet({required this.needPhone, required this.needAddress, required this.phone, required this.address, required this.why});

  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  late final _phone = TextEditingController(text: widget.phone);
  late final _addr = TextEditingController(text: widget.address);
  bool _saving = false;
  String? _phoneErr, _addrErr, _err; // shown on the sheet itself (a snack bar would be hidden behind it)

  @override
  void dispose() {
    _phone.dispose();
    _addr.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ph = _clean(_phone.text);
    setState(() {
      _phoneErr = widget.needPhone && !_mobile.hasMatch(ph) ? 'Enter a valid mobile number, e.g. 03001234567' : null;
      _addrErr = widget.needAddress && _addr.text.trim().length < 10 ? 'Enter the full address' : null;
      _err = null;
    });
    final problem = _phoneErr ?? _addrErr;
    if (problem != null) {
      HapticFeedback.heavyImpact();
      Speak.say(problem);
      return;
    }
    setState(() => _saving = true);
    try {
      await SharedLogic.put('/profile', {
        if (widget.needPhone) 'phone': ph,
        if (widget.needAddress) 'address': _addr.text.trim(),
      });
      if (widget.needPhone) {
        final sp = await SharedPreferences.getInstance();
        await sp.setString('user_phone', ph);
      }
      if (!mounted) return;
      snack(context, 'Saved on your profile');
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _err = cleanErr(e);
      });
      Speak.say(_err!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const CircleAvatar(backgroundColor: C.light, child: Icon(Icons.contact_phone_outlined, color: C.green)),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('Your contact details'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
          ]),
          const SizedBox(height: 10),
          Text(
            tr(widget.why.isNotEmpty ? widget.why : 'We need your mobile number so the other person can reach you.'),
            style: const TextStyle(color: C.grey, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(tr('It is saved on your profile, so we ask only once.'), style: const TextStyle(color: C.grey, fontSize: 12)),
          const SizedBox(height: 14),
          if (widget.needPhone)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofocus: true,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ \-]')), LengthLimitingTextInputFormatter(16)],
                decoration: InputDecoration(
                  labelText: tr('Mobile number'),
                  hintText: '03001234567',
                  errorText: _phoneErr == null ? null : tr(_phoneErr!),
                  prefixIcon: const Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          if (widget.needAddress)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _addr,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: tr('Full address'),
                  hintText: tr('House, street, area, city'),
                  errorText: _addrErr == null ? null : tr(_addrErr!),
                  prefixIcon: const Icon(Icons.home_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          if (_err != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(tr(_err!), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
            ),
          PrimaryButton(label: tr('Save and continue'), icon: Icons.check, loading: _saving, onPressed: _save),
        ]),
      ),
    );
  }
}
