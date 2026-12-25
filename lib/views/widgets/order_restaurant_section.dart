import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

/// Restaurant block returned beside `order` by GetOrderFullDetails.
class OrderRestaurantInfo {
  const OrderRestaurantInfo({
    required this.name,
    required this.phone,
    required this.logo,
    required this.address,
    required this.categoriesName,
    this.lat,
    this.lng,
  });

  final String name;
  final String phone;
  final String logo;
  final String address;
  final String categoriesName;
  final double? lat;
  final double? lng;

  bool get hasCoords {
    if (lat == null || lng == null) return false;
    if (lat!.abs() < 0.0001 && lng!.abs() < 0.0001) return false;
    return true;
  }

  bool get hasContent =>
      name.isNotEmpty ||
      phone.isNotEmpty ||
      logo.isNotEmpty ||
      address.isNotEmpty ||
      categoriesName.isNotEmpty ||
      hasCoords;

  static OrderRestaurantInfo? tryParse(dynamic data) {
    Map<String, dynamic>? orderMap;
    Map<String, dynamic>? restaurant;
    if (data is List && data.isNotEmpty && data.first is Map) {
      orderMap = Map<String, dynamic>.from(data.first as Map);
      final nested = orderMap['restaurant'] ?? orderMap['Restaurant'];
      if (nested is Map) restaurant = Map<String, dynamic>.from(nested);
    } else if (data is Map) {
      final root = Map<String, dynamic>.from(data);
      final order = root['order'] ?? root['Order'];
      if (order is Map) orderMap = Map<String, dynamic>.from(order);
      final rest = root['restaurant'] ?? root['Restaurant'];
      if (rest is Map) {
        restaurant = Map<String, dynamic>.from(rest);
      } else if (orderMap != null) {
        final nested = orderMap['restaurant'] ?? orderMap['Restaurant'];
        if (nested is Map) restaurant = Map<String, dynamic>.from(nested);
      }
      orderMap ??= root;
    }
    if (orderMap == null && restaurant == null) return null;

    final info = OrderRestaurantInfo(
      name: _str(restaurant, const ['name', 'Name']) ??
          _str(orderMap, const ['restaurantName', 'RestaurantName']) ??
          '',
      phone: _str(restaurant, const ['phone', 'Phone']) ??
          _str(orderMap, const [
            'resPhone',
            'ResPhone',
            'restaurantPhone',
            'RestaurantPhone',
          ]) ??
          '',
      logo: _str(restaurant, const ['logo', 'Logo']) ??
          _str(orderMap, const ['logo', 'Logo']) ??
          '',
      address: _str(restaurant, const ['address', 'Address']) ??
          _str(orderMap, const [
            'restaurantAddress',
            'RestaurantAddress',
            'resAddress',
          ]) ??
          '',
      categoriesName: _str(orderMap, const ['categoriesName', 'CategoriesName']) ??
          _str(restaurant, const ['categoriesName', 'CategoriesName']) ??
          '',
      lat: _coord(restaurant, const ['lat', 'Lat', 'latitude', 'Latitude']) ??
          _coord(orderMap, const ['restaurantLat', 'RestaurantLat']),
      lng: _coord(restaurant, const ['long', 'Long', 'lng', 'longitude', 'Longitude']) ??
          _coord(orderMap, const ['restaurantLong', 'RestaurantLong']),
    );
    if (!info.hasContent) return null;
    return info;
  }

  static Future<void> openDirections(double lat, double lng) async {
    final google = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng',
    );
    final apple = Uri.parse('https://maps.apple.com/?daddr=$lat,$lng&dirflg=d');
    final geo = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
    final targets = Platform.isIOS ? [apple, google, geo] : [geo, google, apple];
    for (final uri in targets) {
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (_) {}
    }
  }

  static String? _str(Map<String, dynamic>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final raw = map[key]?.toString().trim() ?? '';
      if (raw.isEmpty || raw.toLowerCase() == 'null') continue;
      return raw;
    }
    return null;
  }

  static double? _coord(Map<String, dynamic>? map, List<String> keys) {
    if (map == null) return null;
    for (final key in keys) {
      final raw = map[key];
      if (raw == null) continue;
      final value = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
      if (value == null || value.abs() < 0.0001) continue;
      return value;
    }
    return null;
  }
}

class OrderRestaurantSection extends StatelessWidget {
  const OrderRestaurantSection({
    super.key,
    required this.info,
    required this.primary,
  });

  final OrderRestaurantInfo? info;
  final Color primary;

  @override
  Widget build(BuildContext context) {
    final data = info;
    if (data == null || !data.hasContent) return const SizedBox.shrink();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: primary.withOpacity(0.15)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تفاصيل المطعم',
              style: GoogleFonts.cairo(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: primary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _logo(data.logo),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (data.name.isNotEmpty)
                        Text(
                          data.name,
                          style: GoogleFonts.cairo(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      if (data.categoriesName.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          data.categoriesName,
                          style: GoogleFonts.cairo(
                            fontSize: 12,
                            color: Colors.grey[700],
                          ),
                        ),
                      ],
                      if (data.address.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          data.address,
                          style: GoogleFonts.cairo(
                            fontSize: 13,
                            color: Colors.grey[800],
                          ),
                        ),
                      ],
                      if (data.phone.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => launchUrl(Uri(scheme: 'tel', path: data.phone)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.phone_rounded, size: 16, color: primary),
                              const SizedBox(width: 6),
                              Text(
                                data.phone,
                                style: GoogleFonts.cairo(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (data.hasCoords) ...[
              const SizedBox(height: 12),
              _map(data.lat!, data.lng!),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () =>
                      OrderRestaurantInfo.openDirections(data.lat!, data.lng!),
                  icon: const Icon(Icons.navigation_rounded, color: Colors.white),
                  label: Text(
                    'التوجه إلى المطعم',
                    style: GoogleFonts.cairo(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primary,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _logo(String url) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 56,
        height: 56,
        child: url.isEmpty
            ? ColoredBox(
                color: primary.withOpacity(0.08),
                child: Icon(Icons.storefront_rounded, color: primary),
              )
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                httpHeaders: const {
                  'Accept': 'image/webp,image/apng,image/*,*/*;q=0.8',
                },
                errorWidget: (_, __, ___) => ColoredBox(
                  color: primary.withOpacity(0.08),
                  child: Icon(Icons.storefront_rounded, color: primary),
                ),
              ),
      ),
    );
  }

  Widget _map(double lat, double lng) {
    const zoom = 16;
    final n = (1 << zoom).toDouble();
    final x = (lng + 180) / 360 * n;
    final latRad = lat * math.pi / 180;
    final y = (1 -
            math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
        2 *
        n;
    final tileX = x.floor();
    final tileY = y.floor();
    final fx = (x - tileX).clamp(0.0, 1.0);
    final fy = (y - tileY).clamp(0.0, 1.0);
    final url = 'https://tile.openstreetmap.org/$zoom/$tileX/$tileY.png';
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            return Stack(
              children: [
                Positioned.fill(
                  child: Image.network(
                    url,
                    fit: BoxFit.fill,
                    headers: const {'User-Agent': 'RummanaApp/1.0'},
                    errorBuilder: (_, __, ___) =>
                        const ColoredBox(color: Color(0xFFE8EEF2)),
                  ),
                ),
                Positioned(
                  left: fx * width - 16,
                  top: fy * height - 32,
                  child: const Icon(
                    Icons.location_on,
                    color: Colors.red,
                    size: 36,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
