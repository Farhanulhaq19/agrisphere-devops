import 'package:agrisphere/services/api/agri_api.dart';

/// Warehouse module — BUSINESS LOGIC LAYER.
///
/// Role functions: Warehouse Owner: manage warehouses, stored products, labour, loading and unloading, payments. Other roles: request storage and monitor stock.
///
/// Screens in `presentation/warehouse/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/warehouse/` -> `backend/controllers/warehouse/` -> `backend/models/warehouse/`.
///
/// Backend endpoints owned by this module: /storage-bookings, /warehouse-owner, /warehouses
class WarehouseLogic {
  WarehouseLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
