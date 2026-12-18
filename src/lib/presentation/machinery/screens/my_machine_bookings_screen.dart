import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/machinery/screens/machinery_browse_screen.dart';
import 'package:agrisphere/presentation/shared/widgets/ux.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/presentation/machinery/screens/booking_detail_screen.dart';
import 'package:agrisphere/presentation/machinery/screens/machinery_widgets.dart';
import 'package:agrisphere/business/machinery/machinery_logic.dart';

/// The renter's own machine bookings (track, pay, rate).
class MyMachineBookingsScreen extends StatefulWidget {
  const MyMachineBookingsScreen({super.key});
  @override
  State<MyMachineBookingsScreen> createState() => _MyMachineBookingsScreenState();
}

class _MyMachineBookingsScreenState extends State<MyMachineBookingsScreen> {
  static const _tabs = {'Active': 'active', 'Past': 'past'};
  String _tab = 'Active';

  @override
  Widget build(BuildContext context) {
    final status = _tabs[_tab]!;
    return ListPage(
      key: ValueKey(_tab),
      title: tr('My machinery bookings'),
      subtitle: tr('Track, pay and rate'),
      headerBottom: HeaderTabs(
        tabs: _tabs.keys.toList(),
        selected: _tab,
        onSelect: (k) => setState(() => _tab = k),
      ),
      load: () => MachineryLogic.get('/machinery-bookings/mine?status=$status'),
      empty: status == 'active' ? 'No active bookings.\nRent or buy a machine to get started.' : 'No past bookings',
      emptyAction: status == 'active' ? EmptyAction('Find a machine', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MachineryBrowseScreen())), icon: Icons.search) : null,
      emptyIcon: Icons.agriculture_outlined,
      item: (ctx, b, reload) => MachineBookingTile(
        b: b,
        onTap: () async {
          await Navigator.push(ctx, MaterialPageRoute(builder: (_) => MachineBookingDetailScreen(bookingId: '${b['id']}')));
          await reload();
        },
      ),
    );
  }
}
