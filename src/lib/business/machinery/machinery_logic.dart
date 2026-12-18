import 'package:agrisphere/services/api/agri_api.dart';

/// Machinery module — BUSINESS LOGIC LAYER.
///
/// Role functions: Machinery Owner: manage machinery, bookings, technicians and maintenance. Farmer / Warehouse Owner / Market Person: book, pay, track and rate machinery.
///
/// Screens in `presentation/machinery/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/machinery/` -> `backend/controllers/machinery/` -> `backend/models/machinery/`.
///
/// Backend endpoints owned by this module: /machinery, /machinery-bookings, /machinery-owner
class MachineryLogic {
  MachineryLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
