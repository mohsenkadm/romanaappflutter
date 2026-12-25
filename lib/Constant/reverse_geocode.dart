import 'dart:convert';

import 'package:http/http.dart' as http;

/// تحويل إحداثيات إلى عنوان نصي عبر Nominatim (OpenStreetMap).
class ReverseGeocode {
  ReverseGeocode._();

  static Future<String?> lookup(double lat, double lng) async {
    try {
      final uri = Uri.https(
        'nominatim.openstreetmap.org',
        '/reverse',
        {
          'lat': lat.toString(),
          'lon': lng.toString(),
          'format': 'json',
          'accept-language': 'ar',
        },
      );
      final response = await http
          .get(
            uri,
            headers: {
              'User-Agent': 'romanaappflutter/2.7.3 (delivery address)',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final body = json.decode(response.body);
      if (body is! Map) return null;
      final display = body['display_name']?.toString().trim();
      if (display == null || display.isEmpty) return null;
      return display;
    } catch (_) {
      return null;
    }
  }
}
