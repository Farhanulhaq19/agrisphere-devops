import 'package:agrisphere/services/api/agri_api.dart';
import 'package:agrisphere/services/api/api_service.dart';
export 'package:agrisphere/services/api/api_service.dart';

/// Auth module — BUSINESS LOGIC LAYER.
///
/// Role functions: All roles: register, log in, verify email, switch role, update profile.
///
/// Screens in `presentation/auth/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/auth/` -> `backend/controllers/auth/` -> `backend/models/auth/`.
///
/// Backend endpoints owned by this module: /me, /profile
class AuthLogic {
  AuthLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);

  /// Account service (sign up, log in, OTP, roles, session).
  static ApiService get api => ApiService.instance;
}
