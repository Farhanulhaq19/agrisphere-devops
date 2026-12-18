import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/agri_inputs/screens/add_product_screen.dart';
import 'package:agrisphere/presentation/shared/widgets/big_tiles.dart';
import 'package:agrisphere/presentation/agri_inputs/screens/expert_home_screen.dart';
import 'package:agrisphere/presentation/agri_inputs/screens/expert_services_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/my_storage_screen.dart';
import 'package:agrisphere/presentation/warehouse/screens/warehouse_browse_screen.dart';
import 'package:agrisphere/presentation/ai/screens/agri_chatbot_screen.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/agri_inputs/agri_inputs_logic.dart';

class SupplierDashboardScreen extends StatefulWidget {
  final void Function(int) goTab;
  const SupplierDashboardScreen({super.key, required this.goTab});
  @override
  State<SupplierDashboardScreen> createState() =>
      _SupplierDashboardScreenState();
}

class _SupplierDashboardScreenState extends State<SupplierDashboardScreen> {
  late Future<dynamic> _f;

  @override
  void initState() {
    super.initState();
    _f = AgriInputsLogic.get('/supplier/dashboard');
  }

  void _reload() => setState(() => _f = AgriInputsLogic.get('/supplier/dashboard'));

  Widget _stat(dynamic v, String l, Color c) => Expanded(
    child: AppCard(
      margin: const EdgeInsets.only(right: 8, bottom: 12),
      child: Column(
        children: [
          Text(
            tr('$v'),
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: c,
            ),
          ),
          Text(tr(l), style: const TextStyle(fontSize: 11, color: C.grey)),
        ],
      ),
    ),
  );

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      floatingActionButton: const AgriChatBotFab(role: 'supplier'),
      body: Async(
        future: _f,
        onRetry: _reload,
        builder: (data) {
          final m = data as Map;
          final low = (m['lowStock'] as List?) ?? [];
          final recent = (m['recentOrders'] as List?) ?? [];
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
                  eyebrow: m['verified'] == true
                      ? 'Verified supplier'
                      : 'Verification pending',
                  title: '${m['businessName']}',
                  trailing: HelpButton(howTo: 'This is your shop home. Add product: put seeds, fertilizer or tools for sale. My products: change price and stock. Orders: see what farmers bought. Rent storage: keep your stock in a warehouse. Expert advice: answer farmers. Tap the speaker on any button to hear it.'),
                  bottom: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr('Total sales'),
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tr(rs(toNum(m['earnings']))),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.trending_up,
                          color: Colors.white,
                          size: 30,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _stat(m['products'], 'Products', C.green),
                          _stat(m['pending'], 'New orders', C.amber),
                          _stat(m['inProgress'], 'In progress', Colors.blue),
                          _stat(m['delivered'], 'Delivered', C.green),
                        ],
                      ),
                      const SizedBox(height: 14),
                      BigTileGrid(
                        title: 'What do you want to do?',
                        tiles: [
                          BigTile('Add product', Icons.add_circle_rounded, C.green, () => _go(const AddProductScreen()), image: 'assets/photos/tile_fertilizer.jpg'),
                          BigTile('My products', Icons.inventory_rounded, const Color(0xFF7C3AED), () => widget.goTab(1), image: 'assets/photos/tile_seeds.jpg'),
                          BigTile('Orders', Icons.local_shipping_rounded, const Color(0xFF2563EB), () => widget.goTab(2), image: 'assets/photos/tile_orders.jpg'),
                          BigTile('Rent storage', Icons.warehouse_rounded, const Color(0xFF0E7490), () => _go(const WarehouseBrowseScreen()), image: 'assets/photos/tile_storage.jpg'),
                          BigTile('My stored stock', Icons.inventory_2_rounded, const Color(0xFFB45309), () => _go(const MyStorageScreen()), image: 'assets/photos/warehouse_1.jpg'),
                          BigTile('Expert services', Icons.design_services_rounded, const Color(0xFF0F766E), () => _go(const SupplierServicesScreen()), image: 'assets/photos/tile_expert.jpg'),
                          BigTile('Expert advice', Icons.support_agent_rounded, const Color(0xFF059669), () => _go(const ExpertHomeScreen()), image: 'assets/photos/tile_expert.jpg'),
                          BigTile('Ask a question', Icons.record_voice_over_rounded, const Color(0xFFD97706), () => _go(const AgriChatBotScreen(role: 'supplier')), image: 'assets/photos/tile_ask.jpg'),
                          BigTile('Help', Icons.help_rounded, const Color(0xFF475569), () => showHelpSheet(context, howTo: 'This is your shop home. Add product: put seeds, fertilizer or tools for sale. My products: change price and stock. Orders: see what farmers bought. Rent storage: keep your stock in a warehouse. Expert advice: answer farmers. Tap the speaker on any button to hear it.', onAskBot: () => _go(const AgriChatBotScreen(role: 'supplier'))), image: 'assets/photos/tile_help.jpg'),
                        ],
                      ),
                      if (low.isNotEmpty) ...[
                        const SectionTitle('Low stock'),
                        ...low.map(
                          (p) => AppCard(
                            onTap: () => widget.goTab(1),
                            child: Row(
                              children: [
                                const Icon(Icons.warning_amber, color: C.amber),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    tr('${p['title']}'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  tr('${toNum(p['quantityKg']).round()} left'),
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      SectionTitle(
                        'Recent orders',
                        trailing: TextButton(
                          onPressed: () => widget.goTab(2),
                          child: Text(tr('See all')),
                        ),
                      ),
                      if (recent.isEmpty)
                        AppCard(
                          child: Text(
                            tr('No orders yet. They appear here when farmers buy your products.'),
                            style: TextStyle(color: C.grey),
                          ),
                        ),
                      ...recent.map((o) {
                        final s = '${o['status']}';
                        return AppCard(
                          onTap: () => widget.goTab(2),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      tr('#${o['number']} - ${o['buyer']}'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      tr('${o['summary']}'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: C.grey,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Pill(statusLabel(s), color: statusColor(s)),
                                  const SizedBox(height: 4),
                                  Text(
                                    tr(rsShort(toNum(o['total']))),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: C.green,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }),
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
