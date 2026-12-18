import 'package:agrisphere/services/api/agri_api.dart';

/// Agri Inputs module — BUSINESS LOGIC LAYER.
///
/// Role functions: Fertilizer Supplier: manage input stock, input orders and expert services. Farmer: ask an expert.
///
/// Screens in `presentation/agri_inputs/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/agri_inputs/` -> `backend/controllers/agri_inputs/` -> `backend/models/agri_inputs/`.
///
/// Backend endpoints owned by this module: /expert, /queries, /supplier
class AgriInputsLogic {
  AgriInputsLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
