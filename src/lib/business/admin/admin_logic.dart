import 'package:agrisphere/services/api/agri_api.dart';

/// Admin module — BUSINESS LOGIC LAYER.
///
/// Role functions: Admin: users, listings, payment verification and activity log.
///
/// Screens in `presentation/admin/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/admin/` -> `backend/controllers/admin/` -> `backend/models/admin/`.
///
/// Backend endpoints owned by this module: /admin
class AdminLogic {
  AdminLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
