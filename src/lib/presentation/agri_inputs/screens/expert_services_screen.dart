import 'package:flutter/material.dart';
import 'package:agrisphere/presentation/shared/i18n/app_lang.dart';
import 'package:agrisphere/presentation/shared/widgets/app_extras.dart';
import 'package:agrisphere/presentation/shared/widgets/app_ui.dart';
import 'package:agrisphere/business/agri_inputs/agri_inputs_logic.dart';

/// Expert services (FR-42, FR-45, FR-47).
/// Supplier: add services, accept / reject farmer requests.
/// Farmer: find a service for a crop, request it, edit or cancel the request.

const _cropList = ['Wheat', 'Rice', 'Maize', 'Cotton', 'Sugarcane', 'Potato', 'Vegetables', 'Fruits'];

String _reqStatus(String s) => const {
      'requested': 'Waiting',
      'accepted': 'Accepted',
      'rejected': 'Rejected',
      'completed': 'Completed',
      'cancelled': 'Cancelled',
    }[s] ??
    s;

Color _reqColor(String s) => switch (s) {
      'accepted' => Colors.blue,
      'completed' => C.green,
      'rejected' || 'cancelled' => Colors.red,
      _ => C.amber,
    };

Future<bool?> _sheet(BuildContext context, String title, List<Widget> Function(StateSetter setM) body) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setM) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(title), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              ...body(setM),
              PrimaryButton(label: tr('Save'), icon: Icons.check, onPressed: () => Navigator.pop(ctx, true)),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _label(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(tr(t), style: const TextStyle(fontSize: 12, color: C.grey, fontWeight: FontWeight.w600)),
    );

// =============================================================== SUPPLIER: my services
class SupplierServicesScreen extends StatelessWidget {
  const SupplierServicesScreen({super.key});

  Future<void> _add(BuildContext context, Future<void> Function() reload) async {
    final title = TextEditingController();
    final fee = TextEditingController();
    final desc = TextEditingController();
    final crops = <String>{};
    final ok = await _sheet(context, 'Add expert service', (setM) => [
          field('Service name', title, hint: 'Soil testing, crop visit, spray advice'),
          field('Fee (Rs, 0 if free)', fee, type: TextInputType.number),
          field('Details', desc, lines: 3),
          _label('Suitable for crops'),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final c in _cropList)
              FilterChip(
                label: Text(tr(c)),
                selected: crops.contains(c),
                onSelected: (on) => setM(() => on ? crops.add(c) : crops.remove(c)),
              ),
          ]),
          const SizedBox(height: 12),
        ]);
    if (ok != true || !context.mounted) return;
    final done = await runAction(
      context,
      () => AgriInputsLogic.post('/supplier/services', {
        'title': title.text.trim(),
        'fee': num.tryParse(fee.text.trim()) ?? 0,
        'description': desc.text.trim(),
        'crops': crops.toList(),
      }),
      ok: 'Service added',
    );
    if (done) await reload();
  }

  @override
  Widget build(BuildContext context) {
    return ListPage(
      title: tr('Expert services'),
      subtitle: tr('Services you offer to farmers'),
      load: () => AgriInputsLogic.get('/supplier/services'),
      empty: 'No services yet. Add soil testing, crop visits or spray advice.',
      emptyIcon: Icons.support_agent_rounded,
      trailing: IconButton(
        tooltip: tr('Requests'),
        icon: const Icon(Icons.inbox_rounded),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupplierServiceRequestsScreen())),
      ),
      fab: (reload) => FloatingActionButton.extended(
        backgroundColor: C.green,
        foregroundColor: Colors.white,
        onPressed: () => _add(context, reload),
        icon: const Icon(Icons.add),
        label: Text(tr('Add service')),
      ),
      item: (ctx, s, reload) => AppCard(
        child: Row(children: [
          const Icon(Icons.support_agent_rounded, color: C.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('${s['title']}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              Text(toNum(s['fee']) > 0 ? rs(toNum(s['fee'])) : tr('Free'), style: const TextStyle(fontSize: 12, color: C.green, fontWeight: FontWeight.w700)),
              if (((s['crops'] as List?) ?? const []).isNotEmpty)
                Text(((s['crops'] as List).map((c) => tr('$c')).join(', ')), style: const TextStyle(fontSize: 11.5, color: C.grey)),
            ]),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            tooltip: tr('Remove'),
            onPressed: () async {
              if (!await confirmDialog(ctx, 'Remove this service?', 'Farmers will no longer see it.')) return;
              if (!ctx.mounted) return;
              final ok = await runAction(ctx, () => AgriInputsLogic.delete('/supplier/services/${s['id']}'), ok: 'Service removed');
              if (ok) await reload();
            },
          ),
        ]),
      ),
    );
  }
}

// =============================================================== SUPPLIER: requests
class SupplierServiceRequestsScreen extends StatelessWidget {
  const SupplierServiceRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListPage(
      title: tr('Expert requests'),
      subtitle: tr('Accept or reject farmer requests'),
      load: () => AgriInputsLogic.get('/supplier/service-requests'),
      empty: 'No requests yet',
      emptyIcon: Icons.inbox_outlined,
      item: (ctx, r, reload) {
        final s = '${r['status']}';
        Future<void> act(String action, String ok) async {
          final done = await runAction(ctx, () => AgriInputsLogic.patch('/expert-requests/${r['id']}/respond', {'action': action}), ok: ok);
          if (done) await reload();
        }

        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(tr('${r['serviceTitle']}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
              Pill(tr(_reqStatus(s)), color: _reqColor(s)),
            ]),
            const SizedBox(height: 4),
            Text('${r['farmerName']}  -  ${tr('${r['crop']}')}', style: const TextStyle(fontSize: 12)),
            Text(tr('${r['message']}'), style: const TextStyle(fontSize: 11.5, color: C.grey)),
            if ('${r['farmerPhone'] ?? ''}'.isNotEmpty) Text('${r['farmerPhone']}', style: const TextStyle(fontSize: 11.5, color: C.grey)),
            if (s == 'requested' || s == 'accepted') const SizedBox(height: 8),
            if (s == 'requested')
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => act('reject', 'Request rejected'),
                    child: Text(tr('Reject'), style: const TextStyle(color: Colors.red)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: C.green, foregroundColor: Colors.white),
                    onPressed: () => act('accept', 'Request accepted'),
                    child: Text(tr('Accept')),
                  ),
                ),
              ]),
            if (s == 'accepted')
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => act('complete', 'Marked completed'), child: Text(tr('Mark completed'))),
              ),
          ]),
        );
      },
    );
  }
}

// =============================================================== FARMER: find a service
class ExpertServicesScreen extends StatefulWidget {
  const ExpertServicesScreen({super.key});
  @override
  State<ExpertServicesScreen> createState() => _ExpertServicesScreenState();
}

class _ExpertServicesScreenState extends State<ExpertServicesScreen> {
  String _crop = 'All crops';

  Future<void> _request(BuildContext context, Map s) async {
    var crop = _crop == 'All crops' ? _cropList.first : _crop;
    final msg = TextEditingController();
    final ok = await _sheet(context, 'Request ${s['title']}', (setM) => [
          _label('Your crop'),
          ChipRow(items: _cropList, selected: crop, onSelect: (v) => setM(() => crop = v)),
          const SizedBox(height: 12),
          field('What do you need?', msg, lines: 3, hint: 'Leaves are turning yellow on 5 acres'),
        ]);
    if (ok != true || !context.mounted) return;
    final done = await runAction(
      context,
      () => AgriInputsLogic.post('/expert-services/${s['id']}/request', {'crop': crop, 'message': msg.text.trim()}),
      ok: 'Request sent',
    );
    if (done && context.mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MyExpertRequestsScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _crop == 'All crops' ? '' : '?crop=${Uri.encodeQueryComponent(_crop)}';
    return ListPage(
      key: ValueKey(_crop),
      title: tr('Request an expert'),
      subtitle: tr('Expert services from suppliers'),
      load: () => AgriInputsLogic.get('/expert-services$q'),
      empty: 'No expert services for this crop yet',
      emptyIcon: Icons.support_agent_rounded,
      trailing: IconButton(
        tooltip: tr('My requests'),
        icon: const Icon(Icons.assignment_rounded),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyExpertRequestsScreen())),
      ),
      top: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ChipRow(items: ['All crops', ..._cropList], selected: _crop, onSelect: (v) => setState(() => _crop = v)),
      ),
      item: (ctx, s, reload) => AppCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(tr('${s['title']}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
            Text(toNum(s['fee']) > 0 ? rs(toNum(s['fee'])) : tr('Free'), style: const TextStyle(color: C.green, fontWeight: FontWeight.w800)),
          ]),
          Text('${s['supplierName']}', style: const TextStyle(fontSize: 12, color: C.grey)),
          if ('${s['description'] ?? ''}'.isNotEmpty) Text(tr('${s['description']}'), style: const TextStyle(fontSize: 12)),
          if (((s['crops'] as List?) ?? const []).isNotEmpty)
            Text(((s['crops'] as List).map((c) => tr('$c')).join(', ')), style: const TextStyle(fontSize: 11.5, color: C.grey)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: C.green, foregroundColor: Colors.white),
              onPressed: () => _request(ctx, s),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: Text(tr('Request')),
            ),
          ),
        ]),
      ),
    );
  }
}

// =============================================================== FARMER: my requests
class MyExpertRequestsScreen extends StatelessWidget {
  const MyExpertRequestsScreen({super.key});

  Future<void> _edit(BuildContext context, Map r, Future<void> Function() reload) async {
    var crop = _cropList.contains('${r['crop']}') ? '${r['crop']}' : _cropList.first;
    final msg = TextEditingController(text: '${r['message'] ?? ''}');
    final ok = await _sheet(context, 'Edit request', (setM) => [
          _label('Your crop'),
          ChipRow(items: _cropList, selected: crop, onSelect: (v) => setM(() => crop = v)),
          const SizedBox(height: 12),
          field('What do you need?', msg, lines: 3),
        ]);
    if (ok != true || !context.mounted) return;
    final done = await runAction(context, () => AgriInputsLogic.patch('/expert-requests/${r['id']}', {'crop': crop, 'message': msg.text.trim()}), ok: 'Request updated');
    if (done) await reload();
  }

  @override
  Widget build(BuildContext context) {
    return ListPage(
      title: tr('My expert requests'),
      subtitle: tr('See the status of each request'),
      load: () => AgriInputsLogic.get('/expert-requests/mine'),
      empty: 'No requests yet',
      emptyIcon: Icons.assignment_outlined,
      item: (ctx, r, reload) {
        final s = '${r['status']}';
        return AppCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(tr('${r['serviceTitle']}'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
              Pill(tr(_reqStatus(s)), color: _reqColor(s)),
            ]),
            Text('${r['supplierName']}  -  ${tr('${r['crop']}')}', style: const TextStyle(fontSize: 12, color: C.grey)),
            Text(tr('${r['message']}'), style: const TextStyle(fontSize: 12)),
            if ('${r['note'] ?? ''}'.isNotEmpty) Text('${tr('Note')}: ${r['note']}', style: const TextStyle(fontSize: 11.5, color: C.grey)),
            if (s == 'requested' || s == 'accepted')
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (s == 'requested') TextButton(onPressed: () => _edit(ctx, r, reload), child: Text(tr('Edit'))),
                TextButton(
                  onPressed: () async {
                    if (!await confirmDialog(ctx, 'Cancel this request?', 'The supplier will be told.')) return;
                    if (!ctx.mounted) return;
                    final ok = await runAction(ctx, () => AgriInputsLogic.patch('/expert-requests/${r['id']}/cancel'), ok: 'Request cancelled');
                    if (ok) await reload();
                  },
                  child: Text(tr('Cancel'), style: const TextStyle(color: Colors.red)),
                ),
              ]),
          ]),
        );
      },
    );
  }
}
