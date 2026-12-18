import 'package:agrisphere/services/api/agri_api.dart';

/// Product Selling module — BUSINESS LOGIC LAYER.
///
/// Role functions: Farmer: sell products. Market Person: manage offers and orders, track pickup and delivery. Farmer: buy inputs (cart and checkout).
///
/// Screens in `presentation/product_selling/` call this class instead of the network code.
/// It passes each request to the REST API client (`services/api/agri_api.dart`, the service layer),
/// and the backend handles it in `backend/routes/product_selling/` -> `backend/controllers/product_selling/` -> `backend/models/product_selling/`.
///
/// Backend endpoints owned by this module: /cart, /favorites, /listings, /mandi-rates, /market-average, /market-home, /market-insight, /offers, /orders, /payment-info, /sellers
class ProductSellingLogic {
  ProductSellingLogic._();

  static Future<dynamic> get(String path) => AgriApi.get(path);
  static Future<dynamic> post(String path, [Map<String, dynamic>? body]) => AgriApi.post(path, body);
  static Future<dynamic> put(String path, [Map<String, dynamic>? body]) => AgriApi.put(path, body);
  static Future<dynamic> patch(String path, [Map<String, dynamic>? body]) => AgriApi.patch(path, body);
  static Future<dynamic> delete(String path) => AgriApi.delete(path);
}
