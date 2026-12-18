import 'package:agrisphere/services/api/agri_api.dart';
export 'package:agrisphere/services/device/weather.dart';

/// Farm module — BUSINESS LOGIC LAYER.
///
/// Role functions: Farmer: dashboard, crops and their task calendar, weather tips.
///
/// Screens in `presentation/farm/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/farm/` -> `backend/controllers/farm/` -> `backend/models/farm/`.
///
/// Backend endpoints owned by this module: /crops, /dashboard
class FarmLogic {
  FarmLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
