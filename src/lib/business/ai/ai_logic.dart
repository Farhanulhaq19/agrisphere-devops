import 'package:agrisphere/services/api/agri_api.dart';

/// Ai module — BUSINESS LOGIC LAYER.
///
/// Role functions: All roles: AgriChatBot farming assistant.
///
/// Screens in `presentation/ai/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/ai/` -> `backend/controllers/ai/` -> `backend/models/ai/`.
///
/// Backend endpoints owned by this module: /ai
class AiLogic {
  AiLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
