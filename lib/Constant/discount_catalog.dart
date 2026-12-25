import 'dart:convert';

import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:romanaappflutter/linkapi.dart';

class DiscountOffer {
  final double originalPrice;
  final double finalPrice;
  final String badge;

  const DiscountOffer({
    required this.originalPrice,
    required this.finalPrice,
    required this.badge,
  });
}

/// أسعار المنتجات المخفّضة من PromoCode/GetDiscountedProducts.
class DiscountCatalog {
  DiscountCatalog._();

  static final offers = <int, DiscountOffer>{}.obs;
  static int _restaurantId = 0;

  static Future<void> load(int restaurantId) async {
    if (restaurantId <= 0 || _restaurantId == restaurantId) return;
    _restaurantId = restaurantId;
    try {
      final response = await http.get(Uri.https(
        AppLink.apiUrl,
        AppLink.getDiscountedProducts,
        {'restaurantId': '$restaurantId'},
      ));
      if (response.statusCode != 200) {
        _restaurantId = 0;
        return;
      }
      final body = json.decode(response.body);
      final data = body is Map ? body['data'] : null;
      if (data is! List) {
        offers.clear();
        return;
      }
      final next = <int, DiscountOffer>{};
      for (final raw in data) {
        if (raw is! Map) continue;
        final id = int.tryParse(
                '${raw['productsId'] ?? raw['ProductsId'] ?? ''}') ??
            0;
        if (id <= 0) continue;
        final original = double.tryParse(
                '${raw['originalPrice'] ?? raw['OriginalPrice'] ?? ''}') ??
            0;
        final finalPrice = double.tryParse(
                '${raw['finalPrice'] ?? raw['FinalPrice'] ?? ''}') ??
            0;
        if (finalPrice <= 0 || original <= finalPrice) continue;
        final percent = double.tryParse(
            '${raw['discountPercent'] ?? raw['DiscountPercent'] ?? ''}');
        final badge = percent != null && percent > 0
            ? '-${percent.toStringAsFixed(0)}%'
            : 'خصم';
        next[id] = DiscountOffer(
          originalPrice: original,
          finalPrice: finalPrice,
          badge: badge,
        );
      }
      offers.assignAll(next);
    } catch (_) {
      _restaurantId = 0;
    }
  }
}
