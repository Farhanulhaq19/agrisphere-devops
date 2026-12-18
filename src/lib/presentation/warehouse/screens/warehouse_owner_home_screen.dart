import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/widgets/usage_chart.dart';
import 'package:agrisphere/presentation/shared/widgets/big_tiles.dart';
import 'package:agrisphere/presentation/ai/screens/agri_chatbot_screen.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/auth/widgets/account_button.dart';
import 'package:agrisphere/presentation/machinery/screens/machinery_browse_screen.dart';
import 'package:agrisphere/presentation/machinery/screens/my_machine_bookings_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/labour_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/storage_booking_detail_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/warehouse_form_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/warehouse_widgets.dart';
import 'package:agrisphere/business/warehouse/warehouse_logic.dart';

class WarehouseOwnerHomeScreen extends StatefulWidget {
  final void Function(int) goTab;
  const WarehouseOwnerHomeScreen({super.key, required this.goTab});
  @override
  State<WarehouseOwnerHomeScreen> createState() => _WarehouseOwnerHomeScreenState();
}

class _WarehouseOwnerHomeScreenState extends State<WarehouseOwnerHomeScreen> {
  late Future<dynamic> _f;

  @override
  void initState() {
    super.initState();
    _f = WarehouseLogic.get('/warehouse-owner/dashboard');
  }

  void _reload() => setState(() => _f = WarehouseLogic.get('/warehouse-owner/dashboard'));

  Future<void> _open(Widget w) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    if (mounted) _reload();
  }

  Widget _quick(IconData i, String l, VoidCallback t) => Expanded(
    child: InkWell(
      onTap: t,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: C.light, borderRadius: BorderRadius.circular(14)),
            child: Icon(i, color: C.green),
          ),
          const SizedBox(height: 6),
          Text(tr(l), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      floatingActionButton: const AgriChatBotFab(role: 'warehouse'),
      body: Async(
        future: _f,
        onRetry: _reload,
        builder: (data) {
          final m = data as Map;
          final recent = (m['recent'] as List?) ?? [];
          return RefreshIndicator(
            color: C.green,
            onRefresh: () async {
              _reload();
              await _f;
            },
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                GreenHeader(
                  eyebrow: 'Warehouse owner',
                  title: '${m['name']}',
                  trailing: const AccountButton(),
                  bottom: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(AppLang.isUrdu
                            ? 'استعمال شدہ جگہ: ${numStr(toNum(m['capacityTons']))} میں سے ${numStr(toNum(m['usedTons']))} ٹن'
                            : 'Space used: ${numStr(toNum(m['usedTons']))} of ${numStr(toNum(m['capacityTons']))} tons', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(value: (toNum(m['occupancy']) / 100).clamp(0.0, 1.0).toDouble(), minHeight: 8, backgroundColor: Colors.white24, color: Colors.white),
                        ),
                        const SizedBox(height: 6),
                        Text(tr('${m['occupancy']}% full'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: BigTileGrid(
                    title: 'What do you want to do?',
                    tiles: [
                      BigTile('Add warehouse', Icons.add_business_rounded, C.green, () => _open(const WarehouseFormScreen()), image: 'assets/photos/tile_storage.jpg'),
                      BigTile('Requests', Icons.inventory_2_rounded, const Color(0xFF2563EB), () => widget.goTab(2), image: 'assets/photos/grain_silo.jpg'),
                      BigTile('Payments', Icons.payments_rounded, const Color(0xFFD97706), () => widget.goTab(3), image: 'assets/photos/tile_money.jpg'),
                      BigTile('Labour', Icons.groups_rounded, const Color(0xFF7C3AED), () => _open(const LabourScreen()), image: 'assets/photos/tile_labour.jpg'),
                      BigTile('Rent tractor', Icons.agriculture_rounded, const Color(0xFFB45309), () => _open(const MachineryBrowseScreen()), image: 'assets/photos/tile_tractor.jpg'),
                      BigTile('Help', Icons.help_rounded, const Color(0xFF475569), () => showHelpSheet(context, howTo: 'This is your warehouse home. Add warehouse: list your storage space. Requests: approve farmers who want to store crops. Payments: see who paid. Labour: manage your workers. Tap the speaker on any button to hear it.', onAskBot: () => _open(const AgriChatBotScreen(role: 'warehouse'))), image: 'assets/photos/tile_help.jpg'),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatGrid([
                        StatCard(icon: Icons.mark_email_unread_outlined, label: tr('New requests'), value: '${m['pendingRequests']}', color: C.amber, onTap: () => widget.goTab(2)),
                        StatCard(icon: Icons.inventory_2_outlined, label: tr('Lots in store'), value: '${m['storedLots']}', onTap: () => widget.goTab(2)),
                        StatCard(icon: Icons.account_balance_wallet_outlined, label: tr('Received'), value: rsShort(toNum(m['earnings'])), onTap: () => widget.goTab(3)),
                        StatCard(icon: Icons.pending_actions, label: tr('Outstanding'), value: rsShort(toNum(m['outstanding'])), color: Colors.red, onTap: () => widget.goTab(3)),
                      ]),
                      const SectionTitle('More options'),
                      Row(
                        children: [
                          _quick(Icons.add_business_outlined, 'Add warehouse', () => _open(const WarehouseFormScreen())),
                          _quick(Icons.groups_outlined, 'Labour (${m['labour']})', () => _open(const LabourScreen())),
                          _quick(Icons.agriculture_outlined, 'Book machinery', () => _open(const MachineryBrowseScreen())),
                          _quick(Icons.local_shipping_outlined, 'Track machinery', () => _open(const MyMachineBookingsScreen())),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const OwnerUsageCard(kind: 'warehouse'),
                      SectionTitle('Recent requests', trailing: TextButton(onPressed: () => widget.goTab(2), child: Text(tr('See all')))),
                      if (recent.isEmpty) AppCard(child: Text(tr('No storage requests yet. List a warehouse so farmers can book space.'), style: TextStyle(color: C.grey))),
                      ...recent.map((b) => StorageBookingTile(
                        b: b as Map,
                        ownerView: true,
                        onTap: () => _open(StorageBookingDetailScreen(bookingId: '${b['id']}', ownerView: true)),
                      )),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
