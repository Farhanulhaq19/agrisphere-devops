import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/machinery/screens/booking_detail_screen.dart';
import 'package:agrisphere/presentation/machinery/screens/machinery_widgets.dart';
import 'package:agrisphere/business/machinery/machinery_logic.dart';

/// Requests, active jobs and history for the owner.
class OwnerBookingsScreen extends StatefulWidget {
  const OwnerBookingsScreen({super.key});
  @override
  State<OwnerBookingsScreen> createState() => _OwnerBookingsScreenState();
}

class _OwnerBookingsScreenState extends State<OwnerBookingsScreen> {
  static const _tabs = {'Requests': 'requests', 'Active': 'active', 'History': 'history'};
  String _tab = 'Requests';

  @override
  Widget build(BuildContext context) {
    final status = _tabs[_tab]!;
    return ListPage(
      key: ValueKey(_tab),
      title: tr('Bookings'),
      subtitle: tr('Manage requests and jobs'),
      headerBottom: HeaderTabs(
        tabs: _tabs.keys.toList(),
        selected: _tab,
        onSelect: (k) => setState(() => _tab = k),
      ),
      load: () => MachineryLogic.get('/machinery-owner/bookings?status=$status'),
      empty: status == 'requests' ? 'No pending requests' : (status == 'active' ? 'No active jobs' : 'No past bookings'),
      emptyIcon: Icons.event_busy_outlined,
      item: (ctx, b, reload) => MachineBookingTile(
        b: b,
        ownerView: true,
        onTap: () async {
          await Navigator.push(ctx, MaterialPageRoute(builder: (_) => MachineBookingDetailScreen(bookingId: '${b['id']}', ownerView: true)));
          await reload();
        },
      ),
    );
  }
}
