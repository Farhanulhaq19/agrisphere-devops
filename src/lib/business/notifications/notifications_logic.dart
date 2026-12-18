import 'package:agrisphere/services/api/agri_api.dart';
export 'package:agrisphere/services/notifications/push.dart';
export 'package:agrisphere/services/notifications/realtime.dart';

/// Notifications module — BUSINESS LOGIC LAYER.
///
/// Role functions: All roles: in-app and push notifications, live updates and chat.
///
/// Screens in `presentation/notifications/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/notifications/` -> `backend/controllers/notifications/` -> `backend/models/notifications/`.
///
/// Backend endpoints owned by this module: /chats, /devices, /notifications
class NotificationsLogic {
  NotificationsLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
