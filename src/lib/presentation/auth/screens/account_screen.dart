import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/ux.dart';
import 'package:agrisphere/presentation/notifications/screens/chat.dart';
import 'package:agrisphere/presentation/product_selling/screens/favorites.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/auth/roles.dart';
import 'package:agrisphere/business/auth/session_helper.dart';
import 'package:agrisphere/presentation/auth/screens/change_password_screen.dart';
import 'package:agrisphere/presentation/notifications/screens/notifications_screen.dart';
import 'package:agrisphere/presentation/auth/screens/role_gate_screen.dart';
import 'package:agrisphere/business/auth/auth_logic.dart';

/// One account page for every role: profile, my roles (switch / add / remove),
/// password, notifications and logout. It is a tab in the owner apps and a
/// pushed page from the farmer, supplier and expert homes.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  AuthSession? _s;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await AuthLogic.api.me(); // refreshes the saved roles
    final s = await AuthLogic.api.session();
    if (!mounted) return;
    if (s == null) {
      setState(() => _err = r.message.isEmpty ? 'Please log in again' : r.message);
      return;
    }
    setState(() {
      _s = s;
      _err = null;
      _name.text = s.name;
      _phone.text = s.phone;
    });
  }

  Future<void> _switch(String role) async {
    setState(() => _busy = true);
    final res = await AuthLogic.api.switchRole(role);
    if (!mounted) return;
    if (res.success) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const RoleGateScreen()),
        (route) => false,
      );
    } else {
      setState(() => _busy = false);
      snack(context, res.message, error: true);
    }
  }

  // One row shows the current role. Tapping it opens the list of the other roles:
  // a role you already have switches straight away; a new one is added and then switched to.
  Widget _roleSelector(dynamic s, String active) {
    final info = roleInfo(s.role);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _busy ? null : () => _pickRole(s, active),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: C.green, width: 1.5)),
          child: Row(children: [
            RoleBadge(info.value, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Current role'), style: const TextStyle(fontSize: 12, color: C.grey)),
                Text(tr(info.name), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
            _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: C.green))
                : const Icon(Icons.keyboard_arrow_down_rounded, color: C.green, size: 32),
          ]),
        ),
      ),
    );
  }

  Future<void> _pickRole(dynamic s, String active) async {
    final owned = (s.roles as List).map((r) => normalizeRole('$r')).toSet();
    final others = kRoles.where((r) => r.value != active).toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Switch role'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            ...others.map((r) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  leading: RoleBadge(r.value, size: 42),
                  title: Text(tr(r.name), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(tr(owned.contains(r.value) ? 'Tap to switch' : 'Tap to add and switch'), style: const TextStyle(fontSize: 12)),
                  trailing: Icon(owned.contains(r.value) ? Icons.swap_horiz_rounded : Icons.add_circle_outline, color: C.green),
                  onTap: () => Navigator.pop(ctx, r.value),
                )),
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (!owned.contains(picked)) {
      setState(() => _busy = true);
      final res = await AuthLogic.api.addRoles([picked]);
      if (!mounted) return;
      if (!res.success) {
        setState(() => _busy = false);
        snack(context, res.message, error: true);
        return;
      }
    }
    await _switch(picked);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final res = await AuthLogic.api.updateAccount(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    snack(context, res.success ? 'Profile saved' : res.message, error: !res.success);
    if (res.success) _load();
  }

  Widget _tile(IconData i, String t, String sub, VoidCallback onTap) => AppCard(
    onTap: onTap,
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(color: C.light, borderRadius: BorderRadius.circular(12)),
          child: Icon(i, color: C.green, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(t), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
              Text(tr(sub), style: const TextStyle(fontSize: 11.5, color: C.grey)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right, color: C.grey),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) {
      return Scaffold(
        backgroundColor: C.bg,
        body: Center(
          child: _err == null
              ? const CircularProgressIndicator(color: C.green)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr(_err!)),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: () => logout(context), child: Text(tr('Back to login'))),
                  ],
                ),
        ),
      );
    }
    final active = normalizeRole(s.role);
    return Scaffold(
      backgroundColor: C.bg,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          GreenHeader(
            title: s.name,
            subtitle: s.phone.isNotEmpty ? s.phone : s.email,
            bottom: Align(
              alignment: Alignment.centerLeft,
              child: Pill('Active: ${roleName(s.role)}', color: Colors.white),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionTitle('My role'),
                _roleSelector(s, active),
                const SectionTitle('Profile'),
                field('Full name', _name, icon: Icons.person_outline),
                field('Phone', _phone, type: TextInputType.phone, icon: Icons.phone_outlined),
                PrimaryButton(label: tr('Save profile'), icon: Icons.check, loading: _busy, onPressed: _save),
                const SectionTitle('Account'),
                _tile(Icons.notifications_none, 'Notifications', 'Orders, offers, bookings, replies', () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
                }),
                _tile(Icons.forum_outlined, 'Messages', 'Chats with buyers, sellers and owners', () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatListScreen()));
                }),
                _tile(Icons.favorite_border, 'Saved items', 'Produce, machines and warehouses you saved', () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const SavedScreen()));
                }),
                _tile(Icons.format_size, 'Text size', 'Make the app text bigger', () => showTextSizeSheet(context)),
                _tile(Icons.tour_outlined, 'App tour', 'See how AgriSphere works again', () => AppTour.show(context)),
                _tile(Icons.lock_reset, 'Change password', 'Keep your account secure', () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const ChangePasswordScreen()));
                }),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => logout(context),
                  icon: const Icon(Icons.logout, color: Colors.red),
                  label: Text(tr('Log out'), style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
