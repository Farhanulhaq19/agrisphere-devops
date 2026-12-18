import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:agrisphere/services/api/agri_api.dart';

/// Reads the running release ("App Version: v1.0.0") from GET /api/version.
Future<String?> fetchAppVersion() async {
  try {
    final r = await http
        .get(Uri.parse('${AgriApi.host}/api/version'), headers: {'Cache-Control': 'no-cache'})
        .timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) return null;
    final v = jsonDecode(r.body)['version'];
    return v is String && v.isNotEmpty ? v : null;
  } catch (_) {
    return null;
  }
}

/// Thin footer with the release the server is running, e.g. "App Version: v1.0.0".
/// The text comes from the API, so after a deploy the new release shows on the next
/// page refresh (and within 30 seconds even without one). Shown on the web build only.
class VersionFooter extends StatefulWidget {
  const VersionFooter({super.key, this.show = kIsWeb, this.load = fetchAppVersion});

  final bool show;
  final Future<String?> Function() load;

  @override
  State<VersionFooter> createState() => _VersionFooterState();
}

class _VersionFooterState extends State<VersionFooter> {
  String? _version;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!widget.show) return;
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _refresh());
  }

  Future<void> _refresh() async {
    final v = await widget.load();
    if (mounted && v != null && v != _version) setState(() => _version = v);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.show || _version == null) return const SizedBox.shrink();
    return Material(
      color: const Color(0xFFF1F5F2),
      child: SafeArea(
        top: false,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                _version!,
                key: const Key('app-version'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Color(0xFF4B5563)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
