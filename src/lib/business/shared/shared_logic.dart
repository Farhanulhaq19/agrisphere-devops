import 'package:flutter/foundation.dart';
import 'package:agrisphere/services/api/agri_api.dart';
import 'package:agrisphere/services/notifications/realtime.dart';
export 'package:agrisphere/services/device/speak.dart';

/// Shared module — BUSINESS LOGIC LAYER.
///
/// Role functions: Shared helpers used by every module: photos, receipts, payment account, offline state, voice.
///
/// Screens in `presentation/shared/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/shared/` -> `backend/controllers/shared/` -> `backend/models/shared/`.
///
/// Backend endpoints owned by this module: /payment-account, /receipt, /uploads
class SharedLogic {
  SharedLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);

  /// Downloads a private file (e.g. a payment receipt) as bytes.
  static Future<List<int>> bytes(String path) => AgriApi.bytes(path);

  /// Server address, used to show photos stored on the server.
  static String get host => AgriApi.host;

  /// True while the phone cannot reach the server (shows the offline banner).
  static ValueNotifier<bool> get offline => AgriApi.offline;

  /// Live "something changed" events: 'machinery', 'warehouse' or 'listing' (NFR-02).
  static Stream<String> get liveChanges => Realtime.changes;
}
